import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';

const _muted = Color(0xFF777C86);
const _primary = Color(0xFF6C63FF);

/// Page 56 — Language Settings: choose app language.
class LanguageSettingsScreen extends StatefulWidget {
  const LanguageSettingsScreen({super.key});

  @override
  State<LanguageSettingsScreen> createState() => _LanguageSettingsScreenState();
}

class _LanguageSettingsScreenState extends State<LanguageSettingsScreen> {
  List<Map<String, dynamic>> _languages = const [];
  String? _selected;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; });
    try {
      final langs = await context.read<PulseApi>().getSupportedLanguages();
      final current = await context.read<PulseApi>().getLanguage();
      if (!mounted) return;
      final list = (langs['languages'] as List? ?? const []).whereType<Map<String, dynamic>>().toList();
      setState(() {
        _languages = list;
        _selected = current['language'] as String? ?? 'en';
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; });
    }
  }

  Future<void> _select(String code) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await context.read<PulseApi>().setLanguage(code);
      if (!mounted) return;
      setState(() { _selected = code; _saving = false; });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Language updated.')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(pulseErrorMessage(e, fallback: 'Could not update language.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Language settings')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: _languages.length,
              itemBuilder: (context, index) {
                final lang = _languages[index];
                final code = lang['code'] as String? ?? '';
                final label = lang['label'] as String? ?? code;
                final native = lang['nativeLabel'] as String? ?? '';
                final selected = code == _selected;
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: selected ? _primary : const Color(0xFFEDEAFD),
                    child: Text(code.toUpperCase(), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: selected ? Colors.white : _primary)),
                  ),
                  title: Text(label, style: TextStyle(fontWeight: selected ? FontWeight.w900 : FontWeight.w600)),
                  subtitle: native.isNotEmpty && native != label ? Text(native) : null,
                  trailing: selected ? const Icon(Icons.check_circle_rounded, color: _primary) : null,
                  onTap: _saving ? null : () => _select(code),
                );
              },
            ),
    );
  }
}
