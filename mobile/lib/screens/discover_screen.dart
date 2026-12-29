import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../theme/pulse_theme.dart';
import '../utils/quick_actions.dart';
import '../widgets/person_widgets.dart';
import 'chat_thread_screen.dart';
import 'live_rooms_screen.dart';
import 'quick_match_screen.dart';
import 'ranking_dashboard_screen.dart';
import 'user_profile_screen.dart';
import 'user_search_screen.dart';

/// Page 11 — dedicated discovery interface.
/// Scopes: Recommended, Global, Nearby, Popular, New members.
/// Entry points to Quick Match (Page 12) and Search users (Page 14).
class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  static const _scopes = <(String, String, IconData)>[
    ('recommended', 'Recommend', Icons.auto_awesome_rounded),
    ('nearby', 'Nearby', Icons.near_me_rounded),
    ('new', 'New', Icons.fiber_new_rounded),
    ('popular', 'Popular', Icons.local_fire_department_rounded),
    ('global', 'Global', Icons.public_rounded),
  ];

  final _search = TextEditingController();
  Map<String, dynamic>? _options;
  String _scope = 'recommended';
  Future<Map<String, dynamic>>? _future;

  // Discovery filters
  String? _gender;
  RangeValues _ageRange = const RangeValues(18, 90);
  String? _country;
  String? _city;
  int? _minRank;
  bool _onlineOnly = false;
  final Set<String> _interests = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_options == null) _loadOptions();
    _future ??= _fetch();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    try {
      final options = await context.read<PulseApi>().getDiscoveryOptions();
      if (mounted) setState(() => _options = options);
    } catch (_) {
      // Filters fall back to safe defaults if options cannot load.
    }
  }

  Future<Map<String, dynamic>> _fetch() {
    return context.read<PulseApi>().discoveryPeople(
          scope: _scope,
          search: _search.text.trim().isEmpty ? null : _search.text.trim(),
          gender: _gender,
          ageMin: _ageRange.start.round() == 18 ? null : _ageRange.start.round(),
          ageMax: _ageRange.end.round() == 90 ? null : _ageRange.end.round(),
          country: _country,
          city: _city,
          minRank: _minRank,
          interests: _interests.isEmpty ? null : _interests.toList(),
          onlineOnly: _onlineOnly,
          take: 100,
        );
  }

  Future<void> _refresh() async {
    final future = _fetch();
    setState(() => _future = future);
    await future.catchError((_) => <String, dynamic>{});
  }

  void _reload() {
    setState(() => _future = _fetch());
  }

  int get _activeFilterCount {
    var count = 0;
    if (_gender != null) count++;
    if (_ageRange.start.round() != 18 || _ageRange.end.round() != 90) count++;
    if (_country != null) count++;
    if (_city != null) count++;
    if (_minRank != null) count++;
    if (_onlineOnly) count++;
    count += _interests.length;
    return count;
  }

  List<String> get _activeFilterLabels {
    final labels = <String>[];
    if (_gender != null) labels.add(_gender!);
    if (_ageRange.start.round() != 18 || _ageRange.end.round() != 90) {
      labels.add('${_ageRange.start.round()}–${_ageRange.end.round()} yrs');
    }
    if (_country != null) labels.add(_country!);
    if (_city != null) labels.add(_city!);
    if (_minRank != null) labels.add('${_rankName(_minRank!)} rank+');
    if (_onlineOnly) labels.add('Online now');
    labels.addAll(_interests);
    return labels;
  }

  String _rankName(int min) {
    const names = {40: 'Bronze', 60: 'Silver', 75: 'Gold', 85: 'Platinum', 95: 'Diamond'};
    return names[min] ?? 'Any';
  }

  void _resetFilters() {
    _gender = null;
    _ageRange = const RangeValues(18, 90);
    _country = null;
    _city = null;
    _minRank = null;
    _onlineOnly = false;
    _interests.clear();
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

  void _openProfile(Map<String, dynamic> user) {
    final username = user['username'] as String?;
    if (username == null || username.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => UserProfileScreen(username: username)),
    );
  }

  void _openQuickMatch() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const QuickMatchScreen()),
    );
  }

  void _openUserSearch() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const UserSearchScreen()),
    );
  }

  void _openLiveRooms() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const LiveRoomsScreen()),
    );
  }

  void _openRankings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const RankingDashboardScreen()),
    );
  }

  Future<void> _sayHi(Map<String, dynamic> user) => sayHiToUser(context, user);

  @override
  Widget build(BuildContext context) {
    final filterCount = _activeFilterCount;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Find your people',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                    color: PulseColors.ink,
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('discover-search-users'),
                tooltip: 'Search users',
                onPressed: _openUserSearch,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: PulseColors.skyDeep,
                  side: const BorderSide(color: PulseColors.border),
                ),
                icon: const Icon(Icons.person_search_rounded),
              ),
              const SizedBox(width: 6),
              IconButton(
                key: const ValueKey('discover-rankings'),
                tooltip: 'Rankings & leaderboards',
                onPressed: _openRankings,
                style: IconButton.styleFrom(
                  backgroundColor: PulseColors.yellow,
                  foregroundColor: PulseColors.ink,
                ),
                icon: const Icon(Icons.emoji_events_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _reload(),
            decoration: InputDecoration(
              hintText: 'Search people by name or username',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Discovery filters',
                    onPressed: _openFilters,
                    icon: Badge(
                      isLabelVisible: filterCount > 0,
                      backgroundColor: PulseColors.pink,
                      label: Text('$filterCount'),
                      child: const Icon(Icons.tune_rounded),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Search',
                    onPressed: _reload,
                    icon: const Icon(Icons.arrow_forward_rounded),
                  ),
                ],
              ),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _QuickTile(
                  key: const ValueKey('quick-tile-voice-chat'),
                  title: 'Voice\nChat',
                  icon: Icons.mic_rounded,
                  color: const Color(0xFFFF8A3D),
                  onTap: _openLiveRooms,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickTile(
                  key: const ValueKey('quick-tile-quick-match'),
                  title: 'Quick\nMatch',
                  icon: Icons.favorite_rounded,
                  color: const Color(0xFFFF5C93),
                  onTap: _openQuickMatch,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickTile(
                  key: const ValueKey('quick-tile-tasks'),
                  title: 'Tasks\nCenter',
                  icon: Icons.emoji_events_rounded,
                  color: const Color(0xFF23C99A),
                  onTap: _openRankings,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _scopes.length,
              separatorBuilder: (_, __) => const SizedBox(width: 13),
              itemBuilder: (context, index) {
                final (value, label, icon) = _scopes[index];
                return _ScopeTab(
                  label: label,
                  icon: icon,
                  selected: _scope == value,
                  onTap: () {
                    if (_scope == value) return;
                    setState(() {
                      _scope = value;
                      _future = _fetch();
                    });
                  },
                );
              },
            ),
          ),
          if (filterCount > 0) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _activeFilterLabels
                        .map(
                          (label) => Chip(
                            label: Text(label, style: const TextStyle(fontSize: 12)),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        )
                        .toList(),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _resetFilters();
                      _future = _fetch();
                    });
                  },
                  child: const Text('Clear'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          FutureBuilder<Map<String, dynamic>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.only(top: 80),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return Padding(
                  padding: const EdgeInsets.only(top: 70),
                  child: Column(
                    children: [
                      const Icon(Icons.cloud_off_rounded, size: 54, color: Color(0xFF969BA7)),
                      const SizedBox(height: 12),
                      const Text('Could not load people'),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _reload,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Try again'),
                      ),
                    ],
                  ),
                );
              }
              final data = snapshot.data ?? const <String, dynamic>{};
              final items = (data['items'] as List<dynamic>? ?? const [])
                  .map((item) => Map<String, dynamic>.from(item as Map))
                  .toList();
              final total = data['total'] as int? ?? items.length;
              if (items.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.only(top: 70),
                  child: Column(
                    children: [
                      const Icon(Icons.travel_explore_rounded, size: 54, color: Color(0xFF969BA7)),
                      const SizedBox(height: 12),
                      const Text(
                        'No people found',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        filterCount > 0
                            ? 'Try clearing a filter or switching the tab.'
                            : 'Check back soon or try another tab.',
                        style: const TextStyle(color: Color(0xFF777C86)),
                      ),
                    ],
                  ),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Showing ${items.length} of $total people',
                      style: const TextStyle(color: Color(0xFF777C86), fontSize: 12.5),
                    ),
                  ),
                  ...items.map(
                    (user) => PersonResultTile(
                      user: user,
                      onTap: () => showPersonSheet(
                        context,
                        user,
                        onMessage: () => _openChat(user),
                        onViewProfile: () => _openProfile(user),
                      ),
                      onMessage: () => _openChat(user),
                      onSayHi: () => _sayHi(user),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  void _openFilters() {
    final options = _options ?? const <String, dynamic>{};
    final genders = (options['genders'] as List<dynamic>? ?? const []).cast<String>();
    final genderOptions = genders.isNotEmpty ? genders : const ['Woman', 'Man', 'Non-binary'];
    final countries = (options['countries'] as List<dynamic>? ?? const []).cast<String>();
    final cities = (options['cities'] as List<dynamic>? ?? const []).cast<String>();
    final interestOptions = (options['interests'] as List<dynamic>? ?? const []).cast<String>();
    final ranks = (options['ranks'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          void update(VoidCallback change) {
            setSheetState(change);
          }

          final sheetFilterCount = _activeFilterCount;

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.85,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            builder: (sheetContext, scrollController) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 12, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Discovery filters',
                          style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => update(_resetFilters),
                        child: const Text('Reset'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
                    children: [
                      const Text('Gender', style: TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('Any'),
                            selected: _gender == null,
                            onSelected: (_) => update(() => _gender = null),
                          ),
                          ...genderOptions.map(
                            (gender) => ChoiceChip(
                              label: Text(gender),
                              selected: _gender == gender,
                              onSelected: (_) => update(
                                () => _gender = _gender == gender ? null : gender,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Age range: ${_ageRange.start.round()}–${_ageRange.end.round()}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      RangeSlider(
                        values: _ageRange,
                        min: 18,
                        max: 90,
                        divisions: 72,
                        labels: RangeLabels(
                          '${_ageRange.start.round()}',
                          '${_ageRange.end.round()}',
                        ),
                        onChanged: (values) => update(() => _ageRange = values),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: _country,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Country',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          const DropdownMenuItem(value: null, child: Text('Any country')),
                          ...countries.map(
                            (code) => DropdownMenuItem(value: code, child: Text(code)),
                          ),
                        ],
                        onChanged: (value) => update(() => _country = value),
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        initialValue: _city,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'City',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          const DropdownMenuItem(value: null, child: Text('Any city')),
                          ...cities.map(
                            (city) => DropdownMenuItem(value: city, child: Text(city)),
                          ),
                        ],
                        onChanged: (value) => update(() => _city = value),
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<int>(
                        initialValue: _minRank,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Minimum user rank',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          const DropdownMenuItem(value: null, child: Text('Any rank')),
                          if (ranks.isNotEmpty)
                            ...ranks
                                .where((tier) => ((tier['min'] as num?) ?? 0) > 0)
                                .map(
                                  (tier) => DropdownMenuItem<int>(
                                    value: (tier['min'] as num).toInt(),
                                    child: Text('${tier['name']} (${tier['min']}+)'),
                                  ),
                                )
                          else
                            ...const [40, 60, 75, 85, 95].map(
                              (min) => DropdownMenuItem<int>(
                                value: min,
                                child: Text('${_rankName(min)} ($min+)'),
                              ),
                            ),
                        ],
                        onChanged: (value) => update(() => _minRank = value),
                      ),
                      const SizedBox(height: 6),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Available now only',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: const Text('People active in the last few minutes'),
                        value: _onlineOnly,
                        onChanged: (value) => update(() => _onlineOnly = value),
                      ),
                      const SizedBox(height: 10),
                      const Text('Interests', style: TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      if (interestOptions.isEmpty)
                        const Text(
                          'Interests will appear once profiles are loaded.',
                          style: TextStyle(color: Color(0xFF777C86)),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: interestOptions.map((interest) {
                            final selected = _interests.contains(interest);
                            return FilterChip(
                              label: Text(interest),
                              selected: selected,
                              onSelected: (value) => update(() {
                                if (value) {
                                  _interests.add(interest);
                                } else {
                                  _interests.remove(interest);
                                }
                              }),
                            );
                          }).toList(),
                        ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: FilledButton(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _reload();
                      },
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      child: Text(
                        sheetFilterCount > 0 ? 'Apply filters ($sheetFilterCount)' : 'Apply filters',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// SOYO-style colourful square quick tile (Voice Chat / Quick Match /
/// Tasks Center). Every tile opens a real, backed feature.
class _QuickTile extends StatelessWidget {
  const _QuickTile({
    super.key,
    required this.title,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      shadowColor: color.withValues(alpha: 0.5),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.25),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 14.5,
                        height: 1.1,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 16),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Underlined tab that mirrors SOYO's Recommend / Nearby / New header.
class _ScopeTab extends StatelessWidget {
  const _ScopeTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: selected ? PulseColors.sky : PulseColors.muted),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: selected ? 15 : 13.5,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
                    color: selected ? PulseColors.ink : PulseColors.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 4,
              width: selected ? 30 : 0,
              decoration: BoxDecoration(
                color: PulseColors.sky,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
