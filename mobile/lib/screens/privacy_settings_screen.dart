import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';

const _muted = Color(0xFF777C86);
const _primary = Color(0xFF2AA4E8);

const _visibilityOptions = ['PUBLIC', 'FOLLOWERS', 'PRIVATE'];
const _messageOptions = ['EVERYONE', 'FOLLOWERS', 'NOBODY'];
const _callOptions = ['EVERYONE', 'FOLLOWERS', 'NOBODY'];

String _labelFor(String value) {
  switch (value) {
    case 'PUBLIC':
    case 'EVERYONE':
      return 'Everyone';
    case 'FOLLOWERS':
      return 'Followers only';
    case 'PRIVATE':
    case 'NOBODY':
      return value == 'PRIVATE' ? 'Only me' : 'Nobody';
    default:
      return value;
  }
}

/// Page 51 — Privacy Settings: profile visibility, online status, message/call
/// permissions, profile info and location visibility.
class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({super.key});

  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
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
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final data = await context.read<PulseApi>().getPrivacySettings();
      if (!mounted) return;
      setState(() { _data = data; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e; _loading = false; });
    }
  }

  Future<void> _update(Map<String, dynamic> changes) async {
    if (_saving != null) return;
    setState(() => _saving = changes.keys.first);
    try {
      final data = await context.read<PulseApi>().updatePrivacySettings(changes);
      if (!mounted) return;
      setState(() { _data = data; _saving = null; });
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = null);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(pulseErrorMessage(e, fallback: 'Could not save privacy settings.'))));
    }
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
          const SizedBox(height: 4),
          ...children,
        ],
      ),
    );
  }

  Widget _dropdownTile(String key, String label, String subtitle, IconData icon, List<String> options) {
    final current = _data?[key] as String? ?? options.first;
    final busy = _saving == key;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: _primary),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle, style: TextStyle(color: _muted, fontSize: 13)),
      trailing: busy
          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : DropdownButton<String>(
              value: current,
              underline: const SizedBox.shrink(),
              items: options.map((o) => DropdownMenuItem(value: o, child: Text(_labelFor(o)))).toList(),
              onChanged: (v) {
                if (v != null && v != current) _update({key: v});
              },
            ),
    );
  }

  Widget _switchTile(String key, String label, String subtitle, IconData icon) {
    final current = _data?[key] == true;
    final busy = _saving == key;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: current,
      onChanged: busy ? null : (v) => _update({key: v}),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle, style: TextStyle(color: _muted, fontSize: 13)),
      secondary: busy
          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : Icon(icon, color: _primary),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacy settings'),
        actions: [
          IconButton(tooltip: 'Reload', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading && data == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && data == null
          ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.error_outline_rounded, color: _muted, size: 48),
              const SizedBox(height: 12),
              Text(pulseErrorMessage(_error!, fallback: 'Could not load privacy settings.')),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _load, child: const Text('Try again')),
            ]))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                _section('Profile visibility', [
                  _dropdownTile('profileVisibility', 'Profile visibility', 'Who can see your profile.', Icons.visibility_rounded, _visibilityOptions),
                  _switchTile('hideOnlineStatus', 'Hide online status', 'Hide your online presence from others.', Icons.wifi_off_rounded),
                  _switchTile('showProfileInfo', 'Show profile info', 'Display age, bio and interests.', Icons.info_outline_rounded),
                  _switchTile('showLocation', 'Show location', 'Display your city/country on profile.', Icons.location_on_rounded),
                ]),
                _section('Messaging & calls', [
                  _dropdownTile('whoCanMessage', 'Who can message me', 'Control incoming message requests.', Icons.message_rounded, _messageOptions),
                  _dropdownTile('whoCanCall', 'Who can call me', 'Control incoming voice/video calls.', Icons.call_rounded, _callOptions),
                ]),
              ],
            ),
    );
  }
}
