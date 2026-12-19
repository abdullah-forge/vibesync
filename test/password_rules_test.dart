import 'package:flutter_test/flutter_test.dart';
import 'package:vibesync/features/auth/password_rules.dart';

void main() {
  test('a long, uncommon password passes', () {
    expect(passwordProblem('blue-kettle-91', email: 'sara@example.com', username: 'sara.k'), isNull);
  });

  test('too short', () => expect(passwordProblem('abc123'), contains('$kMinPassword')));
  test('too long', () => expect(passwordProblem('a' * 70 + 'bcd'), contains('$kMaxPassword')));
  test('one character repeated', () => expect(passwordProblem('zzzzzzzzzz'), isNotNull));
  test('a well known one, in any case', () => expect(passwordProblem('PassWord123'), isNotNull));
  test('a local one', () => expect(passwordProblem('Pakistan123'), isNotNull));
  test('contains the email name', () {
    expect(passwordProblem('ilovesara2026', email: 'sara@example.com'), contains('email'));
  });
  test('contains the username', () {
    expect(passwordProblem('x-ali.raza-x', username: 'Ali.Raza'), contains('username'));
  });
  test('a two letter email name is not held against it', () {
    expect(passwordProblem('green-ocean-77', email: 'oc@example.com'), isNull);
  });
}
