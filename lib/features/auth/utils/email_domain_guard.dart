/// Basic client-side guard against common disposable/temp email domains.
/// Server-side enforcement should also exist (RPC/edge rule) for real protection.
abstract final class EmailDomainGuard {
  static const Set<String> _blockedDomains = {
    '10minutemail.com',
    'dispostable.com',
    'fakeinbox.com',
    'getnada.com',
    'guerrillamail.com',
    'maildrop.cc',
    'mailinator.com',
    'mailnesia.com',
    'mohmal.com',
    'sharklasers.com',
    'temp-mail.org',
    'tempmail.com',
    'throwawaymail.com',
    'yopmail.com',
  };

  static String? normalize(String email) {
    final value = email.trim().toLowerCase();
    if (value.isEmpty) return null;
    return value;
  }

  static bool isDisposable(String email) {
    final normalized = normalize(email);
    if (normalized == null || !normalized.contains('@')) return false;
    final domain = normalized.split('@').last;
    return _blockedDomains.contains(domain);
  }

  static String? validate(String email) {
    final normalized = normalize(email);
    if (normalized == null) return 'Email is required.';
    final emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!emailPattern.hasMatch(normalized)) {
      return 'Enter a valid email address.';
    }
    if (isDisposable(normalized)) {
      return 'Temporary/disposable email domains are not allowed.';
    }
    return null;
  }

  /// Maps the JSON returned by the `check_email_allowed` RPC into an error
  /// message, or null when the address is allowed.
  static String? serverRejectionMessage(dynamic payload) {
    if (payload is! Map) return null;
    if (payload['ok'] == true) return null;
    final code = (payload['error'] ?? '').toString();
    if (code == 'DISPOSABLE_EMAIL') {
      return 'Temporary/disposable email domains are not allowed.';
    }
    if (code == 'INVALID_EMAIL') return 'Enter a valid email address.';
    return 'This email address is not allowed.';
  }

  /// Converts auth errors raised by server-side guards into friendly copy.
  static String authErrorMessage(String raw, {required String fallback}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return fallback;
    final lower = trimmed.toLowerCase();
    if (lower.contains('disposable_email') ||
        lower.contains('disposable email')) {
      return 'Temporary/disposable email domains are not allowed.';
    }
    return trimmed;
  }
}
