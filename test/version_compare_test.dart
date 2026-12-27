import 'package:flutter_test/flutter_test.dart';
import 'package:lovehub/features/updates/utils/version_compare.dart';

void main() {
  group('parseVersionParts', () {
    test('parses plain and prefixed versions into three parts', () {
      expect(parseVersionParts('1.2.3'), [1, 2, 3]);
      expect(parseVersionParts('v0.1.7'), [0, 1, 7]);
      expect(parseVersionParts(' 2.4 '), [2, 4, 0]);
      expect(parseVersionParts('1.2.3+8'), [1, 2, 3]);
      expect(parseVersionParts('1.2.3-beta.1'), [1, 2, 3]);
      expect(parseVersionParts('bad'), [0, 0, 0]);
    });
  });

  group('compareVersions', () {
    test('compares major, minor and patch numerically', () {
      expect(compareVersions('0.1.7', '0.1.6'), greaterThan(0));
      expect(compareVersions('0.1.7', '0.1.7'), 0);
      expect(compareVersions('0.1.7', '0.10.0'), lessThan(0));
      expect(compareVersions('2.0.0', '1.9.9'), greaterThan(0));
    });

    test('ignores build metadata and prerelease suffixes', () {
      expect(compareVersions('0.1.7+9', '0.1.7+1'), 0);
      expect(compareVersions('1.2.3-beta.1', '1.2.3'), 0);
    });
  });

  group('update decision helpers', () {
    test('isNewerVersion detects available updates', () {
      expect(isNewerVersion('0.1.8', '0.1.7'), isTrue);
      expect(isNewerVersion('0.1.7', '0.1.7'), isFalse);
      expect(isNewerVersion('0.1.6', '0.1.7'), isFalse);
    });

    test('isBelowMinimumVersion blocks unsupported clients only', () {
      expect(isBelowMinimumVersion('0.1.5', '0.1.7'), isTrue);
      expect(isBelowMinimumVersion('0.1.7', '0.1.7'), isFalse);
      expect(isBelowMinimumVersion('0.2.0', '0.1.7'), isFalse);
    });
  });
}
