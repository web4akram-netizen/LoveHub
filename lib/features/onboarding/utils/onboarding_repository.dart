import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/storage/storage_utils.dart';
import '../../profile/utils/profile_details.dart';
import '../../profile/utils/user_handle.dart';

/// Storage bucket expected to exist in Supabase (public read, owner write).
/// Docs: create bucket `avatars` with RLS policies for `{auth.uid()}/...` paths.
class OnboardingRepository {
  OnboardingRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String avatarBucket = 'avatars';

  Future<String> uploadAvatar({
    required String userId,
    required Uint8List bytes,
    required String fileExtension,
  }) async {
    final ext = fileExtension.toLowerCase().replaceAll('.', '');
    final safeExt = ext.isEmpty ? 'jpg' : ext;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final path = '$userId/avatar_$stamp.$safeExt';

    await _client.storage.from(avatarBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: false,
            cacheControl: '3600',
            contentType: _contentType(safeExt),
          ),
        );

    return _client.storage.from(avatarBucket).getPublicUrl(path);
  }

  Future<bool> isAvatarUrlReferenced(String avatarUrl) async {
    final url = avatarUrl.trim();
    if (url.isEmpty) return false;
    final row = await _client
        .from('users')
        .select('id')
        .eq('avatar_url', url)
        .limit(1)
        .maybeSingle();
    return row != null;
  }

  Future<void> cleanupAvatarAfterFailure({
    required String avatarUrl,
    required String userId,
    required Object error,
  }) async {
    final path = storageObjectPathFromUrl(avatarUrl, avatarBucket);
    if (path == null || !path.startsWith('$userId/')) return;
    await cleanupUploadedMediaAfterFailure(
      error: error,
      isReferenced: () => isAvatarUrlReferenced(avatarUrl),
      remove: () => removeStorageObject(_client, avatarBucket, path),
    );
  }

  Future<void> saveProfile({
    required String userId,
    required String email,
    required String fullName,
    required DateTime birthDate,
    required String gender,
    required String bio,
    required String avatarUrl,
    String? handle,
    ProfileDetails? details,
  }) async {
    final basePayload = <String, dynamic>{
      'full_name': fullName.trim(),
      'birth_date': _formatDate(birthDate),
      'gender': gender,
      'bio': bio.trim(),
      'avatar_url': avatarUrl,
    };
    final normalizedHandle =
        handle == null ? null : normalizeUserHandle(handle);
    final fullPayload = <String, dynamic>{
      ...basePayload,
      if (normalizedHandle != null && normalizedHandle.isNotEmpty)
        'handle': normalizedHandle,
      if (details != null) ...details.toUpdateMap(),
    };

    var fallbackUsed = false;
    try {
      final updated = await _client
          .from('users')
          .update(fullPayload)
          .eq('id', userId)
          .select('id')
          .maybeSingle();
      if (updated != null) return;
    } on PostgrestException catch (error) {
      if (details == null || !_isMissingExtendedColumnError(error)) rethrow;
      fallbackUsed = true;
      final updated = await _client
          .from('users')
          .update(basePayload)
          .eq('id', userId)
          .select('id')
          .maybeSingle();
      if (updated != null) return;
    }

    if (!fallbackUsed) {
      try {
        await _client.from('users').insert({
          'id': userId,
          'email': email,
          'is_email_verified': true,
          ...fullPayload,
        });
        return;
      } on PostgrestException catch (error) {
        if (details == null || !_isMissingExtendedColumnError(error)) {
          rethrow;
        }
      }
    }

    // Fallback if the row was not created during email verification, or if
    // migration 009 has not been applied yet.
    await _client.from('users').insert({
      'id': userId,
      'email': email,
      'is_email_verified': true,
      ...basePayload,
    });
  }

  static bool _isMissingExtendedColumnError(PostgrestException error) {
    final code = error.code ?? '';
    if (code == 'PGRST204' || code == '42703') return true;
    final message = error.message.toLowerCase();
    return message.contains('schema cache') ||
        (message.contains('column') && message.contains('does not exist'));
  }

  static String _formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String _contentType(String ext) => switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'gif' => 'image/gif',
        _ => 'image/jpeg',
      };
}
