import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pulse/api/pulse_api.dart';
import 'package:pulse/screens/leaderboards_screen.dart';
import 'package:pulse/screens/ranking_dashboard_screen.dart';
import 'package:pulse/screens/user_ranking_screen.dart';

class _FakeRankingsApi extends PulseApi {
  _FakeRankingsApi() : super();

  Map<String, dynamic> _entry(String username, int pos, int value, String label,
          {String? vipPlanId, bool isMe = false}) =>
      {
        'position': pos,
        'userId': 'u_$username',
        'username': username,
        'displayName': username.toUpperCase(),
        'country': 'US',
        'countryName': 'United States',
        'isVerified': pos == 1,
        'isOnline': true,
        'isMe': isMe,
        'vipPlanId': vipPlanId,
        'vipBadge': vipPlanId != null ? '$vipPlanId VIP' : null,
        'tier': 'Gold',
        'profileRank': 80,
        'metricValue': value,
        'metricLabel': label,
      };

  @override
  Future<Map<String, dynamic>> getRankingDashboard({int limit = 5}) async => {
        'totalUsers': 2,
        'vipCount': 1,
        'mySummary': {
          'position': 1,
          'totalUsers': 2,
          'tier': 'Diamond',
          'profileRank': 95,
          'xp': 1850,
          'level': 8,
          'badgesUnlocked': 6,
          'badgesTotal': 12,
        },
        'topUsers': [_entry('nova', 1, 1850, 'XP', vipPlanId: 'GOLD', isMe: true)],
        'popularUsers': [_entry('nova', 1, 42, 'followers', isMe: true)],
        'topGiftReceivers': [_entry('nova', 1, 500, 'coins received', isMe: true)],
        'mostActiveUsers': [_entry('kai', 1, 35, 'activity pts')],
        'vipMembers': [_entry('nova', 1, 1850, 'Gold VIP', vipPlanId: 'GOLD', isMe: true)],
      };

  @override
  Future<Map<String, dynamic>> getMyRanking() async => {
        'user': {
          'id': 'u1',
          'username': 'nova',
          'displayName': 'Nova Lee',
          'country': 'US',
          'countryName': 'United States',
          'vipPlanId': 'GOLD',
          'vipBadge': 'Gold VIP',
        },
        'currentRank': {
          'globalPosition': 1,
          'totalUsers': 50,
          'countryPosition': 1,
          'countryTotal': 12,
          'profileRank': 85,
          'tier': 'Platinum',
        },
        'experience': {
          'xp': 1850,
          'level': 8,
          'xpInLevel': 100,
          'xpForNextLevel': 250,
          'breakdown': [
            {'key': 'profile', 'label': 'Profile completeness', 'count': 85, 'xp': 850},
          ],
        },
        'nextRank': {
          'currentTier': 'Platinum',
          'currentRank': 85,
          'nextTier': 'Diamond',
          'nextTierMin': 95,
          'pointsNeeded': 10,
          'progressPercent': 50,
          'isMaxTier': false,
          'steps': [
            {'key': 'bio', 'label': 'Write a biography (40+ characters)', 'points': 10, 'completed': false},
          ],
        },
        'badges': [
          {
            'id': 'vip_member',
            'title': 'VIP Member',
            'description': 'Active VIP membership',
            'icon': 'workspace_premium',
            'colorHex': '#B37400',
            'unlocked': true,
            'progress': 1,
            'target': 1,
          },
        ],
        'badgesSummary': {'unlocked': 1, 'total': 1},
        'history': [
          {
            'id': 'snap_1',
            'rankPosition': 1,
            'profileRank': 85,
            'tier': 'Platinum',
            'xp': 1850,
            'recordedAt': '2026-12-28T10:00:00.000Z',
          },
        ],
      };

  @override
  Future<Map<String, dynamic>> getLeaderboard({
    String period = 'global',
    String category = 'top',
    String? country,
    int take = 30,
    int skip = 0,
  }) async =>
      {
        'period': period,
        'category': category,
        'country': country ?? (period == 'country' ? 'US' : null),
        'countryName': period == 'country' ? 'United States' : null,
        'total': 1,
        'hasMore': false,
        'myEntry': _entry('nova', 1, 1850, 'XP', isMe: true),
        'items': [_entry('nova', 1, 1850, 'XP', vipPlanId: 'GOLD', isMe: true)],
      };
}

Widget _wrap(PulseApi api, Widget home) {
  return ChangeNotifierProvider<PulseApi>.value(
    value: api,
    child: MaterialApp(home: home),
  );
}

void main() {
  testWidgets('Page 46 Ranking Dashboard shows all 5 ranking sections', (tester) async {
    await tester.pumpWidget(_wrap(_FakeRankingsApi(), const RankingDashboardScreen()));
    await tester.pumpAndSettle();

    final scrollable = find.byType(Scrollable).first;
    for (final heading in [
      'Top users',
      'Popular users',
      'Top gift receivers',
      'Most active users',
      'VIP members (1)',
    ]) {
      await tester.scrollUntilVisible(find.text(heading), 220, scrollable: scrollable);
      expect(find.text(heading), findsOneWidget);
    }
  });

  testWidgets('Page 47 User Ranking shows rank, XP, next rank, badges and history', (tester) async {
    await tester.pumpWidget(_wrap(_FakeRankingsApi(), const UserRankingScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Current rank'), findsOneWidget);
    expect(find.text('Experience points'), findsOneWidget);
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Next rank requirements'), 220, scrollable: scrollable);
    expect(find.text('Next rank requirements'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Achievement badges'), 220, scrollable: scrollable);
    expect(find.text('Achievement badges'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Ranking history'), 220, scrollable: scrollable);
    expect(find.text('Ranking history'), findsOneWidget);
  });

  testWidgets('Page 48 Leaderboards shows daily/weekly/monthly/global/country filters',
      (tester) async {
    await tester.pumpWidget(_wrap(_FakeRankingsApi(), const LeaderboardsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Daily'), findsOneWidget);
    expect(find.text('Weekly'), findsOneWidget);
    expect(find.text('Monthly'), findsOneWidget);
    expect(find.text('Global'), findsOneWidget);
    expect(find.text('Country'), findsOneWidget);
    expect(find.text('Your position'), findsOneWidget);
  });
}
