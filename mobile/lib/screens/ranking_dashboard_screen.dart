import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../utils/rankings_helpers.dart';
import '../widgets/rankings_widgets.dart';
import 'leaderboards_screen.dart';
import 'user_profile_screen.dart';
import 'user_ranking_screen.dart';

const _bg = Color(0xFFF2F7FC);
const _border = Color(0xFFE2ECF6);
const _muted = Color(0xFF777C86);

/// Page 46 — Ranking Dashboard: Top users, Popular users, Top gift receivers,
/// Most active users and VIP members.
class RankingDashboardScreen extends StatefulWidget {
  const RankingDashboardScreen({super.key});

  @override
  State<RankingDashboardScreen> createState() => _RankingDashboardScreenState();
}

class _RankingDashboardScreenState extends State<RankingDashboardScreen> {
  bool _loading = true;
  bool _loadedOnce = false;
  String? _error;

  Map<String, dynamic>? _mySummary;
  List<Map<String, dynamic>> _topUsers = const [];
  List<Map<String, dynamic>> _popularUsers = const [];
  List<Map<String, dynamic>> _topGiftReceivers = const [];
  List<Map<String, dynamic>> _mostActiveUsers = const [];
  List<Map<String, dynamic>> _vipMembers = const [];
  int _vipCount = 0;

  @override
  void initState() {
    super.initState();
    _load(initial: true);
  }

  Future<void> _load({bool initial = false}) async {
    if (!initial && !_loadedOnce && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<PulseApi>().getRankingDashboard(limit: 5);
      if (!mounted) return;
      setState(() {
        _mySummary = rankAsMap(data['mySummary']);
        _topUsers = rankAsMapList(data['topUsers']);
        _popularUsers = rankAsMapList(data['popularUsers']);
        _topGiftReceivers = rankAsMapList(data['topGiftReceivers']);
        _mostActiveUsers = rankAsMapList(data['mostActiveUsers']);
        _vipMembers = rankAsMapList(data['vipMembers']);
        _vipCount = rankAsInt(data['vipCount']);
        _error = null;
        _loading = false;
        _loadedOnce = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = pulseErrorMessage(e, fallback: 'Could not load the ranking dashboard.');
      });
    }
  }

  void _open(Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  void _openProfile(Map<String, dynamic> entry) {
    final username = entry['username'] as String? ?? '';
    if (username.isEmpty) return;
    _open(UserProfileScreen(username: username));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Rankings', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: 'My ranking',
            onPressed: () => _open(const UserRankingScreen()),
            icon: const Icon(Icons.military_tech_outlined),
          ),
          IconButton(
            tooltip: 'Leaderboards',
            onPressed: () => _open(const LeaderboardsScreen()),
            icon: const Icon(Icons.leaderboard_outlined),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && !_loadedOnce) {
      return RankErrorState(message: _error!, onRetry: _load);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
        children: [
          if (_mySummary != null) _buildMySummaryCard(_mySummary!),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _open(const UserRankingScreen()),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  icon: const Icon(Icons.military_tech_outlined, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('My ranking', maxLines: 1, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _open(const LeaderboardsScreen()),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  icon: const Icon(Icons.leaderboard_outlined, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Leaderboards', maxLines: 1, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildSection(
            title: 'Top users',
            icon: Icons.emoji_events_rounded,
            color: const Color(0xFFD99700),
            category: 'top',
            items: _topUsers,
            emptyMessage: 'No ranked users yet.',
          ),
          _buildSection(
            title: 'Popular users',
            icon: Icons.favorite_rounded,
            color: const Color(0xFFE0245E),
            category: 'popular',
            items: _popularUsers,
            emptyMessage: 'No popular users yet.',
          ),
          _buildSection(
            title: 'Top gift receivers',
            icon: Icons.redeem_rounded,
            color: const Color(0xFF0E9594),
            category: 'gifters',
            items: _topGiftReceivers,
            emptyMessage: 'No gifts received yet.',
          ),
          _buildSection(
            title: 'Most active users',
            icon: Icons.bolt_rounded,
            color: const Color(0xFF2563EB),
            category: 'active',
            items: _mostActiveUsers,
            emptyMessage: 'No recent activity yet.',
          ),
          _buildSection(
            title: _vipCount > 0 ? 'VIP members ($_vipCount)' : 'VIP members',
            icon: Icons.workspace_premium_rounded,
            color: const Color(0xFFB37400),
            category: 'vip',
            items: _vipMembers,
            emptyMessage: 'No active VIP members yet.',
          ),
        ],
      ),
    );
  }

  Widget _buildMySummaryCard(Map<String, dynamic> summary) {
    final pos = rankAsInt(summary['position']);
    final total = rankAsInt(summary['totalUsers']);
    final tier = summary['tier'] as String? ?? 'Newcomer';
    final xp = rankAsInt(summary['xp']);
    final level = rankAsInt(summary['level']);
    final badges = rankAsInt(summary['badgesUnlocked']);
    final badgesTotal = rankAsInt(summary['badgesTotal']);

    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => _open(const UserRankingScreen()),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1577B5), Color(0xFF38B6F1)],
          ),
          boxShadow: const [
            BoxShadow(color: Color(0x2E2B2358), blurRadius: 16, offset: Offset(0, 6)),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(18),
              ),
              alignment: Alignment.center,
              child: Text(
                '#$pos',
                style: const TextStyle(
                  color: Color(0xFFFFD166),
                  fontWeight: FontWeight.w900,
                  fontSize: 22,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Your global rank · $tier',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${rankFormatNumber(xp)} XP · Level $level · #$pos of $total',
                    style: const TextStyle(color: Colors.white70, fontSize: 12.6, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$badges / $badgesTotal achievement badges unlocked',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.white70),
          ],
        ),
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required IconData icon,
    required Color color,
    required String category,
    required List<Map<String, dynamic>> items,
    required String emptyMessage,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
                ),
              ),
              TextButton(
                onPressed: () => _open(LeaderboardsScreen(initialCategory: category)),
                child: const Text('See all'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(emptyMessage, style: const TextStyle(color: _muted, fontSize: 13)),
            )
          else
            for (final entry in items)
              LeaderboardRowTile(
                entry: entry,
                compact: true,
                onTap: () => _openProfile(entry),
              ),
        ],
      ),
    );
  }
}
