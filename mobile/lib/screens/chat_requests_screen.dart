import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/chat_socket.dart';
import '../api/pulse_api.dart';
import '../widgets/chat_widgets.dart';
import '../widgets/person_widgets.dart';
import 'chat_thread_screen.dart';

/// Page 21: incoming and outgoing chat requests with accept, decline, block
/// and report actions. The card is reused on the Messages dashboard tab.
class ChatRequestCard extends StatefulWidget {
  const ChatRequestCard({
    super.key,
    required this.summary,
    this.onOpen,
    this.onChanged,
  });

  final Map<String, dynamic> summary;
  final void Function(Map<String, dynamic> conversationInfo)? onOpen;
  final VoidCallback? onChanged;

  @override
  State<ChatRequestCard> createState() => _ChatRequestCardState();
}

class _ChatRequestCardState extends State<ChatRequestCard> {
  String? _busy;

  Map<String, dynamic> get _summary => widget.summary;
  String get _conversationId => _summary['id'] as String;
  Map<String, dynamic> get _user => chatOtherUser(_summary);
  String get _name => chatUserName(_user);
  bool get _incoming => _summary['incomingRequest'] == true;
  bool get _online => chatIsOnline(_user, context.read<ChatRealtime>());

  Future<void> _run(String action, Future<void> Function() task) async {
    if (_busy != null) return;
    setState(() => _busy = action);
    try {
      await task();
    } catch (error) {
      if (mounted) chatSnack(context, pulseErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _accept() async {
    await _run('accept', () async {
      final api = context.read<PulseApi>();
      final realtime = context.read<ChatRealtime>();
      final info = await api.acceptChatRequest(_conversationId);
      if (!mounted) return;
      final conversation = info['conversation'] is Map
          ? Map<String, dynamic>.from(info['conversation'] as Map)
          : <String, dynamic>{..._summary, 'requestStatus': 'ACCEPTED', 'isRequest': false, 'incomingRequest': false, 'canSend': true};
      chatSnack(context, 'Request accepted — say hello to $_name');
      widget.onChanged?.call();
      if (widget.onOpen != null) {
        widget.onOpen!(info);
      } else {
        realtime.removeConversation(_conversationId);
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => ChatThreadScreen(conversation: conversation)),
        );
        widget.onChanged?.call();
      }
    });
  }

  Future<void> _decline() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Decline request?'),
        content: Text('$_name will not be able to message you unless you message them first.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Decline')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run('decline', () async {
      final api = context.read<PulseApi>();
      final realtime = context.read<ChatRealtime>();
      await api.declineChatRequest(_conversationId);
      if (!mounted) return;
      realtime.removeConversation(_conversationId);
      chatSnack(context, 'Request declined');
      widget.onChanged?.call();
    });
  }

