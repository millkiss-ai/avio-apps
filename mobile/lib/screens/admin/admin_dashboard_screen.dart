import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/pulse_api.dart';
import '../../utils/economy_helpers.dart';
import 'admin_kyc_screen.dart';
import 'admin_packages_screen.dart';
import 'admin_payouts_screen.dart';
import 'admin_settings_screen.dart';
import 'admin_users_screen.dart';

const adminPageBg = Color(0xFFF2F7FC);
const adminCardBorder = Color(0xFFE2ECF6);
const adminInk = Color(0xFF142133);
const adminMuted = Color(0xFF777C86);
const adminSky = Color(0xFF2AA4E8);
const adminYellow = Color(0xFFFFE600);

/// Admin dashboard for the Pulse coin/diamond economy. Every tab talks to
/// `/api/admin/*`; the server enforces the ADMIN role from the database.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 6, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: adminPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Economy admin', style: TextStyle(fontWeight: FontWeight.w900)),
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: adminInk,
          unselectedLabelColor: adminMuted,
          indicatorColor: adminSky,
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
          tabs: const [
            Tab(text: 'Overview'),
            Tab(text: 'Settings'),
            Tab(text: 'Packages'),
            Tab(text: 'Payouts'),
            Tab(text: 'KYC'),
            Tab(text: 'Users'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _OverviewTab(onOpenTab: (index) => _tabs.animateTo(index)),
          const AdminSettingsTab(),
          const AdminPackagesTab(),
          const AdminPayoutsTab(),
          const AdminKycTab(),
          const AdminUsersTab(),
        ],
      ),
    );
  }
}

class _OverviewTab extends StatefulWidget {
  const _OverviewTab({required this.onOpenTab});

  final ValueChanged<int> onOpenTab;

