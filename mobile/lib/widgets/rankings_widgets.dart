import 'package:flutter/material.dart';

import '../utils/rankings_helpers.dart';
import 'person_widgets.dart';
import 'vip_widgets.dart';

const _border = Color(0xFFE6E8EF);
const _muted = Color(0xFF777C86);

/// Reusable leaderboard / ranking row used on Pages 46 and 48.
class LeaderboardRowTile extends StatelessWidget {
  const LeaderboardRowTile({
    super.key,
    required this.entry,
    this.onTap,
    this.compact = false,
  });

  final Map<String, dynamic> entry;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final position = rankAsInt(entry['position']);
    final displayName = (entry['displayName'] as String?)?.trim() ??
        (entry['username'] as String? ?? 'User');
    final username = entry['username'] as String? ?? '';
    final isVerified = entry['isVerified'] == true;
    final isMe = entry['isMe'] == true;
    final vipPlanId = entry['vipPlanId'] as String?;
    final vipBadge = entry['vipBadge'] as String?;
    final tier = entry['tier'] as String?;
    final countryName = (entry['countryName'] as String?) ?? (entry['country'] as String?);
    final metricValue = rankAsInt(entry['metricValue']);
    final metricLabel = entry['metricLabel'] as String? ?? 'XP';
    final medalColor = rankMedalColor(position);
    final isTopThree = position >= 1 && position <= 3;

    return Container(
      margin: EdgeInsets.only(bottom: compact ? 6 : 9),
      decoration: BoxDecoration(
        color: isMe ? const Color(0xFFF3F1FF) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isMe
              ? const Color(0xFF6C63FF)
              : isTopThree
                  ? medalColor.withValues(alpha: 0.45)
                  : _border,
          width: isMe ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12, vertical: compact ? 8 : 10),
          child: Row(
            children: [
              SizedBox(
                width: 34,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isTopThree)
                      Icon(Icons.emoji_events_rounded, size: 20, color: medalColor)
                    else
                      const SizedBox(height: 2),
                    Text(
                      '#$position',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: isTopThree ? 12 : 14,
                        color: isTopThree ? medalColor : _muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              PersonAvatar(
                avatarUrl: entry['avatarUrl'] as String?,
                displayName: displayName,
                user: {'isOnline': entry['isOnline'] == true},
                radius: compact ? 20 : 23,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                          ),
                        ),
                        if (isVerified) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.verified_rounded, size: 15, color: Color(0xFF3A78B8)),
                        ],
                        if (isMe) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xFF6C63FF),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'You',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          [
                            if (username.isNotEmpty) '@$username',
                            if (countryName != null && countryName.isNotEmpty) countryName,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: _muted, fontSize: 11.8),
                        ),
                        if (vipPlanId != null)
                          VipBadgePill(planId: vipPlanId, label: vipBadge, compact: true)
                        else if (!compact && tier != null)
                          RankBadge(tier: tier, compact: true),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    rankFormatNumber(metricValue),
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                  Text(
                    metricLabel,
                    style: const TextStyle(color: _muted, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Achievement badge card for Page 47 (User Ranking).
class AchievementBadgeCard extends StatelessWidget {
  const AchievementBadgeCard({super.key, required this.badge});

  final Map<String, dynamic> badge;

  @override
  Widget build(BuildContext context) {
    final title = badge['title'] as String? ?? 'Badge';
    final description = badge['description'] as String? ?? '';
    final unlocked = badge['unlocked'] == true;
    final progress = rankAsInt(badge['progress']);
    final target = rankAsInt(badge['target']).clamp(1, 1 << 30);
    final ratio = (progress / target).clamp(0.0, 1.0);
    final color = unlocked
        ? rankHexColor(badge['colorHex'] as String?)
        : const Color(0xFF9CA3AF);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: unlocked ? color.withValues(alpha: 0.45) : _border,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withValues(alpha: unlocked ? 0.14 : 0.1),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(rankAchievementIcon(badge['icon'] as String?), color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: unlocked
                            ? const Color(0xFFE3F7EC)
                            : const Color(0xFFF1F2F6),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        unlocked ? 'Unlocked' : '$progress / $target',
                        style: TextStyle(
                          color: unlocked
                              ? const Color(0xFF1E8E55)
                              : const Color(0xFF6B7280),
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: const TextStyle(color: _muted, fontSize: 12.2, height: 1.3),
                ),
                if (!unlocked) ...[
                  const SizedBox(height: 7),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 5,
                      backgroundColor: const Color(0xFFECEEF3),
                      color: const Color(0xFF6C63FF),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Ranking history snapshot row for Page 47.
class RankingHistoryTile extends StatelessWidget {
  const RankingHistoryTile({super.key, required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final pos = rankAsInt(item['rankPosition']);
    final profileRank = rankAsInt(item['profileRank']);
    final tier = item['tier'] as String? ?? 'Newcomer';
    final xp = rankAsInt(item['xp']);
    final date = rankFormatDate(item['recordedAt']);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFF0EEFF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '#$pos',
              style: const TextStyle(
                color: Color(0xFF4B43A8),
                fontWeight: FontWeight.w900,
                fontSize: 13.5,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(date, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                const SizedBox(height: 2),
                Text(
                  '$tier · Rank $profileRank/100',
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            ),
          ),
          Text(
            '${rankFormatNumber(xp)} XP',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
          ),
        ],
      ),
    );
  }
}

class RankErrorState extends StatelessWidget {
  const RankErrorState({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 46, color: Color(0xFF9A90CF)),
            const SizedBox(height: 12),
            const Text('Could not load rankings', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: _muted)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class RankEmptyState extends StatelessWidget {
  const RankEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          Icon(icon, size: 30, color: const Color(0xFF9A90CF)),
          const SizedBox(height: 6),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
          const SizedBox(height: 3),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted, fontSize: 12.2, height: 1.35),
          ),
        ],
      ),
    );
  }
}
