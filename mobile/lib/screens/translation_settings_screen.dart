import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/chat_widgets.dart';

/// Page 23: automatic translation preferences — preferred language, incoming
/// and outgoing translation switches, detected language and the active
/// translation engine (including whether network translation is disabled).
class TranslationSettingsScreen extends StatefulWidget {
  const TranslationSettingsScreen({super.key});

  @override
  State<TranslationSettingsScreen> createState() => _TranslationSettingsScreenState();
}

class _TranslationSettingsScreenState extends State<TranslationSettingsScreen> {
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
      final data = await context.read<PulseApi>().getTranslationSettings();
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

  Future<void> _update({String? preferredLanguage, bool? translationEnabled, bool? translateOutgoing}) async {
    if (_saving != null) return;
    setState(() => _saving = preferredLanguage != null ? 'language' : (translationEnabled != null ? 'incoming' : 'outgoing'));
    try {
      final data = await context.read<PulseApi>().updateTranslationSettings(
            preferredLanguage: preferredLanguage,
            translationEnabled: translationEnabled,
            translateOutgoing: translateOutgoing,
          );
      if (!mounted) return;
      setState(() {
        _data = data;
        _saving = null;
      });
      if (preferredLanguage != null) {
        chatSnack(context, 'Preferred language set to ${chatLanguageLabel(data['preferredLanguage'] as String?)}');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = null);
      chatSnack(context, pulseErrorMessage(error, fallback: 'Could not save translation settings.'));
    }
  }

