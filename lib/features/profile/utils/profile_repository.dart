import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/storage/storage_utils.dart';
import 'user_handle.dart';
import 'profile_details.dart';

export 'profile_details.dart';

class UserProfile {
  const UserProfile({
    required this.id,
    required this.email,
    required this.fullName,
    this.handle = '',
    required this.avatarUrl,
    required this.bio,
    required this.gender,
    required this.birthDate,
    required this.lastActiveAt,
    required this.createdAt,
    required this.showOnlineStatus,
    required this.hideApproximateDistance,
    required this.isEmailVerified,
    required this.isOnline,
    this.details = const ProfileDetails(),
  });

  final String id;
  final String email;
  final String fullName;
  final String handle;
  final String avatarUrl;
  final String bio;
  final String gender;
  final DateTime? birthDate;
  final DateTime? lastActiveAt;
  final DateTime? createdAt;
  final bool showOnlineStatus;
  final bool hideApproximateDistance;
  final bool isEmailVerified;

  /// Computed server-side (respects `show_online_status`).
  final bool isOnline;

  /// Extended partner-selection details (privacy-masked by RPCs when public).
  final ProfileDetails details;

  int? get heightCm => details.heightCm;
  int? get weightKg => details.weightKg;
  String? get smokingHabit => details.smokingHabit;
  String? get drinkingHabit => details.drinkingHabit;
  List<String> get hobbies => details.hobbies;
  String? get jobTitle => details.jobTitle;
  String? get company => details.company;
  String? get incomeRange => details.incomeRange;
  String? get hometown => details.hometown;
  String? get currentCity => details.currentCity;
  bool get hideIncome => details.hideIncome;
  bool get hideExactWeight => details.hideExactWeight;

  int? get age {
    final dob = birthDate;
    if (dob == null) return null;
    final now = DateTime.now();
    var years = now.year - dob.year;
    if (now.month < dob.month ||
        (now.month == dob.month && now.day < dob.day)) {
      years -= 1;
    }
    return years;
  }

  String get genderLabel => switch (gender) {
        'female' => 'Female',
        'male' => 'Male',
        'other' => 'Other',
        _ => '',
      };

  String get displayName => fullName.isEmpty ? 'LoveHub member' : fullName;

  String get handleLabel => handle.trim().isEmpty ? '' : '@$handle';

  UserProfile copyWith({
    bool? showOnlineStatus,
    bool? hideApproximateDistance,
    ProfileDetails? details,
  }) {
    return UserProfile(
      id: id,
      email: email,
      fullName: fullName,
      handle: handle,
      avatarUrl: avatarUrl,
      bio: bio,
      gender: gender,
      birthDate: birthDate,
      lastActiveAt: lastActiveAt,
      createdAt: createdAt,
      showOnlineStatus: showOnlineStatus ?? this.showOnlineStatus,
      hideApproximateDistance:
          hideApproximateDistance ?? this.hideApproximateDistance,
      isEmailVerified: isEmailVerified,
      isOnline: isOnline,
      details: details ?? this.details,
    );
  }
}

class BlockedUser {
  const BlockedUser({
    required this.id,
    required this.fullName,
    required this.avatarUrl,
  });

  final String id;
  final String fullName;
  final String avatarUrl;

  String get displayName => fullName.isEmpty ? 'LoveHub member' : fullName;
}

class ProfileRepository {
  ProfileRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String avatarBucket = 'avatars';

