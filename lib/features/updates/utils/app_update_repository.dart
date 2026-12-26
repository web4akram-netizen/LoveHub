import 'package:supabase_flutter/supabase_flutter.dart';

/// App update information read from `public.app_config` with a fallback to
/// `public.app_versions`. Both tables are read-only for anon/authenticated.
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.latestVersion,
    required this.minSupportedVersion,
    required this.apkDownloadUrl,
    required this.releaseNotes,
    required this.isActive,
  });

  final String latestVersion;
  final String minSupportedVersion;
  final String apkDownloadUrl;
  final String releaseNotes;
  final bool isActive;
}

class AppUpdateRepository {
  AppUpdateRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static AppUpdateInfo? _fromMap(Map<String, dynamic> map) {
    final latest = (map['latest_version'] ?? '').toString().trim();
    if (latest.isEmpty) return null;
    return AppUpdateInfo(
      latestVersion: latest,
      minSupportedVersion:
          (map['min_supported_version'] ?? latest).toString().trim(),
      apkDownloadUrl: (map['apk_download_url'] ?? '').toString().trim(),
      releaseNotes: (map['release_notes'] ?? '').toString().trim(),
      isActive: map['is_active'] != false,
    );
  }

  Future<AppUpdateInfo?> loadLatest() async {
    // Primary source: single-row app_config table.
    try {
      final row = await _client
          .from('app_config')
          .select(
            'latest_version, min_supported_version, apk_download_url, '
            'release_notes, is_active',
          )
          .eq('id', 1)
          .eq('is_active', true)
          .maybeSingle();
      if (row != null) {
        final info = _fromMap(Map<String, dynamic>.from(row));
        if (info != null) return info;
      }
    } catch (_) {
      // Fall through to app_versions / silent no-op when not configured.
    }

    try {
      final rows = await _client
          .from('app_versions')
          .select(
            'latest_version, min_supported_version, apk_download_url, '
            'release_notes, is_active',
          )
          .eq('platform', 'android')
          .eq('is_active', true)
          .order('created_at', ascending: false)
          .limit(1);
      if (rows.isNotEmpty) {
        return _fromMap(Map<String, dynamic>.from(rows.first));
      }
    } catch (_) {
      // Update checks must never break startup.
    }
    return null;
  }
}
