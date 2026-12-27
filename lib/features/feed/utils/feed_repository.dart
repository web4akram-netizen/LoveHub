import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

class FeedPost {
  const FeedPost({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.authorAvatarUrl,
    required this.body,
    required this.imageUrl,
    required this.createdAt,
    this.likeCount = 0,
    this.likedByMe = false,
    this.savedByMe = false,
  });

  final String id;
  final String authorId;
  final String authorName;
  final String authorAvatarUrl;
  final String body;
  final String imageUrl;
  final DateTime createdAt;
  final int likeCount;
  final bool likedByMe;
  final bool savedByMe;

  FeedPost copyWith({
    String? body,
    String? imageUrl,
    int? likeCount,
    bool? likedByMe,
    bool? savedByMe,
  }) {
    return FeedPost(
      id: id,
      authorId: authorId,
      authorName: authorName,
      authorAvatarUrl: authorAvatarUrl,
      body: body ?? this.body,
      imageUrl: imageUrl ?? this.imageUrl,
      createdAt: createdAt,
      likeCount: likeCount ?? this.likeCount,
      likedByMe: likedByMe ?? this.likedByMe,
      savedByMe: savedByMe ?? this.savedByMe,
    );
  }
}

/// A user who liked a post (shown in the "Who Liked" bottom sheet).
class PostLiker {
  const PostLiker({
    required this.id,
    required this.fullName,
    required this.avatarUrl,
  });

  final String id;
  final String fullName;
  final String avatarUrl;

  String get displayName {
    final name = fullName.trim();
    return name.isEmpty ? 'LoveHub member' : name;
  }
}

/// Feed uses `public.posts` (text + optional image only; no video).
/// Likes live in `public.post_likes` (post_id, user_id) with RLS respecting
/// blocks; reads are graceful if migration 010 has not been applied yet.
class FeedRepository {
  FeedRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String imageBucket = 'post-images';

  String get _meId {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');
    return me.id;
  }

  Future<List<FeedPost>> load() async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');

    final blockRows = await _client
        .from('user_blocks')
        .select('blocker_id, blocked_id')
        .or('blocker_id.eq.${me.id},blocked_id.eq.${me.id}');

    // Mutual invisibility: posts from anyone blocked either way are hidden.
    final blockedIds = <String>{
      for (final row in blockRows)
        row['blocker_id'] == me.id
            ? row['blocked_id'] as String
            : row['blocker_id'] as String,
    };

    final rows = await _client
        .from('posts')
        .select('id, author_id, body, image_url, created_at')
        .order('created_at', ascending: false)
        .limit(50);

    final visible = [
      for (final row in rows)
        if (!blockedIds.contains(row['author_id'] as String)) row,
    ];
    if (visible.isEmpty) return const [];

    final authorIds = {for (final row in visible) row['author_id'] as String};
    final postIds = {for (final row in visible) row['id'] as String};

    final authorsFuture = _client
        .from('users')
        .select('id, full_name, avatar_url')
        .inFilter('id', authorIds.toList());
    final likesFuture = _loadLikeRows(postIds);
    final savedFuture = _loadSavedIds(postIds);

    final authors = await authorsFuture;
    final likeRows = await likesFuture;
    final savedIds = await savedFuture;
    final authorsById = {
      for (final author in authors) author['id'] as String: author,
    };

    final likeCounts = <String, int>{};
    final likedByMe = <String>{};
    for (final like in likeRows) {
      final postId = like['post_id'];
      if (postId is! String) continue;
      likeCounts[postId] = (likeCounts[postId] ?? 0) + 1;
      if (like['user_id'] == me.id) likedByMe.add(postId);
    }

