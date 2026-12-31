import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/pulse_api.dart';
import '../../utils/economy_helpers.dart';
import 'admin_dashboard_screen.dart';

const _payoutFilters = <String, String>{
  'ALL': 'All',
  'PENDING': 'Pending',
  'APPROVED': 'Approved',
  'PAID': 'Paid',
  'REJECTED': 'Rejected',
  'CANCELLED': 'Cancelled',
};

/// Admin: review withdrawal requests, approve, mark paid with a real payout
/// reference, or reject with a reason (which returns the diamonds).
class AdminPayoutsTab extends StatefulWidget {
  const AdminPayoutsTab({super.key});

  @override
  State<AdminPayoutsTab> createState() => _AdminPayoutsTabState();
}

class _AdminPayoutsTabState extends State<AdminPayoutsTab> {
  final _search = TextEditingController();
  String _status = 'PENDING';
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  String? _busyId;
  List<Map<String, dynamic>> _items = const [];
  Map<String, dynamic> _counts = const {};
  int _total = 0;
  bool _hasMore = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool append = false}) async {
    if (append) {
      if (_loadingMore || !_hasMore) return;
      setState(() => _loadingMore = true);
    } else {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<PulseApi>().adminListWithdrawals(
            status: _status,
            search: _search.text,
            take: 30,
            skip: append ? _items.length : 0,
          );
      if (!mounted) return;
      final items = mapListOf(data['items']);
      setState(() {
        _items = append ? [..._items, ...items] : items;
        _counts = mapOf(data['counts']);
        _total = intOf(data['total']);
        _hasMore = boolOf(data['hasMore']);
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = pulseErrorMessage(e, fallback: 'Could not load withdrawal requests.');
      });
    }
  }

  Future<void> _act(Future<Map<String, dynamic>> Function() action, String success, String id) async {
    setState(() {
      _busyId = id;
      _error = null;
    });
    try {
      final result = await action();
      if (!mounted) return;
      setState(() => _busyId = null);
      final already = boolOf(result['alreadyProcessed']);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(already ? 'Already processed — refreshed.' : success)),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyId = null;
        _error = pulseErrorMessage(e, fallback: 'Could not update this withdrawal request.');
      });
    }
  }

  Future<void> _approve(Map<String, dynamic> item) async {
    final id = stringOrNull(item['id']) ?? '';
    final note = await _noteDialog(
      title: 'Approve withdrawal',
      hint: 'Optional note for the user',
      required: false,
      confirmLabel: 'Approve',
    );
    if (note == null || !mounted) return;
    await _act(
      () => context.read<PulseApi>().adminApproveWithdrawal(id, adminNote: note),
      'Withdrawal approved. Mark it paid once you send the payout.',
      id,
    );
  }

  Future<void> _markPaid(Map<String, dynamic> item) async {
    final id = stringOrNull(item['id']) ?? '';
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _PaidDialog(item: item),
    );
    if (result == null || !mounted) return;
    await _act(
      () => context.read<PulseApi>().adminMarkWithdrawalPaid(
        id,
        payoutReference: result['payoutReference'] ?? '',
        adminNote: result['adminNote'],
      ),
      'Withdrawal marked as paid.',
      id,
    );
  }

  Future<void> _reject(Map<String, dynamic> item) async {
    final id = stringOrNull(item['id']) ?? '';
    final note = await _noteDialog(
      title: 'Reject withdrawal',
      hint: 'Explain why this request was rejected (required)',
      required: true,
      confirmLabel: 'Reject & return diamonds',
    );
    if (note == null || !mounted || note.trim().length < 2) return;
    await _act(
      () => context.read<PulseApi>().adminRejectWithdrawal(id, adminNote: note),
      'Withdrawal rejected. Diamonds returned to the woman.',
      id,
    );
  }

  Future<String?> _noteDialog({
    required String title,
    required String hint,
    required bool required,
    required String confirmLabel,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _NoteDialog(
        title: title,
        hint: hint,
        required: required,
        confirmLabel: confirmLabel,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('admin-payout-search'),
                      controller: _search,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _load(),
                      decoration: InputDecoration(
                        hintText: 'Search reference, name or username',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Search',
                    onPressed: _load,
                    icon: const Icon(Icons.arrow_forward_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entry in _payoutFilters.entries) ...[
                      ChoiceChip(
                        key: ValueKey('admin-payout-filter-${entry.key}'),
                        label: Text(
                          entry.key == 'ALL'
                              ? entry.value
                              : '${entry.value} (${intOf(mapOf(_counts[entry.key])['count'])})',
                        ),
                        selected: _status == entry.key,
                        showCheckmark: false,
                        selectedColor: const Color(0xFFE3F3FD),
                        side: const BorderSide(color: adminCardBorder),
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _status == entry.key ? const Color(0xFF1577B5) : adminInk,
                        ),
                        onSelected: (_) {
                          if (_status == entry.key) return;
                          setState(() => _status = entry.key);
                          _load();
                        },
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildList()),
      ],
    );
  }

  Widget _buildList() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          if (_error != null)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: const Color(0xFFFDECEA), borderRadius: BorderRadius.circular(14)),
              child: Text(_error!, style: const TextStyle(color: Color(0xFFD93025), fontWeight: FontWeight.w700, fontSize: 12.5)),
            ),
          if (_items.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: adminCardBorder),
              ),
              child: Text(
                _error != null ? 'Could not load requests.' : 'No $_status withdrawal requests.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: adminMuted, fontWeight: FontWeight.w700),
              ),
            )
          else ...[
            Text('$_total request${_total == 1 ? '' : 's'} \u2022 showing ${_items.length}', style: const TextStyle(color: adminMuted, fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (final item in _items) ...[
              _PayoutCard(
                item: item,
                busy: _busyId == stringOrNull(item['id']),
                onApprove: () => _approve(item),
                onPaid: () => _markPaid(item),
                onReject: () => _reject(item),
              ),
              const SizedBox(height: 10),
            ],
            if (_hasMore)
              OutlinedButton(
                onPressed: _loadingMore ? null : () => _load(append: true),
                child: _loadingMore
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Load more'),
              ),
          ],
        ],
      ),
    );
  }
}

