import 'package:flutter_test/flutter_test.dart';
import 'package:lovehub/features/auth/utils/otp_clipboard.dart';

void main() {
  group('extractOtpCodeFromClipboard', () {
    test('extracts a plain 6-digit code', () {
      expect(extractOtpCodeFromClipboard('123456'), '123456');
      expect(extractOtpCodeFromClipboard('  123456\n'), '123456');
    });

    test('extracts a code from copied Gmail text and trims whitespace', () {
      const email = '''
LoveHub
Your verification code is 654321.

Enter this code in the app. It expires in 10 minutes.
2026 LoveHub
''';
      expect(extractOtpCodeFromClipboard(email), '654321');
    });

    test('extracts digits separated by spaces, newlines or dashes', () {
      expect(extractOtpCodeFromClipboard('123 456'), '123456');
      expect(extractOtpCodeFromClipboard('Code: 123\n456'), '123456');
      expect(extractOtpCodeFromClipboard('Use 123-456 now'), '123456');
    });

    test('does not split a longer number into a fake code', () {
      expect(extractOtpCodeFromClipboard('Order 1234567'), isNull);
      expect(
        extractOtpCodeFromClipboard('Order 1234567, code 998877'),
        '998877',
      );
    });

    test('returns null for empty or non-code clipboard text', () {
      expect(extractOtpCodeFromClipboard(null), isNull);
      expect(extractOtpCodeFromClipboard('   '), isNull);
      expect(extractOtpCodeFromClipboard('No number here'), isNull);
      expect(extractOtpCodeFromClipboard('12345'), isNull);
    });
  });
}
