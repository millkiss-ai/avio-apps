import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/pulse_api.dart';
import '../../utils/economy_helpers.dart';
import 'admin_dashboard_screen.dart';

/// Admin: immutable audit trail of every privileged action taken in the economy.
class AdminAuditTab extends StatefulWidget {
  const AdminAuditTab({super.key});

  @override
  State<AdminAuditTab> createState() => _AdminAuditTabState();
}

class _AdminAuditTabState extends State<AdminAuditTab> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = const [];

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
      final data = await context.read<PulseApi>().adminAuditLogs(take: 100);
      if (!mounted) return;
      setState(() {
        _items = mapListOf(data['items']);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = pulseErrorMessage(e, fallback: 'Could not load the audit log.');
      });
    }
  }

  String _actionLabel(String? raw) {
    final value = (raw ?? '').trim();
    if (value.isEmpty) return 'ACTION';
    final words = value.replaceAll('_', ' ').toLowerCase();
    return words[0].toUpperCase() + words.substring(1);
  }

  String _detailsText(dynamic details) {
    if (details == null) return '';
    if (details is Map) {
      return details.entries.map((entry) => '${entry.key}: ${entry.value}').join(' \u2022 ');
    }
    return details.toString();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Admin audit log',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: adminInk),
                ),
              ),
              IconButton(
                key: const ValueKey('admin-audit-refresh'),
                tooltip: 'Refresh',
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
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
              child: const Text(
                'No admin actions recorded yet.',
                textAlign: TextAlign.center,
                style: TextStyle(color: adminMuted, fontWeight: FontWeight.w700),
              ),
            )
          else ...[
            Text(
              '${_items.length} recorded action${_items.length == 1 ? '' : 's'} (newest first)',
              style: const TextStyle(color: adminMuted, fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (final entry in _items) ...[
              _AuditCard(
                entry: entry,
                actionLabel: _actionLabel(stringOrNull(entry['action'])),
                detailsText: _detailsText(entry['details']),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }
}

class _AuditCard extends StatelessWidget {
  const _AuditCard({required this.entry, required this.actionLabel, required this.detailsText});

  final Map<String, dynamic> entry;
  final String actionLabel;
  final String detailsText;

  @override
  Widget build(BuildContext context) {
    final admin = mapOf(entry['admin']);
    final adminName = stringOrNull(admin['username']) ?? 'system';
    final targetType = stringOrNull(entry['targetType']);
    final targetId = stringOrNull(entry['targetId']);
    final id = stringOrNull(entry['id']) ?? '';
    final action = stringOrNull(entry['action']) ?? '';
    final color = action.contains('ADJUSTED')
        ? const Color(0xFFD99700)
        : action.contains('BROADCAST')
            ? adminSky
            : action.contains('STATUS') || action.contains('BAN') || action.contains('SUSPEND')
                ? const Color(0xFFD93025)
                : adminInk;
    return Container(
      key: ValueKey('admin-audit-card-$id'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: adminCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  actionLabel,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: adminInk),
                ),
              ),
              Text(
                formatEconomyDate(entry['createdAt']),
                style: const TextStyle(color: adminMuted, fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'By @$adminName${targetType != null ? ' \u2022 $targetType' : ''}${targetId != null ? ' $targetId' : ''}',
            style: const TextStyle(color: adminMuted, fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
          if (detailsText.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              detailsText,
              style: const TextStyle(color: adminInk, fontSize: 12, height: 1.35),
            ),
          ],
        ],
      ),
    );
  }
}

/// Re-exported so callers can render action labels consistently if needed.
String adminAuditActionLabel(String? raw) => (raw ?? 'ACTION').replaceAll('_', ' ');
