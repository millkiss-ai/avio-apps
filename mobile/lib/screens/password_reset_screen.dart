import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/password_field.dart';
import 'email_verification_screen.dart' show formatResendCountdown;

const _sky = Color(0xFF2AA4E8);
const _ink = Color(0xFF142133);
const _muted = Color(0xFF6B7A8F);
const _bg = Color(0xFFF2F7FC);

class _InlineMessage extends StatelessWidget {
  const _InlineMessage({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isError ? const Color(0xFFFFE1EC) : const Color(0xFFE3F5FF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: isError ? const Color(0xFFC2185B) : const Color(0xFF0D5C8C),
          fontWeight: FontWeight.w700,
          fontSize: 12.5,
          height: 1.35,
        ),
      ),
    );
  }
}

/// Step 1 of password recovery: ask for the account email and request a code.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final TextEditingController _email;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(text: widget.initialEmail ?? '');
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (_loading) return;
    final email = _email.text.trim();
    if (!isEmailAddress(email)) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<PulseApi>().forgotPassword(email);
      if (!mounted) return;
      setState(() => _loading = false);
      final cooldown = (data['resendAfterSeconds'] as num?)?.toInt() ?? 0;
      final expires = (data['expiresInSeconds'] as num?)?.toInt() ?? 600;
      final resetEmail = await Navigator.of(context).push<String?>(
        MaterialPageRoute<String?>(
          builder: (_) => ResetPasswordScreen(
            email: email,
            resendAfterSeconds: cooldown,
            expiresInSeconds: expires,
          ),
        ),
      );
      if (!mounted) return;
      if (resetEmail != null) Navigator.of(context).pop(resetEmail);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = pulseErrorMessage(
          error,
          fallback: 'Could not send the reset code. Try again.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text(
          'Recover password',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 24,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE3F5FF),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(
                          Icons.lock_reset_rounded,
                          color: _sky,
                          size: 30,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Forgot your password?',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: _ink,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Enter the email address linked to your Pulse account and we will send you a 6-digit code to choose a new password.',
                      style: TextStyle(color: _muted, fontSize: 13, height: 1.45),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      key: const ValueKey('forgot-email'),
                      controller: _email,
                      enabled: !_loading,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.email],
                      onSubmitted: (_) => _sendCode(),
                      decoration: const InputDecoration(
                        labelText: 'Email address',
                        prefixIcon: Icon(Icons.mail_outline_rounded, color: _sky),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      _InlineMessage(message: _error!, isError: true),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      key: const ValueKey('forgot-submit'),
                      onPressed: _loading ? null : _sendCode,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                        backgroundColor: _sky,
                        foregroundColor: Colors.white,
                      ),
                      child: _loading
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Send reset code',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: _loading
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('Back to sign in'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Step 2 of password recovery: verify the emailed code and set a new password.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({
    super.key,
    required this.email,
    this.resendAfterSeconds = 0,
    this.expiresInSeconds = 600,
  });

  final String email;
  final int resendAfterSeconds;
  final int expiresInSeconds;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _code = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();
  Timer? _timer;
  int _seconds = 0;
  late int _expiresInSeconds;
  bool _submitting = false;
  bool _resending = false;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _expiresInSeconds =
        widget.expiresInSeconds > 0 ? widget.expiresInSeconds : 600;
    _seconds = widget.resendAfterSeconds > 0 ? widget.resendAfterSeconds : 0;
    _scheduleCountdown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  void _scheduleCountdown() {
    _timer?.cancel();
    if (_seconds <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _seconds = _seconds > 1 ? _seconds - 1 : 0);
      if (_seconds == 0) timer.cancel();
    });
  }

  Future<void> _submit() async {
    if (_submitting || _resending) return;
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() {
        _error = 'Enter the 6-digit reset code.';
        _notice = null;
      });
      return;
    }
    final newPassword = _newPassword.text;
    if (newPassword.length < 8) {
      setState(() {
        _error = 'New password must be at least 8 characters.';
        _notice = null;
      });
      return;
    }
    if (newPassword != _confirmPassword.text) {
      setState(() {
        _error = 'Passwords do not match.';
        _notice = null;
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _error = null;
      _notice = null;
    });
    try {
      await context.read<PulseApi>().resetPassword(
            email: widget.email,
            code: code,
            newPassword: newPassword,
            confirmPassword: _confirmPassword.text,
          );
      if (!mounted) return;
      Navigator.of(context).pop(widget.email);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = pulseErrorMessage(
          error,
          fallback: 'Could not reset your password. Try again.',
        );
      });
    }
  }

  Future<void> _resend() async {
    if (_resending || _submitting || _seconds > 0) return;
    setState(() {
      _resending = true;
      _error = null;
      _notice = null;
    });
    try {
      final data = await context.read<PulseApi>().forgotPassword(widget.email);
      if (!mounted) return;
      final cooldown = (data['resendAfterSeconds'] as num?)?.toInt() ?? 60;
      final expires = (data['expiresInSeconds'] as num?)?.toInt();
      setState(() {
        _resending = false;
        _seconds = cooldown > 0 ? cooldown : 0;
        if (expires != null && expires > 0) _expiresInSeconds = expires;
        _notice =
            'A new code was sent to ${widget.email} if it belongs to a Pulse account.';
        _code.clear();
      });
      _scheduleCountdown();
    } catch (error) {
      if (!mounted) return;
      final retryAfter = pulseRetryAfterSeconds(error) ?? 0;
      setState(() {
        _resending = false;
        _error = pulseErrorMessage(
          error,
          fallback: 'Could not resend the reset code. Try again.',
        );
        if (retryAfter > 0) _seconds = retryAfter;
      });
      if (retryAfter > 0) _scheduleCountdown();
    }
  }

  @override
  Widget build(BuildContext context) {
    final expiryMinutes = (_expiresInSeconds / 60).ceil().clamp(1, 1440);
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text(
          'Reset password',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 24,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Choose a new password',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: _ink,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'If an account exists for ${widget.email}, we sent a 6-digit reset code. '
                      'It expires $expiryMinutes minute${expiryMinutes == 1 ? '' : 's'} after it was sent. '
                      'Check your spam folder if you do not see it.',
                      style: const TextStyle(color: _muted, fontSize: 13, height: 1.45),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      key: const ValueKey('reset-code'),
                      controller: _code,
                      enabled: !_submitting && !_resending,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      maxLength: 6,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      decoration: const InputDecoration(
                        labelText: '6-digit reset code',
                        counterText: '',
                        prefixIcon: Icon(Icons.pin_outlined, color: _sky),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    PulsePasswordField(
                      fieldKey: const ValueKey('reset-password'),
                      visibilityKey: const ValueKey('reset-password-visibility'),
                      controller: _newPassword,
                      enabled: !_submitting && !_resending,
                      label: 'New password',
                      helperText: 'At least 8 characters',
                      prefixIcon: Icons.lock_outline_rounded,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.newPassword],
                    ),
                    const SizedBox(height: 14),
                    PulsePasswordField(
                      fieldKey: const ValueKey('reset-confirm-password'),
                      visibilityKey: const ValueKey('reset-confirm-visibility'),
                      controller: _confirmPassword,
                      enabled: !_submitting && !_resending,
                      label: 'Confirm new password',
                      prefixIcon: Icons.lock_outline_rounded,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                      autofillHints: const [AutofillHints.newPassword],
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      _InlineMessage(message: _error!, isError: true),
                    ],
                    if (_notice != null) ...[
                      const SizedBox(height: 12),
                      _InlineMessage(message: _notice!, isError: false),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      key: const ValueKey('reset-submit'),
                      onPressed: _submitting ? null : _submit,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                        backgroundColor: _sky,
                        foregroundColor: Colors.white,
                      ),
                      child: _submitting
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Reset password',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          _seconds == 0
                              ? 'You can resend now'
                              : 'Resend in ${formatResendCountdown(_seconds)}',
                          style: const TextStyle(color: _muted, fontSize: 12.5),
                        ),
                        TextButton(
                          key: const ValueKey('reset-resend'),
                          onPressed: _seconds == 0 && !_resending && !_submitting
                              ? _resend
                              : null,
                          child: _resending
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Text('Resend code'),
                        ),
                      ],
                    ),
                    TextButton(
                      onPressed: _submitting || _resending
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('Back'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
