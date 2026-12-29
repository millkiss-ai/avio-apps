import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:async';

import '../api/chat_socket.dart';
import '../api/pulse_api.dart';

const _muted = Color(0xFF777C86);
const _primary = Color(0xFF2AA4E8);

final _typeIcons = <String, IconData>{
  'FOLLOW': Icons.person_add_rounded,
  'MESSAGE': Icons.message_rounded,
  'MATCH': Icons.favorite_rounded,
  'LIKE': Icons.thumb_up_rounded,
  'COMMENT': Icons.comment_rounded,
  'GIFT': Icons.card_giftcard_rounded,
  'CALL': Icons.call_rounded,
  'SUBSCRIPTION': Icons.star_rounded,
  'SYSTEM': Icons.announcement_rounded,
};

final _typeColors = <String, Color>{
  'FOLLOW': _primary,
  'MESSAGE': Color(0xFF1A73E8),
  'MATCH': Color(0xFFE0245E),
  'LIKE': Color(0xFFE0245E),
  'COMMENT': Color(0xFF2AA4E8),
  'GIFT': Color(0xFFF5A623),
  'CALL': Color(0xFF2E7D32),
  'SUBSCRIPTION': Color(0xFF8E24AA),
  'SYSTEM': _muted,
};

/// Page 49 — Notification Centre: lists followers, messages, matches, likes,
/// comments, gifts, calls, subscription updates and system announcements.
/// Real-time `notification:new` socket events increment the badge and prepend
/// the item. Mark individual or all notifications read; pull to refresh.
class NotificationCentreScreen extends StatefulWidget {
  const NotificationCentreScreen({super.key});

  @override
  State<NotificationCentreScreen> createState() => _NotificationCentreScreenState();
}

class _NotificationCentreScreenState extends State<NotificationCentreScreen> {
  static const _pageSize = 20;

  final List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  bool _hasMore = false;
  int _skip = 0;
  int _unreadCount = 0;
  Object? _error;
  int _requestSeq = 0;
  StreamSubscription<Map<String, dynamic>>? _socketSub;

  @override
  void initState() {
    super.initState();
    _load();
    _socketSub = context.read<ChatRealtime>().notifications.listen((payload) {
      if (!mounted) return;
      final item = Map<String, dynamic>.from(payload);
      setState(() {
        _items.insert(0, item);
        if (item['read'] != true) _unreadCount++;
      });
    });
  }

