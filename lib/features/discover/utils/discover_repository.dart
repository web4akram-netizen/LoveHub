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

  /// Hidden as "Nearby" per `hide_approximate_distance` privacy rule;
  /// otherwise the server-computed distance in km (1 decimal place).
  String get distanceLabel {
    if (hideApproximateDistance) return 'Nearby';
    final km = distanceKm;
    if (km == null) return 'Distance unavailable';
    if (km < 0.1) return '<0.1 km away';
    return '${km.toStringAsFixed(1)} km away';
  }
}

class DiscoverRepository {
  DiscoverRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<List<NearbyUser>> load() async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');

    // Server enforces blocks, online privacy and distance hiding.
    final rawRows = await _client.rpc('nearby_users');
    final rows = rawRows is List
        ? rawRows.cast<Map<String, dynamic>>()
        : const <Map<String, dynamic>>[];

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

    return users;
  }
}
