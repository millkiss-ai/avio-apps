import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/pulse_api.dart';
import '../../utils/economy_helpers.dart';
import 'admin_audit_screen.dart';
import 'admin_kyc_screen.dart';
import 'admin_packages_screen.dart';
import 'admin_payouts_screen.dart';
import 'admin_reports_screen.dart';
import 'admin_settings_screen.dart';
import 'admin_support_screen.dart';
import 'admin_transactions_screen.dart';
import 'admin_users_screen.dart';

const adminPageBg = Color(0xFFF2F7FC);
const adminCardBorder = Color(0xFFE2ECF6);
const adminInk = Color(0xFF142133);
const adminMuted = Color(0xFF777C86);
const adminSky = Color(0xFF2AA4E8);
const adminYellow = Color(0xFFFFE600);

/// Tab indices used by the overview quick links. Keep the first six tabs in
/// their original order so deep links and tests stay stable.
const adminTabOverview = 0;
const adminTabSettings = 1;
const adminTabPackages = 2;
const adminTabPayouts = 3;
const adminTabKyc = 4;
const adminTabUsers = 5;
const adminTabReports = 6;
const adminTabSupport = 7;
const adminTabTransactions = 8;
const adminTabAudit = 9;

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
    _tabs = TabController(length: 10, vsync: this);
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
            Tab(text: 'Reports'),
            Tab(text: 'Support'),
            Tab(text: 'Transactions'),
            Tab(text: 'Audit'),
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
          const AdminReportsTab(),
          const AdminSupportTab(),
          const AdminTransactionsTab(),
          const AdminAuditTab(),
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

  Future<void> _openBroadcast() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _BroadcastDialog(),
    );
    if (result == null || !mounted) return;
    final sent = intOf(result['sent']);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Announcement sent to $sent active user${sent == 1 ? '' : 's'}.')),
    );
    await _load();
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
    final moderation = mapOf(stats['moderation']);
    final hasModerationStats = stats['moderation'] != null;
    final settings = mapOf(data['settings']);
    final rates = mapOf(settings['settings']);
    final pendingWithdrawals = mapListOf(data['pendingWithdrawals']);
    final pendingKyc = mapListOf(data['pendingKyc']);
    final audit = mapListOf(data['recentAudit']);
    final pendingWithdrawalsTotal = intOf(data['pendingWithdrawalsTotal']);
    final pendingKycTotal = intOf(data['pendingKycTotal']);
    final analytics = mapOf(data['analytics']);
    final buckets = mapListOf(analytics['buckets']);
    final analyticsTotals = mapOf(analytics['totals']);
    final hasOpenReports = data.containsKey('openReports');
    final hasOpenTickets = data.containsKey('openSupportTickets');
    final openReports = mapListOf(data['openReports']);
    final openTickets = mapListOf(data['openSupportTickets']);
    final openReportsTotal = intOf(data['openReportsTotal'], fallback: openReports.length);
    final openTicketsTotal = intOf(data['openSupportTicketsTotal'], fallback: openTickets.length);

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
      if (hasModerationStats) ...[
        _StatData('Open reports', '${intOf(moderation['openReports'])}', 'moderation queue'),
        _StatData(
          'Open support tickets',
          '${intOf(moderation['openSupportTickets'])}',
          'suspended ${intOf(moderation['suspendedUsers'])} \u2022 banned ${intOf(moderation['bannedUsers'])}',
        ),
      ],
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
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _QuickAction(
                key: const ValueKey('admin-quick-reports'),
                icon: Icons.flag_outlined,
                label: 'Reports',
                onTap: () => widget.onOpenTab(adminTabReports),
              ),
              _QuickAction(
                key: const ValueKey('admin-quick-support'),
                icon: Icons.support_agent_rounded,
                label: 'Support',
                onTap: () => widget.onOpenTab(adminTabSupport),
              ),
              _QuickAction(
                key: const ValueKey('admin-quick-transactions'),
                icon: Icons.receipt_long_rounded,
                label: 'Transactions',
                onTap: () => widget.onOpenTab(adminTabTransactions),
              ),
              _QuickAction(
                key: const ValueKey('admin-quick-audit'),
                icon: Icons.history_rounded,
                label: 'Audit log',
                onTap: () => widget.onOpenTab(adminTabAudit),
              ),
              _QuickAction(
                key: const ValueKey('admin-quick-broadcast'),
                icon: Icons.campaign_rounded,
                label: 'Announcement',
                onTap: _openBroadcast,
              ),
            ],
          ),
          const SizedBox(height: 12),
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
          if (buckets.isNotEmpty) ...[
            const SizedBox(height: 16),
            _AnalyticsCard(buckets: buckets, totals: analyticsTotals, days: intOf(analytics['days'], fallback: buckets.length)),
          ],
          if (hasOpenReports) ...[
            const SizedBox(height: 16),
            _SectionHeader(
              title: 'Open reports ($openReportsTotal)',
              actionLabel: 'Moderate',
              onAction: () => widget.onOpenTab(adminTabReports),
            ),
            const SizedBox(height: 6),
            if (openReports.isEmpty)
              const _EmptyCard(text: 'No open reports — the moderation queue is clear.')
            else
              for (final item in openReports.take(3)) ...[
                _MiniReport(item: item),
                const SizedBox(height: 8),
              ],
          ],
          if (hasOpenTickets) ...[
            const SizedBox(height: 8),
            _SectionHeader(
              title: 'Open support tickets ($openTicketsTotal)',
              actionLabel: 'Open inbox',
              onAction: () => widget.onOpenTab(adminTabSupport),
            ),
            const SizedBox(height: 6),
            if (openTickets.isEmpty)
              const _EmptyCard(text: 'No support tickets are waiting.')
            else
              for (final item in openTickets.take(3)) ...[
                _MiniTicket(item: item),
                const SizedBox(height: 8),
              ],
          ],
          const SizedBox(height: 18),
          _SectionHeader(
            title: 'Pending withdrawals ($pendingWithdrawalsTotal)',
            actionLabel: 'Review payouts',
            onAction: () => widget.onOpenTab(adminTabPayouts),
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
            onAction: () => widget.onOpenTab(adminTabKyc),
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
          _SectionHeader(
            title: 'Recent admin activity',
            actionLabel: 'View audit log',
            onAction: () => widget.onOpenTab(adminTabAudit),
          ),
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

class _QuickAction extends StatelessWidget {
  const _QuickAction({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
      style: OutlinedButton.styleFrom(
        foregroundColor: adminInk,
        backgroundColor: Colors.white,
        side: const BorderSide(color: adminCardBorder),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

class _AnalyticsCard extends StatelessWidget {
  const _AnalyticsCard({required this.buckets, required this.totals, required this.days});

  final List<Map<String, dynamic>> buckets;
  final Map<String, dynamic> totals;
  final int days;

  @override
  Widget build(BuildContext context) {
    final maxRevenue = buckets.fold<int>(
      0,
      (max, bucket) => intOf(bucket['revenueCents']) > max ? intOf(bucket['revenueCents']) : max,
    );
    final maxSpend = buckets.fold<int>(
      0,
      (max, bucket) => intOf(bucket['coinsSpent']) > max ? intOf(bucket['coinsSpent']) : max,
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: adminCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Last $days days', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: adminInk)),
              ),
              Text(
                'rev ${formatUsdCents(intOf(totals['revenueCents']))} \u2022 spend ${formatDiamonds(intOf(totals['coinsSpent']))}',
                style: const TextStyle(color: adminMuted, fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (maxRevenue > 0) ...[
            const Text('Daily paid coin revenue (USD cents)', style: TextStyle(color: adminMuted, fontSize: 10.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            _BarStrip(buckets: buckets, valueOf: (b) => intOf(b['revenueCents']), maxValue: maxRevenue, color: adminSky),
            const SizedBox(height: 10),
          ],
          if (maxSpend > 0) ...[
            const Text('Daily coins spent on chats, calls & gifts', style: TextStyle(color: adminMuted, fontSize: 10.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            _BarStrip(buckets: buckets, valueOf: (b) => intOf(b['coinsSpent']), maxValue: maxSpend, color: const Color(0xFFD99700)),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _MiniMetric(label: 'Purchases', value: '${intOf(totals['purchases'])}'),
              _MiniMetric(label: 'Diamonds earned', value: formatDiamonds(intOf(totals['diamondsEarned']))),
              _MiniMetric(label: 'New users', value: '${intOf(totals['newUsers'])}'),
              _MiniMetric(label: 'New women', value: '${intOf(totals['newWomen'])}'),
              _MiniMetric(label: 'Payouts', value: formatUsdCents(intOf(totals['payoutsCents']))),
              _MiniMetric(label: 'Reports filed', value: '${intOf(totals['reports'])}'),
            ],
          ),
        ],
      ),
    );
  }
}

class _BarStrip extends StatelessWidget {
  const _BarStrip({required this.buckets, required this.valueOf, required this.maxValue, required this.color});

  final List<Map<String, dynamic>> buckets;
  final int Function(Map<String, dynamic>) valueOf;
  final int maxValue;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (buckets.isEmpty) return const SizedBox.shrink();
    final safeMax = maxValue < 1 ? 1 : maxValue;
    return SizedBox(
      height: 46,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final bucket in buckets)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                child: Tooltip(
                  message: '${stringOrNull(bucket['date']) ?? ''}: ${valueOf(bucket)}',
                  child: Container(
                    height: 4 + (42 * valueOf(bucket) / safeMax).clamp(0, 42),
                    decoration: BoxDecoration(
                      color: valueOf(bucket) > 0 ? color : adminCardBorder,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(color: adminMuted, fontSize: 10, fontWeight: FontWeight.w700)),
        Text(value, style: const TextStyle(color: adminInk, fontSize: 12.5, fontWeight: FontWeight.w900)),
      ],
    );
  }
}

class _BroadcastDialog extends StatefulWidget {
  const _BroadcastDialog();

  @override
  State<_BroadcastDialog> createState() => _BroadcastDialogState();
}

class _BroadcastDialogState extends State<_BroadcastDialog> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  String _audience = 'ALL';
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final title = _title.text.trim();
    if (title.length < 2) {
      setState(() => _error = 'Title must be at least 2 characters.');
      return;
    }
    if (title.length > 120) {
      setState(() => _error = 'Title cannot be longer than 120 characters.');
      return;
    }
    if (_body.text.trim().length > 500) {
      setState(() => _error = 'Message cannot be longer than 500 characters.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final result = await context.read<PulseApi>().adminBroadcastNotification(
            title: title,
            body: _body.text.trim(),
            audience: _audience,
          );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = pulseErrorMessage(e, fallback: 'Could not send the announcement.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Send announcement'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sends an in-app SYSTEM notification to active users. Delivery is real: only active accounts in the selected audience receive it.',
              style: TextStyle(fontSize: 12.5, color: adminMuted, height: 1.35),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('admin-broadcast-title'),
              controller: _title,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Title',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('admin-broadcast-body'),
              controller: _body,
              maxLength: 500,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Message (optional)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            const Text('Audience', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: adminInk)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final entry in const {'ALL': 'Everyone', 'WOMEN': 'Women', 'MEN': 'Men'}.entries)
                  ChoiceChip(
                    key: ValueKey('admin-broadcast-audience-${entry.key}'),
                    label: Text(entry.value),
                    selected: _audience == entry.key,
                    onSelected: _sending ? null : (_) => setState(() => _audience = entry.key),
                  ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: Color(0xFFD93025), fontSize: 12, fontWeight: FontWeight.w700)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('admin-broadcast-send'),
          onPressed: _sending ? null : _send,
          child: Text(_sending ? 'Sending…' : 'Send announcement'),
        ),
      ],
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

class _MiniReport extends StatelessWidget {
  const _MiniReport({required this.item});

  final Map<String, dynamic> item;

  String _label(String? raw) {
    final value = (raw ?? '').trim();
    if (value.isEmpty) return 'Report';
    final words = value.replaceAll('_', ' ').toLowerCase();
    return words[0].toUpperCase() + words.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final reported = mapOf(item['reportedUser']);
    final reporter = mapOf(item['reporter']);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: adminCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_label(stringOrNull(item['reason']))} \u2022 reported @${stringOrNull(reported['username']) ?? 'user'}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: adminInk),
          ),
          const SizedBox(height: 2),
          Text(
            'By @${stringOrNull(reporter['username']) ?? 'unknown'} \u2022 ${formatEconomyDate(item['createdAt'])}'
            '${stringOrNull(item['details']) != null ? ' \u2022 ${item['details']}' : ''}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: adminMuted, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

class _MiniTicket extends StatelessWidget {
  const _MiniTicket({required this.item});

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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            stringOrNull(item['subject']) ?? 'Support ticket',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: adminInk),
          ),
          const SizedBox(height: 2),
          Text(
            '@${stringOrNull(user['username']) ?? 'user'} \u2022 ${formatEconomyDate(item['createdAt'])}',
            style: const TextStyle(color: adminMuted, fontSize: 11.5),
          ),
        ],
      ),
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