  @override
  void dispose() {
    _socketSub?.cancel();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (!showSpinner && _loading) return;
    final seq = ++_requestSeq;
    if (showSpinner) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final api = context.read<PulseApi>();
      final data = await api.getNotifications(take: _pageSize, skip: _skip);
      if (!mounted || seq != _requestSeq) return;
      final items = (data['items'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList();
      final unreadCount = (data['unreadCount'] as num?)?.toInt() ?? 0;
      setState(() {
        _items
          ..clear()
          ..addAll(items);
        _unreadCount = unreadCount;
        _skip = items.length;
        _hasMore = data['hasMore'] == true;
        _loading = false;
        _error = null;
        context.read<ChatRealtime>().seedNotificationCount(unreadCount);
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  Future<void> _markRead(String id) async {
    try {
      await context.read<PulseApi>().markNotificationRead(id);
      if (!mounted) return;
      setState(() {
        _items.removeWhere((item) => item['id'] == id);
        if (_unreadCount > 0) _unreadCount--;
        context.read<ChatRealtime>().markNotificationReadLocally();
      });
    } catch (e) {
      if (!mounted) return;
      _snack(pulseErrorMessage(e, fallback: 'Could not mark notification read.'));
    }
  }

  Future<void> _markAllRead() async {
    try {
      await context.read<PulseApi>().markAllNotificationsRead();
      if (!mounted) return;
      setState(() {
        for (final item in _items) item['read'] = true;
        _unreadCount = 0;
        context.read<ChatRealtime>().seedNotificationCount(0);
      });
      _snack('All notifications marked read');
    } catch (e) {
      if (!mounted) return;
      _snack(pulseErrorMessage(e, fallback: 'Could not mark all notifications read.'));
    }
  }

  Future<void> _delete(String id) async {
    try {
      await context.read<PulseApi>().deleteNotification(id);
      if (!mounted) return;
      setState(() {
        _items.removeWhere((item) => item['id'] == id);
      });
    } catch (e) {
      if (!mounted) return;
      _snack(pulseErrorMessage(e, fallback: 'Could not delete notification.'));
    }
  }

  String _relativeTime(DateTime? createdAt) {
    if (createdAt == null) return '';
    final now = DateTime.now();
    final diff = now.difference(createdAt);
    if (diff.inDays > 6) return _formatDate(createdAt);
    if (diff.inDays > 0) return '${diff.inDays}d ago';
    if (diff.inHours > 0) return '${diff.inHours}h ago';
    if (diff.inMinutes > 0) return '${diff.inMinutes}m ago';
    return 'just now';
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  Widget _buildItem(Map<String, dynamic> item) {
    final type = (item['type'] as String? ?? 'SYSTEM');
    final read = item['read'] == true;
    final icon = _typeIcons[type] ?? Icons.notifications_rounded;
    final color = _typeColors[type] ?? _muted;
    final title = item['title'] as String? ?? 'Notification';
    final body = item['body'] as String?;
    final created = (item['createdAt'] as String?) != null
        ? DateTime.tryParse(item['createdAt'] as String)
        : null;

    return Dismissible(
      key: ValueKey(item['id']),
      background: Container(
        color: Colors.red,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        child: const Icon(Icons.delete_rounded, color: Colors.white),
      ),
      onDismissed: (_) => _delete(item['id'] as String),
      child: ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: read ? FontWeight.normal : FontWeight.bold,
            color: read ? null : Colors.black87,
          ),
        ),
        subtitle: body != null && body.isNotEmpty
            ? Text(
                body,
                style: TextStyle(
                  color: read ? _muted : Colors.black54,
                  fontSize: 13,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              )
            : null,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!read)
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: _primary,
                  shape: BoxShape.circle,
                ),
              ),
            if (created != null) ...[
              const SizedBox(height: 4),
              Text(
                _relativeTime(created),
                style: TextStyle(
                  color: _muted,
                  fontSize: 11,
                ),
              ),
            ],
          ],
        ),
        onTap: () {
          if (!read) _markRead(item['id'] as String);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        centerTitle: false,
        actions: [
          if (_unreadCount > 0)
            TextButton(
              onPressed: _markAllRead,
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading && _items.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : _error != null && _items.isEmpty
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error_outline_rounded, color: _muted, size: 48),
                    const SizedBox(height: 12),
                    Text(pulseErrorMessage(_error!, fallback: 'Could not load notifications.')),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _load,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              )
            : _items.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(28, 90, 28, 28),
                children: [
                  Center(
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: const BoxDecoration(
                        color: Color(0xFFE2F3FC),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.notifications_none_rounded, size: 48, color: _primary),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'No notifications yet',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Color(0xFF142133)),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'New followers, likes, gifts, matches and messages will show up here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _muted, fontSize: 13.5, height: 1.4),
                  ),
                ],
              )
            : CustomScrollView(
                slivers: [
                  if (_unreadCount > 0)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFF3B5C),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                '$_unreadCount new',
                                style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w900),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        if (index == _items.length) {
                          return const SizedBox(height: 24);
                        }
                        return _buildItem(_items[index]);
                      },
                      childCount: _items.length + 1,
                    ),
                  ),
                ],
              ),
      ),
      floatingActionButton: _unreadCount > 0
          ? FloatingActionButton.small(
              onPressed: _markAllRead,
              child: const Icon(Icons.mark_email_read_rounded, size: 20),
            )
          : null,
    );
  }
}
