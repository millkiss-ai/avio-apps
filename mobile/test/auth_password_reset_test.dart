import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pulse/api/pulse_api.dart';
import 'package:pulse/screens/account_security_screen.dart';
import 'package:pulse/screens/auth_screen.dart';
import 'package:pulse/screens/onboarding_screen.dart';
import 'package:pulse/screens/password_reset_screen.dart';
import 'package:pulse/theme/pulse_theme.dart';

import 'economy_test_support.dart' show dioError;

class _FakeAuthApi extends PulseApi {
  final List<Map<String, dynamic>> registerCalls = [];
  final List<Map<String, dynamic>> loginCalls = [];
  final List<String> forgotCalls = [];
  final List<Map<String, String>> resetCalls = [];

  Object? registerError;
  Object? loginError;
  Object? forgotError;
  Object? resetError;
  Map<String, dynamic> forgotResponse = {
    'sent': true,
    'email': 'nova@example.com',
    'expiresInSeconds': 600,
    'resendAfterSeconds': 0,
  };

  @override
  Future<Map<String, dynamic>> register(Map<String, dynamic> data) async {
    registerCalls.add(Map<String, dynamic>.from(data));
    if (registerError != null) throw registerError!;
    return {
      'requiresEmailVerification': true,
      'email': data['email'],
      'expiresInSeconds': 600,
      'resendAfterSeconds': 0,
    };
  }

  @override
  Future<void> login(String identifier, String password) async {
    loginCalls.add({'identifier': identifier, 'password': password});
    if (loginError != null) throw loginError!;
  }

  @override
  Future<Map<String, dynamic>> getActiveSessions() async {
    return {'items': <Map<String, dynamic>>[]};
  }

  @override
  Future<Map<String, dynamic>> forgotPassword(String email) async {
    forgotCalls.add(email);
    if (forgotError != null) throw forgotError!;
    return Map<String, dynamic>.from(forgotResponse)..['email'] = email;
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
    String? confirmPassword,
  }) async {
    resetCalls.add({
      'email': email,
      'code': code,
      'newPassword': newPassword,
      'confirmPassword': confirmPassword ?? '',
    });
    if (resetError != null) throw resetError!;
  }
}

void _usePhoneSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _wrap(PulseApi api, Widget child) {
  return ChangeNotifierProvider<PulseApi>.value(
    value: api,
    child: MaterialApp(theme: buildPulseTheme(), home: child),
  );
}

EditableText _editable(WidgetTester tester, Key fieldKey) {
  return tester.widget<EditableText>(
    find.descendant(
      of: find.byKey(fieldKey),
      matching: find.byType(EditableText),
    ),
  );
}

