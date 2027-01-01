import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/pulse_api.dart';
import '../../utils/economy_helpers.dart';
import 'admin_dashboard_screen.dart';

/// Admin moderation queue: review user, post and chat reports and take action.
class AdminReportsTab extends StatefulWidget {
  const AdminReportsTab({super.key});

  @override
  State<AdminReportsTab> createState() => _AdminReportsTabState();
}

class _AdminReportsTabState extends State<AdminReportsTab> {
  String _status = 'OPEN';
  bool _loading = true;
  String? _error;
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
      final data = await context.read<PulseApi>().adminListReports(status: _status, take: 50);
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
        _error = pulseErrorMessage(e, fallback: 'Could not load reports.');
      });
    }
  }

  Future<void> _resolve(Map<String, dynamic> report, String action) async {
    final controller = TextEditingController();
    final isDestructive = action != 'DISMISS' && action != 'WARN';
    final title = switch (action) {
      'DISMISS' => 'Dismiss report',
      'WARN' => 'Warn user',
      'REMOVE_POST' => 'Remove post',
      'SUSPEND_USER' => 'Suspend user',
      'BAN_USER' => 'Ban user',
      _ => 'Resolve report',
    };
    final confirmLabel = switch (action) {
      'DISMISS' => 'Dismiss',
      'WARN' => 'Send warning',
      'REMOVE_POST' => 'Remove post',
      'SUSPEND_USER' => 'Suspend user',
      'BAN_USER' => 'Ban user',
      _ => 'Confirm',
    };
    final note = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isDestructive
                  ? 'This immediately restricts the reported content or account. The action is logged in the admin audit trail.'
                  : 'The report will be closed and the action logged in the admin audit trail.',
              style: const TextStyle(fontSize: 13, color: adminMuted),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('admin-report-note'),
              controller: controller,
              maxLength: 300,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancel')),
          FilledButton(
            key: const ValueKey('admin-report-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
            style: isDestructive
                ? FilledButton.styleFrom(backgroundColor: const Color(0xFFD93025))
                : null,
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    if (note == null || !mounted) return;
    setState(() => _busyId = report['id'] as String?);
    try {
      final result = await context.read<PulseApi>().adminResolveReport(
            report['id'] as String,
            action: action,
            note: note,
          );
      if (!mounted) return;
      final already = result['alreadyProcessed'] == true;
      final message = already
          ? 'Report was already resolved.'
          : switch (action) {
              'DISMISS' => 'Report dismissed.',
              'WARN' => 'Warning recorded for the reported user.',
              'REMOVE_POST' => 'Post removed and report closed.',
              'SUSPEND_USER' => 'User suspended and report closed.',
              'BAN_USER' => 'User banned and report closed.',
              _ => 'Report resolved.',
            };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = pulseErrorMessage(e, fallback: 'Could not resolve the report.'));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(pulseErrorMessage(e, fallback: 'Could not resolve the report.'))),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  String? _busyId;

  String _filterLabel(String status) {
    final count = _counts[status];
    final label = switch (status) {
      'OPEN' => 'Open',
      'RESOLVED' => 'Resolved',
      'DISMISSED' => 'Dismissed',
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
                      for (final status in const ['OPEN', 'RESOLVED', 'DISMISSED', 'ALL'])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            key: ValueKey('admin-report-filter-$status'),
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
                key: const ValueKey('admin-report-refresh'),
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
          if (_error != null) _ReportBanner(text: _error!),
          if (_items.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: adminCardBorder),
              ),
              child: Text(
                _status == 'ALL' ? 'No reports have been filed yet.' : 'No $_status reports.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: adminMuted, fontWeight: FontWeight.w700),
              ),
            )
          else ...[
            Text(
              'Showing ${_items.length} of $_total report${_total == 1 ? '' : 's'}',
              style: const TextStyle(color: adminMuted, fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (final report in _items) ...[
              _ReportCard(
                report: report,
                busy: _busyId == report['id'],
                onAction: (action) => _resolve(report, action),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ],
      ),
    );
  }
}

class _ReportBanner extends StatelessWidget {
  const _ReportBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(color: const Color(0xFFFDECEA), borderRadius: BorderRadius.circular(14)),
      child: Text(text, style: const TextStyle(color: Color(0xFFD93025), fontWeight: FontWeight.w700, fontSize: 12.5)),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.report, required this.busy, required this.onAction});

  final Map<String, dynamic> report;
  final bool busy;
  final ValueChanged<String> onAction;

  String _label(String? raw) {
    final value = (raw ?? '').trim();
    if (value.isEmpty) return 'Other';
    final words = value.replaceAll('_', ' ').toLowerCase();
    return words[0].toUpperCase() + words.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final id = stringOrNull(report['id']) ?? '';
    final status = stringOrNull(report['status']) ?? 'OPEN';
    final reason = _label(stringOrNull(report['reason']));
    final details = stringOrNull(report['details']);
    final reported = mapOf(report['reportedUser']);
    final reporter = mapOf(report['reporter']);
    final post = mapOf(report['post']);
    final postText = stringOrNull(post['text']);
    final isOpen = status == 'OPEN';
    final statusColor = switch (status) {
      'RESOLVED' => const Color(0xFF1F8A5B),
      'DISMISSED' => adminMuted,
      _ => const Color(0xFFD93025),
    };
    return Container(
      key: ValueKey('admin-report-card-$id'),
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
                  reason,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: adminInk),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.11), borderRadius: BorderRadius.circular(999)),
                child: Text(status, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: statusColor)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Reported @${stringOrNull(reported['username']) ?? 'user'}${stringOrNull(reported['displayName']) != null ? ' (${reported['displayName']})' : ''}'
            '${stringOrNull(reported['status']) != null ? ' \u2022 ${reported['status']}' : ''}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: adminInk),
          ),
          Text(
            'By @${stringOrNull(reporter['username']) ?? 'unknown'} \u2022 ${formatEconomyDate(report['createdAt'])}',
            style: const TextStyle(color: adminMuted, fontSize: 11.5),
          ),
          if (details != null && details.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(details, style: const TextStyle(color: adminInk, fontSize: 12.5, height: 1.35)),
          ],
          if (postText != null && postText.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: adminPageBg, borderRadius: BorderRadius.circular(12)),
              child: Text(
                'Post: "$postText"',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: adminInk, fontSize: 12, fontStyle: FontStyle.italic),
              ),
            ),
          ],
          if (isOpen) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: ValueKey('admin-report-action-$id-DISMISS'),
                  onPressed: busy ? null : () => onAction('DISMISS'),
                  child: const Text('Dismiss'),
                ),
                OutlinedButton(
                  key: ValueKey('admin-report-action-$id-WARN'),
                  onPressed: busy ? null : () => onAction('WARN'),
                  child: const Text('Warn'),
                ),
                if (stringOrNull(post['id']) != null)
                  OutlinedButton(
                    key: ValueKey('admin-report-action-$id-REMOVE_POST'),
                    onPressed: busy ? null : () => onAction('REMOVE_POST'),
                    child: const Text('Remove post'),
                  ),
                OutlinedButton(
                  key: ValueKey('admin-report-action-$id-SUSPEND_USER'),
                  onPressed: busy ? null : () => onAction('SUSPEND_USER'),
                  child: const Text('Suspend user'),
                ),
                FilledButton(
                  key: ValueKey('admin-report-action-$id-BAN_USER'),
                  onPressed: busy ? null : () => onAction('BAN_USER'),
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD93025)),
                  child: const Text('Ban user'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
