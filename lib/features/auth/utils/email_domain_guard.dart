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
}