  Future<UserProfile> loadMyProfile() async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');
    final raw = await _client.rpc('get_my_profile');
    if (raw == null) throw StateError('Profile not found.');
    return _fromRow(Map<String, dynamic>.from(raw as Map));
  }

  Future<UserProfile> loadProfile(String userId) async {
    final me = _client.auth.currentUser;
    if (me != null && me.id == userId) return loadMyProfile();
    final raw = await _client.rpc(
      'get_public_profile',
      params: {'p_user_id': userId},
    );
    if (raw == null) throw StateError('Profile not found.');
    return _fromRow(Map<String, dynamic>.from(raw as Map));
  }

  Future<void> updateProfile({
    required String userId,
    required String fullName,
    required String bio,
    required String? gender,
    required DateTime? birthDate,
    String? avatarUrl,
    String? handle,
    ProfileDetails? details,
  }) async {
    final basePayload = <String, dynamic>{
      'full_name': fullName.trim(),
      'bio': bio.trim(),
      if (gender != null) 'gender': gender,
      if (birthDate != null) 'birth_date': _formatDate(birthDate),
      if (avatarUrl != null) 'avatar_url': avatarUrl,
    };
    final normalizedHandle =
        handle == null ? null : normalizeUserHandle(handle);
    final corePayload = <String, dynamic>{
      ...basePayload,
      if (normalizedHandle != null && normalizedHandle.isNotEmpty)
        'handle': normalizedHandle,
    };
    if (details == null) {
      await _client.from('users').update(corePayload).eq('id', userId);
      return;
    }
    final payload = <String, dynamic>{
      ...corePayload,
      ...details.toUpdateMap(),
    };
    try {
      await _client.from('users').update(payload).eq('id', userId);
    } on PostgrestException catch (error) {
      // Graceful fallback if migration 009 or 017 has not been applied yet:
      // save the core profile fields instead of failing the whole save.
      if (!isMissingExtendedColumnError(error)) rethrow;
      await _client.from('users').update(basePayload).eq('id', userId);
    }
  }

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

  /// Removes a previous avatar only after confirming no users row references
  /// it (or when the database check says it is safe).
  Future<void> deleteAvatarIfUnreferenced(
    String avatarUrl, {
    required String userId,
  }) async {
    final path = storageObjectPathFromUrl(avatarUrl, avatarBucket);
    if (path == null || !path.startsWith('$userId/')) return;
    await removeMediaIfUnreferenced(
      isReferenced: () => isAvatarUrlReferenced(avatarUrl),
      remove: () => removeStorageObject(_client, avatarBucket, path),
    );
  }

  /// Safe cleanup of a freshly uploaded avatar after a failed profile save.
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

  /// Counts for the profile stats tiles (best-effort; callers handle errors).
  Future<int> loadConnectionsCount() async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');
    final res = await _client
        .from('user_connections')
        .select('id')
        .eq('status', 'accepted')
        .or('sender_id.eq.${me.id},receiver_id.eq.${me.id}')
        .count(CountOption.exact);
    return res.count;
  }

  Future<int> loadPostsCount() async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');
    final res = await _client
        .from('posts')
        .select('id')
        .eq('author_id', me.id)
        .count(CountOption.exact);
    return res.count;
  }

  Future<int> loadBlockedCount() async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');
    final res = await _client
        .from('user_blocks')
        .select('blocked_id')
        .eq('blocker_id', me.id)
        .count(CountOption.exact);
    return res.count;
  }

  Future<int> loadSavedCount() async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');
    final res = await _client
        .from('saved_posts')
        .select('post_id')
        .eq('user_id', me.id)
        .count(CountOption.exact);
    return res.count;
  }

  Future<void> updateSafetySetting({
    required String userId,
    bool? showOnlineStatus,
    bool? hideApproximateDistance,
    bool? hideIncome,
    bool? hideExactWeight,
  }) async {
    final basePayload = <String, dynamic>{
      if (showOnlineStatus != null) 'show_online_status': showOnlineStatus,
      if (hideApproximateDistance != null)
        'hide_approximate_distance': hideApproximateDistance,
    };
    final extendedPayload = <String, dynamic>{
      if (hideIncome != null) 'hide_income': hideIncome,
      if (hideExactWeight != null) 'hide_exact_weight': hideExactWeight,
    };
    if (basePayload.isEmpty && extendedPayload.isEmpty) return;
    final payload = <String, dynamic>{...basePayload, ...extendedPayload};
    try {
      await _client.from('users').update(payload).eq('id', userId);
    } on PostgrestException catch (error) {
      if (extendedPayload.isEmpty ||
          basePayload.isEmpty ||
          !isMissingExtendedColumnError(error)) {
        rethrow;
      }
      // Graceful fallback before migration 009: keep core privacy settings.
      await _client.from('users').update(basePayload).eq('id', userId);
    }
  }

  Future<List<BlockedUser>> loadBlockedUsers() async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');

    final rows = await _client
        .from('user_blocks')
        .select('blocked_id')
        .eq('blocker_id', me.id);
    final ids = [for (final row in rows) row['blocked_id'] as String];
    if (ids.isEmpty) return const [];

    final users = await _client
        .from('users')
        .select('id, full_name, avatar_url')
        .inFilter('id', ids);

    return [
      for (final user in users)
        BlockedUser(
          id: user['id'] as String,
          fullName: (user['full_name'] as String?)?.trim() ?? '',
          avatarUrl: (user['avatar_url'] as String?) ?? '',
        ),
    ];
  }

  Future<bool> isBlockedByMe(String userId) async {
    final me = _client.auth.currentUser;
    if (me == null) return false;
    final row = await _client
        .from('user_blocks')
        .select('blocked_id')
        .eq('blocker_id', me.id)
        .eq('blocked_id', userId)
        .maybeSingle();
    return row != null;
  }

  Future<void> blockUser(String userId) async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');
    try {
      await _client.from('user_blocks').insert({
        'blocker_id': me.id,
        'blocked_id': userId,
      });
    } on PostgrestException catch (e) {
      // Already blocked (unique violation) is treated as success.
      if (e.code != '23505') rethrow;
    }
  }

  Future<void> unblockUser(String userId) async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');
    await _client
        .from('user_blocks')
        .delete()
        .eq('blocker_id', me.id)
        .eq('blocked_id', userId);
  }

  /// Requires `public.reports` table (reporter_id, reported_id, reason).
  Future<void> reportUser({
    required String userId,
    required String reason,
  }) async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');
    await _client.from('reports').insert({
      'reporter_id': me.id,
      'reported_id': userId,
      'reason': reason,
    });
  }

  /// Requires `public.delete_my_account()` security-definer RPC.
  Future<void> deleteAccount() async {
    await _client.rpc('delete_my_account');
  }

  static UserProfile _fromRow(Map<String, dynamic> row) {
    return UserProfile(
      id: row['id'] as String,
      email: (row['email'] as String?) ?? '',
      fullName: (row['full_name'] as String?)?.trim() ?? '',
      handle: (row['handle'] as String?)?.trim() ?? '',
      avatarUrl: (row['avatar_url'] as String?) ?? '',
      bio: (row['bio'] as String?)?.trim() ?? '',
      gender: (row['gender'] as String?) ?? '',
      birthDate: _parseDate(row['birth_date']),
      lastActiveAt: _parseDateTime(row['last_active_at']),
      createdAt: _parseDateTime(row['created_at']),
      showOnlineStatus: (row['show_online_status'] as bool?) ?? true,
      hideApproximateDistance:
          (row['hide_approximate_distance'] as bool?) ?? false,
      isEmailVerified: (row['is_email_verified'] as bool?) ?? false,
      isOnline: row['is_online'] == true,
      details: ProfileDetails.fromMap(row),
    );
  }

  /// Detects PostgREST/Postgres errors caused by the extended columns not
  /// existing yet (before migration 009 is applied).
  static bool isMissingExtendedColumnError(PostgrestException error) {
    final code = error.code ?? '';
    if (code == 'PGRST204' || code == '42703') return true;
    final message = error.message.toLowerCase();
    return message.contains('schema cache') ||
        (message.contains('column') && message.contains('does not exist'));
  }

  static DateTime? _parseDate(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }

  static DateTime? _parseDateTime(Object? value) => _parseDate(value);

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
