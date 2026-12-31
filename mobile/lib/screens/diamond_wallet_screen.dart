import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/chat_socket.dart';
import '../api/pulse_api.dart';
import '../utils/economy_helpers.dart';
import '../widgets/diamond_transaction_tile.dart';
import 'diamond_transactions_screen.dart';
import 'kyc_screen.dart';
import 'withdraw_screen.dart';

const _pageBg = Color(0xFFF2F7FC);
const _cardBorder = Color(0xFFE2ECF6);
const _ink = Color(0xFF142133);
const _muted = Color(0xFF777C86);
const _sky = Color(0xFF2AA4E8);

Color _diamondStatusColor(String? status) {
  switch ((status ?? '').trim().toUpperCase()) {
    case 'PAID':
      return const Color(0xFF1F8A5B);
    case 'APPROVED':
      return const Color(0xFF2563EB);
    case 'PENDING':
      return const Color(0xFFB26A00);
    case 'REJECTED':
      return const Color(0xFFD93025);
    default:
      return _muted;
  }
}

/// Diamonds & earnings: real diamond balance, USD conversion, eligibility,
/// identity verification state, withdrawal requests and recent diamond ledger.
class DiamondWalletScreen extends StatefulWidget {
  const DiamondWalletScreen({super.key});

  @override
  State<DiamondWalletScreen> createState() => _DiamondWalletScreenState();
}

class _DiamondWalletScreenState extends State<DiamondWalletScreen> {
  bool _loading = true;
  bool _loadedOnce = false;
  String? _error;
  String? _actionError;
  String? _busyWithdrawalId;
  Map<String, dynamic>? _dashboard;
  ChatRealtime? _realtime;
  StreamSubscription<Map<String, dynamic>>? _diamondSub;
  StreamSubscription<Map<String, dynamic>>? _withdrawalSub;

  @override
  void initState() {
    super.initState();
    _load();
    _bindRealtime();
  }

  void _bindRealtime() {
    try {
      _realtime = context.read<ChatRealtime?>();
    } catch (_) {
      _realtime = null;
    }
    _diamondSub = _realtime?.diamondUpdates.listen((_) => _refreshSilently());
    _withdrawalSub = _realtime?.withdrawalUpdates.listen((_) => _refreshSilently());
  }

  void _refreshSilently() {
    if (!mounted) return;
    _load(silent: true);
  }