  Future<void> _pickLanguage() async {
    final data = _data;
    if (data == null || _saving != null) return;
    final languages = (data['languages'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _LanguageSheet(
        languages: languages,
        selected: data['preferredLanguage'] as String?,
      ),
    );
    if (selected == null || !mounted) return;
    if (selected == data['preferredLanguage']) return;
    await _update(preferredLanguage: selected);
  }

  String _providerLabel(String? provider, bool networkDisabled) {
    if (networkDisabled) {
      return 'Offline phrasebook (network translation disabled)';
    }
    switch ((provider ?? 'auto').toLowerCase()) {
      case 'google':
        return 'Google Translate (network)';
      case 'mymemory':
        return 'MyMemory (network)';
      case 'phrasebook':
      case 'offline':
        return 'Offline phrasebook';
      case 'auto':
      default:
        return 'Automatic (Google → MyMemory → offline phrasebook)';
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final preferred = data?['preferredLanguage'] as String? ?? 'en';
    final detected = data?['detectedLanguage'] as String? ?? preferred;
    final networkDisabled = data?['networkTranslationDisabled'] == true;
    final provider = _providerLabel(data?['provider'] as String?, networkDisabled);
    final busy = _saving != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Translation'),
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
                  child: ChatErrorState(
                    message: pulseErrorMessage(_error!, fallback: 'Could not load translation settings.'),
                    onRetry: _load,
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
                          Icon(Icons.translate_rounded, color: Color(0xFF5A50C9), size: 22),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Pulse detects the language of each message and can translate it for you. Every translated message keeps a Show original button, and you can switch translation off at any time.',
                              style: TextStyle(color: Color(0xFF4A4470), fontSize: 12.8, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _SectionCard(
                      title: 'Incoming messages',
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: data?['translationEnabled'] == true,
                          onChanged: busy ? null : (value) => _update(translationEnabled: value),
                          title: const Text('Translate automatically', style: TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: const Text('Incoming messages in other languages are shown in your preferred language.'),
                          secondary: _saving == 'incoming'
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.auto_awesome_rounded, color: Color(0xFF6C63FF)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _SectionCard(
                      title: 'Preferred language',
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          onTap: busy ? null : _pickLanguage,
                          leading: const Icon(Icons.language_rounded, color: Color(0xFF6C63FF)),
                          title: Text(
                            chatLanguageLabel(preferred),
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                          ),
                          subtitle: Text('Your default language detected from your profile: ${chatLanguageLabel(detected)}'),
                          trailing: _saving == 'language'
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.chevron_right_rounded),
                        ),
                        const Divider(height: 1),
                        const Padding(
                          padding: EdgeInsets.only(top: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.info_outline_rounded, size: 16, color: Color(0xFF777C86)),
                              SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  'Incoming text in any other language is translated into this language. Messages that are already in this language stay unchanged.',
                                  style: TextStyle(color: Color(0xFF777C86), fontSize: 12, height: 1.35),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _SectionCard(
                      title: 'Outgoing messages',
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: data?['translateOutgoing'] == true,
                          onChanged: busy ? null : (value) => _update(translateOutgoing: value),
                          title: const Text('Translate my messages', style: TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: const Text('Show your messages in the other person\'s preferred language, with the original one tap away.'),
                          secondary: _saving == 'outgoing'
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.send_rounded, color: Color(0xFF6C63FF)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _SectionCard(
                      title: 'Translation engine',
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            networkDisabled ? Icons.wifi_off_rounded : Icons.cloud_done_outlined,
                            color: const Color(0xFF6C63FF),
                          ),
                          title: Text(provider, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(
                            networkDisabled
                                ? 'This server uses the built-in offline phrasebook, so translations work without an internet connection but cover common chat phrases.'
                                : 'Pulse tries the engines in order and falls back to the offline phrasebook when a network service cannot be reached.',
                          ),
                        ),
                        const Divider(height: 1),
                        const Padding(
                          padding: EdgeInsets.only(top: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.history_edu_rounded, size: 16, color: Color(0xFF777C86)),
                              SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  'Translations are cached per message so repeat views are instant. You can also translate any single message on demand from its long-press menu.',
                                  style: TextStyle(color: Color(0xFF777C86), fontSize: 12, height: 1.35),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4E6EE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
              color: Color(0xFF6B7180),
            ),
          ),
          const SizedBox(height: 2),
          ...children,
        ],
      ),
    );
  }
}

class _LanguageSheet extends StatefulWidget {
  const _LanguageSheet({required this.languages, required this.selected});

  final List<Map<String, dynamic>> languages;
  final String? selected;

  @override
  State<_LanguageSheet> createState() => _LanguageSheetState();
}

class _LanguageSheetState extends State<_LanguageSheet> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final filtered = widget.languages.where((language) {
      if (query.isEmpty) return true;
      final code = (language['code'] as String? ?? '').toLowerCase();
      final label = (language['label'] as String? ?? '').toLowerCase();
      final native = (language['nativeLabel'] as String? ?? '').toLowerCase();
      return code.contains(query) || label.contains(query) || native.contains(query);
    }).toList();

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Preferred language',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                    ),
                  ),
                  Text(
                    '${widget.languages.length} languages',
                    style: const TextStyle(color: Color(0xFF777C86), fontSize: 12),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: TextField(
                controller: _search,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: 'Search languages',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            _search.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: Text('No matching language', style: TextStyle(color: Color(0xFF777C86))),
                    )
                  : ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final language = filtered[index];
                        final code = language['code'] as String? ?? '';
                        final label = language['label'] as String? ?? code;
                        final native = language['nativeLabel'] as String? ?? '';
                        final selected = code == widget.selected;
                        return ListTile(
                          dense: true,
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundColor: selected ? const Color(0xFF6C63FF) : const Color(0xFFEDEAFD),
                            child: Text(
                              code.toUpperCase(),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                color: selected ? Colors.white : const Color(0xFF5A50C9),
                              ),
                            ),
                          ),
                          title: Text(label, style: TextStyle(fontWeight: selected ? FontWeight.w900 : FontWeight.w600)),
                          subtitle: native.isNotEmpty && native != label ? Text(native) : null,
                          trailing: selected ? const Icon(Icons.check_circle_rounded, color: Color(0xFF6C63FF)) : null,
                          onTap: () => Navigator.of(context).pop(code),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
