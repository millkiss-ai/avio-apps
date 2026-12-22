import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/chat_socket.dart';
import '../api/pulse_api.dart';
import '../widgets/chat_widgets.dart';
import '../widgets/person_widgets.dart';
import 'conversation_media_screen.dart';
import 'conversation_search_screen.dart';
import 'translation_settings_screen.dart';
import 'user_profile_screen.dart';

/// Page 22: conversation information — partner profile, message search, media
/// gallery, mute notifications, block/report and delete conversation.
///
/// Pops with `'deleted'` or `'blocked'` when the chat should close, or
/// `{'highlightMessageId': id}` when a search result should be highlighted.
class ConversationInfoScreen extends StatefulWidget {
  const ConversationInfoScreen({
    super.key,
    required this.conversationId,
    this.initialSummary,
  });

  final String conversationId;
  final Map<String, dynamic>? initialSummary;

  @override
  State<ConversationInfoScreen> createState() => _ConversationInfoScreenState();
}

class _ConversationInfoScreenState extends State<ConversationInfoScreen> {
  Map<String, dynamic>? _info;
  Object? _error;
  bool _loading = true;
  bool _muteBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<PulseApi>().getConversationInfo(widget.conversationId);
      if (!mounted) return;
      setState(() {
        _info = data;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      if (silent) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _toggleMute(bool muted) async {
    if (_muteBusy) return;
    setState(() => _muteBusy = true);
    try {
      final data = await context.read<PulseApi>().updateConversationSettings(
            widget.conversationId,
            muted: muted,
          );
      if (!mounted) return;
      setState(() {
        _info = data;
        _muteBusy = false;
      });
      chatSnack(context, muted ? 'Notifications muted for this chat' : 'Notifications unmuted');
    } catch (error) {
      if (!mounted) return;
      setState(() => _muteBusy = false);
      chatSnack(context, pulseErrorMessage(error, fallback: 'Could not update notifications.'));
    }
  }

  Future<void> _openProfile(Map<String, dynamic> user) async {
    final username = user['username'] as String?;
    if (username == null || username.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => UserProfileScreen(username: username)),
    );
    if (mounted) _load(silent: true);
  }

  Future<void> _openSearch(String otherName) async {
    final messageId = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute<dynamic>(
        builder: (_) => ConversationSearchScreen(
          conversationId: widget.conversationId,
          otherName: otherName,
        ),
      ),
    );
    if (!mounted) return;
    if (messageId is String && messageId.isNotEmpty) {
      Navigator.of(context).pop({'highlightMessageId': messageId});
    }
  }

