import 'package:flutter/material.dart';

/// Password input with an accessible show/hide eye toggle.
///
/// Used by sign-in, sign-up, password recovery and reset forms so every
/// password entry (including confirm password) behaves consistently.
class PulsePasswordField extends StatefulWidget {
  const PulsePasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.fieldKey,
    this.visibilityKey,
    this.prefixIcon,
    this.enabled = true,
    this.textInputAction,
    this.onSubmitted,
    this.autofillHints,
    this.helperText,
  });

  final TextEditingController controller;
  final String label;
  final Key? fieldKey;
  final Key? visibilityKey;
  final IconData? prefixIcon;
  final bool enabled;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofillHints;
  final String? helperText;

  @override
  State<PulsePasswordField> createState() => _PulsePasswordFieldState();
}

class _PulsePasswordFieldState extends State<PulsePasswordField> {
  bool _obscure = true;

  void _toggleVisibility() {
    setState(() => _obscure = !_obscure);
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: widget.fieldKey,
      controller: widget.controller,
      obscureText: _obscure,
      enabled: widget.enabled,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: widget.textInputAction,
      onSubmitted: widget.onSubmitted,
      autofillHints: widget.autofillHints,
      decoration: InputDecoration(
        labelText: widget.label,
        helperText: widget.helperText,
        prefixIcon: widget.prefixIcon == null
            ? null
            : Icon(widget.prefixIcon, color: const Color(0xFF2AA4E8)),
        suffixIcon: IconButton(
          key: widget.visibilityKey,
          tooltip: _obscure ? 'Show password' : 'Hide password',
          onPressed: widget.enabled ? _toggleVisibility : null,
          icon: Icon(
            _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            color: const Color(0xFF6B7A8F),
          ),
        ),
        border: const OutlineInputBorder(),
      ),
    );
  }
}
