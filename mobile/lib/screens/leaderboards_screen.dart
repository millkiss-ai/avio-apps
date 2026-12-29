import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../utils/rankings_helpers.dart';
import '../widgets/country_picker_sheet.dart';
import '../widgets/rankings_widgets.dart';
import 'user_profile_screen.dart';

const _bg = Color(0xFFF6F7FB);
const _border = Color(0xFFE6E8EF);
const _muted = Color(0xFF777C86);

/// Page 48 — Leaderboards: Daily, Weekly, Monthly, Global and Country rankings
/// with category filter chips, country picker, pinned personal position and
/// paged results.
class LeaderboardsScreen extends StatefulWidget {
  const LeaderboardsScreen({
    super.key,
    this.initialPeriod = 'global',
    this.initialCategory = 'top',
  });

  final String initialPeriod;
  final String initialCategory;

  @override
  State<LeaderboardsScreen> createState() => _LeaderboardsScreenState();
}

class _LeaderboardsScreenState extends State<LeaderboardsScreen> {
  static const _periods = ['daily', 'weekly', 'monthly', 'global', 'country'];
  static const _categories = ['top', 'popular', 'gifters', 'active', 'vip'];

  late String _period;
  late String _category;
  String? _countryCode;
  String? _countryName;

  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  List<Map<String, dynamic>> _items = const [];
  Map<String, dynamic>? _myEntry;
  int _total = 0;
  bool _hasMore = false;

  @override
  void initState() {
    super.initState();
    _period = widget.initialPeriod;
    _category = widget.initialCategory;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<PulseApi>().getLeaderboard(
            period: _period,
            category: _category,
            country: _period == 'country' ? _countryCode : null,
            take: 30,
          );
      if (!mounted) return;
      setState(() {
        _items = rankAsMapList(data['items']);
        _myEntry = rankAsMap(data['myEntry']);
        _total = rankAsInt(data['total']);
        _hasMore = data['hasMore'] == true;
        if (_period == 'country') {
          _countryCode = data['country'] as String? ?? _countryCode;
          _countryName = data['countryName'] as String? ?? _countryName;
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = pulseErrorMessage(e, fallback: 'Could not load leaderboard.');
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final data = await context.read<PulseApi>().getLeaderboard(
            period: _period,
            category: _category,
            country: _period == 'country' ? _countryCode : null,
            take: 30,
            skip: _items.length,
          );
      if (!mounted) return;
      setState(() {
        _items = [..._items, ...rankAsMapList(data['items'])];
        _total = rankAsInt(data['total']);
        _hasMore = data['hasMore'] == true;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(pulseErrorMessage(e, fallback: 'Could not load more rankings.'))),
      );
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _pickCountry() async {
    final chosen = await showCountryPicker(
      context,
      selectedCode: _countryCode,
      title: 'Leaderboard country',
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _countryCode = chosen.code;
      _countryName = chosen.name;
    });
    await _load();
  }

  void _openProfile(Map<String, dynamic> entry) {
    final username = entry['username'] as String? ?? '';
    if (username.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => UserProfileScreen(username: username)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Leaderboards', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: Column(
        children: [
          _buildFilters(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final p in _periods) ...[
                  ChoiceChip(
                    label: Text(rankPeriodLabel(p)),
                    selected: _period == p,
                    onSelected: (_) {
                      if (_period == p) return;
                      setState(() => _period = p);
                      _load();
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final c in _categories) ...[
                  FilterChip(
                    label: Text(rankCategoryLabel(c)),
                    selected: _category == c,
                    onSelected: (_) {
                      if (_category == c) return;
                      setState(() => _category = c);
                      _load();
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          if (_period == 'country') ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _pickCountry,
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                minimumSize: const Size.fromHeight(42),
                side: const BorderSide(color: _border),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.public_rounded, size: 18),
              label: Text(
                _countryName != null && _countryName!.isNotEmpty
                    ? 'Country: $_countryName'
                    : (_countryCode != null ? 'Country: $_countryCode' : 'Select country'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return RankErrorState(message: _error!, onRetry: _load);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          if (_myEntry != null) ...[
            const Text(
              'Your position',
              style: TextStyle(color: _muted, fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            LeaderboardRowTile(entry: _myEntry!, onTap: () => _openProfile(_myEntry!)),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: Text(
                  '${rankPeriodLabel(_period)} · ${rankCategoryLabel(_category)}',
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
                ),
              ),
              Text(
                '$_total ranked',
                style: const TextStyle(color: _muted, fontSize: 12.2, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_items.isEmpty)
            const RankEmptyState(
              icon: Icons.leaderboard_outlined,
              title: 'No rankings for this selection yet',
              message: 'Try switching period, category or country to view more members.',
            )
          else ...[
            for (final entry in _items)
              LeaderboardRowTile(entry: entry, onTap: () => _openProfile(entry)),
            if (_hasMore)
              TextButton.icon(
                onPressed: _loadingMore ? null : _loadMore,
                icon: _loadingMore
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.expand_more_rounded),
                label: const Text('Load more'),
              ),
          ],
        ],
      ),
    );
  }
}
