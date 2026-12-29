import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';

const _bg = Color(0xFFF2F7FC);
const _muted = Color(0xFF777C86);
const _primary = Color(0xFF2AA4E8);

final _settingMeta = <String, Map<String, dynamic>>{
  'messages': {
    'label': 'Message notifications',
    'subtitle': 'New direct messages and conversation updates.',
    'icon': Icons.message_rounded,
  },
  'calls': {
    'label': 'Call notifications',
    'subtitle': 'Incoming voice and video call alerts.',
    'icon': Icons.call_rounded,
  },
  'matches': {
    'label': 'Match notifications',
    'subtitle': 'New quick matches and mutual likes.',
    'icon': Icons.favorite_rounded,
  },
  'social': {
    'label': 'Social notifications',
    'subtitle': 'New followers, profile likes, comments and gifts.',
    'icon': Icons.people_rounded,
  },
  'promotional': {
    'label': 'Promotional notifications',
    'subtitle': 'Subscription updates and system announcements.',
    'icon': Icons.announcement_rounded,
  },
};

/// Page 50 — Notification Settings: per-category toggles for message, call,
/// match, social and promotional notifications.
class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  Map<String, dynamic>? _data;
  Object? _error;
  bool _loading = true;
  String? _saving;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<PulseApi>().getNotificationSettings();
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _update(String key, bool value) async {
    if (_saving != null) return;
    setState(() => _saving = key);
    try {
      final data = await context.read<PulseApi>().updateNotificationSettings(
        messages: key == 'messages' ? value : null,
        calls: key == 'calls' ? value : null,
        matches: key == 'matches' ? value : null,
        social: key == 'social' ? value : null,
        promotional: key == 'promotional' ? value : null,
      );
      if (!mounted) return;
      setState(() {
        _data = data;
        _saving = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = null);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(pulseErrorMessage(error, fallback: 'Could not save notification settings.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final busy = _saving != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notification settings'),
        actions: [
          IconButton(
            tooltip: 'Reload settings',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading && data == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && data == null
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.error_outline_rounded, color: _muted, size: 48),
                  const SizedBox(height: 12),
                  Text(pulseErrorMessage(_error!, fallback: 'Could not load notification settings.')),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _load,
                    child: const Text('Try again'),
                  ),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F1FF),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.notifications_rounded, color: _primary, size: 22),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Choose which notification categories you receive. Turning a category off stops its alerts and badge count; it does not delete past notifications.',
                          style: TextStyle(color: Color(0xFF4A4470), fontSize: 12.8, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                ..._settingMeta.entries.map((entry) {
                  final key = entry.key;
                  final meta = entry.value;
                  final current = data?[key] == true;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE4E6EE)),
                    ),
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: current,
                      onChanged: busy ? null : (value) => _update(key, value),
                      title: Text(
                        meta['label']!,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(meta['subtitle']!, style: TextStyle(color: _muted, fontSize: 13)),
                      secondary: _saving == key
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : Icon(meta['icon'] as IconData, color: _primary),
                    ),
                  );
                }),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline_rounded, size: 16, color: _muted),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'Promotional includes subscription updates and system announcements. Social covers followers, likes, comments and gifts.',
                          style: TextStyle(color: _muted, fontSize: 12, height: 1.35),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
