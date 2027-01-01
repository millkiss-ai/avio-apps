import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/pulse_api.dart';
import '../../utils/economy_helpers.dart';
import 'admin_dashboard_screen.dart';

/// Admin support inbox: user help & support tickets with a simple workflow.
class AdminSupportTab extends StatefulWidget {
  const AdminSupportTab({super.key});

  @override
  State<AdminSupportTab> createState() => _AdminSupportTabState();
}

class _AdminSupportTabState extends State<AdminSupportTab> {
  String _status = 'OPEN';
  bool _loading = true;
  String? _error;
  String? _busyId;
  List<Map<String, dynamic>> _items = const [];
  Map<String, int> _counts = const {};
  int _total = 0;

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
      final data = await context.read<PulseApi>().adminListSupportTickets(status: _status, take: 50);
      if (!mounted) return;
      setState(() {
        _items = mapListOf(data['items']);
        _total = intOf(data['total'], fallback: _items.length);
        _counts = {
          for (final entry in mapOf(data['counts']).entries) entry.key: intOf(entry.value),
        };
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = pulseErrorMessage(e, fallback: 'Could not load support tickets.');
      });
    }
  }

  Future<void> _setStatus(Map<String, dynamic> ticket, String status) async {
    setState(() => _busyId = ticket['id'] as String?);
    try {
      await context.read<PulseApi>().adminUpdateSupportTicket(ticket['id'] as String, status: status);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ticket marked ${status.replaceAll('_', ' ').toLowerCase()}.')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      final message = pulseErrorMessage(e, fallback: 'Could not update the ticket.');
      setState(() => _error = message);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  String _filterLabel(String status) {
    final count = _counts[status];
    final label = switch (status) {
      'OPEN' => 'Open',
      'IN_PROGRESS' => 'In progress',
      'RESOLVED' => 'Resolved',
      'CLOSED' => 'Closed',
      _ => 'All',
    };
    return count == null ? label : '$label ($count)';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final status in const ['OPEN', 'IN_PROGRESS', 'RESOLVED', 'CLOSED', 'ALL'])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            key: ValueKey('admin-ticket-filter-$status'),
                            label: Text(_filterLabel(status)),
                            selected: _status == status,
                            onSelected: (_) {
                              setState(() => _status = status);
                              _load();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('admin-ticket-refresh'),
                tooltip: 'Refresh',
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        Expanded(child: _buildBody()),
      ],
    );
  }

  Widget _buildBody() {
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
                _status == 'ALL' ? 'No support tickets yet.' : 'No $_status support tickets.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: adminMuted, fontWeight: FontWeight.w700),
              ),
            )
          else ...[
            Text(
              'Showing ${_items.length} of $_total ticket${_total == 1 ? '' : 's'}',
              style: const TextStyle(color: adminMuted, fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (final ticket in _items) ...[
              _TicketCard(
                ticket: ticket,
                busy: _busyId == ticket['id'],
                onSetStatus: (status) => _setStatus(ticket, status),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ],
      ),
    );
  }
}

class _TicketCard extends StatelessWidget {
  const _TicketCard({required this.ticket, required this.busy, required this.onSetStatus});

  final Map<String, dynamic> ticket;
  final bool busy;
  final ValueChanged<String> onSetStatus;

  String _typeLabel(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return 'OTHER';
    return value.replaceAll('_', ' ');
  }

  @override
  Widget build(BuildContext context) {
    final id = stringOrNull(ticket['id']) ?? '';
    final status = stringOrNull(ticket['status']) ?? 'OPEN';
    final user = mapOf(ticket['user']);
    final statusColor = switch (status) {
      'IN_PROGRESS' => const Color(0xFF2AA4E8),
      'RESOLVED' => const Color(0xFF1F8A5B),
      'CLOSED' => adminMuted,
      _ => const Color(0xFFB26A00),
    };
    return Container(
      key: ValueKey('admin-ticket-card-$id'),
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
                  stringOrNull(ticket['subject']) ?? 'Support ticket',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: adminInk),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.11), borderRadius: BorderRadius.circular(999)),
                child: Text(status.replaceAll('_', ' '), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: statusColor)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${_typeLabel(stringOrNull(ticket['type']) ?? '')} \u2022 @${stringOrNull(user['username']) ?? 'unknown'} \u2022 ${formatEconomyDate(ticket['createdAt'])}',
            style: const TextStyle(color: adminMuted, fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(stringOrNull(ticket['message']) ?? '', style: const TextStyle(color: adminInk, fontSize: 12.5, height: 1.35)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (status == 'OPEN')
                FilledButton.tonal(
                  key: ValueKey('admin-ticket-status-$id-IN_PROGRESS'),
                  onPressed: busy ? null : () => onSetStatus('IN_PROGRESS'),
                  child: const Text('Start progress'),
                ),
              if (status == 'OPEN' || status == 'IN_PROGRESS') ...[
                FilledButton(
                  key: ValueKey('admin-ticket-status-$id-RESOLVED'),
                  onPressed: busy ? null : () => onSetStatus('RESOLVED'),
                  child: const Text('Resolve'),
                ),
                OutlinedButton(
                  key: ValueKey('admin-ticket-status-$id-CLOSED'),
                  onPressed: busy ? null : () => onSetStatus('CLOSED'),
                  child: const Text('Close'),
                ),
              ],
              if (status == 'RESOLVED' || status == 'CLOSED')
                OutlinedButton(
                  key: ValueKey('admin-ticket-status-$id-OPEN'),
                  onPressed: busy ? null : () => onSetStatus('OPEN'),
                  child: const Text('Reopen'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
