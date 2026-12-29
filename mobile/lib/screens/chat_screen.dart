import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/chat_socket.dart';
import '../api/pulse_api.dart';
import '../widgets/chat_widgets.dart';
import '../widgets/person_widgets.dart';
import 'chat_requests_screen.dart';
import 'chat_thread_screen.dart';
import 'conversation_info_screen.dart';
import 'user_search_screen.dart';

/// Page 19: Messages dashboard — all conversations, new messages, unread
/// messages, recent conversations, online contacts, message requests and
/// conversation search with live updates from [ChatRealtime].
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _searchController = TextEditingController();
  Map<String, dynamic>? _data;
  Object? _error;
  bool _loading = true;
  bool _refreshing = false;
  String _tab = 'all';
  String _query = '';
  Timer? _searchDebounce;
  Timer? _reloadDebounce;
  final List<StreamSubscription<dynamic>> _subs = [];
  ChatRealtime? _realtime;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final realtime = context.read<ChatRealtime>();
    if (_realtime != realtime) {
      for (final sub in _subs) {
        sub.cancel();
      }
      _subs.clear();
      _realtime = realtime;
      _subs.add(realtime.messages.listen((_) => _scheduleReload()));
      _subs.add(realtime.conversationEvents.listen((_) => _scheduleReload()));
      _subs.add(realtime.reads.listen((_) => _scheduleReload()));
      _subs.add(realtime.messageUpdates.listen((_) => _scheduleReload()));
      _load();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _reloadDebounce?.cancel();
    for (final sub in _subs) {
      sub.cancel();
    }
    _searchController.dispose();
    super.dispose();
  }

  void _scheduleReload() {
    _reloadDebounce?.cancel();
    _reloadDebounce = Timer(const Duration(milliseconds: 220), () => _load(silent: true));
  }

  Future<void> _load({bool silent = false}) async {
    if (mounted) {
      setState(() {
        if (silent) {
          _refreshing = true;
        } else {
          _loading = true;
          _error = null;
        }
      });
    }
    final query = _query;
    try {
      final data = await context.read<PulseApi>().getChatDashboard(q: query.isEmpty ? null : query);
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = null;
        _loading = false;
        _refreshing = false;
      });
      // Only seed unread badges from an unfiltered, authoritative snapshot.
      if (query.isEmpty && query == _query) {
        context.read<ChatRealtime>().seedDashboard(data);
      }
    } catch (error) {
      if (!mounted) return;
      if (silent && _data != null) {
        setState(() => _refreshing = false);
        return;
      }
      setState(() {
        _error = error;
        _loading = false;
        _refreshing = false;
      });
    }
  }

  void _onSearchChanged(String value) {
    final query = value.trim();
    setState(() {
      _query = query;
      if (query.isNotEmpty && _tab != 'all' && _tab != 'requests') _tab = 'all';
    });
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 320), () => _load(silent: _data != null));
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() => _query = '');
    _load(silent: _data != null);
  }

  Future<void> _openNewChat() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const UserSearchScreen()),
    );
    if (mounted) _load(silent: true);
  }

  Future<void> _openRequests() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ChatRequestsScreen()),
    );
    if (mounted) _load(silent: true);
  }

  Future<void> _openThread(Map<String, dynamic> summary, {String? highlightMessageId}) async {
    context.read<ChatRealtime>().setConversationRead(summary['id'] as String? ?? '');
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatThreadScreen(
          conversation: summary,
          highlightMessageId: highlightMessageId,
        ),
      ),
    );
    if (mounted) _load(silent: true);
  }

  Future<void> _openInfo(Map<String, dynamic> summary) async {
    final result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute<dynamic>(
        builder: (_) => ConversationInfoScreen(
          conversationId: summary['id'] as String,
          initialSummary: summary,
        ),
      ),
    );
    if (!mounted) return;
    if (result is Map && result['highlightMessageId'] is String) {
      await _load(silent: true);
      if (!mounted) return;
      await _openThread(summary, highlightMessageId: result['highlightMessageId'] as String);
      return;
    }
    await _load(silent: true);
  }

  Future<void> _toggleMute(Map<String, dynamic> summary) async {
    final id = summary['id'] as String;
    final muted = summary['muted'] == true;
    try {
      await context.read<PulseApi>().updateConversationSettings(id, muted: !muted);
      if (!mounted) return;
      chatSnack(context, muted ? 'Notifications unmuted' : 'Notifications muted');
      await _load(silent: true);
    } catch (error) {
      if (mounted) chatSnack(context, pulseErrorMessage(error, fallback: 'Could not update notifications.'));
    }
  }

  Future<void> _deleteConversation(Map<String, dynamic> summary) async {
    final name = chatUserName(chatOtherUser(summary));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete conversation?'),
        content: Text(
          'This removes the conversation with $name from your inbox. New messages from them will bring it back.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFC0392B)),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final api = context.read<PulseApi>();
      await api.deleteConversation(summary['id'] as String);
      if (!mounted) return;
      context.read<ChatRealtime>().removeConversation(summary['id'] as String);
      chatSnack(context, 'Conversation deleted');
      await _load(silent: true);
    } catch (error) {
      if (mounted) chatSnack(context, pulseErrorMessage(error, fallback: 'Could not delete this conversation.'));
    }
  }

  Future<void> _showConversationActions(Map<String, dynamic> summary) async {
    final muted = summary['muted'] == true;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.info_outline_rounded, color: Color(0xFF2AA4E8)),
              title: const Text('Conversation info', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('Profile, search, media, mute and safety'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _openInfo(summary);
              },
            ),
            ListTile(
              leading: Icon(
                muted ? Icons.notifications_active_outlined : Icons.notifications_off_outlined,
                color: const Color(0xFF2AA4E8),
              ),
              title: Text(muted ? 'Unmute notifications' : 'Mute notifications', style: const TextStyle(fontWeight: FontWeight.w700)),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _toggleMute(summary);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFC0392B)),
              title: const Text(
                'Delete conversation',
                style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFFC0392B)),
              ),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _deleteConversation(summary);
              },
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  Map<String, dynamic> _summaryForContact(Map<String, dynamic> contact, List<Map<String, dynamic>> conversations) {
    final id = contact['conversationId'] as String?;
    for (final conversation in conversations) {
      if (conversation['id'] == id) return conversation;
    }
    final user = contact['user'] is Map ? Map<String, dynamic>.from(contact['user'] as Map) : <String, dynamic>{};
    return {
      'id': id ?? '',
      'requestStatus': 'ACCEPTED',
      'muted': false,
      'unreadCount': 0,
      'hasNew': false,
      'isOnline': true,
      'otherUser': user,
      'isRequest': false,
      'incomingRequest': false,
      'canSend': true,
      'lastMessageAt': contact['lastMessageAt'],
    };
  }

  List<Map<String, dynamic>> _maps(dynamic value) {
    if (value is! List) return [];
    return value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final realtime = context.watch<ChatRealtime>();
    final myId = context.read<PulseApi>().currentUser?['id'] as String?;
    final data = _data;
    final conversations = _maps(data?['conversations']);
    final requests = _maps(data?['requests']);
    final sentRequests = _maps(data?['sentRequests']);
    final onlineContacts = _maps(data?['onlineContacts']);
    final counts = data?['counts'] is Map
        ? Map<String, dynamic>.from(data!['counts'] as Map)
        : const <String, dynamic>{};
    int count(String key) => (counts[key] as num?)?.toInt() ?? 0;
    final requestTotal = count('requests') + count('sentRequests');

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search conversations, people or messages',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: _clearSearch,
                      icon: const Icon(Icons.close_rounded),
                    ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _openNewChat,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.add_comment_outlined, size: 17),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('New chat', maxLines: 1, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _openRequests,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: Icon(
                    requestTotal > 0 ? Icons.mark_email_unread_outlined : Icons.mark_email_read_outlined,
                    size: 17,
                    color: requestTotal > 0 ? const Color(0xFF2AA4E8) : null,
                  ),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      requestTotal > 0 ? 'Requests ($requestTotal)' : 'Requests',
                      maxLines: 1,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 40,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _tabChip('all', 'All', count('all'), Icons.forum_outlined),
                  _tabChip('unread', 'Unread', count('unreadConversations'), Icons.mark_chat_unread_outlined),
                  _tabChip('new', 'New', count('newMessages'), Icons.fiber_new_outlined),
                  _tabChip('online', 'Online', count('onlineContacts'), Icons.circle_outlined),
                  _tabChip('requests', 'Requests', requestTotal, Icons.mark_email_unread_outlined),
                ],
              ),
            ),
          ),
          if (_refreshing || (_loading && data != null))
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (_loading && data == null)
            const Padding(
              padding: EdgeInsets.only(top: 70),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null && data == null)
            Center(
              child: ChatErrorState(
                message: pulseErrorMessage(_error!, fallback: 'Could not load your messages.'),
                onRetry: _load,
              ),
            )
          else ..._buildSections(
            context: context,
            realtime: realtime,
            myId: myId,
            conversations: conversations,
            requests: requests,
            sentRequests: sentRequests,
            onlineContacts: onlineContacts,
            counts: counts,
          ),
        ],
      ),
    );
  }

  Widget _tabChip(String key, String label, int count, IconData icon) {
    final selected = _tab == key;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        selected: selected,
        showCheckmark: false,
        onSelected: (_) => setState(() => _tab = key),
        avatar: Icon(
          icon,
          size: 15,
          color: selected ? const Color(0xFF1577B5) : const Color(0xFF6B7180),
        ),
        label: Text('$label $count'),
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
        ),
      ),
    );
  }

  List<Widget> _buildSections({
    required BuildContext context,
    required ChatRealtime realtime,
    required String? myId,
    required List<Map<String, dynamic>> conversations,
    required List<Map<String, dynamic>> requests,
    required List<Map<String, dynamic>> sentRequests,
    required List<Map<String, dynamic>> onlineContacts,
    required Map<String, dynamic> counts,
  }) {
    int count(String key) => (counts[key] as num?)?.toInt() ?? 0;
    final children = <Widget>[];

    Widget threadTile(Map<String, dynamic> summary) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _ConversationTile(
            key: ValueKey('conversation-${summary['id']}'),
            summary: summary,
            realtime: realtime,
            myId: myId,
            onTap: () => _openThread(summary),
            onLongPress: () => _showConversationActions(summary),
          ),
        );

    Widget requestCard(Map<String, dynamic> summary, String prefix) => ChatRequestCard(
          key: ValueKey('$prefix-${summary['id']}'),
          summary: summary,
          onChanged: () => _load(silent: true),
          onOpen: (info) {
            final conversation = info['conversation'];
            if (conversation is Map) {
              _openThread(Map<String, dynamic>.from(conversation));
            }
          },
        );

    // Search mode: show matching conversations and requests together.
    if (_query.isNotEmpty) {
      final sentIds = sentRequests.map((item) => item['id']).toSet();
      final incoming = requests.where((item) => !sentIds.contains(item['id'])).toList();
      final total = conversations.length + incoming.length + sentRequests.length;
      if (total == 0) {
        children.add(
          ChatEmptyState(
            icon: Icons.search_off_rounded,
            title: 'Nothing found',
            subtitle: 'No conversations or requests match "$_query". Try a name, username, message or file name.',
          ),
        );
        return children;
      }
      if (conversations.isNotEmpty) {
        children.add(ChatSectionLabel(text: 'CONVERSATIONS (${conversations.length})'));
        children.addAll(conversations.map(threadTile));
      }
      if (incoming.isNotEmpty) {
        children.add(ChatSectionLabel(text: 'INCOMING REQUESTS (${incoming.length})'));
        children.addAll(incoming.map((item) => requestCard(item, 'search-in')));
      }
      if (sentRequests.isNotEmpty) {
        children.add(ChatSectionLabel(text: 'SENT REQUESTS (${sentRequests.length})'));
        children.addAll(sentRequests.map((item) => requestCard(item, 'search-out')));
      }
      return children;
    }

    // Online contacts strip.
    if (_tab != 'requests' && onlineContacts.isNotEmpty) {
      children.add(ChatSectionLabel(text: 'ONLINE NOW (${onlineContacts.length})'));
      children.add(
        SizedBox(
          height: 92,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 4),
            itemCount: onlineContacts.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final contact = onlineContacts[index];
              final rawUser = contact['user'] is Map
                  ? Map<String, dynamic>.from(contact['user'] as Map)
                  : <String, dynamic>{};
              final user = chatUserWithPresence(rawUser, realtime);
              final name = chatUserName(user);
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  final summary = _summaryForContact(contact, conversations);
                  if ((summary['id'] as String?)?.isNotEmpty == true) _openThread(summary);
                },
                child: SizedBox(
                  width: 72,
                  child: Column(
                    children: [
                      PersonAvatar(user: user, radius: 25),
                      const SizedBox(height: 5),
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
    }

    switch (_tab) {
      case 'unread':
        final unread = conversations.where((c) => ((c['unreadCount'] as num?)?.toInt() ?? 0) > 0).toList();
        children.add(
          ChatSectionLabel(
            text: 'UNREAD CONVERSATIONS (${unread.length})',
            trailing: Text(
              '${count('unreadMessages')} unread message${count('unreadMessages') == 1 ? '' : 's'}',
              style: const TextStyle(color: Color(0xFF8A9099), fontSize: 11.5, fontWeight: FontWeight.w600),
            ),
          ),
        );
        if (unread.isEmpty) {
          children.add(
            const ChatEmptyState(
              icon: Icons.mark_chat_read_outlined,
              title: 'You\'re all caught up',
              subtitle: 'No unread conversations right now. New messages will show up here.',
            ),
          );
        } else {
          children.addAll(unread.map(threadTile));
        }
        break;
      case 'new':
        final fresh = conversations.where((c) => c['hasNew'] == true).toList();
        children.add(ChatSectionLabel(text: 'NEW MESSAGES (${fresh.length})'));
        children.add(
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Conversations where the latest message is from the other person and arrived in the last 24 hours.',
              style: TextStyle(color: Color(0xFF777C86), fontSize: 12, height: 1.35),
            ),
          ),
        );
        if (fresh.isEmpty) {
          children.add(
            const ChatEmptyState(
              icon: Icons.fiber_new_outlined,
              title: 'No new messages',
              subtitle: 'When someone messages you, their conversation appears here for 24 hours.',
            ),
          );
        } else {
          children.addAll(fresh.map(threadTile));
        }
        break;
      case 'online':
        final online = conversations
            .where((c) => chatIsOnline(chatOtherUser(c), realtime))
            .toList();
        children.add(ChatSectionLabel(text: 'ONLINE CONTACTS (${online.length})'));
        if (online.isEmpty) {
          children.add(
            const ChatEmptyState(
              icon: Icons.wifi_tethering_rounded,
              title: 'No one is online right now',
              subtitle: 'People you have accepted chats with will appear here while they are online.',
            ),
          );
        } else {
          children.addAll(online.map(threadTile));
        }
        break;
      case 'requests':
        final incoming = requests;
        children.add(const ChatSectionLabel(text: 'MESSAGE REQUESTS'));
        children.add(
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'People you have not chatted with yet land here first. Accept to reply, or decline, block or report them.',
              style: TextStyle(color: Color(0xFF777C86), fontSize: 12, height: 1.35),
            ),
          ),
        );
        children.add(ChatSectionLabel(text: 'INCOMING (${incoming.length})'));
        if (incoming.isEmpty) {
          children.add(
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Text('No incoming requests', style: TextStyle(color: Color(0xFF777C86))),
              ),
            ),
          );
        } else {
          children.addAll(incoming.map((item) => requestCard(item, 'in')));
        }
        children.add(ChatSectionLabel(text: 'SENT BY YOU (${sentRequests.length})'));
        if (sentRequests.isEmpty) {
          children.add(
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Text('No pending sent requests', style: TextStyle(color: Color(0xFF777C86))),
              ),
            ),
          );
        } else {
          children.addAll(sentRequests.map((item) => requestCard(item, 'out')));
        }
        if (incoming.isEmpty && sentRequests.isEmpty) {
          children.add(
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Center(
                child: FilledButton.tonalIcon(
                  onPressed: _openNewChat,
                  icon: const Icon(Icons.person_search_outlined),
                  label: const Text('Find someone to message'),
                ),
              ),
            ),
          );
        }
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: OutlinedButton.icon(
              onPressed: _openRequests,
              icon: const Icon(Icons.open_in_full_rounded, size: 17),
              label: const Text('Open chat requests'),
            ),
          ),
        );
        break;
      case 'all':
      default:
        children.add(ChatSectionLabel(text: 'RECENT CONVERSATIONS (${conversations.length})'));
        if (conversations.isEmpty) {
          children.add(
            ChatEmptyState(
              icon: Icons.forum_outlined,
              title: _query.isEmpty ? 'No conversations yet' : 'No conversations found',
              subtitle: 'Start a new chat to send a message request. Once they accept, your conversation appears here.',
            ),
          );
          children.add(
            Center(
              child: FilledButton.tonalIcon(
                onPressed: _openNewChat,
                icon: const Icon(Icons.add_comment_outlined),
                label: const Text('Start a new chat'),
              ),
            ),
          );
        } else {
          children.addAll(conversations.map(threadTile));
        }
        break;
    }
    return children;
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    super.key,
    required this.summary,
    required this.realtime,
    required this.myId,
    required this.onTap,
    required this.onLongPress,
  });

  final Map<String, dynamic> summary;
  final ChatRealtime realtime;
  final String? myId;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rawUser = chatOtherUser(summary);
    final user = chatUserWithPresence(rawUser, realtime);
    final name = chatUserName(user);
    final last = summary['lastMessage'] is Map
        ? Map<String, dynamic>.from(summary['lastMessage'] as Map)
        : null;
    final deleted = last?['deleted'] == true;
    final preview = last?['preview'] as String? ?? 'Tap to open the conversation';
    final original = last?['originalPreview'] as String?;
    final translated = last?['translated'] == true && original != null && original != preview;
    final mine = myId != null && last?['senderId'] == myId;
    final muted = summary['muted'] == true;
    final unread = (summary['unreadCount'] as num?)?.toInt() ?? 0;
    final hasNew = summary['hasNew'] == true;
    final time = chatFormatListTime(summary['lastMessageAt'] ?? summary['createdAt']);
    final highlighted = unread > 0 || hasNew;
    final mutedColor = theme.colorScheme.onSurfaceVariant;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(color: Color(0x122A6FA8), blurRadius: 14, offset: Offset(0, 6)),
        ],
      ),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(
            color: unread > 0 ? const Color(0xFF2AA4E8) : const Color(0xFFE2ECF6),
            width: unread > 0 ? 1.6 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Row(
              children: [
                PersonAvatar(user: user, radius: 30),
                const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: highlighted ? FontWeight.w900 : FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        if (muted)
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Icon(Icons.notifications_off_outlined, size: 15, color: mutedColor),
                          ),
                        if (time.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Text(
                            time,
                            style: TextStyle(
                              color: unread > 0 ? const Color(0xFF2AA4E8) : mutedColor,
                              fontSize: 11.5,
                              fontWeight: unread > 0 ? FontWeight.w800 : FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (hasNew)
                          Container(
                            width: 7,
                            height: 7,
                            margin: const EdgeInsets.only(right: 5),
                            decoration: const BoxDecoration(
                              color: Color(0xFF34C77B),
                              shape: BoxShape.circle,
                            ),
                          ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${mine ? 'You: ' : ''}$preview',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: unread > 0 ? theme.colorScheme.onSurface : mutedColor,
                                  fontSize: 13,
                                  fontWeight: highlighted ? FontWeight.w700 : FontWeight.w400,
                                  fontStyle: deleted ? FontStyle.italic : FontStyle.normal,
                                ),
                              ),
                              if (translated)
                                Text(
                                  'Original: $original',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: mutedColor,
                                    fontSize: 11.2,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (unread > 0) ...[
                          const SizedBox(width: 8),
                          ChatUnreadBadge(count: unread, muted: muted),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    );
  }
}
