/// Lightweight semantic version helpers for the app update check.
///
/// Accepts values like `0.1.0`, `v1.2.3`, `1.2.3+4` or `1.2.3-beta.1`.
List<int> parseVersionParts(String version) {
  var value = version.trim();
  if (value.startsWith('v') || value.startsWith('V')) {
    value = value.substring(1);
  }
  // Drop build metadata and pre-release suffix for numeric comparison.
  final plus = value.indexOf('+');
  if (plus >= 0) value = value.substring(0, plus);
  final dash = value.indexOf('-');
  if (dash >= 0) value = value.substring(0, dash);
  final parts = value.split('.');
  final numbers = <int>[];
  for (final part in parts) {
    final digits = RegExp(r'^\d+').stringMatch(part.trim());
    numbers.add(digits == null ? 0 : (int.tryParse(digits) ?? 0));
  }
  while (numbers.length < 3) {
    numbers.add(0);
  }
  return numbers.length > 3 ? numbers.sublist(0, 3) : numbers;
}

/// Returns > 0 when [a] is newer than [b], 0 when equal and < 0 when older.
int compareVersions(String a, String b) {
  final left = parseVersionParts(a);
  final right = parseVersionParts(b);
  for (var i = 0; i < 3; i++) {
    if (left[i] != right[i]) return left[i].compareTo(right[i]);
  }
  return 0;
}

bool isNewerVersion(String latest, String current) =>
    compareVersions(latest, current) > 0;

bool isBelowMinimumVersion(String current, String minimum) =>
    compareVersions(current, minimum) < 0;
