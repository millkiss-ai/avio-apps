import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';

/// True when the entered verification code has exactly six digits.
bool isSixDigitVerificationCode(String value) =>
    RegExp(r'^\d{6}$').hasMatch(value.trim());

/// Formats a resend countdown as `mm:ss`.
String formatResendCountdown(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final minutes = safe ~/ 60;
  final remainder = safe % 60;
  return '${minutes.toString().padLeft(2, '0')}:${remainder.toString().padLeft(2, '0')}';
}

class OtpScreen extends StatefulWidget {
  const OtpScreen({
    required this.destination,
    this.resendAfterSeconds = 0,
    this.expiresInSeconds = 600,
    this.next,
    super.key,
  });

  final String destination;
  final int resendAfterSeconds;
  final int expiresInSeconds;

  /// Screen pushed after verification succeeds. When null, the app returns to
  /// its root (which switches to the signed-in shell once the session is saved).
  final WidgetBuilder? next;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final List<TextEditingController> _digits =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(6, (_) => FocusNode());
  Timer? _timer;
  int _seconds = 0;
  int _expiresInSeconds = 600;
  bool _verifying = false;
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

  void _scheduleCountdown() {
    _timer?.cancel();
    if (_seconds <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _seconds = _seconds > 1 ? _seconds - 1 : 0;
      });
      if (_seconds == 0) timer.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final controller in _digits) {
      controller.dispose();
    }
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  String get _code => _digits.map((controller) => controller.text.trim()).join();

  void _clearDigits() {
    for (final controller in _digits) {
      controller.clear();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNodes.first.requestFocus();
    });
  }

  Future<void> _verify() async {
    if (_verifying) return;
    final code = _code;
    if (!isSixDigitVerificationCode(code)) {
      setState(() {
        _error = 'Enter the six-digit code';
        _notice = null;
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _verifying = true;
      _error = null;
      _notice = null;
    });
    try {
      await context.read<PulseApi>().verifyEmail(widget.destination, code);
      if (!mounted) return;
      final next = widget.next;
      if (next != null) {
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: next),
        );
      } else {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _error = pulseErrorMessage(
          error,
          fallback: 'Could not verify the code. Try again.',
        );
      });
      _clearDigits();
    }
  }

  Future<void> _resend() async {
    if (_resending || _verifying || _seconds > 0) return;
    setState(() {
      _resending = true;
      _error = null;
      _notice = null;
    });
    try {
      final data = await context
          .read<PulseApi>()
          .resendVerificationCode(widget.destination);
      if (!mounted) return;
      final cooldown = (data['resendAfterSeconds'] as num?)?.toInt() ?? 60;
      final expires = (data['expiresInSeconds'] as num?)?.toInt();
      setState(() {
        _resending = false;
        _seconds = cooldown > 0 ? cooldown : 0;
        if (expires != null && expires > 0) _expiresInSeconds = expires;
        _notice = 'A new code was sent to ${widget.destination}.';
      });
      _scheduleCountdown();
      _clearDigits();
    } catch (error) {
      if (!mounted) return;
      final retryAfter = pulseRetryAfterSeconds(error) ?? 0;
      setState(() {
        _resending = false;
        _error = pulseErrorMessage(
          error,
          fallback: 'Could not resend the code. Try again.',
        );
        if (retryAfter > 0) _seconds = retryAfter;
      });
      if (retryAfter > 0) _scheduleCountdown();
    }
  }

  @override
  Widget build(BuildContext context) {
    final expiryMinutes = (_expiresInSeconds / 60).ceil().clamp(1, 1440);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Verify email')),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight > 48 ? constraints.maxHeight - 48 : 0,
              ),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Icon(Icons.mark_email_read_rounded, size: 62, color: scheme.primary),
                  const SizedBox(height: 16),
                  const Text(
                    'Enter verification code',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Sent to ${widget.destination}',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Enter the six-digit code from your email. It expires $expiryMinutes minute${expiryMinutes == 1 ? '' : 's'} after it was sent. Check your spam folder if you do not see it.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(6, (index) {
                      return SizedBox(
                        width: 44,
                        child: TextField(
                          controller: _digits[index],
                          focusNode: _focusNodes[index],
                          enabled: !_verifying && !_resending,
                          textAlign: TextAlign.center,
                          keyboardType: TextInputType.number,
                          textInputAction: index == 5
                              ? TextInputAction.done
                              : TextInputAction.next,
                          maxLength: 1,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          onChanged: (value) {
                            if (value.isNotEmpty && index < 5) {
                              _focusNodes[index + 1].requestFocus();
                            }
                          },
                          onSubmitted: (_) {
                            if (index == 5) _verify();
                          },
                          decoration: const InputDecoration(
                            counterText: '',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      );
                    }),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600),
                    ),
                  ],
                  if (_notice != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _notice!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Text(
                    _seconds == 0
                        ? 'You can resend now'
                        : 'Resend in ${formatResendCountdown(_seconds)}',
                  ),
                  TextButton(
                    onPressed: _seconds == 0 && !_resending && !_verifying ? _resend : null,
                    child: _resending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Resend code'),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _verifying ? null : _verify,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: _verifying
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Verify'),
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