  Future<void> _withdraw() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Withdraw request?'),
        content: Text('Your message request to $_name will be removed.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Withdraw')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run('withdraw', () async {
      final api = context.read<PulseApi>();
      final realtime = context.read<ChatRealtime>();
      await api.deleteConversation(_conversationId);
      if (!mounted) return;
      realtime.removeConversation(_conversationId);
      chatSnack(context, 'Request withdrawn');
      widget.onChanged?.call();
    });
  }

  Future<void> _block() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Block $_name?'),
        content: const Text(
          'They will no longer be able to message you or start new chats, and this conversation will be removed from both inboxes.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFC0392B)),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Block'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run('block', () async {
      final api = context.read<PulseApi>();
      final realtime = context.read<ChatRealtime>();
      await api.blockConversationUser(_conversationId);
      if (!mounted) return;
      realtime.removeConversation(_conversationId);
      chatSnack(context, '$_name has been blocked');
      widget.onChanged?.call();
    });
  }

  Future<void> _report() async {
    final api = context.read<PulseApi>();
    final realtime = context.read<ChatRealtime>();
    final submitted = await showChatReportSheet(
      context,
      targetName: _name,
      onSubmit: (reason, details, block) async {
        await api.reportConversationUser(
          _conversationId,
          reason: reason,
          details: details,
          block: block,
        );
        if (block) realtime.removeConversation(_conversationId);
      },
    );
    if (!submitted || !mounted) return;
    chatSnack(context, 'Report submitted. Thank you for keeping Pulse safe.');
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final user = chatUserWithPresence(_user, context.read<ChatRealtime>());
    final last = _summary['lastMessage'] is Map
        ? Map<String, dynamic>.from(_summary['lastMessage'] as Map)
        : null;
    final preview = last?['preview'] as String? ?? 'Wants to start a chat with you';
    final original = last?['originalPreview'] as String?;
    final translated = last?['translated'] == true && original != null && original != preview;
    final time = chatFormatListTime(_summary['lastMessageAt'] ?? _summary['createdAt']);
    final busy = _busy != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _incoming ? const Color(0xFF6C63FF).withValues(alpha: 0.35) : const Color(0xFFE3E5EC),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PersonAvatar(user: user, radius: 25),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            _name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5),
                          ),
                        ),
                        if (_online) ...[
                          const SizedBox(width: 6),
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(color: Color(0xFF34C77B), shape: BoxShape.circle),
                          ),
                        ],
                        const Spacer(),
                        if (time.isNotEmpty)
                          Text(time, style: const TextStyle(color: Color(0xFF8A9099), fontSize: 11.5)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '@${_user['username'] ?? ''}',
                      style: const TextStyle(color: Color(0xFF777C86), fontSize: 12.5),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_incoming)
                          Container(
                            margin: const EdgeInsets.only(top: 1, right: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEDEAFD),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'REQUEST',
                              style: TextStyle(
                                color: Color(0xFF5A50C9),
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                preview,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Color(0xFF3E4350), fontSize: 13.5, height: 1.3),
                              ),
                              if (translated)
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                    'Original: $original',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Color(0xFF8A9099), fontSize: 11.5, fontStyle: FontStyle.italic),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_incoming)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: busy ? null : _accept,
                  icon: _busy == 'accept'
                      ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Accept'),
                ),
                OutlinedButton.icon(
                  onPressed: busy ? null : _decline,
                  icon: _busy == 'decline'
                      ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Decline'),
                ),
                IconButton(
                  tooltip: 'Block $_name',
                  onPressed: busy ? null : _block,
                  icon: const Icon(Icons.block_rounded, color: Color(0xFFC0392B)),
                ),
                IconButton(
                  tooltip: 'Report $_name',
                  onPressed: busy ? null : _report,
                  icon: const Icon(Icons.flag_outlined, color: Color(0xFF6B7180)),
                ),
              ],
            )
          else
            Row(
              children: [
                const Icon(Icons.hourglass_top_rounded, size: 16, color: Color(0xFF8A9099)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Waiting for $_name to accept',
                    style: const TextStyle(color: Color(0xFF6B7180), fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton.icon(
                  onPressed: busy ? null : _withdraw,
                  icon: const Icon(Icons.undo_rounded, size: 17),
                  label: const Text('Withdraw'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class ChatRequestsScreen extends StatefulWidget {
  const ChatRequestsScreen({super.key});

  @override
  State<ChatRequestsScreen> createState() => _ChatRequestsScreenState();
}

class _ChatRequestsScreenState extends State<ChatRequestsScreen> {
  Map<String, dynamic>? _data;
  Object? _error;
  bool _loading = true;
  Timer? _debounce;
  final List<StreamSubscription<dynamic>> _subs = [];
  ChatRealtime? _realtime;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final realtime = context.read<ChatRealtime>();
    if (_realtime != realtime) {
      _realtime = realtime;
      _subs.add(realtime.messages.listen((_) => _scheduleReload()));
      _subs.add(realtime.conversationEvents.listen((_) => _scheduleReload()));
      _load();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final sub in _subs) {
      sub.cancel();
    }
    super.dispose();
  }

  void _scheduleReload() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () => _load(silent: true));
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<PulseApi>().getChatRequests();
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      if (silent && _data != null) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _openThread(Map<String, dynamic> info) async {
    final summary = info['conversation'] is Map
        ? Map<String, dynamic>.from(info['conversation'] as Map)
        : null;
    if (summary == null) {
      await _load(silent: true);
      return;
    }
    _realtime?.removeConversation(summary['id'] as String);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ChatThreadScreen(conversation: summary)),
    );
    if (mounted) await _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final incoming = (_data?['incoming'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final outgoing = (_data?['outgoing'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chat requests'),
        actions: [
          IconButton(
            tooltip: 'Refresh requests',
            onPressed: () => _load(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading && _data == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _data == null
              ? Center(
                  child: ChatErrorState(
                    message: pulseErrorMessage(_error!, fallback: 'Could not load chat requests.'),
                    onRetry: _load,
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => _load(silent: true),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F1FF),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.shield_outlined, size: 20, color: Color(0xFF5A50C9)),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Message requests keep your inbox calm. People you have not chatted with yet appear here until you accept, decline, block or report them.',
                                style: TextStyle(color: Color(0xFF4A4470), fontSize: 12.5, height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      ChatSectionLabel(text: 'INCOMING (${incoming.length})'),
                      if (incoming.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 18),
                          child: Center(
                            child: Text(
                              'No incoming requests right now',
                              style: TextStyle(color: Color(0xFF777C86)),
                            ),
                          ),
                        )
                      else
                        ...incoming.map(
                          (summary) => ChatRequestCard(
                            key: ValueKey('in-${summary['id']}'),
                            summary: summary,
                            onChanged: () => _load(silent: true),
                            onOpen: _openThread,
                          ),
                        ),
                      const SizedBox(height: 6),
                      ChatSectionLabel(text: 'SENT BY YOU (${outgoing.length})'),
                      if (outgoing.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 18),
                          child: Center(
                            child: Text(
                              'You have no pending sent requests',
                              style: TextStyle(color: Color(0xFF777C86)),
                            ),
                          ),
                        )
                      else
                        ...outgoing.map(
                          (summary) => ChatRequestCard(
                            key: ValueKey('out-${summary['id']}'),
                            summary: summary,
                            onChanged: () => _load(silent: true),
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}
