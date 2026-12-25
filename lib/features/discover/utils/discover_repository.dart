import 'package:supabase_flutter/supabase_flutter.dart';

import '../../profile/utils/profile_details.dart';

class NearbyUser {
  const NearbyUser({
    required this.id,
    required this.fullName,
    required this.avatarUrl,
    required this.bio,
    required this.isOnline,
    required this.hideApproximateDistance,
    required this.distanceKm,
    this.gender = '',
    this.birthDate,
    this.details = const ProfileDetails(),
  });

  final String id;
  final String fullName;
  final String avatarUrl;
  final String bio;
  final bool isOnline;
  final bool hideApproximateDistance;
  final double? distanceKm;
  final String gender;
  final DateTime? birthDate;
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

  /// Age computed from the public `birth_date` (null when unknown).
  int? get age {
    final dob = birthDate;
    if (dob == null) return null;
    final now = DateTime.now();
    var years = now.year - dob.year;
    if (now.month < dob.month ||
        (now.month == dob.month && now.day < dob.day)) {
      years -= 1;
    }
    return years >= 0 ? years : null;
  }

  String get genderLabel => switch (gender) {
        'female' => 'Female',
        'male' => 'Male',
        'other' => 'Other',
        _ => '',
      };

  /// Hidden as "Nearby" per `hide_approximate_distance` privacy rule;
  /// otherwise the server-computed distance in km (1 decimal place).
  ///
  /// When [approximate] is true the exact number is replaced with a nearby
  /// range bucket, still respecting the privacy rule.
  String distanceLabelFor({bool approximate = false}) {
    if (hideApproximateDistance) return 'Nearby';
    final km = distanceKm;
    if (km == null) return approximate ? 'Nearby' : 'Distance unavailable';
    if (approximate) {
      if (km < 1) return 'Under 1 km • Nearby';
      if (km < 5) return 'Within 5 km • Nearby';
      if (km < 15) return 'Within 15 km • Nearby';
      if (km < 30) return 'Within 30 km • Nearby';
      return '30+ km • Nearby';
    }
    if (km < 0.1) return '<0.1 km away';
    return '${km.toStringAsFixed(1)} km away';
  }

  String get distanceLabel => distanceLabelFor();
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
          gender: (row['gender'] as String?) ?? '',
          birthDate: DateTime.tryParse((row['birth_date'] as String?) ?? ''),
          details: ProfileDetails.fromMap(row),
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
