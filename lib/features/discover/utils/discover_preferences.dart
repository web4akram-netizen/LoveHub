import 'package:shared_preferences/shared_preferences.dart';

enum DiscoverGenderFilter { all, men, women }

enum DiscoverDistanceMode { kilometers, nearby }

/// Local, device-persisted Discover filter preferences.
///
/// Filtering is applied client-side on top of the server-enforced privacy and
/// block rules so no backend changes are required.
class DiscoverPreferences {
  const DiscoverPreferences({
    this.onlineOnly = false,
    this.gender = DiscoverGenderFilter.all,
    this.radiusKm = 50,
    this.distanceMode = DiscoverDistanceMode.kilometers,
  });

  final bool onlineOnly;
  final DiscoverGenderFilter gender;
  final double radiusKm;
  final DiscoverDistanceMode distanceMode;

  static const _kOnlineOnly = 'discover_online_only';
  static const _kGender = 'discover_gender_filter';
  static const _kRadius = 'discover_radius_km';
  static const _kNearbyMode = 'discover_nearby_mode';

  DiscoverPreferences copyWith({
    bool? onlineOnly,
    DiscoverGenderFilter? gender,
    double? radiusKm,
    DiscoverDistanceMode? distanceMode,
  }) {
    return DiscoverPreferences(
      onlineOnly: onlineOnly ?? this.onlineOnly,
      gender: gender ?? this.gender,
      radiusKm: radiusKm ?? this.radiusKm,
      distanceMode: distanceMode ?? this.distanceMode,
    );
  }

  bool get showsExactKm => distanceMode == DiscoverDistanceMode.kilometers;

  String get radiusLabel =>
      radiusKm >= 50 ? '50+ km' : '${radiusKm.round()} km';

  String get genderLabel => switch (gender) {
        DiscoverGenderFilter.men => 'Men',
        DiscoverGenderFilter.women => 'Women',
        DiscoverGenderFilter.all => 'Everyone',
      };

  String get distanceModeLabel =>
      showsExactKm ? 'Exact KM' : 'Nearby approx';

  String get summary {
    final online = onlineOnly ? ' • Online only' : '';
    return '$radiusLabel • $genderLabel$online';
  }

  static Future<DiscoverPreferences> load() async {
    final prefs = await SharedPreferences.getInstance();
    final rawRadius = prefs.getDouble(_kRadius) ?? 50;
    final radius = rawRadius.clamp(1.0, 50.0).toDouble();
    final gender = switch (prefs.getString(_kGender)) {
      'men' => DiscoverGenderFilter.men,
      'women' => DiscoverGenderFilter.women,
      _ => DiscoverGenderFilter.all,
    };
    final distanceMode = prefs.getBool(_kNearbyMode) == true
        ? DiscoverDistanceMode.nearby
        : DiscoverDistanceMode.kilometers;
    return DiscoverPreferences(
      onlineOnly: prefs.getBool(_kOnlineOnly) ?? false,
      gender: gender,
      radiusKm: radius,
      distanceMode: distanceMode,
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kOnlineOnly, onlineOnly);
    await prefs.setString(_kGender, gender.name);
    await prefs.setDouble(_kRadius, radiusKm);
    await prefs.setBool(
      _kNearbyMode,
      distanceMode == DiscoverDistanceMode.nearby,
    );
  }
}