class _PayoutCard extends StatelessWidget {
  const _PayoutCard({
    required this.item,
    required this.busy,
    required this.onApprove,
    required this.onPaid,
    required this.onReject,
  });

  final Map<String, dynamic> item;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onPaid;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final status = (stringOrNull(item['status']) ?? 'PENDING').toUpperCase();
    final statusColor = withdrawalStatusColor(status);
    final user = mapOf(item['user']);
    final kyc = item['kyc'] is Map ? mapOf(item['kyc']) : null;
    final feeDiamonds = intOf(item['feeDiamonds']);
    final note = stringOrNull(item['note']);
    final adminNote = stringOrNull(item['adminNote']);
    final payoutReference = stringOrNull(item['payoutReference']);
    final canDecide = status == 'PENDING' || status == 'APPROVED';
    return Container(
      key: ValueKey('admin-payout-card-${item['id']}'),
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
                child: Text(
                  stringOrNull(item['reference']) ?? 'Withdrawal',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: adminInk),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
                child: Text(withdrawalStatusLabel(status), style: TextStyle(color: statusColor, fontWeight: FontWeight.w800, fontSize: 10.5)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${stringOrNull(user['displayName']) ?? stringOrNull(user['username']) ?? 'User'} (@${stringOrNull(user['username']) ?? 'unknown'})'
            '${stringOrNull(user['email']) != null ? ' \u2022 ${user['email']}' : ''}',
            style: const TextStyle(color: adminInk, fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFFF7FBFE), borderRadius: BorderRadius.circular(12), border: Border.all(color: adminCardBorder)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${formatDiamonds(intOf(item['diamonds']))} diamonds \u2192 ${stringOrNull(item['payoutUsdLabel']) ?? formatUsdCents(intOf(item['payoutUsdCents']))}',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: adminInk),
                ),
                const SizedBox(height: 3),
                Text(
                  'Rate ${formatDiamonds(intOf(item['diamondsPerUsd']))} diamonds = \$1'
                  '${feeDiamonds > 0 ? ' \u2022 fee ${formatDiamonds(feeDiamonds)} diamonds (${intOf(item['feeBps']) / 100}%)' : ' \u2022 no fee'}'
                  ' \u2022 net ${formatDiamonds(intOf(item['netDiamonds']))} diamonds',
                  style: const TextStyle(color: adminMuted, fontSize: 11.5, height: 1.35),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _Line('Method', '${stringOrNull(item['methodLabel']) ?? stringOrNull(item['method']) ?? 'Unknown'}'),
          _Line('Account name', stringOrNull(item['accountName']) ?? '—'),
          _Line('Account / destination', stringOrNull(item['accountNumber']) ?? '—'),
          if (stringOrNull(item['bankName']) != null) _Line('Bank / network', stringOrNull(item['bankName'])!),
          _Line('Submitted', formatEconomyDate(item['submittedAt'] ?? item['createdAt'])),
          if (kyc != null)
            _Line(
              'KYC',
              '${kycStatusLabel(stringOrNull(kyc['status']))} \u2022 ${stringOrNull(kyc['legalName']) ?? '—'} \u2022 ${kycIdTypeLabel(stringOrNull(kyc['idType']))} ${stringOrNull(kyc['idNumber']) ?? ''}',
            )
          else
            const _Line('KYC', 'No KYC record on file'),
          if (note != null) _Line('User note', note),
          if (adminNote != null) _Line('Admin note', adminNote),
          if (payoutReference != null) _Line('Payout reference', payoutReference),
          if (canDecide) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (status == 'PENDING')
                  FilledButton.icon(
                    key: ValueKey('admin-payout-approve-${item['id']}'),
                    onPressed: busy ? null : onApprove,
                    icon: busy ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Approve'),
                  ),
                if (status == 'APPROVED')
                  FilledButton.icon(
                    key: ValueKey('admin-payout-paid-${item['id']}'),
                    onPressed: busy ? null : onPaid,
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1F8A5B)),
                    icon: busy ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.payments_outlined, size: 18),
                    label: const Text('Mark paid'),
                  ),
                if (status == 'PENDING')
                  OutlinedButton.icon(
                    key: ValueKey('admin-payout-reject-${item['id']}'),
                    onPressed: busy ? null : onReject,
                    style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFD93025)),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: const Text('Reject'),
                  ),
              ],
            ),
            if (status == 'APPROVED')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: TextButton(
                  key: ValueKey('admin-payout-reject-${item['id']}'),
                  onPressed: busy ? null : onReject,
                  style: TextButton.styleFrom(foregroundColor: const Color(0xFFD93025)),
                  child: const Text('Reject and return diamonds instead'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 108, child: Text(label, style: const TextStyle(color: adminMuted, fontSize: 11.5))),
          Expanded(child: Text(value, style: const TextStyle(color: adminInk, fontSize: 12, fontWeight: FontWeight.w700, height: 1.35))),
        ],
      ),
    );
  }
}

