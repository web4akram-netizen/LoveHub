import 'package:flutter_test/flutter_test.dart';
import 'package:lovehub/features/profile/utils/user_handle.dart';

void main() {
  test('normalizeUserHandle trims, lowercases and strips leading @', () {
    expect(normalizeUserHandle('  @Alice.Rose_01 '), 'alice.rose_01');
    expect(normalizeUserHandle('@@Bob'), 'bob');
    expect(normalizeUserHandle(''), '');
  });

  test('validateUserHandle enforces length 3-24 and allowed characters', () {
    expect(validateUserHandle('alice.01'), isNull);
    expect(validateUserHandle('abc'), isNull);
    expect(validateUserHandle('a' * 24), isNull);
    expect(validateUserHandle(''), isNotNull);
    expect(validateUserHandle('ab'), isNotNull);
    expect(validateUserHandle('a' * 25), isNotNull);
    expect(validateUserHandle('alice smith'), isNotNull);
    expect(validateUserHandle('alice@home'), isNotNull);
  });

  test('formatUserHandle renders @handle and tolerates empty values', () {
    expect(formatUserHandle('Alice_01'), '@alice_01');
    expect(formatUserHandle('  '), '');
    expect(formatUserHandle(null), '');
  });

  test('HandleCheckResult classifies server errors', () {
    const invalid = HandleCheckResult(
      available: false,
      normalized: 'ab',
      error: 'INVALID_HANDLE',
    );
    const taken = HandleCheckResult(
      available: false,
      normalized: 'alice',
      error: 'HANDLE_TAKEN',
    );
    const available = HandleCheckResult(
      available: true,
      normalized: 'alice',
    );
    expect(invalid.isInvalid, isTrue);
    expect(invalid.isTaken, isFalse);
    expect(taken.isTaken, isTrue);
    expect(available.available, isTrue);
  });
}
