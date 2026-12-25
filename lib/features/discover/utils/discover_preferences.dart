import 'package:shared_preferences/shared_preferences.dart';

enum DiscoverGenderFilter { all, men, women }

enum DiscoverDistanceMode { kilometers, nearby }

const Object _unset = Object();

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
    this.smokingHabit,
    this.drinkingHabit,
    this.minHeightCm,
    this.hometownQuery = '',
  });

  final bool onlineOnly;
  final DiscoverGenderFilter gender;
  final double radiusKm;
  final DiscoverDistanceMode distanceMode;

  /// Optional lightweight detail filters (null/empty = any).
  final String? smokingHabit;
  final String? drinkingHabit;
  final int? minHeightCm;
  final String hometownQuery;

  static const _kOnlineOnly = 'discover_online_only';
  static const _kGender = 'discover_gender_filter';
  static const _kRadius = 'discover_radius_km';
  static const _kNearbyMode = 'discover_nearby_mode';
  static const _kSmoking = 'discover_smoking_filter';
  static const _kDrinking = 'discover_drinking_filter';
  static const _kMinHeight = 'discover_min_height_cm';
  static const _kHometown = 'discover_hometown_query';

  DiscoverPreferences copyWith({
    bool? onlineOnly,
    DiscoverGenderFilter? gender,
    double? radiusKm,
    DiscoverDistanceMode? distanceMode,
    Object? smokingHabit = _unset,
    Object? drinkingHabit = _unset,
    Object? minHeightCm = _unset,
    String? hometownQuery,
  }) {
    return DiscoverPreferences(
      onlineOnly: onlineOnly ?? this.onlineOnly,
      gender: gender ?? this.gender,
      radiusKm: radiusKm ?? this.radiusKm,
      distanceMode: distanceMode ?? this.distanceMode,
      smokingHabit: identical(smokingHabit, _unset)
          ? this.smokingHabit
          : smokingHabit as String?,
      drinkingHabit: identical(drinkingHabit, _unset)
          ? this.drinkingHabit
          : drinkingHabit as String?,
      minHeightCm: identical(minHeightCm, _unset)
          ? this.minHeightCm
          : minHeightCm as int?,
      hometownQuery: hometownQuery ?? this.hometownQuery,
    );
  }

  bool get showsExactKm => distanceMode == DiscoverDistanceMode.kilometers;

  bool get hasDetailFilters =>
      smokingHabit != null ||
      drinkingHabit != null ||
      minHeightCm != null ||
      hometownQuery.trim().isNotEmpty;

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
    final details = hasDetailFilters ? ' • Details' : '';
    return '$radiusLabel • $genderLabel$online$details';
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
    final rawSmoking = prefs.getString(_kSmoking);
    final rawDrinking = prefs.getString(_kDrinking);
    final rawMinHeight = prefs.getInt(_kMinHeight);
    return DiscoverPreferences(
      onlineOnly: prefs.getBool(_kOnlineOnly) ?? false,
      gender: gender,
      radiusKm: radius,
      distanceMode: distanceMode,
      smokingHabit: _validSmoking.contains(rawSmoking) ? rawSmoking : null,
      drinkingHabit: _validDrinking.contains(rawDrinking) ? rawDrinking : null,
      minHeightCm:
          rawMinHeight != null && rawMinHeight > 0 ? rawMinHeight : null,
      hometownQuery: (prefs.getString(_kHometown) ?? '').trim(),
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
    if (smokingHabit == null) {
      await prefs.remove(_kSmoking);
    } else {
      await prefs.setString(_kSmoking, smokingHabit!);
    }
    if (drinkingHabit == null) {
      await prefs.remove(_kDrinking);
    } else {
      await prefs.setString(_kDrinking, drinkingHabit!);
    }
    if (minHeightCm == null) {
      await prefs.remove(_kMinHeight);
    } else {
      await prefs.setInt(_kMinHeight, minHeightCm!);
    }
    final hometown = hometownQuery.trim();
    if (hometown.isEmpty) {
      await prefs.remove(_kHometown);
    } else {
      await prefs.setString(_kHometown, hometown);
    }
  }

  static const Set<String> _validSmoking = {
    'never',
    'sometimes',
    'regularly',
    'prefer_not_to_say',
  };

  static const Set<String> _validDrinking = {
    'never',
    'socially',
    'regularly',
    'prefer_not_to_say',
  };
}
