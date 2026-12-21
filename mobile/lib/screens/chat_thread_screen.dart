import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/person_widgets.dart';

class ChatThreadScreen extends StatefulWidget {
  const ChatThreadScreen({super.key, required this.conversation});

  final Map<String, dynamic> conversation;

  @override
  State<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends State<ChatThreadScreen> {
  Future<List<dynamic>>? _messages;
  final _controller = TextEditingController();
  bool _sending = false;

  String get _conversationId => widget.conversation['id'] as String;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messages ??= context.read<PulseApi>().getMessages(_conversationId);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    setState(() {
      _messages = context.read<PulseApi>().getMessages(_conversationId);
    });
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await context.read<PulseApi>().sendConversationMessage(_conversationId, text);
      _controller.clear();
      if (!mounted) return;
      await _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Message could not be sent')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final members = widget.conversation['members'] as List<dynamic>? ?? [];
    final currentId = context.read<PulseApi>().currentUser?['id'];
    final other = members.cast<Map<String, dynamic>>().firstWhere(
          (member) => member['userId'] != currentId,
          orElse: () => members.isNotEmpty
              ? members.first as Map<String, dynamic>
              : <String, dynamic>{},
        );
    final user = other['user'] as Map<String, dynamic>? ?? {};
    final profile = user['profile'] as Map<String, dynamic>? ?? {};
    final name = profile['displayName'] as String? ?? user['username'] as String? ?? 'Chat';

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            PersonAvatar(user: user, radius: 18, showOnlineDot: false),
            const SizedBox(width: 10),
            Expanded(
              child: Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: FutureBuilder<List<dynamic>>(
              future: _messages,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Could not load messages'),
                        const SizedBox(height: 8),
                        OutlinedButton(onPressed: _reload, child: const Text('Retry')),
                      ],
                    ),
                  );
                }
                final messages = snapshot.data ?? [];
                if (messages.isEmpty) {
                  return Center(child: Text('Say hello to $name'));
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index] as Map<String, dynamic>;
                    final senderId = message['senderId'] as String?;
                    final mine = senderId == context.read<PulseApi>().currentUser?['id'];
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 280),
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: mine ? const Color(0xFF6C63FF) : const Color(0xFFF0F1F5),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          message['text'] as String? ?? '',
                          style: TextStyle(color: mine ? Colors.white : Colors.black87),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Write a message...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Send message',
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
