import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../utils/rankings_helpers.dart';
import '../widgets/person_widgets.dart';
import '../widgets/rankings_widgets.dart';
import '../widgets/vip_widgets.dart';

const _bg = Color(0xFFF6F7FB);
const _border = Color(0xFFE6E8EF);
const _muted = Color(0xFF777C86);

/// Page 47 — User Ranking: Current rank, Experience points, Ranking history,
/// Achievement badges and Next rank requirements.
class UserRankingScreen extends StatefulWidget {
  const UserRankingScreen({super.key, this.username});

  /// When null, loads the signed-in user's ranking (`/rankings/me`).
  final String? username;

  @override
  State<UserRankingScreen> createState() => _UserRankingScreenState();
}

class _UserRankingScreenState extends State<UserRankingScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _data;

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
    try {
      final api = context.read<PulseApi>();
      final result = widget.username == null || widget.username!.trim().isEmpty
          ? await api.getMyRanking()
          : await api.getUserRanking(widget.username!.trim());
      if (!mounted) return;
      setState(() {
        _data = result;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = pulseErrorMessage(e, fallback: 'Could not load ranking details.');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.username == null ? 'My ranking' : '@${widget.username} ranking';
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null || _data == null) {
      return RankErrorState(message: _error ?? 'Ranking unavailable.', onRetry: _load);
    }

    final data = _data!;
    final user = rankAsMap(data['user']) ?? const {};
    final currentRank = rankAsMap(data['currentRank']) ?? const {};
    final experience = rankAsMap(data['experience']) ?? const {};
    final nextRank = rankAsMap(data['nextRank']) ?? const {};
    final badges = rankAsMapList(data['badges']);
    final badgesSummary = rankAsMap(data['badgesSummary']) ?? const {};
    final history = rankAsMapList(data['history']);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
        children: [
          _buildCurrentRankCard(user, currentRank),
          const SizedBox(height: 14),
          _buildExperienceCard(experience),
          const SizedBox(height: 14),
          _buildNextRankCard(nextRank),
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Achievement badges',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
                ),
              ),
              Text(
                '${rankAsInt(badgesSummary['unlocked'])} / ${rankAsInt(badgesSummary['total'])} unlocked',
                style: const TextStyle(color: _muted, fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (badges.isEmpty)
            const RankEmptyState(
              icon: Icons.emoji_events_outlined,
              title: 'No badges yet',
              message: 'Complete your profile and participate on Pulse to unlock badges.',
            )
          else
            for (final badge in badges) AchievementBadgeCard(badge: badge),
          const SizedBox(height: 12),
          const Text(
            'Ranking history',
            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 10),
          if (history.isEmpty)
            const RankEmptyState(
              icon: Icons.history_rounded,
              title: 'No ranking history yet',
              message: 'Daily ranking snapshots are recorded as you check your ranking and grow on Pulse.',
            )
          else
            for (final item in history) RankingHistoryTile(item: item),
        ],
      ),
    );
  }

  Widget _buildCurrentRankCard(Map<String, dynamic> user, Map<String, dynamic> currentRank) {
    final globalPos = rankAsInt(currentRank['globalPosition']);
    final totalUsers = rankAsInt(currentRank['totalUsers']);
    final countryPos = currentRank['countryPosition'] is num
        ? (currentRank['countryPosition'] as num).toInt()
        : null;
    final countryTotal = rankAsInt(currentRank['countryTotal']);
    final profileRank = rankAsInt(currentRank['profileRank']);
    final tier = currentRank['tier'] as String? ?? 'Newcomer';
    final vipPlanId = user['vipPlanId'] as String?;
    final vipBadge = user['vipBadge'] as String?;
    final countryName = (user['countryName'] as String?) ?? (user['country'] as String?);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2B2358), Color(0xFF5448D8)],
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x2E2B2358), blurRadius: 16, offset: Offset(0, 6)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PersonAvatar(
                avatarUrl: user['avatarUrl'] as String?,
                displayName: user['displayName'] as String?,
                radius: 26,
                showOnlineDot: false,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user['displayName'] as String? ?? user['username'] as String? ?? 'User',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        RankBadge(tier: tier, rank: profileRank, compact: true),
                        if (vipPlanId != null)
                          VipBadgePill(planId: vipPlanId, label: vipBadge, compact: true),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _RankStat(
                  label: 'Current rank',
                  value: '#$globalPos',
                  caption: 'of $totalUsers users',
                ),
              ),
              Expanded(
                child: _RankStat(
                  label: countryName ?? 'Country rank',
                  value: countryPos != null ? '#$countryPos' : '—',
                  caption: countryPos != null ? 'of $countryTotal' : 'Set country',
                ),
              ),
              Expanded(
                child: _RankStat(
                  label: 'Profile score',
                  value: '$profileRank/100',
                  caption: tier,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildExperienceCard(Map<String, dynamic> experience) {
    final xp = rankAsInt(experience['xp']);
    final level = rankAsInt(experience['level']);
    final xpInLevel = rankAsInt(experience['xpInLevel']);
    final xpForNext = rankAsInt(experience['xpForNextLevel']).clamp(1, 1 << 30);
    final breakdown = rankAsMapList(experience['breakdown']);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome_rounded, color: Color(0xFF6C63FF), size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Experience points',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
              ),
              Text(
                'Level $level',
                style: const TextStyle(color: Color(0xFF6C63FF), fontWeight: FontWeight.w900),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${rankFormatNumber(xp)} XP',
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: (xpInLevel / xpForNext).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: const Color(0xFFECEEF3),
              color: const Color(0xFF6C63FF),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '$xpInLevel / $xpForNext XP to Level ${level + 1}',
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
          if (breakdown.isNotEmpty) ...[
            const Divider(height: 22, color: _border),
            for (final item in breakdown)
              if (rankAsInt(item['xp']) > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          item['label'] as String? ?? '',
                          style: const TextStyle(fontSize: 13, color: Color(0xFF3A3F4B)),
                        ),
                      ),
                      Text(
                        '+${rankFormatNumber(rankAsInt(item['xp']))} XP',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
          ],
        ],
      ),
    );
  }

  Widget _buildNextRankCard(Map<String, dynamic> nextRank) {
    final isMax = nextRank['isMaxTier'] == true;
    final nextTier = nextRank['nextTier'] as String?;
    final pointsNeeded = rankAsInt(nextRank['pointsNeeded']);
    final progressPercent = rankAsInt(nextRank['progressPercent']).clamp(0, 100);
    final steps = rankAsMapList(nextRank['steps']);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.trending_up_rounded, color: Color(0xFF1E8E55), size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Next rank requirements',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            isMax
                ? 'You have reached the highest tier (Diamond)!'
                : '$pointsNeeded more profile points needed to reach $nextTier.',
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progressPercent / 100.0,
              minHeight: 7,
              backgroundColor: const Color(0xFFECEEF3),
              color: const Color(0xFF1E8E55),
            ),
          ),
          const SizedBox(height: 12),
          for (final step in steps)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Icon(
                    step['completed'] == true
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 19,
                    color: step['completed'] == true
                        ? const Color(0xFF1E8E55)
                        : const Color(0xFF9CA3AF),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      step['label'] as String? ?? '',
                      style: TextStyle(
                        fontSize: 13,
                        color: step['completed'] == true ? _muted : const Color(0xFF1F2937),
                        decoration:
                            step['completed'] == true ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  ),
                  Text(
                    '+${rankAsInt(step['points'])}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: step['completed'] == true ? _muted : const Color(0xFF1E8E55),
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

class _RankStat extends StatelessWidget {
  const _RankStat({required this.label, required this.value, required this.caption});

  final String label;
  final String value;
  final String caption;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
          ),
          Text(
            caption,
            style: const TextStyle(color: Colors.white54, fontSize: 10.2),
          ),
        ],
      ),
    );
  }
}
