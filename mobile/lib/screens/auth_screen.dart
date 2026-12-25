import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:provider/provider.dart';
import '../api/pulse_api.dart';
import 'email_verification_screen.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final api = context.read<PulseApi>();
    setState(() { _loading = true; _error = null; });
    try {
      if (_register) {
        final email = _identifier.text.trim();
        if (!isEmailAddress(email)) {
          setState(() {
            _loading = false;
            _error = 'Enter a valid email address.';
          });
          return;
        }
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
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.bolt_rounded, size: 72, color: Color(0xFF6C63FF)),
                  const SizedBox(height: 12),
                  Text('Pulse', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text(_register ? 'Create your account' : 'Welcome back', textAlign: TextAlign.center),
                  const SizedBox(height: 32),
                  TextField(
                    controller: _identifier,
                    decoration: InputDecoration(
                      labelText: _register
                          ? 'Email address'
                          : 'Email, phone or username',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _loading ? null : _submit,
                    child: _loading
                        ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(_register ? 'Create account' : 'Sign in'),
                  ),
                  TextButton(
                    onPressed: _loading ? null : () => setState(() => _register = !_register),
                    child: Text(_register ? 'Already have an account? Sign in' : 'New here? Create account'),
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