/// Optional/required note dialog used for approving or rejecting a payout.
/// Owns its controller so it is only disposed once the dialog route is gone.
class _NoteDialog extends StatefulWidget {
  const _NoteDialog({
    required this.title,
    required this.hint,
    required this.required,
    required this.confirmLabel,
  });

  final String title;
  final String hint;
  final bool required;
  final String confirmLabel;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = _controller.text.trim();
    final canConfirm = !widget.required || value.length >= 2;
    return AlertDialog(
      title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w900)),
      content: TextField(
        controller: _controller,
        maxLines: 3,
        maxLength: 300,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: widget.required ? 'Reason (required)' : 'Note (optional)',
          hintText: widget.hint,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: canConfirm ? () => Navigator.pop(context, value) : null,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _PaidDialog extends StatefulWidget {
  const _PaidDialog({required this.item});

  final Map<String, dynamic> item;

  @override
  State<_PaidDialog> createState() => _PaidDialogState();
}

class _PaidDialogState extends State<_PaidDialog> {
  final _reference = TextEditingController();
  final _note = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _reference.dispose();
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final reference = _reference.text.trim();
    if (reference.length < 3) {
      setState(() => _error = 'Enter the real payout reference / transaction id (min 3 characters).');
      return;
    }
    Navigator.of(context).pop({
      'payoutReference': reference,
      'adminNote': _note.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return AlertDialog(
      title: const Text('Mark withdrawal paid', style: TextStyle(fontWeight: FontWeight.w900)),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Only mark as paid after you have actually sent ${stringOrNull(item['payoutUsdLabel']) ?? formatUsdCents(intOf(item['payoutUsdCents']))} to ${stringOrNull(item['accountName']) ?? 'the account'} via ${stringOrNull(item['methodLabel']) ?? 'the selected method'}.',
              style: const TextStyle(color: adminMuted, fontSize: 12.5, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('admin-paid-reference'),
              controller: _reference,
              decoration: const InputDecoration(
                labelText: 'Payout reference (required)',
                hintText: 'e.g. PayPal transaction id',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('admin-paid-note'),
              controller: _note,
              maxLines: 2,
              maxLength: 300,
              decoration: const InputDecoration(
                labelText: 'Note for the user (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(_error!, style: const TextStyle(color: Color(0xFFD93025), fontWeight: FontWeight.w700, fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const ValueKey('admin-paid-confirm'),
          onPressed: _submit,
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1F8A5B)),
          child: const Text('Confirm payout sent'),
        ),
      ],
    );
  }
}
