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
  });

  final String id;
  final String authorId;
  final String authorName;
  final String authorAvatarUrl;
  final String body;
  final String imageUrl;
  final DateTime createdAt;
}

/// Feed uses `public.posts` (text + optional image only; no video).
/// Assumed columns: id, author_id, body, image_url, created_at.
/// Requires RLS: authenticated select, insert where author_id = auth.uid().
class FeedRepository {
  FeedRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String imageBucket = 'post-images';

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
    final authors = await _client
        .from('users')
        .select('id, full_name, avatar_url')
        .inFilter('id', authorIds.toList());
    final authorsById = {
      for (final author in authors) author['id'] as String: author,
    };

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
