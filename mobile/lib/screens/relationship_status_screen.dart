import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';

const _pageBackground = Color(0xFFF6F7FB);
const _cardBorder = Color(0xFFE6E8EF);
const _mutedText = Color(0xFF777C86);
const _primary = Color(0xFF6C63FF);

const _fallbackStatuses = <String>[
  'Single',
  'Dating',
  'In a Relationship',
  'Engaged',
  'Married',
  'Prefer Not to Say',
];

const _fallbackIntents = <String>[
  'Looking for Love',
  'Looking for Friendship',
  'Looking for a Serious Relationship',
  'Looking for Marriage',
  'Not Looking for a Relationship',
];

/// Page 18 — Relationship Status.
///
/// Lets the user choose their relationship status and what they are looking
/// for, and decide separately whether each one is publicly visible.
class RelationshipStatusScreen extends StatefulWidget {
  const RelationshipStatusScreen({super.key});

  @override
  State<RelationshipStatusScreen> createState() => _RelationshipStatusScreenState();
}

class _RelationshipStatusScreenState extends State<RelationshipStatusScreen> {
  Map<String, dynamic>? _options;
  bool _loading = true;
  Object? _error;
  bool _saving = false;

  String _status = 'Single';
  String? _intent;
  bool _statusVisible = true;
  bool _intentVisible = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = context.read<PulseApi>();
    try {
      final results = await Future.wait<Map<String, dynamic>>([
        api.getProfileOptions(),
        api.getMyProfile(),
      ]);
      if (!mounted) return;
      final profile = results[1];
      setState(() {
        _options = results[0];
        final status = profile['relationshipStatus'] as String?;
        _status = (status != null && status.isNotEmpty) ? status : 'Single';
        final intent = profile['relationshipIntent'] as String?;
        _intent = (intent != null && intent.isNotEmpty) ? intent : null;
        _statusVisible = profile['relationshipStatusVisible'] != false;
        _intentVisible = profile['relationshipIntentVisible'] != false;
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

  List<String> _listFrom(String key, List<String> fallback) {
    final raw = _options?[key];
    if (raw is List) {
      final values = raw.whereType<String>().where((value) => value.isNotEmpty).toList();
      if (values.isNotEmpty) return values;
    }
    return List<String>.from(fallback);
  }

  List<String> get _statuses {
    final list = _listFrom('relationshipStatuses', _fallbackStatuses);
    if (!list.contains(_status)) list.insert(0, _status);
    return list;
  }

  List<String> get _intents {
    final list = _listFrom('relationshipIntentions', _fallbackIntents);
    if (_intent != null && !list.contains(_intent)) list.insert(0, _intent!);
    return list;
  }

  Future<void> _save() async {
    if (_saving) return;
    final api = context.read<PulseApi>();
    setState(() => _saving = true);
    try {
      await api.updateRelationship({
        'relationshipStatus': _status,
        'relationshipIntent': _intent,
        'relationshipStatusVisible': _statusVisible,
        'relationshipIntentVisible': _intentVisible,
      });
      await api.refreshSession();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Relationship settings saved')),
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(pulseErrorMessage(error))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _pageBackground,
      appBar: AppBar(
        title: const Text('Relationship status'),
        backgroundColor: _pageBackground,
        surfaceTintColor: Colors.transparent,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 46, color: Color(0xFF9A90CF)),
              const SizedBox(height: 12),
              const Text(
                'Could not load relationship settings',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
              ),
              const SizedBox(height: 6),
              Text(
                pulseErrorMessage(_error ?? Object()),
                textAlign: TextAlign.center,
                style: const TextStyle(color: _mutedText),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _buildIntro(),
        const SizedBox(height: 14),
        _buildStatusSection(),
        const SizedBox(height: 14),
        _buildIntentSection(),
        const SizedBox(height: 14),
        _buildVisibilitySection(),
        const SizedBox(height: 14),
        _buildPreview(),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_rounded),
          label: Text(_saving ? 'Saving…' : 'Save changes'),
        ),
      ],
    );
  }

  Widget _buildIntro() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF0EEFF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFDCD7FF)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.favorite_rounded, color: _primary, size: 22),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'You decide what others see. Choose your relationship status and what you are looking for, '
              'then switch either one off if you would rather keep it private.',
              style: TextStyle(fontSize: 13.5, height: 1.4, color: Color(0xFF3F3A66)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({required String title, String? helper, Widget? trailing, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          if (helper != null) ...[
            const SizedBox(height: 4),
            Text(helper, style: const TextStyle(color: _mutedText, fontSize: 12.5, height: 1.35)),
          ],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildStatusSection() {
    return _card(
      title: 'Relationship status',
      helper: 'Choose the option that fits you best.',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _statuses.map((status) {
          final selected = _status == status;
          return ChoiceChip(
            label: Text(status),
            selected: selected,
            onSelected: _saving ? null : (_) => setState(() => _status = status),
            selectedColor: const Color(0xFFE3DFFF),
            side: BorderSide(color: selected ? _primary : const Color(0xFFDDE0E6)),
            labelStyle: TextStyle(
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? const Color(0xFF3F37A8) : const Color(0xFF3A3F4B),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildIntentSection() {
    return _card(
      title: 'Relationship intentions',
      helper: 'What are you hoping to find on Pulse? This is optional — tap a selected option again to clear it.',
      trailing: _intent == null
          ? null
          : TextButton(
              onPressed: _saving ? null : () => setState(() => _intent = null),
              child: const Text('Clear'),
            ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _intents.map((intent) {
          final selected = _intent == intent;
          return ChoiceChip(
            label: Text(intent),
            selected: selected,
            onSelected: _saving
                ? null
                : (value) => setState(() => _intent = value ? intent : null),
            selectedColor: const Color(0xFFFFE6EF),
            side: BorderSide(color: selected ? const Color(0xFFD85C8C) : const Color(0xFFDDE0E6)),
            labelStyle: TextStyle(
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? const Color(0xFFA23863) : const Color(0xFF3A3F4B),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildVisibilitySection() {
    final statusSubtitle = _statusVisible
        ? 'Visible on your profile: $_status'
        : 'Hidden from other people';
    final intentSubtitle = _intentVisible
        ? (_intent == null
            ? 'Visible, but no intention is selected yet'
            : 'Visible on your profile: $_intent')
        : 'Hidden from other people';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardBorder),
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.visibility_outlined, size: 19, color: _primary),
              SizedBox(width: 8),
              Text('Who can see this?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
            ],
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(
              _statusVisible ? Icons.public_rounded : Icons.visibility_off_outlined,
              color: _statusVisible ? const Color(0xFF1E8E55) : _mutedText,
            ),
            title: const Text(
              'Show my relationship status',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
            ),
            subtitle: Text(statusSubtitle, style: const TextStyle(fontSize: 12.5)),
            value: _statusVisible,
            onChanged: _saving ? null : (value) => setState(() => _statusVisible = value),
          ),
          const Divider(height: 1, color: _cardBorder),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(
              _intentVisible ? Icons.public_rounded : Icons.visibility_off_outlined,
              color: _intentVisible ? const Color(0xFF1E8E55) : _mutedText,
            ),
            title: const Text(
              'Show my relationship intentions',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
            ),
            subtitle: Text(intentSubtitle, style: const TextStyle(fontSize: 12.5)),
            value: _intentVisible,
            onChanged: _saving ? null : (value) => setState(() => _intentVisible = value),
          ),
        ],
      ),
    );
  }

  Widget _buildPreview() {
    final statusText = _statusVisible ? _status : 'Hidden from others';
    final intentText = _intentVisible ? (_intent ?? 'Not specified') : 'Hidden from others';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F9FC),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Preview on your profile',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 10),
          _PreviewRow(
            icon: Icons.people_alt_outlined,
            label: 'Relationship status',
            value: statusText,
            hidden: !_statusVisible,
          ),
          const SizedBox(height: 8),
          _PreviewRow(
            icon: Icons.favorite_outline_rounded,
            label: 'Relationship intentions',
            value: intentText,
            hidden: !_intentVisible || (_intentVisible && _intent == null),
          ),
          const SizedBox(height: 8),
          const Text(
            'Hidden details never appear on your public profile.',
            style: TextStyle(color: _mutedText, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.hidden,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 19, color: _primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(color: _mutedText, fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: hidden ? const Color(0xFF6B7280) : const Color(0xFF1B1D25),
                ),
              ),
            ],
          ),
        ),
        if (hidden) const Icon(Icons.visibility_off_outlined, size: 16, color: _mutedText),
      ],
    );
  }
}