void main() {
  testWidgets('sign-in password eye toggles visibility and Forgot password opens recovery', (tester) async {
    _usePhoneSurface(tester);
    final api = _FakeAuthApi();
    await tester.pumpWidget(_wrap(api, const AuthScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.byKey(const ValueKey('auth-forgot-password')), findsOneWidget);
    expect(find.byKey(const ValueKey('auth-confirm-password')), findsNothing);
    expect(_editable(tester, const ValueKey('auth-password')).obscureText, isTrue);

    await tester.tap(find.byKey(const ValueKey('auth-password-visibility')));
    await tester.pump();
    expect(_editable(tester, const ValueKey('auth-password')).obscureText, isFalse);
    expect(find.byTooltip('Hide password'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('auth-password-visibility')));
    await tester.pump();
    expect(_editable(tester, const ValueKey('auth-password')).obscureText, isTrue);
    expect(find.byTooltip('Show password'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('auth-identifier')), 'nova@example.com');
    await tester.tap(find.byKey(const ValueKey('auth-forgot-password')));
    await tester.pumpAndSettle();

    expect(find.text('Recover password'), findsOneWidget);
    final emailField = tester.widget<TextField>(find.byKey(const ValueKey('forgot-email')));
    expect(emailField.controller?.text, 'nova@example.com');
    expect(api.forgotCalls, isEmpty);
  });

  testWidgets('create-account mode shows confirm password with its own eye and blocks mismatches', (tester) async {
    _usePhoneSurface(tester);
    final api = _FakeAuthApi();
    await tester.pumpWidget(_wrap(api, const AuthScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('New here? Create account'));
    await tester.pump();
    expect(find.byKey(const ValueKey('auth-forgot-password')), findsNothing);
    expect(find.byKey(const ValueKey('auth-confirm-password')), findsOneWidget);
    expect(_editable(tester, const ValueKey('auth-password')).obscureText, isTrue);
    expect(_editable(tester, const ValueKey('auth-confirm-password')).obscureText, isTrue);

    await tester.tap(find.byKey(const ValueKey('auth-password-visibility')));
    await tester.pump();
    expect(_editable(tester, const ValueKey('auth-password')).obscureText, isFalse);
    expect(_editable(tester, const ValueKey('auth-confirm-password')).obscureText, isTrue);

    await tester.tap(find.byKey(const ValueKey('auth-confirm-visibility')));
    await tester.pump();
    expect(_editable(tester, const ValueKey('auth-confirm-password')).obscureText, isFalse);

    await tester.enterText(find.byKey(const ValueKey('auth-identifier')), 'new@example.com');
    await tester.enterText(find.byKey(const ValueKey('auth-password')), 'Pulse!123');
    await tester.enterText(find.byKey(const ValueKey('auth-confirm-password')), 'Pulse!124');
    await tester.ensureVisible(find.text('Create account'));
    await tester.tap(find.text('Create account'));
    await tester.pump();

    expect(find.text('Passwords do not match.'), findsOneWidget);
    expect(api.registerCalls, isEmpty);

    await tester.enterText(find.byKey(const ValueKey('auth-confirm-password')), 'Pulse!123');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(api.registerCalls, hasLength(1));
    expect(api.registerCalls.single['email'], 'new@example.com');
    expect(api.registerCalls.single['password'], 'Pulse!123');
    expect(find.text('Verify email'), findsOneWidget);
  });

  testWidgets('recover password validates the email and shows real server errors', (tester) async {
    _usePhoneSurface(tester);
    final api = _FakeAuthApi()
      ..forgotError = dioError(
        503,
        'Email delivery is not configured. Set SMTP_HOST and SMTP_FROM in backend/.env and restart the API.',
      );
    await tester.pumpWidget(_wrap(api, const ForgotPasswordScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('forgot-submit')));
    await tester.pump();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(api.forgotCalls, isEmpty);

    await tester.enterText(find.byKey(const ValueKey('forgot-email')), 'nova@example.com');
    await tester.tap(find.byKey(const ValueKey('forgot-submit')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Email delivery is not configured. Set SMTP_HOST and SMTP_FROM in backend/.env and restart the API.',
      ),
      findsOneWidget,
    );
    expect(find.text('Choose a new password'), findsNothing);
    expect(api.forgotCalls, ['nova@example.com']);
  });

  testWidgets('full recovery flow sends a code, validates reset, reports wrong codes and returns to sign in', (tester) async {
    _usePhoneSurface(tester);
    final api = _FakeAuthApi();
    await tester.pumpWidget(_wrap(api, const AuthScreen()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('auth-identifier')), 'nova@example.com');
    await tester.tap(find.byKey(const ValueKey('auth-forgot-password')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('forgot-submit')));
    await tester.pumpAndSettle();

    expect(find.byType(ResetPasswordScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('reset-submit')), findsOneWidget);
    expect(find.text('Choose a new password'), findsOneWidget);
    expect(api.forgotCalls, ['nova@example.com']);
    expect(find.byKey(const ValueKey('reset-password')), findsOneWidget);
    expect(find.byKey(const ValueKey('reset-confirm-password')), findsOneWidget);

    expect(_editable(tester, const ValueKey('reset-password')).obscureText, isTrue);
    expect(_editable(tester, const ValueKey('reset-confirm-password')).obscureText, isTrue);
    await tester.tap(find.byKey(const ValueKey('reset-password-visibility')));
    await tester.pump();
    expect(_editable(tester, const ValueKey('reset-password')).obscureText, isFalse);
    expect(_editable(tester, const ValueKey('reset-confirm-password')).obscureText, isTrue);
    await tester.tap(find.byKey(const ValueKey('reset-confirm-visibility')));
    await tester.pump();
    expect(_editable(tester, const ValueKey('reset-confirm-password')).obscureText, isFalse);

    // Local validation: six-digit code, minimum length, then matching passwords.
    await tester.tap(find.byKey(const ValueKey('reset-submit')));
    await tester.pump();
    expect(find.text('Enter the 6-digit reset code.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('reset-code')), '123456');
    await tester.enterText(find.byKey(const ValueKey('reset-password')), 'short');
    await tester.enterText(find.byKey(const ValueKey('reset-confirm-password')), 'short');
    await tester.tap(find.byKey(const ValueKey('reset-submit')));
    await tester.pump();
    expect(find.text('New password must be at least 8 characters.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('reset-password')), 'NewPulse!456');
    await tester.enterText(find.byKey(const ValueKey('reset-confirm-password')), 'NewPulse!457');
    await tester.tap(find.byKey(const ValueKey('reset-submit')));
    await tester.pump();
    expect(find.text('Passwords do not match.'), findsOneWidget);
    expect(api.resetCalls, isEmpty);

    // Server-side wrong-code error is shown honestly and stays on the reset form.
    api.resetError = dioError(400, 'Incorrect code. 4 attempts remaining.');
    await tester.ensureVisible(find.byKey(const ValueKey('reset-confirm-password')));
    await tester.enterText(find.byKey(const ValueKey('reset-confirm-password')), 'NewPulse!456');
    await tester.ensureVisible(find.byKey(const ValueKey('reset-submit')));
    await tester.tap(find.byKey(const ValueKey('reset-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Incorrect code. 4 attempts remaining.'), findsOneWidget);
    expect(find.text('Choose a new password'), findsOneWidget);
    expect(api.resetCalls, hasLength(1));

    // Correcting the request completes reset, pops back to sign-in and prefills the email.
    api.resetError = null;
    await tester.tap(find.byKey(const ValueKey('reset-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Choose a new password'), findsNothing);
    expect(find.text('Welcome back'), findsOneWidget);
    final identifier = tester.widget<TextField>(find.byKey(const ValueKey('auth-identifier')));
    expect(identifier.controller?.text, 'nova@example.com');
    expect(find.text('Password reset. Sign in with your new password.'), findsOneWidget);
    expect(api.loginCalls, isEmpty);
    expect(api.resetCalls, hasLength(2));
    expect(api.resetCalls.last, {
      'email': 'nova@example.com',
      'code': '123456',
      'newPassword': 'NewPulse!456',
      'confirmPassword': 'NewPulse!456',
    });
  });

  testWidgets('reset form can resend the code and keeps cooldown errors honest', (tester) async {
    _usePhoneSurface(tester);
    final api = _FakeAuthApi()
      ..forgotError = DioException(
        requestOptions: RequestOptions(path: '/auth/forgot-password'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(path: '/auth/forgot-password'),
          statusCode: 429,
          data: {
            'message': 'Please wait 25 seconds before requesting another code.',
            'retryAfterSeconds': 25,
          },
        ),
      );
    await tester.pumpWidget(
      _wrap(api, const ResetPasswordScreen(email: 'nova@example.com', resendAfterSeconds: 0)),
    );
    await tester.pump();

    await tester.enterText(find.byKey(const ValueKey('reset-code')), '123456');
    await tester.ensureVisible(find.byKey(const ValueKey('reset-resend')));
    await tester.tap(find.byKey(const ValueKey('reset-resend')));
    await tester.pump();
    await tester.pump();

    expect(find.text('Please wait 25 seconds before requesting another code.'), findsOneWidget);
    expect(find.textContaining('Resend in 00:25'), findsOneWidget);
    expect(api.forgotCalls, ['nova@example.com']);
    final resendButton = tester.widget<TextButton>(find.byKey(const ValueKey('reset-resend')));
    expect(resendButton.onPressed, isNull);
  });

  testWidgets('sign-up screen has independent eye toggles for password and confirm password', (tester) async {
    _usePhoneSurface(tester);
    final api = _FakeAuthApi();
    await tester.pumpWidget(_wrap(api, const RegistrationScreen()));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('signup-password')),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('signup-confirm-password')), findsOneWidget);
    expect(_editable(tester, const ValueKey('signup-password')).obscureText, isTrue);
    expect(_editable(tester, const ValueKey('signup-confirm-password')).obscureText, isTrue);

    await tester.tap(find.byKey(const ValueKey('signup-password-visibility')));
    await tester.pump();
    expect(_editable(tester, const ValueKey('signup-password')).obscureText, isFalse);
    expect(_editable(tester, const ValueKey('signup-confirm-password')).obscureText, isTrue);

    await tester.tap(find.byKey(const ValueKey('signup-confirm-visibility')));
    await tester.pump();
    expect(_editable(tester, const ValueKey('signup-confirm-password')).obscureText, isFalse);
  });

  testWidgets('account security change-password fields each have their own eye toggle', (tester) async {
    _usePhoneSurface(tester);
    final api = _FakeAuthApi();
    await tester.pumpWidget(_wrap(api, const AccountSecurityScreen()));
    await tester.pumpAndSettle();

    expect(_editable(tester, const ValueKey('security-current-password')).obscureText, isTrue);
    expect(_editable(tester, const ValueKey('security-new-password')).obscureText, isTrue);

    await tester.tap(find.byKey(const ValueKey('security-current-password-visibility')));
    await tester.pump();
    expect(_editable(tester, const ValueKey('security-current-password')).obscureText, isFalse);
    expect(_editable(tester, const ValueKey('security-new-password')).obscureText, isTrue);

    await tester.ensureVisible(find.byKey(const ValueKey('security-new-password-visibility')));
    await tester.tap(find.byKey(const ValueKey('security-new-password-visibility')));
    await tester.pump();
    expect(_editable(tester, const ValueKey('security-current-password')).obscureText, isFalse);
    expect(_editable(tester, const ValueKey('security-new-password')).obscureText, isFalse);
  });
}
