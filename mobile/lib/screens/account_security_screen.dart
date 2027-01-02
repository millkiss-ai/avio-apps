import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/password_field.dart';

const _muted = Color(0xFF777C86);
const _primary = Color(0xFF2AA4E8);

/// Page 54 — Account Security: change password, email/phone verification,
/// active sessions, logout other devices, two-factor authentication.
class AccountSecurityScreen extends StatefulWidget {
  const AccountSecurityScreen({super.key});

  @override
  State<AccountSecurityScreen> createState() => _AccountSecurityScreenState();
}

class _AccountSecurityScreenState extends State<AccountSecurityScreen> {
  Map<String, dynamic>? _sessions;
  Object? _error;
  bool _loading = true;
  bool _twoFactor = false;
  bool _changingPassword = false;

  final _currentPwController = TextEditingController();
  final _newPwController = TextEditingController();
  final _phoneController = TextEditingController();
  final _codeController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _currentPwController.dispose();
    _newPwController.dispose();
    _phoneController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final sessions = await context.read<PulseApi>().getActiveSessions();
      if (!mounted) return;
      setState(() { _sessions = sessions; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e; _loading = false; });
    }
  }

  Future<void> _changePassword() async {
    final current = _currentPwController.text;
    final next = _newPwController.text;
    if (current.isEmpty || next.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Enter both current and new passwords.')));
      return;
    }
    setState(() => _changingPassword = true);
    try {
      await context.read<PulseApi>().changePassword(currentPassword: current, newPassword: next);
      if (!mounted) return;
      setState(() => _changingPassword = false);
      _currentPwController.clear();
      _newPwController.clear();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Password changed. Other sessions revoked.')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _changingPassword = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(pulseErrorMessage(e, fallback: 'Could not change password.'))));
    }
  }

  Future<void> _revokeSession(String id) async {
    try {
      await context.read<PulseApi>().revokeSession(id);
      if (!mounted) return;
      setState(() => (_sessions?['items'] as List?)?.removeWhere((s) => s['id'] == id));
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Session revoked.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(pulseErrorMessage(e, fallback: 'Could not revoke session.'))));
    }
  }

  Future<void> _revokeOthers() async {
    try {
      await context.read<PulseApi>().revokeOtherSessions();
      if (!mounted) return;
      _load();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Other sessions revoked.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(pulseErrorMessage(e, fallback: 'Could not revoke sessions.'))));
    }
  }

  Future<void> _toggle2FA(bool value) async {
    try {
      await context.read<PulseApi>().toggleTwoFactor(value);
      if (!mounted) return;
      setState(() => _twoFactor = value);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(pulseErrorMessage(e, fallback: 'Could not update 2FA.'))));
    }
  }

  Future<void> _verifyPhone() async {
    final phone = _phoneController.text.trim();
    final code = _codeController.text.trim();
    if (phone.isEmpty || code.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Enter phone and code.')));
      return;
    }
    try {
      await context.read<PulseApi>().verifyPhone(phone, code);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Phone verified.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(pulseErrorMessage(e, fallback: 'Could not verify phone.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessions = (_sessions?['items'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? const [];
    return Scaffold(
      appBar: AppBar(title: const Text('Account security')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.error_outline_rounded, color: _muted, size: 48),
              const SizedBox(height: 12),
              Text(pulseErrorMessage(_error!, fallback: 'Could not load security settings.')),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _load, child: const Text('Try again')),
            ]))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                // Change password
                _section('Change password', [
                  PulsePasswordField(
                    key: const ValueKey('security-current-password-field'),
                    fieldKey: const ValueKey('security-current-password'),
                    visibilityKey: const ValueKey('security-current-password-visibility'),
                    controller: _currentPwController,
                    enabled: !_changingPassword,
                    label: 'Current password',
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.password],
                  ),
                  const SizedBox(height: 12),
                  PulsePasswordField(
                    key: const ValueKey('security-new-password-field'),
                    fieldKey: const ValueKey('security-new-password'),
                    visibilityKey: const ValueKey('security-new-password-visibility'),
                    controller: _newPwController,
                    enabled: !_changingPassword,
                    label: 'New password',
                    helperText: 'At least 8 characters',
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.newPassword],
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _changingPassword ? null : _changePassword,
                    child: _changingPassword
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Change password'),
                  ),
                ]),
                // Phone verification
                _section('Phone verification', [
                  TextField(controller: _phoneController, decoration: const InputDecoration(labelText: 'Phone number', border: OutlineInputBorder())),
                  const SizedBox(height: 8),
                  TextField(controller: _codeController, decoration: const InputDecoration(labelText: 'Verification code', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: _verifyPhone, child: const Text('Verify phone')),
                ]),
                // Two-factor
                _section('Two-factor authentication', [
                  Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _twoFactor,
                      onChanged: _toggle2FA,
                      title: const Text('Enable 2FA', style: TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('Add an extra layer of security to your account.', style: TextStyle(color: _muted, fontSize: 13)),
                    ),
                  ),
                ]),
                // Active sessions
                _section('Active sessions', [
                  ...sessions.map((s) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(s['active'] == true ? Icons.devices_rounded : Icons.device_unknown_rounded, color: _primary),
                        title: Text('Session ${s['id'].toString().substring(0, 8)}'),
                        subtitle: Text(
                          s['active'] == true ? 'Active' : 'Revoked/Expired',
                          style: TextStyle(color: s['active'] == true ? Colors.green : _muted, fontSize: 12),
                        ),
                        trailing: s['active'] == true
                            ? TextButton(onPressed: () => _revokeSession(s['id'] as String), child: const Text('Revoke'))
                            : null,
                      )),
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: _revokeOthers, child: const Text('Log out of other devices')),
                ]),
              ],
            ),
    );
  }

  Widget _section(String title, List<Widget> children) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4E6EE)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title.toUpperCase(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: 0.5, color: Color(0xFF6B7180))),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}
