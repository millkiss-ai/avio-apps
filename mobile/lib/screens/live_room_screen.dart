import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/chat_socket.dart';
import '../api/pulse_api.dart';
import '../widgets/gift_visuals.dart';
import '../widgets/live_widgets.dart';
import '../widgets/person_widgets.dart';
import 'live_gift_sheet.dart';
import 'user_profile_screen.dart';

class LiveRoomScreen extends StatefulWidget {
  const LiveRoomScreen({super.key, required this.room, this.isHost = false});

  final Map<String, dynamic> room;
  final bool isHost;

  @override
  State<LiveRoomScreen> createState() => _LiveRoomScreenState();
}

class _LiveRoomScreenState extends State<LiveRoomScreen> {
  late Map<String, dynamic> _room;
  late ChatRealtime _realtime;
  late bool _isHost;
  late bool _ended;
  int _viewerCount = 0;
  int _coinTotal = 0;
  bool _joining = true;
  bool _joined = false;
  bool _ending = false;
  String? _joinError;
  String? _actionError;

  StreamSubscription<Map<String, dynamic>>? _giftSub;
  StreamSubscription<Map<String, dynamic>>? _viewerSub;
  StreamSubscription<Map<String, dynamic>>? _endedSub;
  Timer? _clockTimer;

  final List<Map<String, dynamic>> _giftQueue = [];
  Map<String, dynamic>? _activeGift;
  final Set<String> _seenSendIds = {};
  final List<Map<String, dynamic>> _recentGifts = [];

