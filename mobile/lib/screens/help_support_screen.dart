import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';

const _muted = Color(0xFF777C86);
const _primary = Color(0xFF2AA4E8);

const _ticketTypes = [
  {'value': 'CONTACT_SUPPORT', 'label': 'Contact support'},
  {'value': 'COMPLAINT', 'label': 'Submit complaint'},
  {'value': 'TECHNICAL_ISSUE', 'label': 'Report technical issue'},
];

/// Page 57 — Help & Support: FAQs, contact support, submit complaint, report
/// technical issue, customer service.
class HelpSupportScreen extends StatefulWidget {
  const HelpSupportScreen({super.key});

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen> {
  String _ticketType = 'CONTACT_SUPPORT';
  final _subjectController = TextEditingController();
  final _messageController = TextEditingController();
  bool _submitting = false;
  List<Map<String, dynamic>> _tickets = const [];
  bool _loadingTickets = true;

  @override
  void initState() {
    super.initState();
    _loadTickets();
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _loadTickets() async {
    try {
      final data = await context.read<PulseApi>().getSupportTickets();
      if (!mounted) return;
      final items = (data['items'] as List? ?? const []).whereType<Map<String, dynamic>>().toList();
      setState(() { _tickets = items; _loadingTickets = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _loadingTickets = false; });
    }
  }

  Future<void> _submit() async {
    final subject = _subjectController.text.trim();
    final message = _messageController.text.trim();
    if (subject.isEmpty || message.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Subject and message are required.')));
      return;
    }
    setState(() => _submitting = true);
    try {
      await context.read<PulseApi>().createSupportTicket(type: _ticketType, subject: subject, message: message);
      if (!mounted) return;
      setState(() => _submitting = false);
      _subjectController.clear();
      _messageController.clear();
      _loadTickets();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Ticket submitted. We will get back to you.')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(pulseErrorMessage(e, fallback: 'Could not submit ticket.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Help & support')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // FAQ section
          const Text('Frequently asked questions', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 8),
          _faq('How do I reset my password?', 'Go to Settings > Security settings > Change password.'),
          _faq('How do I block a user?', 'Go to Privacy settings > Blocked users, or long-press a user profile.'),
          _faq('How do I report inappropriate content?', 'Use the Report option on any post, message, or profile.'),
          _faq('How do I delete my account?', 'Contact support for account deletion requests.'),
          const SizedBox(height: 24),
          // Contact support form
          const Text('Contact support', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _ticketType,
            decoration: const InputDecoration(labelText: 'Type', border: OutlineInputBorder()),
            items: _ticketTypes.map((t) => DropdownMenuItem(value: t['value'], child: Text(t['label']!))).toList(),
            onChanged: (v) => setState(() => _ticketType = v ?? 'CONTACT_SUPPORT'),
          ),
          const SizedBox(height: 8),
          TextField(controller: _subjectController, decoration: const InputDecoration(labelText: 'Subject', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: _messageController, maxLines: 4, decoration: const InputDecoration(labelText: 'Message', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Submit'),
          ),
          const SizedBox(height: 24),
          // Previous tickets
          const Text('Your tickets', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 8),
          if (_loadingTickets)
            const Center(child: CircularProgressIndicator())
          else if (_tickets.isEmpty)
            Text('No tickets yet.', style: TextStyle(color: _muted))
          else
            ..._tickets.map((t) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(t['subject'] as String? ?? ''),
                    subtitle: Text('${t['type']} • ${t['status']}', style: TextStyle(color: _muted, fontSize: 12)),
                  ),
                )),
          const SizedBox(height: 16),
          // Customer service
          Card(
            child: ListTile(
              leading: const Icon(Icons.email_rounded, color: _primary),
              title: const Text('Customer service', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('support@pulse.local', style: TextStyle(color: _muted, fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _faq(String question, String answer) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        title: Text(question, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        children: [Padding(padding: const EdgeInsets.all(16), child: Text(answer, style: TextStyle(color: _muted)))],
      ),
    );
  }
}
