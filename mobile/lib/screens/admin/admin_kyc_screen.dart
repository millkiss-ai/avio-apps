import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/pulse_api.dart';
import '../../utils/economy_helpers.dart';
import 'admin_dashboard_screen.dart';

const _kycFilters = ['ALL', 'PENDING', 'VERIFIED', 'REJECTED'];

/// Admin: review women's identity verification submissions.
class AdminKycTab extends StatefulWidget {
  const AdminKycTab({super.key});

  @override
  State<AdminKycTab> createState() => _AdminKycTabState();
}

class _AdminKycTabState extends State<AdminKycTab> {
  String _status = 'PENDING';
  bool _loading = true;
  String? _error;
  String? _busyId;
  List<Map<String, dynamic>> _items = const [];
  Map<String, dynamic> _counts = const {};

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
      final data = await context.read<PulseApi>().adminListKyc(status: _status, take: 50);
      if (!mounted) return;
      setState(() {
        _items = mapListOf(data['items']);
        _counts = mapOf(data['counts']);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = pulseErrorMessage(e, fallback: 'Could not load KYC submissions.');
      });
    }
  }

  Future<void> _review(Map<String, dynamic> item, String status) async {
    final id = stringOrNull(item['id']) ?? '';
    String note = '';
    if (status == 'REJECTED') {
      final result = await showDialog<String>(
        context: context,
        builder: (_) => const _RejectKycDialog(),
      );
      if (result == null || !mounted) return;
      note = result;
    }
    setState(() {
      _busyId = id;
      _error = null;
    });
    try {
      final result = await context.read<PulseApi>().adminReviewKyc(id, status: status, note: note);
      if (!mounted) return;
      final already = boolOf(result['alreadyProcessed']);
      setState(() => _busyId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(already ? 'Already reviewed.' : status == 'VERIFIED' ? 'Identity verified.' : 'Verification rejected.')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyId = null;
        _error = pulseErrorMessage(e, fallback: 'Could not review this verification.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final status in _kycFilters) ...[
                  ChoiceChip(
                    key: ValueKey('admin-kyc-filter-$status'),
                    label: Text(status == 'ALL' ? 'All' : '${kycStatusLabel(status)} (${intOf(_counts[status])})'),
                    selected: _status == status,
                    showCheckmark: false,
                    selectedColor: const Color(0xFFE3F3FD),
                    side: const BorderSide(color: adminCardBorder),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _status == status ? const Color(0xFF1577B5) : adminInk,
                    ),
                    onSelected: (_) {
                      if (_status == status) return;
                      setState(() => _status = status);
                      _load();
                    },
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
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
                _status == 'PENDING' ? 'No identities are waiting for review.' : 'No $_status verifications.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: adminMuted, fontWeight: FontWeight.w700),
              ),
            )
          else
            for (final item in _items) ...[
              _KycCard(
                item: item,
                busy: _busyId == stringOrNull(item['id']),
                onApprove: () => _review(item, 'VERIFIED'),
                onReject: () => _review(item, 'REJECTED'),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

/// Rejection reason dialog. Owns its controller so it lives until the route's
/// exit animation finishes.
class _RejectKycDialog extends StatefulWidget {
  const _RejectKycDialog();

  @override
  State<_RejectKycDialog> createState() => _RejectKycDialogState();
}

class _RejectKycDialogState extends State<_RejectKycDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = _controller.text.trim();
    return AlertDialog(
      title: const Text('Reject verification', style: TextStyle(fontWeight: FontWeight.w900)),
      content: TextField(
        key: const ValueKey('admin-kyc-reject-note'),
        controller: _controller,
        maxLines: 3,
        maxLength: 300,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
          labelText: 'Reason shown to the user (required)',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const ValueKey('admin-kyc-reject-confirm'),
          onPressed: value.length < 2 ? null : () => Navigator.pop(context, value),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD93025)),
          child: const Text('Reject verification'),
        ),
      ],
    );
  }
}

class _KycCard extends StatelessWidget {
  const _KycCard({required this.item, required this.busy, required this.onApprove, required this.onReject});

  final Map<String, dynamic> item;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final status = (stringOrNull(item['status']) ?? 'PENDING').toUpperCase();
    final color = kycStatusColor(status);
    final user = mapOf(item['user']);
    final note = stringOrNull(item['note']);
    final canReview = status == 'PENDING';
    return Container(
      key: ValueKey('admin-kyc-card-${item['id']}'),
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
                  stringOrNull(item['legalName']) ?? 'Applicant',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: adminInk),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
                child: Text(kycStatusLabel(status), style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 10.5)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${stringOrNull(user['displayName']) ?? stringOrNull(user['username']) ?? 'User'} (@${stringOrNull(user['username']) ?? 'unknown'})'
            '${stringOrNull(user['email']) != null ? ' \u2022 ${user['email']}' : ''}',
            style: const TextStyle(color: adminMuted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          _KycLine('Document', '${kycIdTypeLabel(stringOrNull(item['idType']))} \u2022 ${stringOrNull(item['idNumber']) ?? '—'}'),
          _KycLine('Country', stringOrNull(item['country']) ?? 'Not provided'),
          _KycLine('Phone', stringOrNull(item['phone']) ?? 'Not provided'),
          _KycLine('Submitted', formatEconomyDate(item['submittedAt'])),
          if (stringOrNull(item['reviewedAt']) != null) _KycLine('Reviewed', formatEconomyDate(item['reviewedAt'])),
          if (note != null) _KycLine('Reviewer note', note),
          if (canReview) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: ValueKey('admin-kyc-approve-${item['id']}'),
                    onPressed: busy ? null : onApprove,
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1F8A5B)),
                    icon: busy
                        ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.verified_user_rounded, size: 18),
                    label: const Text('Verify'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: ValueKey('admin-kyc-reject-${item['id']}'),
                    onPressed: busy ? null : onReject,
                    style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFD93025)),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: const Text('Reject'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _KycLine extends StatelessWidget {
  const _KycLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 90, child: Text(label, style: const TextStyle(color: adminMuted, fontSize: 11.5))),
          Expanded(child: Text(value, style: const TextStyle(color: adminInk, fontSize: 12, fontWeight: FontWeight.w700, height: 1.35))),
        ],
      ),
    );
  }
}
