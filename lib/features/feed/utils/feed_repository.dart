import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/storage/storage_utils.dart';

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

/// One page of feed posts with keyset cursor metadata for the next request.
class FeedPage {
  const FeedPage({
    required this.posts,
    required this.hasMore,
    this.nextBeforeCreatedAt,
    this.nextBeforeId,
  });

  final List<FeedPost> posts;
  final bool hasMore;
  final DateTime? nextBeforeCreatedAt;
  final String? nextBeforeId;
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
/// Likes live in `public.post_likes` (post_id, user_id) and are protected by
/// RLS. Queries exclude blocked authors before applying limits and use keyset
/// pagination for feed, saved and own-post lists.
class FeedRepository {
  FeedRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String imageBucket = 'post-images';
  static const int defaultPageSize = 20;
  static const String _postColumns =
      'id, author_id, body, image_url, created_at';

  String get _meId {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');
    return me.id;
  }

  Future<List<FeedPost>> load() async => (await loadPage()).posts;

  Future<FeedPage> loadPage({
    DateTime? beforeCreatedAt,
    String? beforeId,
    int limit = defaultPageSize,
  }) async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');

    final blockedIds = await _loadBlockedIds(me.id);
    var query = _client.from('posts').select(_postColumns);
    if (blockedIds.isNotEmpty) {
      query = query.not('author_id', 'in', blockedIds.toList());
    }
    if (beforeCreatedAt != null && beforeId != null) {
      query = query.or(_postCursorFilter(beforeCreatedAt, beforeId));
    }

    final raw = await query
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .limit(limit + 1);
    final hasMore = raw.length > limit;
    final pageRows = [
      for (final row in raw.take(limit))
        Map<String, dynamic>.from(row as Map),
    ];
    final last = pageRows.isEmpty ? null : pageRows.last;
    final posts = await _hydratePosts(pageRows, meId: me.id);
    return FeedPage(
      posts: posts,
      hasMore: hasMore,
      nextBeforeCreatedAt: hasMore && last != null
          ? _parseDate(last['created_at'])
          : null,
      nextBeforeId:
          hasMore && last != null ? last['id'] as String? : null,
    );
  }

  Future<Set<String>> _loadBlockedIds(String meId) async {
    final blockRows = await _client
        .from('user_blocks')
        .select('blocker_id, blocked_id')
        .or('blocker_id.eq.$meId,blocked_id.eq.$meId');
    return <String>{
      for (final row in blockRows)
        row['blocker_id'] == meId
            ? row['blocked_id'] as String
            : row['blocker_id'] as String,
    };
  }

  Future<List<FeedPost>> _hydratePosts(
    List<Map<String, dynamic>> rows, {
    required String meId,
    bool savedByDefault = false,
  }) async {
    if (rows.isEmpty) return const [];

    final authorIds = {for (final row in rows) row['author_id'] as String};
    final postIds = {for (final row in rows) row['id'] as String};

    final authorsFuture = _client
        .from('users')
        .select('id, full_name, avatar_url')
        .inFilter('id', authorIds.toList());
    final likesFuture = _loadLikeRows(postIds);
    final savedFuture = savedByDefault
        ? Future.value(savedIdsForAll(postIds))
        : _loadSavedIds(postIds);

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
      if (like['user_id'] == meId) likedByMe.add(postId);
    }

