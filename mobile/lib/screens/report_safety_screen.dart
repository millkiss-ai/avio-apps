import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';

const _muted = Color(0xFF777C86);
const _primary = Color(0xFF2AA4E8);

const _reportReasons = [
  {'value': 'FAKE_PROFILE', 'label': 'Fake profile'},
  {'value': 'HARASSMENT', 'label': 'Harassment'},
  {'value': 'INAPPROPRIATE_PHOTO', 'label': 'Inappropriate photograph'},
  {'value': 'INAPPROPRIATE_MESSAGE', 'label': 'Inappropriate message'},
  {'value': 'SUSPICIOUS_ACTIVITY', 'label': 'Suspicious activity'},
];

/// Page 53 — Report & Safety Centre: submit reports for various reasons.
class ReportSafetyScreen extends StatefulWidget {
  const ReportSafetyScreen({super.key, this.reportedUserId});

  final String? reportedUserId;

  @override
  State<ReportSafetyScreen> createState() => _ReportSafetyScreenState();
}

class _ReportSafetyScreenState extends State<ReportSafetyScreen> {
  String? _reason;
  final _detailsController = TextEditingController();
  final _userIdController = TextEditingController();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.reportedUserId != null) {
      _userIdController.text = widget.reportedUserId!;
    }
  }

  @override
  void dispose() {
    _detailsController.dispose();
    _userIdController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final userId = _userIdController.text.trim();
    if (userId.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Enter a user ID to report.')));
      return;
    }
    if (_reason == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Select a reason.')));
      return;
    }
    setState(() => _submitting = true);
    try {
      await context.read<PulseApi>().reportUser(
        reportedUserId: userId,
        reason: _reason!,
        details: _detailsController.text,
      );
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Report submitted. Our team will review it.')));
      _detailsController.clear();
      _reason = null;
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(pulseErrorMessage(e, fallback: 'Could not submit report.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Report & safety centre')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F1FF),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.shield_rounded, color: _primary, size: 22),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Report fake profiles, harassment, inappropriate content, or suspicious activity. Our moderation team reviews every report.',
                    style: TextStyle(color: Color(0xFF4A4470), fontSize: 12.8, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _userIdController,
            decoration: const InputDecoration(
              labelText: 'User ID to report',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Reason', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          ..._reportReasons.map((r) => RadioListTile<String>(
                title: Text(r['label']!),
                value: r['value']!,
                groupValue: _reason,
                onChanged: (v) => setState(() => _reason = v),
              )),
          const SizedBox(height: 16),
          TextField(
            controller: _detailsController,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Additional details (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Submit report'),
          ),
        ],
      ),
    );
  }
}