  @override
  void dispose() {
    _diamondSub?.cancel();
    _withdrawalSub?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && !_loadedOnce && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<PulseApi>().getDiamondDashboard();
      if (!mounted) return;
      setState(() {
        _dashboard = data;
        _error = null;
        _actionError = null;
        _loading = false;
        _loadedOnce = true;
      });
    } catch (e) {
      if (!mounted) return;
      final message = pulseErrorMessage(e, fallback: 'Could not load your diamond wallet.');
      if (silent && _dashboard != null) return;
      setState(() {
        _loading = false;
        if (_loadedOnce) {
          _actionError = message;
        } else {
          _error = message;
        }
      });
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) await _load(silent: true);
  }

  Future<void> _cancelWithdrawal(Map<String, dynamic> request) async {
    final id = stringOrNull(request['id']);
    if (id == null || _busyWithdrawalId != null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel withdrawal?'),
        content: Text(
          'Your ${formatDiamonds(intOf(request['diamonds']))} diamonds will be returned to your available balance.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Keep request')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Cancel request')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busyWithdrawalId = id;
      _actionError = null;
    });
    try {
      await context.read<PulseApi>().cancelWithdrawal(id);
      if (!mounted) return;
      setState(() => _busyWithdrawalId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Withdrawal cancelled. Diamonds returned.')),
      );
      await _load(silent: true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyWithdrawalId = null;
        _actionError = pulseErrorMessage(e, fallback: 'Could not cancel this withdrawal.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _pageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Diamonds & earnings', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: 'Diamond transactions',
            onPressed: () => _open(const DiamondTransactionsScreen()),
            icon: const Icon(Icons.receipt_long_outlined),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return _ErrorState(message: _error!, onRetry: _load);
    }
    final data = _dashboard ?? const <String, dynamic>{};
    final wallet = mapOf(data['wallet']);
    final conversion = mapOf(data['conversion']);
    final eligibility = mapOf(data['eligibility']);
    final rules = mapOf(data['rules']);
    final kyc = data['kyc'] is Map ? mapOf(data['kyc']) : null;
    final withdrawals = mapListOf(data['withdrawals']);
    final recent = mapListOf(data['recentTransactions']);

    final balance = intOf(wallet['balance']);
    final pending = intOf(wallet['pending']);
    final lifetimeEarned = intOf(wallet['lifetimeEarned']);
    final lifetimeWithdrawn = intOf(wallet['lifetimeWithdrawn']);
    final isWoman = boolOf(eligibility['isWoman']);
    final canWithdraw = boolOf(eligibility['canWithdraw']);
    final withdrawalsEnabled = boolOf(rules['withdrawalsEnabled'], fallback: true);
    final requireKyc = boolOf(rules['requireKyc'], fallback: true);
    final perUsd = intOf(conversion['diamondsPerUsd'], fallback: 1);
    final minDiamonds = intOf(conversion['minWithdrawalDiamonds'], fallback: 1);
    final feeBps = intOf(conversion['withdrawalFeeBps']);
    final balanceUsdCents = intOf(conversion['balanceUsdCents']);
    final kycStatus = kyc == null ? 'NONE' : (stringOrNull(kyc['status']) ?? 'PENDING');
    final kycOk = !requireKyc || kycStatus == 'VERIFIED';
    final enoughBalance = balance >= minDiamonds;

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          _BalanceCard(
            balance: balance,
            pending: pending,
            usdCents: balanceUsdCents,
            lifetimeEarned: lifetimeEarned,
            lifetimeWithdrawn: lifetimeWithdrawn,
          ),
          const SizedBox(height: 12),
          if (_actionError != null)
            _Notice(
              message: _actionError!,
              isError: true,
              onDismiss: () => setState(() => _actionError = null),
            ),
          if (!isWoman) ...[
            const _Notice(
              message:
                  'Diamonds are earned and cashed out by women accounts only. Men buy coins and spend them on chats, calls and gifts; women receive diamonds for those paid interactions.',
            ),
            const SizedBox(height: 12),
          ],
          if (isWoman) ...[
            if (!withdrawalsEnabled)
              const _Notice(
                message: 'Withdrawals are currently paused by Pulse. Your diamonds stay safe in your balance.',
                isError: true,
              ),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.account_balance_outlined, color: _sky, size: 20),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text('Cash out diamonds', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: _ink)),
                      ),
                      _StatusChip(
                        label: kycStatusLabel(kycStatus),
                        color: kycStatusColor(kycStatus),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${formatDiamonds(perUsd)} diamonds = \$1.00 \u2022 minimum withdrawal ${formatDiamonds(minDiamonds)} diamonds',
                    style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.4),
                  ),
                  if (feeBps > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Withdrawal fee: ${(feeBps / 100).toStringAsFixed(2)}% (deducted from the requested diamonds).',
                      style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.4),
                    ),
                  ],
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const ValueKey('diamond-withdraw-button'),
                    onPressed: canWithdraw
                        ? () => _open(WithdrawScreen(dashboard: data))
                        : null,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.payments_outlined, size: 19),
                    label: const Text('Request withdrawal', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                  if (canWithdraw && !enoughBalance) ...[
                    const SizedBox(height: 8),
                    Text(
                      'You need ${formatDiamonds(minDiamonds - balance)} more diamonds to reach the minimum withdrawal.',
                      style: const TextStyle(color: Color(0xFFB26A00), fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ],
                  if (canWithdraw && enoughBalance && !kycOk) ...[
                    const SizedBox(height: 8),
                    Text(
                      kycStatus == 'PENDING'
                          ? 'Identity verification is under review. You can request a withdrawal once it is approved.'
                          : 'Verify your identity before requesting a withdrawal.',
                      style: const TextStyle(color: Color(0xFFB26A00), fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ],
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    key: const ValueKey('diamond-kyc-button'),
                    onPressed: () => _open(KycScreen(kyc: kyc)),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: Icon(
                      kycStatus == 'VERIFIED' ? Icons.verified_user_outlined : Icons.badge_outlined,
                      size: 19,
                    ),
                    label: Text(
                      kycStatus == 'VERIFIED'
                          ? 'Identity verified'
                          : kycStatus == 'PENDING'
                              ? 'View identity review'
                              : kycStatus == 'REJECTED'
                                  ? 'Resubmit identity verification'
                                  : 'Verify identity (KYC)',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (kycStatus == 'REJECTED' && stringOrNull(kyc?['note']) != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Reviewer note: ${kyc!['note']}',
                      style: const TextStyle(color: Color(0xFFD93025), fontSize: 12.5),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          _RulesCard(rules: rules, conversion: conversion),
          const SizedBox(height: 16),
          if (isWoman && withdrawals.isNotEmpty) ...[
            const _SectionTitle('Withdrawal requests'),
            const SizedBox(height: 8),
            for (final request in withdrawals) ...[
              _WithdrawalTile(
                request: request,
                busy: _busyWithdrawalId == stringOrNull(request['id']),
                onCancel: stringOrNull(request['status']) == 'PENDING'
                    ? () => _cancelWithdrawal(request)
                    : null,
              ),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 6),
          ],
          Row(
            children: [
              const Expanded(child: _SectionTitle('Recent diamond activity')),
              TextButton(
                key: const ValueKey('diamond-see-all-transactions'),
                onPressed: () => _open(const DiamondTransactionsScreen()),
                child: const Text('See all'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (recent.isEmpty)
            const _EmptyState(
              icon: Icons.diamond_outlined,
              title: 'No diamond activity yet',
              message: 'Diamond earnings from paid chats, calls and gifts will appear here with their source.',
            )
          else
            for (final item in recent) ...[
              DiamondTransactionTile(item: item),
              const SizedBox(height: 10),
            ],
          const SizedBox(height: 4),
          const Text(
            'Rates, earning share, minimum withdrawal and fees are set by Pulse admins and shown live from your account. Diamond payouts are reviewed manually before they are sent.',
            style: TextStyle(color: _muted, fontSize: 11.5, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.balance,
    required this.pending,
    required this.usdCents,
    required this.lifetimeEarned,
    required this.lifetimeWithdrawn,
  });

  final int balance;
  final int pending;
  final int usdCents;
  final int lifetimeEarned;
  final int lifetimeWithdrawn;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1D9DD9), Color(0xFF5BC8F5)],
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x332AA4E8), blurRadius: 18, offset: Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.diamond_rounded, color: Color(0xFFFFE600)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Diamond balance',
                      style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${formatDiamonds(balance)} diamonds',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 28, height: 1.1),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '\u2248 ${formatUsdCents(usdCents)} available value${pending > 0 ? ' \u2022 ${formatDiamonds(pending)} pending payout' : ''}',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MiniStat(label: 'Lifetime earned', value: formatDiamonds(lifetimeEarned)),
              ),
              Container(width: 1, height: 30, color: Colors.white24),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: _MiniStat(label: 'Withdrawn', value: formatDiamonds(lifetimeWithdrawn)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
      ],
    );
  }
}

class _RulesCard extends StatelessWidget {
  const _RulesCard({required this.rules, required this.conversion});

  final Map<String, dynamic> rules;
  final Map<String, dynamic> conversion;

  @override
  Widget build(BuildContext context) {
    final chat = intOf(rules['chatRateCoins']);
    final voice = intOf(rules['voiceRateCoinsPerMinute']);
    final video = intOf(rules['videoRateCoinsPerMinute']);
    final earnPercent = rules['diamondEarnPercent'] is num
        ? (rules['diamondEarnPercent'] as num).toDouble()
        : intOf(rules['diamondEarnBps']) / 100;
    final methods = mapListOf(rules['payoutMethods']);
    final payoutNote = stringOrNull(rules['payoutNote']);
    final billingEnabled = boolOf(rules['billingEnabled'], fallback: true);
    final earnBps = intOf(rules['diamondEarnBps']);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 18, color: _sky),
              SizedBox(width: 8),
              Text('How Pulse coins and diamonds work', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: _ink)),
            ],
          ),
          const SizedBox(height: 10),
          if (!billingEnabled)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'Paid interaction billing is currently switched off by an admin.',
                style: TextStyle(color: Color(0xFFB26A00), fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
          _RuleRow(label: 'Chat message', value: '${formatDiamonds(chat)} coins'),
          _RuleRow(label: 'Voice call', value: '${formatDiamonds(voice)} coins / started minute'),
          _RuleRow(label: 'Video call', value: '${formatDiamonds(video)} coins / started minute'),
          _RuleRow(
            label: 'Woman earns from paid coins',
            value: earnBps == 0 ? 'Disabled' : '${earnPercent.toStringAsFixed(earnPercent == earnPercent.roundToDouble() ? 0 : 2)}%',
          ),
          const Divider(height: 20),
          const Text(
            'Only Man \u2192 Woman paid chats, calls and gifts are billed. Each started call minute and each sent message is charged once.',
            style: TextStyle(color: _muted, fontSize: 12, height: 1.4),
          ),
          if (methods.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text('Payout methods', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: _ink)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final method in methods)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF6FD),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      stringOrNull(method['label']) ?? stringOrNull(method['id']) ?? 'Payout',
                      style: const TextStyle(color: Color(0xFF1577B5), fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                  ),
              ],
            ),
          ],
          if (payoutNote != null) ...[
            const SizedBox(height: 8),
            Text(payoutNote, style: const TextStyle(color: _muted, fontSize: 12, height: 1.4)),
          ],
        ],
      ),
    );
  }
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: _muted, fontSize: 12.5))),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(color: _ink, fontSize: 12.5, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _WithdrawalTile extends StatelessWidget {
  const _WithdrawalTile({required this.request, required this.busy, this.onCancel});

  final Map<String, dynamic> request;
  final bool busy;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final status = stringOrNull(request['status']) ?? 'PENDING';
    final color = _diamondStatusColor(status);
    final adminNote = stringOrNull(request['adminNote']);
    final payoutRef = stringOrNull(request['payoutReference']);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${formatDiamonds(intOf(request['diamonds']))} diamonds \u2022 ${stringOrNull(request['payoutUsdLabel']) ?? formatUsdCents(intOf(request['payoutUsdCents']))}',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: _ink),
                ),
              ),
              const SizedBox(width: 6),
              _StatusChip(label: withdrawalStatusLabel(status), color: color),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            '${stringOrNull(request['methodLabel']) ?? stringOrNull(request['method']) ?? 'Payout'} \u2022 ${stringOrNull(request['accountNumber']) ?? ''}',
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
          if (stringOrNull(request['reference']) != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Ref ${request['reference']} \u2022 ${formatEconomyDate(request['submittedAt'] ?? request['createdAt'])}',
                style: const TextStyle(color: _muted, fontSize: 11.5),
              ),
            ),
          if (adminNote != null) ...[
            const SizedBox(height: 6),
            Text('Reviewer note: $adminNote', style: const TextStyle(color: _ink, fontSize: 12, height: 1.35)),
          ],
          if (payoutRef != null) ...[
            const SizedBox(height: 4),
            Text('Payout reference: $payoutRef', style: const TextStyle(color: Color(0xFF1F8A5B), fontSize: 12, fontWeight: FontWeight.w700)),
          ],
          if (onCancel != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: busy ? null : onCancel,
                icon: busy
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.close_rounded, size: 17),
                label: const Text('Cancel request'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: _ink));
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 11)),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message, this.isError = false, this.onDismiss});

  final String message;
  final bool isError;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final color = isError ? const Color(0xFFD93025) : const Color(0xFFB26A00);
    final bg = isError ? const Color(0xFFFDECEA) : const Color(0xFFFFF6E5);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(isError ? Icons.error_outline_rounded : Icons.info_outline_rounded, size: 19, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12.5, height: 1.35)),
          ),
          if (onDismiss != null)
            InkWell(
              onTap: onDismiss,
              child: Icon(Icons.close_rounded, size: 18, color: color),
            ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title, required this.message});

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        children: [
          Icon(icon, size: 32, color: _sky),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w900, color: _ink, fontSize: 14)),
          const SizedBox(height: 4),
          Text(message, textAlign: TextAlign.center, style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.4)),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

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
            const Icon(Icons.cloud_off_rounded, size: 42, color: _muted),
            const SizedBox(height: 10),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: _ink, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

