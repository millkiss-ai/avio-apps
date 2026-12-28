import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import 'account_security_screen.dart';
import 'blocked_users_screen.dart';
import 'language_settings_screen.dart';
import 'help_support_screen.dart';
import 'notification_settings_screen.dart';
import 'privacy_settings_screen.dart';

const _muted = Color(0xFF777C86);
const _primary = Color(0xFF6C63FF);

/// Page 55 — Settings Dashboard: central hub for all settings.
class SettingsDashboardScreen extends StatelessWidget {
  const SettingsDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.watch<PulseApi>();
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _tile(context, Icons.person_rounded, 'Account settings', 'Manage your account', () {}),
          _tile(context, Icons.edit_rounded, 'Profile settings', 'Edit profile details', () {}),
          _tile(context, Icons.lock_rounded, 'Privacy settings', 'Control who sees what', () {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrivacySettingsScreen()));
          }),
          _tile(context, Icons.notifications_rounded, 'Notification settings', 'Manage alerts', () {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationSettingsScreen()));
          }),
          _tile(context, Icons.language_rounded, 'Language settings', 'Choose your language', () {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LanguageSettingsScreen()));
          }),
          _tile(context, Icons.security_rounded, 'Security settings', 'Password, 2FA, sessions', () {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AccountSecurityScreen()));
          }),
          _tile(context, Icons.help_rounded, 'Help centre', 'FAQs and support', () {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HelpSupportScreen()));
          }),
          _tile(context, Icons.info_rounded, 'About the application', 'Version and info', () async {
            final info = await api.getAppInfo();
            if (!context.mounted) return;
            showDialog(
              context: context,
              builder: (_) => AlertDialog(
                title: Text(info['appName'] as String? ?? 'Pulse'),
                content: Text('Version ${info['version']} (${info['buildNumber']})'),
                actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
              ),
            );
          }),
          _tile(context, Icons.description_rounded, 'Terms and conditions', 'Read our terms', () {}),
          _tile(context, Icons.privacy_tip_rounded, 'Privacy policy', 'Read our privacy policy', () {}),
          _tile(context, Icons.block_rounded, 'Blocked users', 'Manage blocked accounts', () {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BlockedUsersScreen()));
          }),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () async {
              await api.logout();
              if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
            },
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Log out'),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, IconData icon, String title, String subtitle, VoidCallback onTap) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon, color: _primary),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle, style: TextStyle(color: _muted, fontSize: 12)),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}
