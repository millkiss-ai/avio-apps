import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/call_manager.dart';
import '../api/pulse_api.dart';
import '../theme/pulse_theme.dart';
import '../utils/quick_actions.dart';
import '../widgets/person_widgets.dart';
import 'chat_thread_screen.dart';

class QuickMatchScreen extends StatefulWidget {
  const QuickMatchScreen({super.key});

  @override
  State<QuickMatchScreen> createState() => _QuickMatchScreenState();
}

class _QuickMatchScreenState extends State<QuickMatchScreen> {
  Map<String, dynamic>? _options;
  bool _loadingOptions = true;

  // Matching preferences (Page 12)
  String? _gender;
  RangeValues _ageRange = const RangeValues(21, 40);
  String? _country;
  String? _city;
  String? _intent;
  int? _minRank;
  bool _onlineOnly = false;

  // Matching session (Page 13)
  bool _showResult = false;
  bool _searching = false;
  Map<String, dynamic>? _current;
  String? _message;
  final Set<String> _exclude = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_options == null && _loadingOptions) _loadOptions();
  }

  Future<void> _loadOptions() async {
    try {
      final options = await context.read<PulseApi>().getDiscoveryOptions();
      if (mounted) setState(() => _options = options);
    } catch (_) {
      // Form still works with fallback gender choices and free defaults.
    }
    if (mounted) setState(() => _loadingOptions = false);
  }

  Future<void> _findMatch({bool resetSeen = false}) async {
    if (_searching) return;
    if (resetSeen) _exclude.clear();
    setState(() {
      _showResult = true;
      _searching = true;
      _message = null;
    });
    try {
      final result = await context.read<PulseApi>().quickMatch(
            gender: _gender,
            ageMin: _ageRange.start.round(),
            ageMax: _ageRange.end.round(),
            country: _country,
            city: _city,
            intent: _intent,
            minRank: _minRank,
            onlineOnly: _onlineOnly,
            exclude: _exclude.toList(),
          );
      if (!mounted) return;
      final user = result['user'];
      setState(() {
        _current = user is Map ? Map<String, dynamic>.from(user) : null;
        _message = result['message'] as String?;
        if (user is Map && user['id'] is String) {
          _exclude.add(user['id'] as String);
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _current = null;
          _message = 'Could not search for matches. Check your connection and try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _openChat(Map<String, dynamic> user) async {
    try {
      final conversation = await context.read<PulseApi>().startConversation(user['id'] as String);
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => ChatThreadScreen(conversation: conversation)),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open a conversation')),
        );
      }
    }
  }

  Future<void> _sayHi(Map<String, dynamic> user) => sayHiToUser(context, user);

  void _openCall(Map<String, dynamic> user) {
    startVoiceCallFromUi(context, user);
  }

  void _openVideoCall(Map<String, dynamic> user) {
    startVideoCallFromUi(context, user);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F7FC),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF2F7FC),
        title: Text(_showResult ? 'Your match' : 'Quick Match'),
        actions: [
          if (_showResult)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                onPressed: () => setState(() => _showResult = false),
                icon: const Icon(Icons.tune_rounded, size: 19),
                label: const Text('Filters'),
              ),
            ),
        ],
      ),
      body: _showResult ? _buildResult(context) : _buildPreferences(context),
    );
  }

  // ---------------------------------------------------------------------------
  // Page 12 — Quick Match preferences
  // ---------------------------------------------------------------------------

  Widget _buildPreferences(BuildContext context) {
    if (_loadingOptions) {
      return const Center(child: CircularProgressIndicator());
    }
    final options = _options ?? const <String, dynamic>{};
    final countries = (options['countries'] as List<dynamic>? ?? const []).cast<String>();
    final cities = (options['cities'] as List<dynamic>? ?? const []).cast<String>();
    final intents = (options['intents'] as List<dynamic>? ?? const []).cast<String>();
    final ranks = (options['ranks'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final genders = (options['genders'] as List<dynamic>? ?? const []).cast<String>();
    final genderOptions = genders.isNotEmpty ? genders : const ['Woman', 'Man', 'Non-binary'];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF2AA4E8), Color(0xFF1687C9)],
            ),
            boxShadow: const [BoxShadow(color: Color(0x332AA4E8), blurRadius: 20, offset: Offset(0, 10))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(color: PulseColors.yellow, shape: BoxShape.circle),
                child: const Icon(Icons.bolt_rounded, color: PulseColors.ink, size: 30),
              ),
              const SizedBox(height: 12),
              const Text(
                'Find someone\navailable now',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  height: 1.1,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Filter by gender, age, location and rank. Pulse picks a real matching profile you can '
                'say hi to, call or skip — you stay in control.',
                style: TextStyle(color: Colors.white70, height: 1.4, fontSize: 13),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _SectionLabel('Gender'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Any'),
              selected: _gender == null,
              onSelected: (_) => setState(() => _gender = null),
            ),
            ...genderOptions.map(
              (gender) => ChoiceChip(
                label: Text(gender),
                selected: _gender == gender,
                onSelected: (_) => setState(() => _gender = _gender == gender ? null : gender),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _SectionLabel('Age range: ${_ageRange.start.round()}–${_ageRange.end.round()}'),
        RangeSlider(
          values: _ageRange,
          min: 18,
          max: 90,
          divisions: 72,
          labels: RangeLabels('${_ageRange.start.round()}', '${_ageRange.end.round()}'),
          onChanged: (values) => setState(() => _ageRange = values),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _country,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Country',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.public_rounded),
          ),
          items: [
            const DropdownMenuItem(value: null, child: Text('Any country')),
            ...countries.map((code) => DropdownMenuItem(value: code, child: Text(code))),
          ],
          onChanged: (value) => setState(() => _country = value),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          initialValue: _city,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'City / location',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.location_on_outlined),
          ),
          items: [
            const DropdownMenuItem(value: null, child: Text('Any location')),
            ...cities.map((city) => DropdownMenuItem(value: city, child: Text(city))),
          ],
          onChanged: (value) => setState(() => _city = value),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          initialValue: _intent,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Relationship intentions',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.favorite_outline_rounded),
          ),
          items: [
            const DropdownMenuItem(value: null, child: Text('Any intention')),
            ...intents.map((intent) => DropdownMenuItem(value: intent, child: Text(intent))),
          ],
          onChanged: (value) => setState(() => _intent = value),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<int>(
          initialValue: _minRank,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Minimum user rank',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.verified_user_outlined),
          ),
          items: [
            const DropdownMenuItem(value: null, child: Text('Any rank')),
            ...ranks
                .where((tier) => ((tier['min'] as num?) ?? 0) > 0)
                .map(
                  (tier) => DropdownMenuItem<int>(
                    value: (tier['min'] as num).toInt(),
                    child: Text('${tier['name']} (${tier['min']}+)'),
                  ),
                ),
          ],
          onChanged: (value) => setState(() => _minRank = value),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Available now only', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
            'Only show people active in the last ${options['onlineWindowMinutes'] ?? 5} minutes',
          ),
          value: _onlineOnly,
          onChanged: (value) => setState(() => _onlineOnly = value),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _searching ? null : () => _findMatch(),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
            backgroundColor: PulseColors.yellow,
            foregroundColor: PulseColors.ink,
          ),
          icon: const Icon(Icons.bolt_rounded),
          label: const Text('Start Matching', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        ),
        const SizedBox(height: 8),
        const Text(
          'Matches are active Pulse members who fit your preferences. Rank reflects profile completeness and verification — it is not a popularity score.',
          style: TextStyle(color: Color(0xFF777C86), fontSize: 12.5, height: 1.35),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Page 13 — Matching result
  // ---------------------------------------------------------------------------

  Widget _buildResult(BuildContext context) {
    if (_searching) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Searching for an available match…', style: TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      );
    }

    final user = _current;
    if (user == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.person_search_rounded, size: 64, color: Color(0xFF969BA7)),
              const SizedBox(height: 14),
              const Text(
                'No more matches right now',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              Text(
                _message ?? 'Try widening your preferences to see more people.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF777C86), height: 1.4),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => setState(() => _showResult = false),
                icon: const Icon(Icons.tune_rounded),
                label: const Text('Adjust preferences'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _findMatch(resetSeen: true),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Start over'),
              ),
            ],
          ),
        ),
      );
    }

    final profile = user['profile'] as Map<String, dynamic>? ?? const {};
    final name = (profile['displayName'] as String?) ?? (user['username'] as String?) ?? 'User';
    final age = profile['age'];
    final interests = (profile['interests'] as List<dynamic>? ?? const []).cast<String>();
    final shared = (user['sharedInterests'] as List<dynamic>? ?? const []).cast<String>();
    final isOnline = user['isOnline'] == true;
    final rankTier = profile['rankTier'] as String?;
    final rank = profile['rank'] as int?;
    final score = user['matchScore'] as int? ?? 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        Card(
          clipBehavior: Clip.antiAlias,
          elevation: 3,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 330,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PersonPhoto(user: user),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [0.5, 1],
                          colors: [Colors.transparent, Colors.black87],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 12,
                      left: 12,
                      child: Row(
                        children: [
                          if (rankTier != null) RankBadge(tier: rankTier, rank: rank),
                          if (isOnline) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE3F7EC),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Text(
                                'Available now',
                                style: TextStyle(
                                  color: Color(0xFF1E8E55),
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 14,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            age != null ? '$name, $age' : name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '@${user['username'] ?? ''}',
                            style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if ((user['country'] as String?)?.isNotEmpty == true)
                          _DetailPill(icon: Icons.public_rounded, label: '${user['country']}'),
                        if ((profile['location'] as String?)?.isNotEmpty == true)
                          _DetailPill(
                            icon: Icons.location_on_outlined,
                            label: '${profile['location']}',
                          ),
                        if ((profile['relationshipIntent'] as String?)?.isNotEmpty == true)
                          _DetailPill(
                            icon: Icons.favorite_outline_rounded,
                            label: '${profile['relationshipIntent']}',
                          ),
                        if (score > 0)
                          _DetailPill(
                            icon: Icons.auto_awesome_rounded,
                            label: 'Match score $score%',
                          ),
                      ],
                    ),
                    if (interests.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      const Text('Interests', style: TextStyle(fontWeight: FontWeight.w900)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: interests.map((interest) {
                          final isShared = shared.contains(interest);
                          return Chip(
                            label: Text(isShared ? '$interest · shared' : interest),
                            backgroundColor: isShared ? const Color(0xFFDFF2FC) : null,
                            side: BorderSide(
                              color: isShared ? const Color(0xFF2AA4E8) : const Color(0xFFDDE0E6),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                    if ((profile['biography'] as String?)?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 14),
                      Text(
                        '${profile['biography']}',
                        style: const TextStyle(color: Color(0xFF4A4F5A), height: 1.4),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => _sayHi(user),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          icon: const Icon(Icons.waving_hand_rounded),
          label: Text('Say hi to $name', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _openChat(user),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Open chat', maxLines: 1, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _openCall(user),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.call_rounded, size: 18),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Voice call', maxLines: 1, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => _openVideoCall(user),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          icon: const Icon(Icons.videocam_rounded),
          label: const Text('Video call'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextButton.icon(
                onPressed: _searching ? null : () => _findMatch(),
                style: TextButton.styleFrom(minimumSize: const Size(0, 50)),
                icon: const Icon(Icons.person_remove_alt_1_rounded),
                label: const Text('Skip'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _searching ? null : () => _findMatch(),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                icon: const Icon(Icons.skip_next_rounded),
                label: const Text('Next user'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Center(
          child: Text(
            'Skip and Next both move on to another available profile.',
            style: TextStyle(color: Color(0xFF888D98), fontSize: 12),
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
    );
  }
}

class _DetailPill extends StatelessWidget {
  const _DetailPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F1F5),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: const Color(0xFF5F6570)),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
