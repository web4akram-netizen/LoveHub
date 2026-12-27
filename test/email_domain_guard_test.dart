import 'package:flutter_test/flutter_test.dart';
import 'package:lovehub/features/auth/utils/email_domain_guard.dart';

void main() {
  group('EmailDomainGuard', () {
    test('normalizes and validates addresses', () {
      expect(EmailDomainGuard.normalize('  User@Example.COM '),
          'user@example.com');
      expect(EmailDomainGuard.validate('user@example.com'), isNull);
      expect(EmailDomainGuard.validate('not-an-email'), isNotNull);
      expect(
        EmailDomainGuard.validate('user@mailinator.com'),
        'Temporary/disposable email domains are not allowed.',
      );
    });

    test('maps server preflight payloads', () {
      expect(EmailDomainGuard.serverRejectionMessage({'ok': true}), isNull);
      expect(
        EmailDomainGuard.serverRejectionMessage({
          'ok': false,
          'error': 'DISPOSABLE_EMAIL',
        }),
        'Temporary/disposable email domains are not allowed.',
      );
      expect(
        EmailDomainGuard.serverRejectionMessage({
          'ok': false,
          'error': 'INVALID_EMAIL',
        }),
        'Enter a valid email address.',
      );
      expect(
        EmailDomainGuard.serverRejectionMessage({'ok': false}),
        'This email address is not allowed.',
      );
      expect(EmailDomainGuard.serverRejectionMessage(null), isNull);
    });

    test('maps server auth trigger errors to friendly copy', () {
      expect(
        EmailDomainGuard.authErrorMessage(
          'DISPOSABLE_EMAIL_NOT_ALLOWED',
          fallback: 'fallback',
        ),
        'Temporary/disposable email domains are not allowed.',
      );
      expect(
        EmailDomainGuard.authErrorMessage('', fallback: 'fallback'),
        'fallback',
      );
      expect(
        EmailDomainGuard.authErrorMessage(
          'Email rate limit exceeded',
          fallback: 'fallback',
        ),
        'Email rate limit exceeded',
      );
    });
  });
}