  String get _roomId => '${_room['id'] ?? ''}';
  String get _hostId => _room['host'] is Map ? '${(_room['host'] as Map)['id'] ?? ''}' : '';
  String get _hostName => liveHostName(_room);
  String get _hostUsername => _room['host'] is Map ? '${(_room['host'] as Map)['username'] ?? ''}' : '';
  String? get _hostAvatar {
    final host = _room['host'];
    if (host is Map) {
      final url = host['avatarUrl'] as String?;
      if (url != null && url.isNotEmpty) return url;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _room = Map<String, dynamic>.from(widget.room);
    _realtime = context.read<ChatRealtime>();
    _isHost = widget.isHost;
    _ended = _room['status'] == 'ENDED' || _room['live'] == false;
    _viewerCount = (_room['viewerCount'] as num?)?.toInt() ?? 0;
    _coinTotal = (_room['coinTotal'] as num?)?.toInt() ?? 0;
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !_ended) setState(() {});
    });
    _bindRealtime();
    _refreshRoom();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _giftSub?.cancel();
    _viewerSub?.cancel();
    _endedSub?.cancel();
    if (_joined) _realtime.leaveLiveRoom(_roomId);
    super.dispose();
  }

  void _bindRealtime() {
    final realtime = _realtime;
    _giftSub = realtime.liveGifts.listen((payload) {
      if (_roomId.isNotEmpty && '${payload['roomId'] ?? ''}' == _roomId) {
        _handleGiftPayload(payload);
      }
    });
    _viewerSub = realtime.liveViewers.listen((payload) {
      if ('${payload['roomId'] ?? ''}' != _roomId || !mounted) return;
      final count = (payload['viewerCount'] as num?)?.toInt();
      if (count != null) setState(() => _viewerCount = count);
    });
    _endedSub = realtime.liveEnded.listen((payload) {
      if ('${payload['roomId'] ?? ''}' != _roomId) return;
      _markEnded(payload['endedAt']);
    });
    if (!_ended) _joinRoom();
  }

  Future<void> _refreshRoom() async {
    try {
      final fresh = await context.read<PulseApi>().getLiveRoom(_roomId);
      if (!mounted) return;
      if (fresh['status'] == 'ENDED' || fresh['live'] == false) {
        setState(() {
          _room = fresh;
          _coinTotal = (fresh['coinTotal'] as num?)?.toInt() ?? _coinTotal;
        });
        _markEnded(fresh['endedAt']);
        return;
      }
      setState(() {
        _room = fresh;
        _coinTotal = (fresh['coinTotal'] as num?)?.toInt() ?? _coinTotal;
        final freshViewers = (fresh['viewerCount'] as num?)?.toInt();
        // Socket viewer events are more current than a REST snapshot, so only
        // raise the count here and let live:viewers handle decreases.
        if (freshViewers != null && freshViewers > _viewerCount) _viewerCount = freshViewers;
      });
    } catch (_) {
      // The socket join below reports connection problems; a transient
      // refresh failure should not kick the viewer out of the room.
    }
  }

  Future<void> _joinRoom() async {
    if (_roomId.isEmpty) return;
    setState(() {
      _joining = true;
      _joinError = null;
    });
    final result = await _realtime.joinLiveRoom(_roomId);
    if (!mounted) return;
    final ok = result['ok'] == true;
    setState(() {
      _joining = false;
      _joined = ok;
      _joinError = ok ? null : '${result['error'] ?? 'Could not join this LIVE.'}';
      final count = (result['viewerCount'] as num?)?.toInt();
      if (ok && count != null) _viewerCount = count;
    });
  }

  void _markEnded([dynamic endedAt]) {
    if (!mounted || _ended) return;
    _realtime.leaveLiveRoom(_roomId);
    setState(() {
      _ended = true;
      _ending = false;
      _joined = false;
      _giftQueue.clear();
      _activeGift = null;
      if (endedAt is String && endedAt.isNotEmpty) _room['endedAt'] = endedAt;
      _room['status'] = 'ENDED';
      _room['live'] = false;
    });
  }

  void _handleGiftPayload(Map<String, dynamic> payload) {
    if (!mounted || _ended) return;
    final sendId = '${payload['sendId'] ?? ''}'.trim();
    if (sendId.isNotEmpty) {
      if (!_seenSendIds.add(sendId)) return;
      if (_seenSendIds.length > 300) {
        _seenSendIds.removeAll(_seenSendIds.take(150).toList());
      }
    }
    final gift = payload['gift'] is Map ? Map<String, dynamic>.from(payload['gift'] as Map) : <String, dynamic>{};
    final price = (gift['priceCoins'] as num?)?.toInt() ?? 0;
    setState(() {
      _coinTotal += price;
      _recentGifts.insert(0, payload);
      if (_recentGifts.length > 30) _recentGifts.removeLast();
      if (_activeGift == null) {
        _activeGift = payload;
      } else {
        _giftQueue.add(payload);
      }
    });
  }

  void _onEffectFinished() {
    if (!mounted) return;
    setState(() {
      if (_giftQueue.isNotEmpty) {
        _activeGift = _giftQueue.removeAt(0);
      } else {
        _activeGift = null;
      }
    });
  }

  Future<void> _openGiftSheet() async {
    if (_ended || _isHost) return;
    final result = await showLiveGiftSheet(
      context,
      roomId: _roomId,
      hostId: _hostId,
      hostName: _hostName,
    );
    if (!mounted || result == null) return;
    final send = result['send'];
    if (send is Map) {
      _handleGiftPayload({
        'roomId': _roomId,
        'sendId': send['id'],
        'gift': send['gift'],
        'sender': send['sender'],
        'recipient': send['recipient'],
        'createdAt': send['createdAt'],
      });
    }
  }

  Future<void> _endLive() async {
    if (_ending) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('End this LIVE?'),
        content: const Text(
          'Viewers will be told the stream ended and no more gifts can be sent to this room.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD93025)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('End LIVE'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _ending = true;
      _actionError = null;
    });
    try {
      final ended = await context.read<PulseApi>().endLiveRoom(_roomId);
      if (!mounted) return;
      setState(() => _coinTotal = (ended['coinTotal'] as num?)?.toInt() ?? _coinTotal);
      _markEnded(ended['endedAt']);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ending = false;
        _actionError = pulseErrorMessage(e, fallback: 'Could not end the LIVE. Please try again.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final host = _hostAvatar;
    final category = '${_room['category'] ?? 'Chat'}';
    final categoryColor = liveCategoryColor(category);
    final title = '${_room['title'] ?? 'LIVE'}';
    final startedAt = _room['startedAt'] as String?;
    return Scaffold(
      backgroundColor: liveBg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Stage backdrop.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF2C5BA8).withValues(alpha: 0.65),
                  const Color(0xFF13264F),
                  const Color(0xFF0A1730),
                ],
                stops: const [0.0, 0.5, 1.0],
              ),
            ),
          ),
          Positioned(
            top: -90,
            right: -70,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF2AA4E8).withValues(alpha: 0.24),
              ),
            ),
          ),
          Positioned(
            top: 190,
            left: -60,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFFFE600).withValues(alpha: 0.10),
              ),
            ),
          ),
          Positioned(
            bottom: -110,
            left: -80,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: livePurple.withValues(alpha: 0.28),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                _topBar(category, categoryColor, startedAt),
                if (_joining && !_ended)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70),
                    ),
                  ),
                if (_joinError != null && !_ended)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: _banner(
                      icon: Icons.wifi_off_rounded,
                      color: const Color(0xFFFFE1E6),
                      background: const Color(0x33D93025),
                      text: _joinError!,
                      action: TextButton(
                        onPressed: _joining ? null : _joinRoom,
                        style: TextButton.styleFrom(foregroundColor: Colors.white),
                        child: const Text('Retry'),
                      ),
                    ),
                  ),
                if (_actionError != null && !_ended)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: _banner(
                      icon: Icons.error_outline_rounded,
                      color: const Color(0xFFFFE1E6),
                      background: const Color(0x33D93025),
                      text: _actionError!,
                    ),
                  ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFFFE600), livePink, Color(0xFF7B6CF6)],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF2AA4E8).withValues(alpha: 0.55),
                                  blurRadius: 44,
                                  spreadRadius: 5,
                                ),
                              ],
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(color: Color(0xFF13264F), shape: BoxShape.circle),
                              child: PersonAvatar(
                                user: {
                                  'username': _hostUsername,
                                  'profile': {'displayName': _hostName, if (host != null) 'avatarUrl': host},
                                },
                                displayName: _hostName,
                                radius: 66,
                                showOnlineDot: false,
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  _hostName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              if (_isHost) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: const Text(
                                    'You',
                                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (_hostUsername.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                '@$_hostUsername · ID $_roomId',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: liveMuted, fontWeight: FontWeight.w600, fontSize: 12.5),
                              ),
                            ),
                          if (!_isHost && _hostUsername.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => UserProfileScreen(username: _hostUsername),
                                  ),
                                );
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white38),
                                backgroundColor: Colors.white.withValues(alpha: 0.10),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                minimumSize: const Size(0, 36),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                              ),
                              icon: const Icon(Icons.person_rounded, size: 16),
                              label: const Text('View host', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                            ),
                          ],
                          const SizedBox(height: 16),
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _statPill(Icons.visibility_rounded, '$_viewerCount watching'),
                              _statPill(Icons.toll_rounded, '${formatCoins(_coinTotal)} coins received'),
                              _statPill(Icons.timer_outlined, liveElapsedLabel(startedAt)),
                            ],
                          ),
                          if (_ended) ...[
                            const SizedBox(height: 22),
                            _endedCard(startedAt),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                if (_recentGifts.isNotEmpty && !_ended) _giftTicker(),
                if (!_ended) _bottomControls(),
                const SizedBox(height: 12),
              ],
            ),
          ),
          if (_activeGift != null && !_ended)
            Positioned.fill(
              child: LiveGiftEffect(
                key: ValueKey('${_activeGift!['sendId'] ?? identityHashCode(_activeGift)}'),
                event: _activeGift!,
                onFinished: _onEffectFinished,
              ),
            ),
        ],
      ),
    );
  }

  Widget _topBar(String category, Color categoryColor, String? startedAt) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 8, 14, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          ),
          if (_ended)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'ENDED',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11, letterSpacing: 0.6),
              ),
            )
          else
            const LiveBadge(),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: categoryColor.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(liveCategoryIcon(category), size: 13, color: Colors.white),
                const SizedBox(width: 4),
                Text(category, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11.5)),
              ],
            ),
          ),
          const Spacer(),
          if (!_ended)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.32),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.visibility_rounded, size: 14, color: Colors.white),
                  const SizedBox(width: 4),
                  Text(
                    '$_viewerCount',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    liveElapsedLabel(startedAt),
                    style: const TextStyle(color: liveMuted, fontWeight: FontWeight.w700, fontSize: 11.5),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _statPill(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: const Color(0xFFFFE082)),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _banner({
    required IconData icon,
    required Color color,
    required Color background,
    required String text,
    Widget? action,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
          if (action != null) action,
        ],
      ),
    );
  }

  Widget _endedCard(String? startedAt) {
    final endedAt = _room['endedAt'] as String?;
    String duration = liveElapsedLabel(startedAt);
    if (startedAt != null && endedAt != null) {
      final start = DateTime.tryParse(startedAt)?.toLocal();
      final end = DateTime.tryParse(endedAt)?.toLocal();
      if (start != null && end != null && !end.isBefore(start)) {
        final diff = end.difference(start);
        final m = diff.inMinutes.remainder(60).toString().padLeft(2, '0');
        final s = diff.inSeconds.remainder(60).toString().padLeft(2, '0');
        duration = diff.inHours > 0 ? '${diff.inHours}:$m:$s' : '$m:$s';
      }
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: liveCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        children: [
          const Icon(Icons.videocam_off_rounded, color: Color(0xFFFF8A9A), size: 36),
          const SizedBox(height: 8),
          const Text(
            'This LIVE has ended',
            style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(
            _isHost
                ? 'Your room is closed. Gifts can no longer be sent to it.'
                : 'Thanks for watching $_hostName. Gifts can no longer be sent to this room.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: liveMuted, fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _statPill(Icons.timer_outlined, duration),
              const SizedBox(width: 8),
              _statPill(Icons.toll_rounded, '${formatCoins(_coinTotal)} coins'),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(context).maybePop(),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                backgroundColor: livePink,
                foregroundColor: Colors.white,
              ),
              child: const Text('Back to LIVE', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _giftTicker() {
    final latest = _recentGifts.take(6).toList();
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: latest.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final payload = latest[index];
          final gift = payload['gift'] is Map ? Map<String, dynamic>.from(payload['gift'] as Map) : <String, dynamic>{};
          final sender = payload['sender'] is Map ? Map<String, dynamic>.from(payload['sender'] as Map) : <String, dynamic>{};
          final senderName = '${sender['displayName'] ?? sender['username'] ?? 'Someone'}';
          final price = (gift['priceCoins'] as num?)?.toInt() ?? 0;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.36),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                GiftIcon(gift: gift, size: 28, background: Colors.white.withValues(alpha: 0.12)),
                const SizedBox(width: 7),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 190),
                  child: Text(
                    '$senderName sent ${gift['name'] ?? 'a gift'}${price > 0 ? ' · ${formatCoins(price)}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _bottomControls() {
    if (_isHost) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _ending ? null : _endLive,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  foregroundColor: Colors.white,
                  backgroundColor: const Color(0x33D93025),
                  side: const BorderSide(color: Color(0x99FF6B6B)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                icon: _ending
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.stop_circle_outlined),
                label: Text(_ending ? 'Ending LIVE…' : 'End LIVE', style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: _ended ? null : _openGiftSheet,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
            backgroundColor: const Color(0xFFFFE600),
            foregroundColor: const Color(0xFF142133),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
            elevation: 6,
            shadowColor: const Color(0x66FFE600),
          ),
          icon: const Icon(Icons.card_giftcard_rounded),
          label: const Text(
            'Send a gift',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
          ),
        ),
      ),
    );
  }
}
