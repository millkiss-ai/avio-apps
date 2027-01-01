import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/pulse_api.dart';
import '../../utils/economy_helpers.dart';
import '../../utils/wallet_helpers.dart';
import 'admin_dashboard_screen.dart';

/// Opens the admin user management sheet. Resolves to `true` when a balance,
/// status or role change was saved so the caller can refresh its list.
Future<bool?> showAdminUserSheet(BuildContext context, String userId) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: adminPageBg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => _AdminUserSheet(userId: userId),
  );
}

class _AdminUserSheet extends StatefulWidget {
  const _AdminUserSheet({required this.userId});

  final String userId;

  @override
  State<_AdminUserSheet> createState() => _AdminUserSheetState();
}

class _AdminUserSheetState extends State<_AdminUserSheet> {
  bool _loading = true;
  bool _changed = false;
  String? _error;
  Map<String, dynamic>? _detail;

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
      final data = await context.read<PulseApi>().adminUserDetail(widget.userId);
      if (!mounted) return;
      setState(() {
        _detail = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = pulseErrorMessage(e, fallback: 'Could not load this user.');
      });
    }
  }

  Future<void> _adjust(String currency) async {
    final user = mapOf(_detail?['user']);
    final balance = currency == 'COINS' ? intOf(user['coinBalance']) : intOf(user['diamondBalance']);
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _AdjustDialog(
        userId: widget.userId,
        username: stringOrNull(user['username']) ?? 'user',
        currency: currency,
        currentBalance: balance,
      ),
    );
    if (result == null || !mounted) return;
    final adjustment = mapOf(result['adjustment']);
    final updated = mapOf(result['user']);
    _changed = true;
    final before = intOf(adjustment['balanceBefore']);
    final after = intOf(adjustment['balanceAfter']);
    final unit = currency == 'COINS' ? 'coins' : 'diamonds';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$unit adjusted for @${stringOrNull(user['username']) ?? 'user'}: ${formatDiamonds(before)} \u2192 ${formatDiamonds(after)}.')),
    );
    // Reflect new balances immediately, then reload the full detail.
    final current = Map<String, dynamic>.from(_detail?['user'] as Map? ?? {});
    if (currency == 'COINS') {
      current['coinBalance'] = intOf(updated['coinBalance'], fallback: after);
    } else {
      current['diamondBalance'] = intOf(updated['diamondBalance'], fallback: after);
      current['diamondPending'] = intOf(updated['diamondPending'], fallback: intOf(current['diamondPending']));
    }
    setState(() => _detail = {...?_detail, 'user': current});
    await _load();
  }

  Future<void> _changeStatus() async {
    final user = mapOf(_detail?['user']);
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _StatusDialog(
        userId: widget.userId,
        username: stringOrNull(user['username']) ?? 'user',
        currentStatus: stringOrNull(user['status']) ?? 'ACTIVE',
      ),
    );
    if (result == null || !mounted) return;
    _changed = true;
    final status = stringOrNull(mapOf(result['user'])['status']) ?? '';
    final already = result['alreadyProcessed'] == true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          already
              ? 'Account was already ${status.isNotEmpty ? status : 'updated'}.'
              : 'Account status changed to ${status.isNotEmpty ? status : 'updated'}.',
        ),
      ),
    );
    await _load();
  }

  Future<void> _changeRole() async {
    final user = mapOf(_detail?['user']);
    final username = stringOrNull(user['username']) ?? 'user';
    final currentRole = stringOrNull(user['role']) ?? 'USER';
    final nextRole = currentRole == 'ADMIN' ? 'USER' : 'ADMIN';
    final promoting = nextRole == 'ADMIN';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(promoting ? 'Promote to admin?' : 'Remove admin role?'),
        content: Text(
          promoting
              ? '@$username will be able to open this dashboard and change settings, packages, payouts, KYC, users and balances.'
              : '@$username will lose access to the admin dashboard. At least one active admin must remain.',
          style: const TextStyle(fontSize: 13, color: adminMuted),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
          FilledButton(
            key: const ValueKey('admin-role-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(promoting ? 'Promote' : 'Remove admin'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final result = await context.read<PulseApi>().adminUpdateUserRole(widget.userId, role: nextRole);
      if (!mounted) return;
      _changed = true;
      final already = result['alreadyProcessed'] == true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(already ? 'Role was already updated.' : '@$username is now ${nextRole.toLowerCase()}.')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(pulseErrorMessage(e, fallback: 'Could not update the role.'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height * 0.9;
    return SafeArea(
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'User management',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: adminInk),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('admin-user-sheet-refresh'),
                    tooltip: 'Refresh',
                    onPressed: _loading ? null : _load,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                  IconButton(
                    key: const ValueKey('admin-user-sheet-close'),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(_changed),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading && _detail == null) return const Center(child: CircularProgressIndicator());
    if (_error != null && _detail == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: adminInk, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
    final detail = _detail ?? const <String, dynamic>{};
    final user = mapOf(detail['user']);
    final kyc = mapOf(detail['kyc']);
    final coinTx = mapListOf(detail['recentCoinTransactions']);
    final diamondTx = mapListOf(detail['recentDiamondTransactions']);
    final withdrawals = mapListOf(detail['withdrawals']);
    final username = stringOrNull(user['username']) ?? 'user';
    final displayName = stringOrNull(user['displayName']) ?? username;
    final role = stringOrNull(user['role']) ?? 'USER';
    final status = stringOrNull(user['status']) ?? 'ACTIVE';
    final statusColor = status == 'ACTIVE'
        ? const Color(0xFF1F8A5B)
        : status == 'SUSPENDED'
            ? const Color(0xFFB26A00)
            : const Color(0xFFD93025);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        if (_error != null)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(color: const Color(0xFFFDECEA), borderRadius: BorderRadius.circular(14)),
            child: Text(_error!, style: const TextStyle(color: Color(0xFFD93025), fontWeight: FontWeight.w700, fontSize: 12.5)),
          ),
        Container(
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
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: adminSky.withValues(alpha: 0.12),
                    child: Text(
                      displayName.isNotEmpty ? displayName[0].toUpperCase() : '?',
                      style: const TextStyle(fontWeight: FontWeight.w900, color: adminSky),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$displayName  @$username',
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: adminInk),
                        ),
                        Text(
                          '${stringOrNull(user['email']) ?? 'no email'} \u2022 ID ${stringOrNull(user['id']) ?? widget.userId}',
                          style: const TextStyle(color: adminMuted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _Badge(text: role, color: role == 'ADMIN' ? const Color(0xFF6B4A00) : adminMuted, background: role == 'ADMIN' ? const Color(0xFFFFF8D6) : adminPageBg),
                  _Badge(text: status, color: statusColor, background: statusColor.withValues(alpha: 0.1)),
                  _Badge(text: 'KYC ${kycStatusLabel(stringOrNull(user['kycStatus'])).toLowerCase()}', color: kycStatusColor(stringOrNull(user['kycStatus'])), background: kycStatusColor(stringOrNull(user['kycStatus'])).withValues(alpha: 0.1)),
                  _Badge(text: stringOrNull(user['gender']) ?? 'gender n/a', color: adminSky, background: adminSky.withValues(alpha: 0.1)),
                  if (stringOrNull(user['country']) != null) _Badge(text: stringOrNull(user['country'])!, color: adminSky, background: adminSky.withValues(alpha: 0.1)),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Joined ${formatEconomyDate(user['createdAt'])} \u2022 last active ${stringOrNull(user['lastActiveAt']) != null ? formatEconomyDate(user['lastActiveAt']) : 'unknown'}',
                style: const TextStyle(color: adminMuted, fontSize: 11.5),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _BalanceBox(label: 'Coin balance', value: '${formatDiamonds(intOf(user['coinBalance']))} coins', icon: Icons.toll_rounded, color: const Color(0xFF1577B5))),
                  const SizedBox(width: 8),
                  Expanded(child: _BalanceBox(label: 'Diamond balance', value: '${formatDiamonds(intOf(user['diamondBalance']))} diamonds', icon: Icons.diamond_rounded, color: const Color(0xFFD99700))),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Diamonds pending: ${formatDiamonds(intOf(user['diamondPending']))} \u2022 lifetime earned ${formatDiamonds(intOf(user['lifetimeEarned']))} \u2022 paid out ${formatDiamonds(intOf(user['lifetimeWithdrawn']))}',
                style: const TextStyle(color: adminMuted, fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'Purchases: ${intOf(user['purchases'])} \u2022 posts: ${intOf(user['posts'])} \u2022 reports received: ${intOf(user['reportsReceived'])} \u2022 reports sent: ${intOf(user['reportsSent'])}',
                style: const TextStyle(color: adminMuted, fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              key: const ValueKey('admin-user-adjust-coins'),
              onPressed: status == 'DELETED' ? null : () => _adjust('COINS'),
              icon: const Icon(Icons.toll_rounded, size: 17),
              label: const Text('Adjust coins'),
            ),
            FilledButton.icon(
              key: const ValueKey('admin-user-adjust-diamonds'),
              onPressed: status == 'DELETED' ? null : () => _adjust('DIAMONDS'),
              icon: const Icon(Icons.diamond_rounded, size: 17),
              label: const Text('Adjust diamonds'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('admin-user-status'),
              onPressed: status == 'DELETED' ? null : _changeStatus,
              icon: const Icon(Icons.gpp_maybe_outlined, size: 17),
              label: const Text('Change status'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('admin-user-role'),
              onPressed: status == 'DELETED' ? null : _changeRole,
              icon: const Icon(Icons.admin_panel_settings_outlined, size: 17),
              label: Text(role == 'ADMIN' ? 'Remove admin' : 'Make admin'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _SectionTitle(title: 'KYC profile'),
        const SizedBox(height: 6),
        if (kyc.isEmpty)
          const _InfoCard(text: 'No KYC profile submitted.')
        else
          _InfoCard(
            text: '${stringOrNull(kyc['legalName']) ?? 'Applicant'} \u2022 ${kycStatusLabel(stringOrNull(kyc['status']))}'
                '${stringOrNull(kyc['idType']) != null ? ' \u2022 ${kycIdTypeLabel(stringOrNull(kyc['idType']))}' : ''}'
                '${stringOrNull(kyc['idNumber']) != null ? ' \u2022 ${kyc['idNumber']}' : ''}'
                '${stringOrNull(kyc['submittedAt']) != null ? '\nSubmitted ${formatEconomyDate(kyc['submittedAt'])}' : ''}'
                '${stringOrNull(kyc['note']) != null ? '\nAdmin note: ${kyc['note']}' : ''}',
          ),
        const SizedBox(height: 14),
        _SectionTitle(title: 'Recent coin transactions (${coinTx.length})'),
        const SizedBox(height: 6),
        if (coinTx.isEmpty)
          const _InfoCard(text: 'No coin transactions yet.')
        else
          for (final entry in coinTx) ...[
            _TxRow(
              icon: walletTransactionIcon(entry),
              title: walletTransactionTitle(entry),
              subtitle: '${formatEconomyDate(entry['createdAt'])} \u2022 ref ${stringOrNull(entry['reference']) ?? '-'}'
                  '${stringOrNull(mapOf(entry['actor'])['username']) != null ? ' \u2022 by @${mapOf(entry['actor'])['username']}' : ''}',
              amount: _signedAmount(intOf(entry['amount']), 'coins'),
              positive: intOf(entry['amount']) >= 0,
              balanceAfter: 'balance ${formatDiamonds(intOf(entry['balanceAfter']))}',
            ),
            const SizedBox(height: 6),
          ],
        const SizedBox(height: 14),
        _SectionTitle(title: 'Recent diamond transactions (${diamondTx.length})'),
        const SizedBox(height: 6),
        if (diamondTx.isEmpty)
          const _InfoCard(text: 'No diamond transactions yet.')
        else
          for (final entry in diamondTx) ...[
            _TxRow(
              icon: diamondTypeIcon(stringOrNull(entry['type'])),
              title: diamondTypeLabel(stringOrNull(entry['type'])),
              subtitle: '${formatEconomyDate(entry['createdAt'])}${stringOrNull(entry['description']) != null ? ' \u2022 ${entry['description']}' : ''}',
              amount: _signedAmount(intOf(entry['amount']), 'diamonds'),
              positive: intOf(entry['amount']) >= 0,
              balanceAfter: 'balance ${formatDiamonds(intOf(entry['balanceAfter']))}',
            ),
            const SizedBox(height: 6),
          ],
        const SizedBox(height: 14),
        _SectionTitle(title: 'Withdrawals (${withdrawals.length})'),
        const SizedBox(height: 6),
        if (withdrawals.isEmpty)
          const _InfoCard(text: 'No withdrawal requests yet.')
        else
          for (final item in withdrawals) ...[
            Container(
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
                    '${stringOrNull(item['reference']) ?? 'Withdrawal'} \u2022 ${formatDiamonds(intOf(item['diamonds']))} diamonds \u2192 ${formatUsdCents(intOf(item['payoutUsdCents']))}',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: adminInk),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${withdrawalStatusLabel(stringOrNull(item['status']))} \u2022 ${stringOrNull(item['method']) ?? ''} \u2022 ${formatEconomyDate(item['submittedAt'] ?? item['createdAt'])}'
                    '${stringOrNull(item['payoutReference']) != null ? ' \u2022 ref ${item['payoutReference']}' : ''}',
                    style: const TextStyle(color: adminMuted, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
          ],
      ],
    );
  }

  String _signedAmount(int amount, String unit) {
    final sign = amount >= 0 ? '+' : '-';
    return '$sign${formatDiamonds(amount.abs())} $unit';
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: adminInk));
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: adminCardBorder),
      ),
      child: Text(text, style: const TextStyle(color: adminInk, fontSize: 12.5, height: 1.4)),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color, required this.background});

  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: color)),
    );
  }
}

