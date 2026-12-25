import 'package:supabase_flutter/supabase_flutter.dart';

class NearbyUser {
  const NearbyUser({
    required this.id,
    required this.fullName,
    required this.avatarUrl,
    required this.bio,
    required this.isOnline,
    required this.hideApproximateDistance,
    required this.distanceKm,
  });

  final String id;
  final String fullName;
  final String avatarUrl;
  final String bio;
  final bool isOnline;
  final bool hideApproximateDistance;
  final double? distanceKm;

  /// Omitted/rounded per `hide_approximate_distance` privacy rule.
  String get distanceLabel {
    if (hideApproximateDistance) return 'Nearby';
    final km = distanceKm;
    if (km == null) return 'Distance unavailable';
    if (km < 1) return '<1 km away';
    return '${km.toStringAsFixed(1)} km away';
  }
}

typedef DiscoverResult = ({List<NearbyUser> users, int dmRemaining});

class DiscoverRepository {
  DiscoverRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const int dailyDmLimit = 5;

  Future<DiscoverResult> load() async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');

    // Server enforces blocks, online privacy and distance hiding.
    final results = await Future.wait<dynamic>([
      _client.rpc('nearby_users'),
      _dmRemaining(me.id),
    ]);

    final rawRows = results[0];
    final rows = rawRows is List
        ? rawRows.cast<Map<String, dynamic>>()
        : const <Map<String, dynamic>>[];
    final dmRemaining = results[1] as int;

    final users = <NearbyUser>[
      for (final row in rows)
        NearbyUser(
          id: row['id'] as String,
          fullName: (row['full_name'] as String?)?.trim().isNotEmpty == true
              ? (row['full_name'] as String).trim()
              : 'LoveHub member',
          avatarUrl: (row['avatar_url'] as String?) ?? '',
          bio: (row['bio'] as String?)?.trim() ?? '',
          isOnline: row['is_online'] == true,
          hideApproximateDistance:
              row['hide_approximate_distance'] == true,
          distanceKm: (row['distance_km'] as num?)?.toDouble(),
        ),
    ];

    users.sort((a, b) {
      final onlineOrder = (a.isOnline ? 0 : 1) - (b.isOnline ? 0 : 1);
      if (onlineOrder != 0) return onlineOrder;
      return (a.distanceKm ?? double.infinity)
          .compareTo(b.distanceKm ?? double.infinity);
    });

    return (users: users, dmRemaining: dmRemaining);
  }

  Future<int> _dmRemaining(String userId) async {
    try {
      // Quota is tracked per UTC date (matches send_message_guarded RPC).
      final now = DateTime.now().toUtc();
      final date = '${now.year.toString().padLeft(4, '0')}-'
          '${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')}';
      final row = await _client
          .from('daily_dm_quotas')
          .select('used_count')
          .eq('user_id', userId)
          .eq('quota_date', date)
          .maybeSingle();
      final used = (row?['used_count'] as num?)?.toInt() ?? 0;
      return (dailyDmLimit - used).clamp(0, dailyDmLimit).toInt();
    } catch (_) {
      // Policy/read unavailable: fail open to full quota display only.
      return dailyDmLimit;
    }
  }
}
