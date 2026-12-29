/// Extracts a numeric OTP of [length] digits from pasted text, such as a
/// Gmail message or a copied code containing spaces, dashes or newlines.
///
/// Returns the first exact-length contiguous digit run when present, otherwise
/// the first exact-length group of digits separated only by whitespace or
/// dashes. Returns null when no valid code can be found.
String? extractOtpCodeFromClipboard(String? raw, {int length = 6}) {
  if (raw == null || raw.trim().isEmpty || length < 1) return null;
  final text = raw.trim();

  final contiguous = RegExp(r'\d+');
  for (final match in contiguous.allMatches(text)) {
    final value = match.group(0) ?? '';
    if (value.length == length) return value;
  }

  final separated = RegExp(
    r'\d(?:[\s-]*\d){' + (length - 1).toString() + r'}',
  );
  for (final match in separated.allMatches(text)) {
    final start = match.start;
    final end = match.end;
    final before = start > 0 ? text[start - 1] : '';
    final after = end < text.length ? text[end] : '';
    if (RegExp(r'\d').hasMatch(before) || RegExp(r'\d').hasMatch(after)) {
      continue;
    }
    final digits = (match.group(0) ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length == length) return digits;
  }
  return null;
}