    return [
      for (final row in visible)
        FeedPost(
          id: row['id'] as String,
          authorId: row['author_id'] as String,
          authorName: _nameOf(authorsById[row['author_id']]),
          authorAvatarUrl:
              (authorsById[row['author_id']]?['avatar_url'] as String?) ?? '',
          body: (row['body'] as String?)?.trim() ?? '',
          imageUrl: (row['image_url'] as String?) ?? '',
          createdAt:
              DateTime.tryParse(row['created_at'] as String) ?? DateTime.now(),
          likeCount: likeCounts[row['id'] as String] ?? 0,
          likedByMe: likedByMe.contains(row['id'] as String),
          savedByMe: savedIds.contains(row['id'] as String),
        ),
    ];
  }

  Future<Set<String>> _loadSavedIds(Set<String> postIds) async {
    if (postIds.isEmpty) return const <String>{};
    try {
      final rows = await _client
          .from('saved_posts')
          .select('post_id')
          .eq('user_id', _meId)
          .inFilter('post_id', postIds.toList());
      return {
        for (final row in rows)
          if (row['post_id'] is String) row['post_id'] as String,
      };
    } catch (_) {
      // Saved posts table may not exist before migration 011 is applied.
      return const <String>{};
    }
  }

  Future<void> savePost(String postId) async {
    final meId = _meId;
    try {
      await _client.from('saved_posts').insert({
        'user_id': meId,
        'post_id': postId,
      });
    } on PostgrestException catch (error) {
      // Double-tap / duplicate bookmark is idempotent for the user.
      if (error.code != '23505') rethrow;
    }
  }

  Future<void> unsavePost(String postId) async {
    final meId = _meId;
    await _client
        .from('saved_posts')
        .delete()
        .eq('user_id', meId)
        .eq('post_id', postId);
  }

  /// Loads the signed-in user's saved posts, newest save first, hiding
  /// blocked authors and any post that is no longer available.
  Future<List<FeedPost>> loadSavedPosts() async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');

    final savedRows = await _client
        .from('saved_posts')
        .select('post_id, created_at')
        .eq('user_id', me.id)
        .order('created_at', ascending: false)
        .limit(100);

    final orderedIds = <String>[];
    for (final row in savedRows) {
      final id = row['post_id'];
      if (id is String && !orderedIds.contains(id)) orderedIds.add(id);
    }
    if (orderedIds.isEmpty) return const [];

    final blockRows = await _client
        .from('user_blocks')
        .select('blocker_id, blocked_id')
        .or('blocker_id.eq.${me.id},blocked_id.eq.${me.id}');
    final blockedIds = <String>{
      for (final row in blockRows)
        row['blocker_id'] == me.id
            ? row['blocked_id'] as String
            : row['blocker_id'] as String,
    };

    final rows = await _client
        .from('posts')
        .select('id, author_id, body, image_url, created_at')
        .inFilter('id', orderedIds)
        .limit(100);
    final rowsById = <String, Map<String, dynamic>>{
      for (final row in rows)
        if (row['id'] is String) row['id'] as String: Map<String, dynamic>.from(row),
    };

    final visible = <Map<String, dynamic>>[
      for (final id in orderedIds)
        if (rowsById[id] != null &&
            !blockedIds.contains(rowsById[id]!['author_id']))
          rowsById[id]!,
    ];
    if (visible.isEmpty) return const [];

    final authorIds = {for (final row in visible) row['author_id'] as String};
    final postIds = {for (final row in visible) row['id'] as String};

    final authors = await _client
        .from('users')
        .select('id, full_name, avatar_url')
        .inFilter('id', authorIds.toList());
    final likeRows = await _loadLikeRows(postIds);
    final authorsById = {
      for (final author in authors) author['id'] as String: author,
    };

    final likeCounts = <String, int>{};
    final likedByMe = <String>{};
    for (final like in likeRows) {
      final postId = like['post_id'];
      if (postId is! String) continue;
      likeCounts[postId] = (likeCounts[postId] ?? 0) + 1;
      if (like['user_id'] == me.id) likedByMe.add(postId);
    }

    return [
      for (final row in visible)
        FeedPost(
          id: row['id'] as String,
          authorId: row['author_id'] as String,
          authorName: _nameOf(authorsById[row['author_id']]),
          authorAvatarUrl:
              (authorsById[row['author_id']]?['avatar_url'] as String?) ?? '',
          body: (row['body'] as String?)?.trim() ?? '',
          imageUrl: (row['image_url'] as String?) ?? '',
          createdAt:
              DateTime.tryParse(row['created_at'] as String) ?? DateTime.now(),
          likeCount: likeCounts[row['id'] as String] ?? 0,
          likedByMe: likedByMe.contains(row['id'] as String),
          savedByMe: true,
        ),
    ];
  }

  /// Loads the signed-in user's own posts, newest first.
  Future<List<FeedPost>> loadMyPosts() async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');

    final rows = await _client
        .from('posts')
        .select('id, author_id, body, image_url, created_at')
        .eq('author_id', me.id)
        .order('created_at', ascending: false)
        .limit(100);
    if (rows.isEmpty) return const [];

    final visible = [
      for (final row in rows) Map<String, dynamic>.from(row),
    ];
    final meRow = await _client
        .from('users')
        .select('id, full_name, avatar_url')
        .eq('id', me.id)
        .maybeSingle();
    final myName = _nameOf(meRow == null ? null : Map<String, dynamic>.from(meRow));
    final myAvatar = (meRow?['avatar_url'] as String?) ?? '';

    final postIds = {for (final row in visible) row['id'] as String};
    final likeRows = await _loadLikeRows(postIds);
    final savedIds = await _loadSavedIds(postIds);

    final likeCounts = <String, int>{};
    final likedByMe = <String>{};
    for (final like in likeRows) {
      final postId = like['post_id'];
      if (postId is! String) continue;
      likeCounts[postId] = (likeCounts[postId] ?? 0) + 1;
      if (like['user_id'] == me.id) likedByMe.add(postId);
    }

    return [
      for (final row in visible)
        FeedPost(
          id: row['id'] as String,
          authorId: me.id,
          authorName: myName,
          authorAvatarUrl: myAvatar,
          body: (row['body'] as String?)?.trim() ?? '',
          imageUrl: (row['image_url'] as String?) ?? '',
          createdAt:
              DateTime.tryParse(row['created_at'] as String) ?? DateTime.now(),
          likeCount: likeCounts[row['id'] as String] ?? 0,
          likedByMe: likedByMe.contains(row['id'] as String),
          savedByMe: savedIds.contains(row['id'] as String),
        ),
    ];
  }

  /// Updates the signed-in user's own post. Returns the new image URL when the
  /// image changed (`''` when removed), or null when the existing image stays.
  Future<String?> updatePost({
    required String postId,
    required String body,
    Uint8List? imageBytes,
    String? imageExtension,
    bool removeImage = false,
  }) async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');

    String? nextImageUrl;
    if (imageBytes != null) {
      final ext = (imageExtension ?? 'jpg').toLowerCase().replaceAll('.', '');
      final safeExt = ext.isEmpty ? 'jpg' : ext;
      final path = '${me.id}/${DateTime.now().millisecondsSinceEpoch}.$safeExt';
      await _client.storage.from(imageBucket).uploadBinary(
            path,
            imageBytes,
            fileOptions: FileOptions(
              upsert: false,
              cacheControl: '3600',
              contentType: _contentType(safeExt),
            ),
          );
      nextImageUrl = _client.storage.from(imageBucket).getPublicUrl(path);
    } else if (removeImage) {
      nextImageUrl = '';
    }

    final updates = <String, dynamic>{
      'body': body.trim(),
      if (nextImageUrl != null) 'image_url': nextImageUrl,
    };
    await _client
        .from('posts')
        .update(updates)
        .eq('id', postId)
        .eq('author_id', me.id);
    return nextImageUrl;
  }

  /// Deletes the signed-in user's own post (RLS also enforces ownership).
  Future<void> deletePost(String postId) async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');
    await _client
        .from('posts')
        .delete()
        .eq('id', postId)
        .eq('author_id', me.id);
  }

  Future<List<Map<String, dynamic>>> _loadLikeRows(Set<String> postIds) async {
    if (postIds.isEmpty) return const [];
    try {
      final rows = await _client
          .from('post_likes')
          .select('post_id, user_id')
          .inFilter('post_id', postIds.toList());
      return [
        for (final row in rows) Map<String, dynamic>.from(row),
      ];
    } catch (_) {
      // Likes table may not exist before migration 010 is applied.
      return const [];
    }
  }

  Future<void> likePost(String postId) async {
    final meId = _meId;
    try {
      await _client.from('post_likes').insert({
        'post_id': postId,
        'user_id': meId,
      });
    } on PostgrestException catch (error) {
      // Double-tap / duplicate insert is idempotent for the user.
      if (error.code != '23505') rethrow;
    }
  }

  Future<void> unlikePost(String postId) async {
    final meId = _meId;
    await _client
        .from('post_likes')
        .delete()
        .eq('post_id', postId)
        .eq('user_id', meId);
  }

  Future<List<PostLiker>> loadLikers(String postId) async {
    final rows = await _client
        .from('post_likes')
        .select('user_id')
        .eq('post_id', postId)
        .order('created_at', ascending: false);
    final userIds = <String>[
      for (final row in rows)
        if (row['user_id'] is String) row['user_id'] as String,
    ];
    if (userIds.isEmpty) return const [];

    final users = await _client
        .from('users')
        .select('id, full_name, avatar_url')
        .inFilter('id', userIds);
    final usersById = {
      for (final user in users)
        if (user['id'] is String)
          user['id'] as String: Map<String, dynamic>.from(user),
    };

    return [
      for (final userId in userIds)
        if (usersById[userId] != null)
          PostLiker(
            id: userId,
            fullName:
                (usersById[userId]!['full_name'] as String?)?.trim() ?? '',
            avatarUrl:
                (usersById[userId]!['avatar_url'] as String?) ?? '',
          ),
    ];
  }

  Future<void> createPost({
    required String body,
    Uint8List? imageBytes,
    String? imageExtension,
  }) async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');

    var imageUrl = '';
    if (imageBytes != null) {
      final ext = (imageExtension ?? 'jpg').toLowerCase().replaceAll('.', '');
      final safeExt = ext.isEmpty ? 'jpg' : ext;
      final path = '${me.id}/${DateTime.now().millisecondsSinceEpoch}.$safeExt';
      await _client.storage.from(imageBucket).uploadBinary(
            path,
            imageBytes,
            fileOptions: FileOptions(
              upsert: false,
              cacheControl: '3600',
              contentType: _contentType(safeExt),
            ),
          );
      imageUrl = _client.storage.from(imageBucket).getPublicUrl(path);
    }

    await _client.from('posts').insert({
      'author_id': me.id,
      'body': body.trim(),
      'image_url': imageUrl,
    });
  }

  static String _nameOf(Map<String, dynamic>? author) {
    final name = (author?['full_name'] as String?)?.trim() ?? '';
    return name.isEmpty ? 'LoveHub member' : name;
  }

  static String _contentType(String ext) => switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'gif' => 'image/gif',
        _ => 'image/jpeg',
      };
}