class _BalanceBox extends StatelessWidget {
  const _BalanceBox({required this.label, required this.value, required this.icon, required this.color});

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(label, style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: adminInk)),
          ),
        ],
      ),
    );
  }
}

class _TxRow extends StatelessWidget {
  const _TxRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.positive,
    required this.balanceAfter,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String amount;
  final bool positive;
  final String balanceAfter;

  @override
  Widget build(BuildContext context) {
    final color = positive ? const Color(0xFF1F8A5B) : const Color(0xFFD93025);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: adminCardBorder),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: adminSky),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: adminInk)),
                Text(subtitle, style: const TextStyle(color: adminMuted, fontSize: 11)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(amount, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: color)),
              Text(balanceAfter, style: const TextStyle(color: adminMuted, fontSize: 10.5)),
            ],
          ),
        ],
      ),
    );
  }
}

class _AdjustDialog extends StatefulWidget {
  const _AdjustDialog({
    required this.userId,
    required this.username,
    required this.currency,
    required this.currentBalance,
  });

  final String userId;
  final String username;
  final String currency;
  final int currentBalance;

  @override
  State<_AdjustDialog> createState() => _AdjustDialogState();
}

class _AdjustDialogState extends State<_AdjustDialog> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final raw = _amount.text.trim().replaceAll(',', '');
    final amount = int.tryParse(raw);
    final unit = widget.currency == 'COINS' ? 'coins' : 'diamonds';
    if (amount == null || amount == 0) {
      setState(() => _error = 'Enter a non-zero whole number (negative to deduct).');
      return;
    }
    if (widget.currentBalance + amount < 0) {
      setState(() => _error = 'Insufficient $unit balance (${formatDiamonds(widget.currentBalance)} available).');
      return;
    }
    if (_reason.text.trim().length < 2) {
      setState(() => _error = 'A reason is required for manual adjustments.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await context.read<PulseApi>().adminAdjustUserBalance(
            widget.userId,
            currency: widget.currency,
            amount: amount,
            reason: _reason.text.trim(),
          );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = pulseErrorMessage(e, fallback: 'Could not save the balance adjustment.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final unit = widget.currency == 'COINS' ? 'coins' : 'diamonds';
    return AlertDialog(
      title: Text('Adjust ${widget.currency.toLowerCase()}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '@${widget.username} has ${formatDiamonds(widget.currentBalance)} $unit. Enter a positive number to credit or a negative number to deduct.',
              style: const TextStyle(fontSize: 12.5, color: adminMuted, height: 1.35),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('admin-adjust-amount'),
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(signed: true),
              decoration: const InputDecoration(
                labelText: 'Amount (signed)',
                hintText: 'e.g. 250 or -100',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('admin-adjust-reason'),
              controller: _reason,
              maxLength: 300,
              decoration: const InputDecoration(
                labelText: 'Reason (required, logged)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 4),
              Text(_error!, style: const TextStyle(color: Color(0xFFD93025), fontSize: 12, fontWeight: FontWeight.w700)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('admin-adjust-confirm'),
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Saving…' : 'Apply adjustment'),
        ),
      ],
    );
  }
}

class _StatusDialog extends StatefulWidget {
  const _StatusDialog({required this.userId, required this.username, required this.currentStatus});

  final String userId;
  final String username;
  final String currentStatus;

  @override
  State<_StatusDialog> createState() => _StatusDialogState();
}

class _StatusDialogState extends State<_StatusDialog> {
  late String _status;
  final _reason = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _status = widget.currentStatus == 'SUSPENDED' || widget.currentStatus == 'BANNED'
        ? 'ACTIVE'
        : 'SUSPENDED';
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_status != 'ACTIVE' && _reason.text.trim().length < 2) {
      setState(() => _error = 'A reason is required to suspend or ban an account.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await context.read<PulseApi>().adminUpdateUserStatus(
            widget.userId,
            status: _status,
            reason: _status == 'ACTIVE' ? null : _reason.text.trim(),
          );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = pulseErrorMessage(e, fallback: 'Could not update the account status.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Change account status'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '@${widget.username} is currently ${widget.currentStatus}. Suspended and banned accounts are signed out and cannot use Pulse.',
              style: const TextStyle(fontSize: 12.5, color: adminMuted, height: 1.35),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final status in const ['ACTIVE', 'SUSPENDED', 'BANNED'])
                  ChoiceChip(
                    key: ValueKey('admin-status-choice-$status'),
                    label: Text(switch (status) {
                      'ACTIVE' => 'Reactivate',
                      'SUSPENDED' => 'Suspend',
                      _ => 'Ban',
                    }),
                    selected: _status == status,
                    onSelected: _saving ? null : (_) => setState(() => _status = status),
                  ),
              ],
            ),
            if (_status != 'ACTIVE') ...[
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('admin-status-reason'),
                controller: _reason,
                maxLength: 300,
                decoration: const InputDecoration(
                  labelText: 'Reason (required, logged)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 4),
              Text(_error!, style: const TextStyle(color: Color(0xFFD93025), fontSize: 12, fontWeight: FontWeight.w700)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('admin-status-confirm'),
          onPressed: _saving || _status == widget.currentStatus ? null : _submit,
          style: _status == 'BANNED'
              ? FilledButton.styleFrom(backgroundColor: const Color(0xFFD93025))
              : null,
          child: Text(_saving ? 'Saving…' : 'Update status'),
        ),
      ],
    );
  }
}