  @override
  State<_OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends State<_OverviewTab> {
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
      final data = await context.read<PulseApi>().adminOverview();
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = pulseErrorMessage(e, fallback: 'Could not load the economy overview.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return _AdminError(message: _error!, onRetry: _load);
    }
    final data = _data ?? const <String, dynamic>{};
    final stats = mapOf(data['stats']);
    final users = mapOf(stats['users']);
    final coins = mapOf(stats['coins']);
    final diamonds = mapOf(stats['diamonds']);
    final revenue = mapOf(stats['revenue']);
    final withdrawals = mapOf(stats['withdrawals']);
    final pendingW = mapOf(withdrawals['PENDING']);
    final kycStats = mapOf(stats['kyc']);
    final settings = mapOf(data['settings']);
    final rates = mapOf(settings['settings']);
    final pendingWithdrawals = mapListOf(data['pendingWithdrawals']);
    final pendingKyc = mapListOf(data['pendingKyc']);
    final audit = mapListOf(data['recentAudit']);
    final pendingWithdrawalsTotal = intOf(data['pendingWithdrawalsTotal']);
    final pendingKycTotal = intOf(data['pendingKycTotal']);

    final tiles = <_StatData>[
      _StatData('Users', '${intOf(users['total'])}', '${intOf(users['women'])} women'),
      _StatData('Coins in wallets', formatDiamonds(intOf(coins['circulating'])), 'spent: ${formatDiamonds(intOf(coins['spentOnChatCallsGifts']))}'),
      _StatData('Diamonds in wallets', formatDiamonds(intOf(diamonds['circulating'])), 'pending: ${formatDiamonds(intOf(diamonds['pending']))}'),
      _StatData('Diamonds earned', formatDiamonds(intOf(diamonds['lifetimeEarned'])), 'withdrawn: ${formatDiamonds(intOf(diamonds['lifetimeWithdrawn']))}'),
      _StatData('Paid coin revenue', formatUsdCents(intOf(revenue['paidCoinRevenueCents'])), '${intOf(revenue['paidCoinPurchases'])} purchases'),
      _StatData('Pending payouts', '${intOf(pendingW['count'])}', '${formatDiamonds(intOf(pendingW['diamonds']))} diamonds \u2022 ${formatUsdCents(intOf(pendingW['payoutUsdCents']))}'),
      _StatData('Pending KYC', '${intOf(kycStats['pending'])}', 'identity reviews waiting'),
      _StatData(
        'Live rates',
        '${formatDiamonds(intOf(rates['chatRateCoins']))} / ${formatDiamonds(intOf(rates['voiceRateCoinsPerMinute']))} / ${formatDiamonds(intOf(rates['videoRateCoinsPerMinute']))}',
        'chat / voice / video coins \u2022 ${(intOf(rates['diamondEarnBps']) / 100).toStringAsFixed(2)}% earn share',
      ),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Economy overview', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: adminInk)),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = (constraints.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final tile in tiles)
                    SizedBox(width: width, child: _StatTile(data: tile)),
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          _SectionHeader(
            title: 'Pending withdrawals ($pendingWithdrawalsTotal)',
            actionLabel: 'Review payouts',
            onAction: () => widget.onOpenTab(3),
          ),
          const SizedBox(height: 6),
          if (pendingWithdrawals.isEmpty)
            const _EmptyCard(text: 'No withdrawal requests are waiting for review.')
          else
            for (final item in pendingWithdrawals.take(3)) ...[
              _MiniWithdrawal(item: item),
              const SizedBox(height: 8),
            ],
          const SizedBox(height: 12),
          _SectionHeader(
            title: 'Pending KYC ($pendingKycTotal)',
            actionLabel: 'Review KYC',
            onAction: () => widget.onOpenTab(4),
          ),
          const SizedBox(height: 6),
          if (pendingKyc.isEmpty)
            const _EmptyCard(text: 'No identity verifications are waiting for review.')
          else
            for (final item in pendingKyc.take(3)) ...[
              _MiniKyc(item: item),
              const SizedBox(height: 8),
            ],
          const SizedBox(height: 12),
          const Text('Recent admin activity', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: adminInk)),
          const SizedBox(height: 8),
          if (audit.isEmpty)
            const _EmptyCard(text: 'No admin actions recorded yet.')
          else
            for (final entry in audit.take(8)) ...[
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: adminCardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${stringOrNull(entry['action']) ?? 'ACTION'} \u2022 ${stringOrNull(mapOf(entry['admin'])['username']) ?? 'admin'}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: adminInk),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${stringOrNull(entry['targetType']) ?? ''} ${stringOrNull(entry['targetId']) ?? ''} \u2022 ${formatEconomyDate(entry['createdAt'])}',
                      style: const TextStyle(color: adminMuted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }
}

class _StatData {
  _StatData(this.label, this.value, this.caption);
  final String label;
  final String value;
  final String caption;
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.data});

  final _StatData data;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: adminCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(data.label, style: const TextStyle(color: adminMuted, fontSize: 11.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(data.value, style: const TextStyle(color: adminInk, fontWeight: FontWeight.w900, fontSize: 19)),
          ),
          const SizedBox(height: 3),
          Text(data.caption, style: const TextStyle(color: adminMuted, fontSize: 10.5, height: 1.3)),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.actionLabel, required this.onAction});

  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: adminInk))),
        TextButton(onPressed: onAction, child: Text(actionLabel, style: const TextStyle(fontWeight: FontWeight.w800))),
      ],
    );
  }
}

class _MiniWithdrawal extends StatelessWidget {
  const _MiniWithdrawal({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final user = mapOf(item['user']);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: adminCardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${stringOrNull(item['reference']) ?? 'Withdrawal'} \u2022 ${formatDiamonds(intOf(item['diamonds']))} diamonds',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: adminInk),
                ),
                const SizedBox(height: 2),
                Text(
                  '${stringOrNull(user['username']) ?? 'user'} \u2022 ${stringOrNull(item['payoutUsdLabel']) ?? formatUsdCents(intOf(item['payoutUsdCents']))} \u2022 ${stringOrNull(item['methodLabel']) ?? stringOrNull(item['method']) ?? ''}',
                  style: const TextStyle(color: adminMuted, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniKyc extends StatelessWidget {
  const _MiniKyc({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final user = mapOf(item['user']);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: adminCardBorder),
      ),
      child: Text(
        '${stringOrNull(item['legalName']) ?? 'Applicant'} \u2022 ${stringOrNull(user['username']) ?? 'user'} \u2022 ${kycIdTypeLabel(stringOrNull(item['idType']))}',
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: adminInk),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: adminCardBorder),
      ),
      child: Text(text, style: const TextStyle(color: adminMuted, fontSize: 12.5)),
    );
  }
}

class _AdminError extends StatelessWidget {
  const _AdminError({required this.message, required this.onRetry});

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
            const Icon(Icons.cloud_off_rounded, size: 40, color: adminMuted),
            const SizedBox(height: 10),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: adminInk, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}
