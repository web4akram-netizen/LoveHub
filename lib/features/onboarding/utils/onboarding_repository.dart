import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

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
    final path = '$userId/avatar.$safeExt';

    await _client.storage.from(avatarBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: true,
            cacheControl: '3600',
            contentType: _contentType(safeExt),
          ),
        );

    return _client.storage.from(avatarBucket).getPublicUrl(path);
  }

  Future<void> saveProfile({
    required String userId,
    required String email,
    required String fullName,
    required DateTime birthDate,
    required String gender,
    required String bio,
    required String avatarUrl,
  }) async {
    final payload = <String, dynamic>{
      'full_name': fullName.trim(),
      'birth_date': _formatDate(birthDate),
      'gender': gender,
      'bio': bio.trim(),
      'avatar_url': avatarUrl,
    };

    final updated = await _client
        .from('users')
        .update(payload)
        .eq('id', userId)
        .select('id')
        .maybeSingle();

    if (updated != null) return;

    // Fallback if the row was not created during email verification.
    await _client.from('users').insert({
      'id': userId,
      'email': email,
      'is_email_verified': true,
      ...payload,
    });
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
