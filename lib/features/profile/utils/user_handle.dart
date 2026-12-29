/// Pure User ID (`@handle`) validation helpers shared by profile UI, RPC
/// callers and tests.
///
/// Server rule (migration 017): lowercase `[a-z0-9._]`, length 3-24.
final RegExp userHandlePattern = RegExp(r'^[a-z0-9._]{3,24}$');

/// Trims, lowercases and removes a leading `@` from user-entered handles.
String normalizeUserHandle(String raw) {
  var value = raw.trim().toLowerCase();
  while (value.startsWith('@')) {
    value = value.substring(1).trimLeft();
  }
  return value;
}

/// Returns a user-facing validation error, or null when [raw] is valid.
String? validateUserHandle(String? raw) {
  final handle = normalizeUserHandle(raw ?? '');
  if (handle.isEmpty) return 'Choose a User ID.';
  if (handle.length < 3 || handle.length > 24) {
    return 'User ID must be 3–24 characters.';
  }
  if (!userHandlePattern.hasMatch(handle)) {
    return 'Use only lowercase letters, numbers, dots or underscores.';
  }
  return null;
}

/// Formats a stored handle as `@handle` (empty string when unset).
String formatUserHandle(String? handle) {
  final normalized = normalizeUserHandle(handle ?? '');
  return normalized.isEmpty ? '' : '@$normalized';
}

/// Parsed result from the server-side availability RPC.
class HandleCheckResult {
  const HandleCheckResult({
    required this.available,
    required this.normalized,
    this.error,
  });

  final bool available;
  final String normalized;
  final String? error;

  bool get isInvalid => error == 'INVALID_HANDLE';
  bool get isTaken => error == 'HANDLE_TAKEN';
}