    return [
      for (final row in rows)
        FeedPost(
          id: row['id'] as String,
          authorId: row['author_id'] as String,
          authorName: _nameOf(authorsById[row['author_id']]),
          authorAvatarUrl:
              (authorsById[row['author_id']]?['avatar_url'] as String?) ?? '',
          body: (row['body'] as String?)?.trim() ?? '',
          imageUrl: (row['image_url'] as String?) ?? '',
          createdAt: _parseDate(row['created_at']) ?? DateTime.now(),
          likeCount: likeCounts[row['id'] as String] ?? 0,
          likedByMe: likedByMe.contains(row['id'] as String),
          savedByMe: savedIds.contains(row['id'] as String),
        ),
    ];
  }

  static Set<String> savedIdsForAll(Set<String> postIds) => {...postIds};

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

  Future<List<FeedPost>> loadSavedPosts() async =>
      (await loadSavedPostsPage()).posts;

  /// Loads saved posts page by page using a keyset cursor on `saved_posts`.
  /// Blocked/deleted/unavailable posts are skipped server-side before results
  /// are returned, and we continue through saved rows when a whole page was
  /// filtered out so the UI still gets visible posts when available.
  Future<FeedPage> loadSavedPostsPage({
    DateTime? beforeCreatedAt,
    String? beforeId,
    int limit = defaultPageSize,
  }) async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');

    final blockedIds = await _loadBlockedIds(me.id);
    var cursorCreated = beforeCreatedAt;
    var cursorId = beforeId;
    final collected = <Map<String, dynamic>>[];
    var hasMore = false;
    DateTime? nextCreated;
    String? nextId;

    while (true) {
      var savedQuery = _client
          .from('saved_posts')
          .select('post_id, created_at')
          .eq('user_id', me.id);
      if (cursorCreated != null && cursorId != null) {
        savedQuery = savedQuery.or(
          _savedCursorFilter(cursorCreated, cursorId),
        );
      }
      final savedRows = await savedQuery
          .order('created_at', ascending: false)
          .order('post_id', ascending: false)
          .limit(limit + 1);
      if (savedRows.isEmpty) {
        hasMore = false;
        nextCreated = null;
        nextId = null;
        break;
      }

      final pageSaved = savedRows.take(limit).toList();
      hasMore = savedRows.length > limit;
      final lastSaved = pageSaved.last;
      nextCreated = _parseDate(lastSaved['created_at']);
      nextId = lastSaved['post_id'] as String?;

      final orderedIds = <String>[];
      for (final row in pageSaved) {
        final id = row['post_id'];
        if (id is String && !orderedIds.contains(id)) orderedIds.add(id);
      }

      if (orderedIds.isNotEmpty) {
        var postQuery = _client
            .from('posts')
            .select(_postColumns)
            .inFilter('id', orderedIds);
        if (blockedIds.isNotEmpty) {
          postQuery = postQuery.not('author_id', 'in', blockedIds.toList());
        }
        final rows = await postQuery.limit(limit);
        final rowsById = <String, Map<String, dynamic>>{
          for (final row in rows)
            if (row['id'] is String)
              row['id'] as String: Map<String, dynamic>.from(row as Map),
        };
        for (final id in orderedIds) {
          final row = rowsById[id];
          if (row != null) collected.add(row);
        }
      }

      if (collected.isNotEmpty || !hasMore) break;
      if (nextCreated == null || nextId == null) {
        hasMore = false;
        break;
      }
      cursorCreated = nextCreated;
      cursorId = nextId;
    }

    final posts = await _hydratePosts(
      collected,
      meId: me.id,
      savedByDefault: true,
    );
    return FeedPage(
      posts: posts,
      hasMore: hasMore,
      nextBeforeCreatedAt: hasMore ? nextCreated : null,
      nextBeforeId: hasMore ? nextId : null,
    );
  }

  Future<List<FeedPost>> loadMyPosts() async => (await loadMyPostsPage()).posts;

  /// Loads the signed-in user's own posts with keyset pagination.
  Future<FeedPage> loadMyPostsPage({
    DateTime? beforeCreatedAt,
    String? beforeId,
    int limit = defaultPageSize,
  }) async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');

    var query = _client
        .from('posts')
        .select(_postColumns)
        .eq('author_id', me.id);
    if (beforeCreatedAt != null && beforeId != null) {
      query = query.or(_postCursorFilter(beforeCreatedAt, beforeId));
    }
    final raw = await query
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .limit(limit + 1);
    final hasMore = raw.length > limit;
    final pageRows = [
      for (final row in raw.take(limit))
        Map<String, dynamic>.from(row as Map),
    ];
    final last = pageRows.isEmpty ? null : pageRows.last;
    final posts = await _hydratePosts(pageRows, meId: me.id);
    return FeedPage(
      posts: posts,
      hasMore: hasMore,
      nextBeforeCreatedAt: hasMore && last != null
          ? _parseDate(last['created_at'])
          : null,
      nextBeforeId:
          hasMore && last != null ? last['id'] as String? : null,
    );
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

    final imageChanges = imageBytes != null || removeImage;
    var oldImageUrl = '';
    if (imageChanges) {
      final existing = await _client
          .from('posts')
          .select('image_url')
          .eq('id', postId)
          .eq('author_id', me.id)
          .maybeSingle();
      if (existing == null) {
        throw StateError('Post not found or you do not have permission to edit it.');
      }
      oldImageUrl = ((existing['image_url'] as String?) ?? '').trim();
    }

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
    Map<String, dynamic>? updated;
    try {
      updated = await _client
          .from('posts')
          .update(updates)
          .eq('id', postId)
          .eq('author_id', me.id)
          .select('id')
          .maybeSingle();
    } catch (error) {
      if (nextImageUrl != null && nextImageUrl.isNotEmpty) {
        await _cleanupUploadedPostImageAfterFailure(
          nextImageUrl,
          me.id,
          error,
        );
      }
      rethrow;
    }
    if (updated == null) {
      if (nextImageUrl != null && nextImageUrl.isNotEmpty) {
        // Confirmed 0-row update: no database row can reference the upload.
        await _deleteOwnedImageUrl(nextImageUrl, me.id);
      }
      throw StateError('Post not found or you do not have permission to edit it.');
    }

    if (nextImageUrl != null &&
        oldImageUrl.isNotEmpty &&
        oldImageUrl != nextImageUrl) {
      await _removeOwnedImageIfUnreferenced(oldImageUrl, me.id);
    }
    return nextImageUrl;
  }

  /// Deletes the signed-in user's own post (RLS also enforces ownership) and
  /// removes its uploaded image object when one exists.
  Future<void> deletePost(String postId) async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');
    final existing = await _client
        .from('posts')
        .select('image_url')
        .eq('id', postId)
        .eq('author_id', me.id)
        .maybeSingle();
    final oldImageUrl = ((existing?['image_url'] as String?) ?? '').trim();
    final deleted = await _client
        .from('posts')
        .delete()
        .eq('id', postId)
        .eq('author_id', me.id)
        .select('id')
        .maybeSingle();
    if (deleted == null) {
      throw StateError(
        'Post not found or you do not have permission to delete it.',
      );
    }
    if (oldImageUrl.isNotEmpty) {
      await _removeOwnedImageIfUnreferenced(oldImageUrl, me.id);
    }
  }

  Future<bool> _isPostImageReferenced(String imageUrl) async {
    final url = imageUrl.trim();
    if (url.isEmpty) return false;
    final row = await _client
        .from('posts')
        .select('id')
        .eq('image_url', url)
        .limit(1)
        .maybeSingle();
    return row != null;
  }

  Future<void> _deleteOwnedImageUrl(String imageUrl, String meId) async {
    final path = storageObjectPathFromUrl(imageUrl, imageBucket);
    if (path == null || !path.startsWith('$meId/')) return;
    await removeStorageObject(_client, imageBucket, path);
  }

  Future<void> _cleanupUploadedPostImageAfterFailure(
    String imageUrl,
    String meId,
    Object error,
  ) async {
    final path = storageObjectPathFromUrl(imageUrl, imageBucket);
    if (path == null || !path.startsWith('$meId/')) return;
    await cleanupUploadedMediaAfterFailure(
      error: error,
      isReferenced: () => _isPostImageReferenced(imageUrl),
      remove: () => removeStorageObject(_client, imageBucket, path),
    );
  }

  Future<void> _removeOwnedImageIfUnreferenced(
    String imageUrl,
    String meId,
  ) async {
    final path = storageObjectPathFromUrl(imageUrl, imageBucket);
    if (path == null || !path.startsWith('$meId/')) return;
    await removeMediaIfUnreferenced(
      isReferenced: () => _isPostImageReferenced(imageUrl),
      remove: () => removeStorageObject(_client, imageBucket, path),
    );
  }

  Future<List<Map<String, dynamic>>> _loadLikeRows(Set<String> postIds) async {
    if (postIds.isEmpty) return const [];
    try {
      final rows = await _client
          .from('post_likes')
          .select('post_id, user_id')
          .inFilter('post_id', postIds.toList());
      return [
        for (final row in rows) Map<String, dynamic>.from(row as Map),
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
          user['id'] as String: Map<String, dynamic>.from(user as Map),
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

    Map<String, dynamic>? inserted;
    try {
      inserted = await _client
          .from('posts')
          .insert({
            'author_id': me.id,
            'body': body.trim(),
            'image_url': imageUrl,
          })
          .select('id')
          .maybeSingle();
    } catch (error) {
      if (imageUrl.isNotEmpty) {
        await _cleanupUploadedPostImageAfterFailure(imageUrl, me.id, error);
      }
      rethrow;
    }
    if (inserted == null) {
      if (imageUrl.isNotEmpty) {
        await _removeOwnedImageIfUnreferenced(imageUrl, me.id);
      }
      throw StateError('Could not publish this post. Please retry.');
    }
  }

  static String _postCursorFilter(DateTime createdAt, String id) {
    final iso = createdAt.toUtc().toIso8601String();
    return 'created_at.lt.$iso,and(created_at.eq.$iso,id.lt.$id)';
  }

  static String _savedCursorFilter(DateTime createdAt, String postId) {
    final iso = createdAt.toUtc().toIso8601String();
    return 'created_at.lt.$iso,and(created_at.eq.$iso,post_id.lt.$postId)';
  }

  static DateTime? _parseDate(Object? value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    return DateTime.tryParse(value.toString());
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
