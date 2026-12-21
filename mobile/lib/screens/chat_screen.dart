import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../api/pulse_api.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  Future<List<dynamic>>? _conversations;
  Map<String, dynamic>? _activeConversation;
  Future<List<dynamic>>? _messages;
  final _messageController = TextEditingController();
  final _searchController = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _conversations ??= context.read<PulseApi>().getConversations();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _openConversation(Map<String, dynamic> conversation) {
    setState(() {
      _activeConversation = conversation;
      _messages = context.read<PulseApi>().getMessages(conversation['id'] as String);
    });
  }

  Future<void> _refreshConversations() async {
    setState(() => _conversations = context.read<PulseApi>().getConversations());
  }

  Future<void> _sendMessage() async {
    final conversation = _activeConversation;
    final text = _messageController.text.trim();
    if (conversation == null || text.isEmpty) return;
    await context.read<PulseApi>().sendConversationMessage(
      conversation['id'] as String,
      text,
    );
    _messageController.clear();
    setState(() {
      _messages = context.read<PulseApi>().getMessages(conversation['id'] as String);
    });
  }

  Future<void> _startChat() async {
    final search = _searchController.text.trim();
    if (search.isEmpty) return;
    final users = await context.read<PulseApi>().getDiscover(search);
    if (!mounted || users.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No matching person found')),
        );
      }
      return;
    }
    final user = users.first as Map<String, dynamic>;
    final conversation = await context.read<PulseApi>().startConversation(user['id'] as String);
    await _refreshConversations();
    _openConversation(conversation);
  }

  @override
  Widget build(BuildContext context) {
    final active = _activeConversation;
    if (active != null) return _buildChat(active);
    return RefreshIndicator(
      onRefresh: _refreshConversations,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Chats',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchController,
            onSubmitted: (_) => _startChat(),
            decoration: InputDecoration(
              hintText: 'Find a person to message',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(
                tooltip: 'Start chat',
                onPressed: _startChat,
                icon: const Icon(Icons.arrow_forward_rounded),
              ),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FutureBuilder<List<dynamic>>(
            future: _conversations,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.only(top: 80),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final conversations = snapshot.data ?? [];
              if (conversations.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.only(top: 80),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.forum_outlined, size: 52, color: Color(0xFF969BA7)),
                        SizedBox(height: 12),
                        Text('No conversations yet'),
                        Text('Search for someone to start chatting'),
                      ],
                    ),
                  ),
                );
              }
              return Column(
                children: conversations.map((item) {
                  final conversation = item as Map<String, dynamic>;
                  final members = conversation['members'] as List<dynamic>? ?? [];
                  final currentId = context.read<PulseApi>().currentUser?['id'];
                  final other = members.cast<Map<String, dynamic>>().firstWhere(
                        (member) => member['userId'] != currentId,
                        orElse: () => members.isNotEmpty
                            ? members.first as Map<String, dynamic>
                            : <String, dynamic>{},
                      );
                  final user = other['user'] as Map<String, dynamic>? ?? {};
                  final profile = user['profile'] as Map<String, dynamic>? ?? {};
                  final name = profile['displayName'] as String? ??
                      user['username'] as String? ??
                      'Chat';
                  final messages = conversation['messages'] as List<dynamic>? ?? [];
                  final last = messages.isNotEmpty
                      ? messages.first as Map<String, dynamic>
                      : null;
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                    leading: CircleAvatar(
                      radius: 27,
                      backgroundColor: const Color(0xFFEDEAFD),
                      child: Text(
                        name.substring(0, 1).toUpperCase(),
                        style: const TextStyle(
                          color: Color(0xFF594F91),
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    title: Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(last?['text'] as String? ?? 'Start the conversation'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _openConversation(conversation),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildChat(Map<String, dynamic> conversation) {
    final members = conversation['members'] as List<dynamic>? ?? [];
    final currentId = context.read<PulseApi>().currentUser?['id'];
    final other = members.cast<Map<String, dynamic>>().firstWhere(
          (member) => member['userId'] != currentId,
          orElse: () => members.isNotEmpty
              ? members.first as Map<String, dynamic>
              : <String, dynamic>{},
        );
    final user = other['user'] as Map<String, dynamic>? ?? {};
    final profile = user['profile'] as Map<String, dynamic>? ?? {};
    final name = profile['displayName'] as String? ??
        user['username'] as String? ??
        'Chat';
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => setState(() => _activeConversation = null),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: const Color(0xFFEDEAFD),
              child: Text(name.substring(0, 1).toUpperCase()),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontSize: 16)),
                const Text('Active now', style: TextStyle(fontSize: 12, color: Color(0xFF5DBF83))),
              ],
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
                final messages = snapshot.data ?? [];
                if (messages.isEmpty) {
                  return const Center(child: Text('Say hello'));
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
                          color: mine
                              ? const Color(0xFF6C63FF)
                              : const Color(0xFFF0F1F5),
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
                      controller: _messageController,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: const InputDecoration(
                        hintText: 'Write a message...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sendMessage,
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
