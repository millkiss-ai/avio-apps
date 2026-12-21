import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/person_widgets.dart';
import 'chat_thread_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  Future<List<dynamic>>? _conversations;
  final _searchController = TextEditingController();
  bool _starting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _conversations ??= context.read<PulseApi>().getConversations();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshConversations() async {
    setState(() => _conversations = context.read<PulseApi>().getConversations());
    await _conversations;
  }

  Future<void> _openConversation(Map<String, dynamic> conversation) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatThreadScreen(conversation: conversation),
      ),
    );
    if (mounted) _refreshConversations();
  }

  Future<void> _startChat() async {
    final search = _searchController.text.trim();
    if (search.isEmpty || _starting) return;
    setState(() => _starting = true);
    try {
      final users = await context.read<PulseApi>().getDiscover(search);
      if (!mounted) return;
      if (users.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No matching person found')),
        );
        return;
      }
      final user = users.first as Map<String, dynamic>;
      if (user['id'] == context.read<PulseApi>().currentUser?['id']) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('That is your own profile')),
        );
        return;
      }
      final conversation = await context.read<PulseApi>().startConversation(user['id'] as String);
      if (!mounted) return;
      _searchController.clear();
      await _openConversation(conversation);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not start that chat')),
        );
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _refreshConversations,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Chats',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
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
                onPressed: _starting ? null : _startChat,
                icon: _starting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.arrow_forward_rounded),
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
              if (snapshot.hasError) {
                return const Padding(
                  padding: EdgeInsets.only(top: 80),
                  child: Center(child: Text('Could not load conversations')),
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
                  final last = messages.isNotEmpty ? messages.first as Map<String, dynamic> : null;
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                    leading: PersonAvatar(user: user, radius: 27),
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
}