  Future<void> _openMedia(String filter) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ConversationMediaScreen(
          conversationId: widget.conversationId,
          initialFilter: filter,
        ),
      ),
    );
  }

  Future<void> _openTranslation() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const TranslationSettingsScreen()),
    );
    if (mounted) _load(silent: true);
  }

  Future<void> _block(String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Block $name?'),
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
    final api = context.read<PulseApi>();
    final realtime = context.read<ChatRealtime>();
    try {
      await api.blockConversationUser(widget.conversationId);
      realtime.removeConversation(widget.conversationId);
      if (!mounted) return;
      chatSnack(context, '$name has been blocked');
      Navigator.of(context).pop('blocked');
    } catch (error) {
      if (mounted) chatSnack(context, pulseErrorMessage(error, fallback: 'Could not block this user.'));
    }
  }

  Future<void> _report(Map<String, dynamic> user, String name) async {
    final api = context.read<PulseApi>();
    final realtime = context.read<ChatRealtime>();
    List<String> reasons = defaultReportReasons;
    try {
      final options = await api.getChatOptions();
      final raw = options['reportReasons'];
      if (raw is List) {
        final parsed = raw.whereType<String>().where((item) => item.trim().isNotEmpty).toList();
        if (parsed.isNotEmpty) reasons = parsed;
      }
    } catch (_) {
      // Defaults are the same list the server ships with.
    }
    if (!mounted) return;
    final submitted = await showChatReportSheet(
      context,
      targetName: name,
      reasons: reasons,
      onSubmit: (reason, details, block) async {
        await api.reportConversationUser(
          widget.conversationId,
          reason: reason,
          details: details,
          block: block,
        );
        if (block) realtime.removeConversation(widget.conversationId);
        _reportedWithBlock = block;
      },
    );
    if (!submitted || !mounted) return;
    if (_reportedWithBlock) {
      Navigator.of(context).pop('blocked');
      return;
    }
    chatSnack(context, 'Report submitted. Thank you for keeping Pulse safe.');
  }

  bool _reportedWithBlock = false;

  Future<void> _delete(String name) async {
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
    final api = context.read<PulseApi>();
    final realtime = context.read<ChatRealtime>();
    try {
      await api.deleteConversation(widget.conversationId);
      realtime.removeConversation(widget.conversationId);
      if (!mounted) return;
      chatSnack(context, 'Conversation deleted');
      Navigator.of(context).pop('deleted');
    } catch (error) {
      if (mounted) chatSnack(context, pulseErrorMessage(error, fallback: 'Could not delete this conversation.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final realtime = context.watch<ChatRealtime>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Conversation info'),
        actions: [
          IconButton(
            tooltip: 'Reload info',
            onPressed: _loading ? null : () => _load(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading && info == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && info == null
              ? Center(
                  child: ChatErrorState(
                    message: pulseErrorMessage(_error!, fallback: 'Could not load conversation info.'),
                    onRetry: _load,
                  ),
                )
              : _buildContent(info!, realtime),
    );
  }

  Widget _buildContent(Map<String, dynamic> info, ChatRealtime realtime) {
    final user = info['otherUser'] is Map
        ? Map<String, dynamic>.from(info['otherUser'] as Map)
        : chatOtherUser(info['conversation'] is Map ? Map<String, dynamic>.from(info['conversation'] as Map) : const {});
    final userWithPresence = chatUserWithPresence(user, realtime);
    final name = chatUserName(userWithPresence);
    final profile = userWithPresence['profile'] is Map
        ? Map<String, dynamic>.from(userWithPresence['profile'] as Map)
        : const <String, dynamic>{};
    final username = userWithPresence['username'] as String? ?? '';
    final member = info['member'] is Map ? Map<String, dynamic>.from(info['member'] as Map) : const <String, dynamic>{};
    final muted = member['muted'] == true;
    final translation = info['translation'] is Map
        ? Map<String, dynamic>.from(info['translation'] as Map)
        : const <String, dynamic>{};
    final mediaCounts = info['mediaCounts'] is Map
        ? Map<String, dynamic>.from(info['mediaCounts'] as Map)
        : const <String, dynamic>{};
    final counts = {
      'image': (mediaCounts['image'] as num?)?.toInt() ?? 0,
      'video': (mediaCounts['video'] as num?)?.toInt() ?? 0,
      'audio': (mediaCounts['audio'] as num?)?.toInt() ?? 0,
      'file': (mediaCounts['file'] as num?)?.toInt() ?? 0,
      'total': (mediaCounts['total'] as num?)?.toInt() ?? 0,
    };
    final preferred = translation['preferredLanguage'] as String? ?? 'en';
    final enabled = translation['translationEnabled'] != false;
    final outgoing = translation['translateOutgoing'] == true;
    final partnerLanguage = info['partnerLanguage'] as String? ?? preferred;
    final pending = info['isRequest'] == true;
    final location = profile['location'] as String?;
    final age = profile['age'];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE4E6EE)),
          ),
          child: Column(
            children: [
              PersonAvatar(user: userWithPresence, radius: 42),
              const SizedBox(height: 10),
              Text(
                name,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
              if (username.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text('@$username', style: const TextStyle(color: Color(0xFF777C86), fontSize: 13)),
                ),
              const SizedBox(height: 6),
              Text(
                chatPresenceText(user, realtime),
                style: TextStyle(
                  color: chatIsOnline(user, realtime) ? const Color(0xFF1F7A4D) : const Color(0xFF6B7180),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (location != null || age != null) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  alignment: WrapAlignment.center,
                  children: [
                    if (location != null && location.trim().isNotEmpty)
                      _InfoPill(icon: Icons.place_outlined, label: location.trim()),
                    if (age != null) _InfoPill(icon: Icons.cake_outlined, label: '$age years'),
                    if (profile['isVerified'] == true)
                      const _InfoPill(icon: Icons.verified_rounded, label: 'Verified'),
                  ],
                ),
              ],
              if (pending) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEDEAFD),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    info['incomingRequest'] == true
                        ? 'Message request waiting for your response'
                        : '$name has not accepted your request yet',
                    style: const TextStyle(color: Color(0xFF5A50C9), fontSize: 11.5, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: username.isEmpty ? null : () => _openProfile(user),
                  icon: const Icon(Icons.person_outline_rounded),
                  label: const Text('View profile'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _InfoCard(
          children: [
            _InfoActionTile(
              icon: Icons.search_rounded,
              title: 'Search messages',
              subtitle: 'Find text, captions and file names in this chat',
              onTap: () => _openSearch(name),
            ),
            const Divider(height: 1),
            _InfoActionTile(
              icon: Icons.photo_library_outlined,
              title: 'Media gallery',
              subtitle: '${counts['total']} shared item${counts['total'] == 1 ? '' : 's'}',
              onTap: () => _openMedia(counts['image']! > 0 || counts['total'] == 0 ? 'image' : _firstMediaType(counts)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _InfoCard(
          children: [
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              value: muted,
              onChanged: _muteBusy ? null : _toggleMute,
              secondary: const Icon(Icons.notifications_off_outlined, color: Color(0xFF6C63FF)),
              title: const Text('Mute notifications', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('Keep the chat quiet without leaving it'),
            ),
            const Divider(height: 1),
            _InfoActionTile(
              icon: Icons.translate_rounded,
              title: 'Automatic translation',
              subtitle: [
                if (enabled) 'On · into ${chatLanguageLabel(preferred)}' else 'Off',
                if (outgoing) 'Your messages → ${chatLanguageLabel(partnerLanguage)}',
              ].join(' · '),
              onTap: _openTranslation,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _InfoCard(
          children: [
            if (counts['image']! > 0)
              _MediaCountRow(label: 'Photos', count: counts['image']!, icon: Icons.photo_outlined, onTap: () => _openMedia('image')),
            if (counts['video']! > 0)
              _MediaCountRow(label: 'Videos', count: counts['video']!, icon: Icons.movie_outlined, onTap: () => _openMedia('video')),
            if (counts['audio']! > 0)
              _MediaCountRow(label: 'Voice messages', count: counts['audio']!, icon: Icons.mic_none_rounded, onTap: () => _openMedia('audio')),
            if (counts['file']! > 0)
              _MediaCountRow(label: 'Files', count: counts['file']!, icon: Icons.folder_outlined, onTap: () => _openMedia('file')),
            if (counts['total'] == 0)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                child: Row(
                  children: [
                    Icon(Icons.perm_media_outlined, size: 18, color: Color(0xFF9AA0AC)),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'No photos, videos, voice messages or files have been shared in this chat yet.',
                        style: TextStyle(color: Color(0xFF6B7180), fontSize: 12.5, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _InfoCard(
          children: [
            _InfoActionTile(
              icon: Icons.block_rounded,
              iconColor: const Color(0xFFC0392B),
              title: 'Block ${user['username'] != null ? '@$username' : name}',
              subtitle: 'Stop them from messaging you and remove this chat',
              onTap: () => _block(name),
            ),
            const Divider(height: 1),
            _InfoActionTile(
              icon: Icons.flag_outlined,
              iconColor: const Color(0xFFC0392B),
              title: 'Report ${user['username'] != null ? '@$username' : name}',
              subtitle: 'Send a confidential report to the Pulse team',
              onTap: () => _report(user, name),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _InfoCard(
          children: [
            _InfoActionTile(
              icon: Icons.delete_outline_rounded,
              iconColor: const Color(0xFFC0392B),
              title: 'Delete conversation',
              subtitle: 'Remove this chat from your inbox',
              onTap: () => _delete(name),
            ),
          ],
        ),
      ],
    );
  }

  String _firstMediaType(Map<String, int> counts) {
    for (final key in ['video', 'audio', 'file', 'image']) {
      if ((counts[key] ?? 0) > 0) return key;
    }
    return 'image';
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4E6EE)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _InfoActionTile extends StatelessWidget {
  const _InfoActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.iconColor = const Color(0xFF6C63FF),
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: iconColor),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12.3, height: 1.3)),
      trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF9AA0AC)),
    );
  }
}

class _MediaCountRow extends StatelessWidget {
  const _MediaCountRow({
    required this.label,
    required this.count,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final int count;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      onTap: onTap,
      leading: Icon(icon, size: 20, color: const Color(0xFF6B7180)),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$count', style: const TextStyle(color: Color(0xFF6B7180), fontWeight: FontWeight.w800)),
          const SizedBox(width: 2),
          const Icon(Icons.chevron_right_rounded, size: 20, color: Color(0xFF9AA0AC)),
        ],
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F8),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: const Color(0xFF6B7180)),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(color: Color(0xFF555B67), fontSize: 11.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
