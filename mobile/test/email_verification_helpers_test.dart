import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/api/pulse_api.dart';
import 'package:pulse/screens/email_verification_screen.dart';

void main() {
  test('validates registration email addresses', () {
    expect(isEmailAddress('new.person@example.com'), isTrue);
    expect(isEmailAddress('  user+tag@pulse.local  '), isTrue);
    expect(isEmailAddress('not-an-email'), isFalse);
    expect(isEmailAddress('user@localhost'), isFalse);
    expect(isEmailAddress(''), isFalse);
  });

  test('requires exactly six digits for verification codes', () {
    expect(isSixDigitVerificationCode('123456'), isTrue);
    expect(isSixDigitVerificationCode('042917'), isTrue);
    expect(isSixDigitVerificationCode('12345'), isFalse);
    expect(isSixDigitVerificationCode('1234567'), isFalse);
    expect(isSixDigitVerificationCode('12a456'), isFalse);
    expect(isSixDigitVerificationCode(''), isFalse);
  });

  test('formats resend countdowns as mm:ss', () {
    expect(formatResendCountdown(60), '01:00');
    expect(formatResendCountdown(9), '00:09');
    expect(formatResendCountdown(125), '02:05');
    expect(formatResendCountdown(0), '00:00');
    expect(formatResendCountdown(-3), '00:00');
  });
}
