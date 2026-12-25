/// Extended partner-selection profile attributes with privacy toggles.
///
/// Kept separate from the core [UserProfile] fields so both own-profile and
/// public-profile payloads can parse gracefully even before the extended
/// columns migration has been applied.
class ProfileDetails {
  const ProfileDetails({
    this.heightCm,
    this.weightKg,
    this.smokingHabit,
    this.drinkingHabit,
    this.hobbies = const [],
    this.jobTitle,
    this.company,
    this.incomeRange,
    this.hometown,
    this.currentCity,
    this.hideIncome = true,
    this.hideExactWeight = false,
  });

  final int? heightCm;
  final int? weightKg;
  final String? smokingHabit;
  final String? drinkingHabit;
  final List<String> hobbies;
  final String? jobTitle;
  final String? company;
  final String? incomeRange;
  final String? hometown;
  final String? currentCity;
  final bool hideIncome;
  final bool hideExactWeight;

  factory ProfileDetails.fromMap(Map<String, dynamic> map) {
    return ProfileDetails(
      heightCm: _parseInt(map['height_cm']),
      weightKg: _parseInt(map['weight_kg']),
      smokingHabit: _parseText(map['smoking_habit']),
      drinkingHabit: _parseText(map['drinking_habit']),
      hobbies: _parseHobbies(map['hobbies']),
      jobTitle: _parseText(map['job_title']),
      company: _parseText(map['company']),
      incomeRange: _parseText(map['income_range']),
      hometown: _parseText(map['hometown']),
      currentCity: _parseText(map['current_city']),
      hideIncome: (map['hide_income'] as bool?) ?? true,
      hideExactWeight: (map['hide_exact_weight'] as bool?) ?? false,
    );
  }

  /// Payload for `public.users` updates. Explicit nulls clear optional fields.
  Map<String, dynamic> toUpdateMap() {
    return {
      'height_cm': heightCm,
      'weight_kg': weightKg,
      'smoking_habit': _clean(smokingHabit),
      'drinking_habit': _clean(drinkingHabit),
      'hobbies': hobbies,
      'job_title': _clean(jobTitle),
      'company': _clean(company),
      'income_range': _clean(incomeRange),
      'hometown': _clean(hometown),
      'current_city': _clean(currentCity),
      'hide_income': hideIncome,
      'hide_exact_weight': hideExactWeight,
    };
  }

  ProfileDetails copyWith({
    Object? heightCm = _unset,
    Object? weightKg = _unset,
    Object? smokingHabit = _unset,
    Object? drinkingHabit = _unset,
    List<String>? hobbies,
    Object? jobTitle = _unset,
    Object? company = _unset,
    Object? incomeRange = _unset,
    Object? hometown = _unset,
    Object? currentCity = _unset,
    bool? hideIncome,
    bool? hideExactWeight,
  }) {
    return ProfileDetails(
      heightCm: identical(heightCm, _unset) ? this.heightCm : heightCm as int?,
      weightKg: identical(weightKg, _unset) ? this.weightKg : weightKg as int?,
      smokingHabit: identical(smokingHabit, _unset)
          ? this.smokingHabit
          : smokingHabit as String?,
      drinkingHabit: identical(drinkingHabit, _unset)
          ? this.drinkingHabit
          : drinkingHabit as String?,
      hobbies: hobbies ?? this.hobbies,
      jobTitle: identical(jobTitle, _unset)
          ? this.jobTitle
          : jobTitle as String?,
      company: identical(company, _unset) ? this.company : company as String?,
      incomeRange: identical(incomeRange, _unset)
          ? this.incomeRange
          : incomeRange as String?,
      hometown: identical(hometown, _unset)
          ? this.hometown
          : hometown as String?,
      currentCity: identical(currentCity, _unset)
          ? this.currentCity
          : currentCity as String?,
      hideIncome: hideIncome ?? this.hideIncome,
      hideExactWeight: hideExactWeight ?? this.hideExactWeight,
    );
  }

  bool get hasAnyDetails =>
      heightCm != null ||
      weightKg != null ||
      (smokingHabit ?? '').isNotEmpty ||
      (drinkingHabit ?? '').isNotEmpty ||
      hobbies.isNotEmpty ||
      (jobTitle ?? '').isNotEmpty ||
      (company ?? '').isNotEmpty ||
      (incomeRange ?? '').isNotEmpty ||
      (hometown ?? '').isNotEmpty ||
      (currentCity ?? '').isNotEmpty;

  String? get smokingLabel => smokingHabitLabel(smokingHabit);
  String? get drinkingLabel => drinkingHabitLabel(drinkingHabit);

  String? get jobLine {
    final job = _clean(jobTitle);
    final org = _clean(company);
    if (job != null && org != null) return '$job • $org';
    return job ?? org;
  }

  static String? _clean(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  static int? _parseInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  static String? _parseText(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static List<String> _parseHobbies(Object? value) {
    if (value is! List) return const [];
    final result = <String>[];
    for (final item in value) {
      final text = item?.toString().trim() ?? '';
      if (text.isNotEmpty && !result.contains(text)) result.add(text);
    }
    return result;
  }
}

const Object _unset = Object();

const Map<String, String> smokingHabitOptions = {
  'never': 'Never',
  'sometimes': 'Sometimes',
  'regularly': 'Regularly',
  'prefer_not_to_say': 'Prefer not to say',
};

const Map<String, String> drinkingHabitOptions = {
  'never': 'Never',
  'socially': 'Socially',
  'regularly': 'Regularly',
  'prefer_not_to_say': 'Prefer not to say',
};

const List<String> incomeRangeOptions = [
  'Under 25k',
  '25k - 50k',
  '50k - 1L',
  '1L - 2L',
  '2L - 5L',
  '5L+',
];

const List<String> hobbySuggestions = [
  'Reading',
  'Travel',
  'Music',
  'Movies',
  'Fitness',
  'Cooking',
  'Photography',
  'Art & Craft',
  'Gaming',
  'Dancing',
  'Coffee',
  'Pets',
  'Nature',
  'Sports',
  'Volunteering',
  'Fashion',
];

String? smokingHabitLabel(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  return smokingHabitOptions[value] ?? value;
}

String? drinkingHabitLabel(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  return drinkingHabitOptions[value] ?? value;
}

String? formatHeightCm(int? value) => value == null ? null : '$value cm';

String? formatWeightKg(int? value) => value == null ? null : '$value kg';
