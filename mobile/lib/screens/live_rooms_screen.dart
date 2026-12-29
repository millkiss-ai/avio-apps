import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/live_widgets.dart';
import '../widgets/person_widgets.dart';
import 'live_room_screen.dart';

class LiveRoomsScreen extends StatefulWidget {
  const LiveRoomsScreen({super.key});

  @override
  State<LiveRoomsScreen> createState() => _LiveRoomsScreenState();
}

class _LiveRoomsScreenState extends State<LiveRoomsScreen> {
  List<Map<String, dynamic>> _rooms = const [];
  List<String> _categories = liveCategories;
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  String _category = 'all';
  Timer? _pollTimer;

  String get _myId {
    final user = context.read<PulseApi>().currentUser;
    return '${user?['id'] ?? ''}';
  }

  @override
  void initState() {
    super.initState();
    _load();
    _pollTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (mounted && !_refreshing) _load(silent: true);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = _rooms.isEmpty;
        _error = null;
      });
    } else {
      _refreshing = true;
    }
    try {
      final data = await context.read<PulseApi>().getLiveRooms(status: 'live');
      if (!mounted) return;
      final rooms = (data['rooms'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final categories = (data['categories'] as List? ?? const []).map((e) => '$e').toList();
      setState(() {
        _rooms = rooms;
        if (categories.isNotEmpty) _categories = categories;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_rooms.isEmpty) {
          _error = pulseErrorMessage(e, fallback: 'Could not load LIVE rooms.');
        }
      });
    } finally {
      _refreshing = false;
    }
  }

  List<Map<String, dynamic>> get _visibleRooms {
    if (_category == 'all') return _rooms;
    return _rooms.where((room) => room['category'] == _category).toList();
  }

  Map<String, dynamic>? get _myLiveRoom {
    final myId = _myId;
    if (myId.isEmpty) return null;
    for (final room in _rooms) {
      final host = room['host'];
      if (host is Map && host['id'] == myId) return room;
    }
    return null;
  }

  Future<void> _goLive() async {
    final existing = _myLiveRoom;
    if (existing != null) {
      await _openRoom(existing, isHost: true);
      return;
    }
    final created = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: const _GoLiveSheet(),
      ),
    );
    if (!mounted || created == null) return;
    await _openRoom(created, isHost: true);
  }

  Future<void> _openRoom(Map<String, dynamic> room, {required bool isHost}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => LiveRoomScreen(room: room, isHost: isHost)),
    );
    if (mounted) _load(silent: _rooms.isNotEmpty);
  }

  @override
  Widget build(BuildContext context) {
    final myId = _myId;
    final myRoom = _myLiveRoom;
    final rooms = _visibleRooms;
    return Scaffold(
      backgroundColor: liveBg,
      appBar: AppBar(
        backgroundColor: liveBg,
        surfaceTintColor: liveBg,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            LiveBadge(),
            SizedBox(width: 8),
            Text('LIVE rooms', style: TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => _load(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
          children: [
            _goLiveCard(myRoom != null, myRoom),
            const SizedBox(height: 18),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Live now',
                    style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: livePink.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(color: livePink, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${_rooms.length} live',
                        style: const TextStyle(color: Color(0xFFFF8FB0), fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _categoryChip('all', 'All'),
                  for (final category in _categories) _categoryChip(category, category),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              _errorState()
            else if (rooms.isEmpty)
              _emptyState()
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: rooms.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.78,
                ),
                itemBuilder: (context, index) {
                  final room = rooms[index];
                  final host = room['host'];
                  final isHost = myId.isNotEmpty && host is Map && host['id'] == myId;
                  return _LiveRoomCard(
                    room: room,
                    isHost: isHost,
                    onTap: () => _openRoom(room, isHost: isHost),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _categoryChip(String id, String label) {
    final selected = _category == id;
    final color = id == 'all' ? livePink : liveCategoryColor(id);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        avatar: Icon(
          id == 'all' ? Icons.grid_view_rounded : liveCategoryIcon(id),
          size: 16,
          color: selected ? Colors.white : liveMuted,
        ),
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _category = id),
        selectedColor: color,
        backgroundColor: liveCard,
        side: BorderSide(color: selected ? color : Colors.white.withValues(alpha: 0.12)),
        labelStyle: TextStyle(
          color: selected ? Colors.white : Colors.white70,
          fontWeight: FontWeight.w700,
          fontSize: 12.5,
        ),
        showCheckmark: false,
      ),
    );
  }

  Widget _goLiveCard(bool alreadyLive, Map<String, dynamic>? myRoom) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xFFFF2D6F), Color(0xFF4C7DFF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: const [BoxShadow(color: Color(0x55FF2D6F), blurRadius: 24, offset: Offset(0, 10))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  alreadyLive ? Icons.sensors_rounded : Icons.videocam_rounded,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alreadyLive ? 'You are LIVE right now' : 'Go LIVE on Pulse',
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      alreadyLive
                          ? '${myRoom?['title'] ?? 'Your room'} · tap to return to your stream'
                          : 'Start a room and get real TikTok LIVE gifts from viewers in real time.',
                      style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 12.5, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('go-live-button'),
              onPressed: _goLive,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFFC2185B),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: Icon(alreadyLive ? Icons.login_rounded : Icons.sensors_rounded, size: 20),
              label: Text(
                alreadyLive ? 'Back to your LIVE' : 'Go LIVE',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorState() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: liveCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        children: [
          const Icon(Icons.wifi_off_rounded, size: 42, color: liveMuted),
          const SizedBox(height: 10),
          Text(
            _error ?? 'Could not load LIVE rooms.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => _load(),
            style: FilledButton.styleFrom(backgroundColor: livePink, foregroundColor: Colors.white),
            child: const Text('Try again'),
          ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    final filtered = _category != 'all';
    return Container(
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: liveCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        children: [
          const Icon(Icons.live_tv_rounded, size: 44, color: liveMuted),
          const SizedBox(height: 10),
          Text(
            filtered ? 'No LIVE rooms in $_category right now.' : 'No one is LIVE right now.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(
            filtered
                ? 'Try another category, or start your own room.'
                : 'Be the first to go LIVE and let viewers send you real TikTok gifts.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: liveMuted, fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 14),
          if (filtered)
            OutlinedButton(
              onPressed: () => setState(() => _category = 'all'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(color: Colors.white.withValues(alpha: 0.25)),
              ),
              child: const Text('Show all rooms'),
            )
          else
            FilledButton.icon(
              onPressed: _goLive,
              style: FilledButton.styleFrom(backgroundColor: livePink, foregroundColor: Colors.white),
              icon: const Icon(Icons.sensors_rounded),
              label: const Text('Go LIVE', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
        ],
      ),
    );
  }
}

class _LiveRoomCard extends StatelessWidget {
  const _LiveRoomCard({required this.room, required this.isHost, required this.onTap});

  final Map<String, dynamic> room;
  final bool isHost;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final host = room['host'] is Map ? Map<String, dynamic>.from(room['host'] as Map) : <String, dynamic>{};
    final hostName = liveHostName(room);
    final username = '${host['username'] ?? ''}';
    final avatarUrl = host['avatarUrl'] as String?;
    final category = '${room['category'] ?? 'Chat'}';
    final color = liveCategoryColor(category);
    final title = '${room['title'] ?? 'LIVE'}';
    final viewers = (room['viewerCount'] as num?)?.toInt() ?? 0;
    final coins = (room['coinTotal'] as num?)?.toInt() ?? 0;
    final started = liveStartedLabel(room['startedAt'] as String?);

    return Material(
      color: liveCard,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [color.withValues(alpha: 0.55), liveCard, liveCard],
              stops: const [0.0, 0.6, 1.0],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (isHost)
                    _hostPill('YOU', const Color(0xFF4C7DFF))
                  else
                    const LiveBadge(small: true),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.36),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.visibility_rounded, size: 12, color: Colors.white),
                        const SizedBox(width: 3),
                        Text(
                          '$viewers',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: [livePink, color]),
                  ),
                  child: PersonAvatar(
                    user: {
                      'username': username,
                      'profile': {'displayName': hostName, if (avatarUrl != null) 'avatarUrl': avatarUrl},
                    },
                    displayName: hostName,
                    radius: 27,
                    showOnlineDot: false,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                hostName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5),
              ),
              if (username.isNotEmpty)
                Text(
                  '@$username',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: liveMuted, fontSize: 11, fontWeight: FontWeight.w600),
                ),
              const SizedBox(height: 5),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.3),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(liveCategoryIcon(category), size: 12, color: const Color(0xFFFFE082)),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: liveMuted, fontSize: 10.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (coins > 0) ...[
                    const Icon(Icons.toll_rounded, size: 11, color: Color(0xFFFFE082)),
                    const SizedBox(width: 2),
                    Text(
                      '$coins',
                      style: const TextStyle(color: Color(0xFFFFE9A8), fontSize: 10.5, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(width: 5),
                  ],
                  if (started.isNotEmpty)
                    Text(
                      started,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: liveMuted, fontSize: 10),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hostPill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
      child: Text(
        label,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 9.5, letterSpacing: 0.6),
      ),
    );
  }
}

class _GoLiveSheet extends StatefulWidget {
  const _GoLiveSheet();

  @override
  State<_GoLiveSheet> createState() => _GoLiveSheetState();
}

class _GoLiveSheetState extends State<_GoLiveSheet> {
  final TextEditingController _titleController = TextEditingController();
  String _category = liveCategories.first;
  bool _starting = false;
  String? _error;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_starting) return;
    final title = _titleController.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (title.length < 3) {
      setState(() => _error = 'Give your LIVE a title of at least 3 characters.');
      return;
    }
    if (title.length > 80) {
      setState(() => _error = 'Keep the title to 80 characters or fewer.');
      return;
    }
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final room = await context.read<PulseApi>().createLiveRoom(title: title, category: _category);
      if (!mounted) return;
      Navigator.of(context).pop(room);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _error = pulseErrorMessage(e, fallback: 'Could not start your LIVE. Please try again.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoryColor = liveCategoryColor(_category);
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(color: const Color(0xFFD6D9E0), borderRadius: BorderRadius.circular(999)),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFFFF2D6F), Color(0xFF4C7DFF)]),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.sensors_rounded, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Go LIVE', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                        SizedBox(height: 2),
                        Text(
                          'Viewers can watch and send you real TikTok LIVE gifts.',
                          style: TextStyle(color: Color(0xFF777C86), fontSize: 12.5, height: 1.3),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Text('Room title', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              const SizedBox(height: 8),
              TextField(
                key: const Key('go-live-title'),
                controller: _titleController,
                enabled: !_starting,
                maxLength: 80,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _start(),
                decoration: InputDecoration(
                  hintText: 'e.g. Late night chat & Q&A',
                  counterText: '',
                  filled: true,
                  fillColor: const Color(0xFFF2F7FC),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE2ECF6)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE2ECF6)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFF2AA4E8), width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text('Category', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final category in liveCategories)
                    ChoiceChip(
                      avatar: Icon(
                        liveCategoryIcon(category),
                        size: 16,
                        color: _category == category ? Colors.white : const Color(0xFF777C86),
                      ),
                      label: Text(category),
                      selected: _category == category,
                      showCheckmark: false,
                      selectedColor: liveCategoryColor(category),
                      backgroundColor: const Color(0xFFF2F7FC),
                      side: BorderSide(
                        color: _category == category ? liveCategoryColor(category) : const Color(0xFFE2ECF6),
                      ),
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: _category == category ? Colors.white : const Color(0xFF4A4F58),
                      ),
                      onSelected: _starting ? null : (_) => setState(() => _category = category),
                    ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDEBEC),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.error_outline_rounded, size: 17, color: Color(0xFFB42318)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Color(0xFFB42318), fontSize: 12.5, height: 1.35),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('start-live-button'),
                  onPressed: _starting ? null : _start,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    backgroundColor: categoryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: _starting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.videocam_rounded),
                  label: Text(
                    _starting ? 'Starting LIVE…' : 'Start LIVE',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
