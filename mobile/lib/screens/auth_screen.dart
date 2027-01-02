import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:provider/provider.dart';
import '../api/pulse_api.dart';
import '../widgets/password_field.dart';
import 'email_verification_screen.dart';
import 'password_reset_screen.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _register = false;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _openForgotPassword() async {
    if (_loading) return;
    FocusScope.of(context).unfocus();
    final raw = _identifier.text.trim();
    final resetEmail = await Navigator.of(context).push<String?>(
      MaterialPageRoute<String?>(
        builder: (_) => ForgotPasswordScreen(
          initialEmail: isEmailAddress(raw) ? raw : '',
        ),
      ),
    );
    if (!mounted || resetEmail == null) return;
    _identifier.text = resetEmail;
    _password.clear();
    _confirm.clear();
    setState(() {
      _register = false;
      _error = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Password reset. Sign in with your new password.'),
      ),
    );
  }

  Future<void> _submit() async {
    if (_loading) return;
    if (_register) {
      final email = _identifier.text.trim();
      if (!isEmailAddress(email)) {
        setState(() => _error = 'Enter a valid email address.');
        return;
      }
      if (_password.text.isEmpty) {
        setState(() => _error = 'Password is required.');
        return;
      }
      if (_password.text != _confirm.text) {
        setState(() => _error = 'Passwords do not match.');
        return;
      }
    }
    FocusScope.of(context).unfocus();
    final api = context.read<PulseApi>();
    setState(() { _loading = true; _error = null; });
    try {
      if (_register) {
        final email = _identifier.text.trim();
        final result = await api.register({
          'username': email,
          'email': email,
          'password': _password.text,
        });
        if (!mounted) return;
        setState(() => _loading = false);
        final cooldown = (result['resendAfterSeconds'] as num?)?.toInt() ?? 0;
        final expires = (result['expiresInSeconds'] as num?)?.toInt() ?? 600;
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => OtpScreen(
              destination: email,
              resendAfterSeconds: cooldown,
              expiresInSeconds: expires,
            ),
          ),
        );
        return;
      }
      await api.login(_identifier.text.trim(), _password.text);
      if (mounted && Navigator.of(context).canPop()) {
        // The app root swaps to MainShell once a session exists; drop the
        // pushed auth route so it does not keep covering the home screen.
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (error) {
      if (!mounted) return;
      if (error is DioException) {
        final status = error.response?.statusCode;
        final data = error.response?.data;
        if (status == 403 &&
            data is Map &&
            data['code'] == 'EMAIL_NOT_VERIFIED' &&
            data['email'] is String) {
          final email = data['email'] as String;
          final cooldown = (data['retryAfterSeconds'] as num?)?.toInt() ?? 0;
          setState(() {
            _loading = false;
            _error = null;
          });
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => OtpScreen(
                destination: email,
                resendAfterSeconds: cooldown,
              ),
            ),
          );
          return;
        }
        setState(() {
          if (status == 401) {
            _error = 'Invalid email, phone or username, or password.';
          } else {
            _error = pulseErrorMessage(
              error,
              fallback: 'Could not reach the API at ${api.dio.options.baseUrl}.',
            );
          }
        });
      } else {
        setState(() {
          _error = 'Unable to continue. Check your details and connection.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 700;
    return Scaffold(
      backgroundColor: const Color(0xFF2AA4E8),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(narrow ? 20 : 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFE600),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          'P',
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            color: Color(0xFF142133),
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                            height: 1,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'Pulse',
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          color: Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                          fontStyle: FontStyle.italic,
                          letterSpacing: -0.8,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _register ? 'Create your account' : 'Welcome back',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xE6FFFFFF), fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  const SizedBox(height: 22),
                  Container(
                    padding: EdgeInsets.all(narrow ? 20 : 28),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: const [
                        BoxShadow(color: Color(0x33000000), blurRadius: 28, offset: Offset(0, 14)),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _register
                              ? 'Create your account to meet new friends'
                              : 'Sign in to meet new friends',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF142133),
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _register
                              ? 'Sign up with your email and confirm your password.'
                              : 'Quick Match, chats, calls, live rooms and gifts are waiting.',
                          style: const TextStyle(color: Color(0xFF6B7A8F), fontSize: 12.5, height: 1.4),
                        ),
                        const SizedBox(height: 20),
                        TextField(
                          key: const ValueKey('auth-identifier'),
                          controller: _identifier,
                          enabled: !_loading,
                          keyboardType: _register
                              ? TextInputType.emailAddress
                              : TextInputType.text,
                          textInputAction: TextInputAction.next,
                          autofillHints: _register
                              ? const [AutofillHints.email]
                              : const [AutofillHints.username],
                          decoration: InputDecoration(
                            labelText: _register
                                ? 'Email address'
                                : 'Email, phone or username',
                            prefixIcon: const Icon(Icons.person_outline_rounded, color: Color(0xFF2AA4E8)),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 14),
                        PulsePasswordField(
                          key: ValueKey(
                            'auth-password-field-${_register ? 'register' : 'login'}',
                          ),
                          fieldKey: const ValueKey('auth-password'),
                          visibilityKey: const ValueKey('auth-password-visibility'),
                          controller: _password,
                          enabled: !_loading,
                          label: 'Password',
                          prefixIcon: Icons.lock_outline_rounded,
                          textInputAction: _register
                              ? TextInputAction.next
                              : TextInputAction.done,
                          onSubmitted: (_) {
                            if (!_register) _submit();
                          },
                          autofillHints: [
                            _register
                                ? AutofillHints.newPassword
                                : AutofillHints.password,
                          ],
                        ),
                        if (_register) ...[
                          const SizedBox(height: 14),
                          PulsePasswordField(
                            key: const ValueKey('auth-confirm-field'),
                            fieldKey: const ValueKey('auth-confirm-password'),
                            visibilityKey: const ValueKey('auth-confirm-visibility'),
                            controller: _confirm,
                            enabled: !_loading,
                            label: 'Confirm password',
                            prefixIcon: Icons.lock_outline_rounded,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _submit(),
                            autofillHints: const [AutofillHints.newPassword],
                          ),
                        ] else ...[
                          const SizedBox(height: 2),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              key: const ValueKey('auth-forgot-password'),
                              onPressed: _loading ? null : _openForgotPassword,
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFF2AA4E8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 4,
                                ),
                                minimumSize: const Size(0, 36),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text(
                                'Forgot password?',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFE1EC),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _error!,
                              style: const TextStyle(color: Color(0xFFC2185B), fontWeight: FontWeight.w700, fontSize: 12.5),
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _loading ? null : _submit,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(54),
                            backgroundColor: const Color(0xFF2AA4E8),
                            foregroundColor: Colors.white,
                          ),
                          child: _loading
                              ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : Text(
                                  _register ? 'Create account' : 'Sign in',
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                                ),
                        ),
                        TextButton(
                          onPressed: _loading
                              ? null
                              : () {
                                  FocusScope.of(context).unfocus();
                                  setState(() {
                                    _register = !_register;
                                    _error = null;
                                    _confirm.clear();
                                  });
                                },
                          child: Text(_register ? 'Already have an account? Sign in' : 'New here? Create account'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
