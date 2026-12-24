import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/call_manager.dart';
import '../api/chat_socket.dart';
import '../api/pulse_api.dart';
import '../widgets/person_widgets.dart';

const _historyBackground = Color(0xFFF7F8FC);
const _historyCardBorder = Color(0xFFE6E8EF);
const _historyMuted = Color(0xFF777C86);
const _historyPrimary = Color(0xFF6C63FF);

/// Outcome pill shown on a call history row of [kind] ('voice' or 'video'):
/// its label, colors and leading icon, derived only from the recorded call.
({String label, Color color, Color background, IconData icon}) callHistoryOutcome(
  Map<String, dynamic> call, {
  String kind = 'voice',
}) {
  final video = kind == 'video';
  final status = '${call['status'] ?? ''}';
  final direction = '${call['direction'] ?? 'outgoing'}';
  final isMissed = call['isMissed'] == true;
  final duration = (call['durationSeconds'] as num?)?.toInt() ?? 0;
  final incoming = direction == 'incoming';
  final kindLabel = video ? ' video' : '';

  if (status == 'ENDED') {
    return (
      label: duration > 0
          ? '${incoming ? 'Incoming' : 'Outgoing'}$kindLabel · ${formatCallDuration(duration)}'
          : '${incoming ? 'Incoming' : 'Outgoing'}$kindLabel call',
      color: const Color(0xFF1E8E55),
      background: const Color(0xFFE3F7EC),
      icon: incoming ? Icons.call_received_rounded : Icons.call_made_rounded,
    );
  }
  if (isMissed) {
    return (
      label: status == 'REJECTED'
          ? (video ? 'Video call declined' : 'Declined')
          : (video ? 'Missed video call' : 'Missed'),
      color: const Color(0xFFC0392B),
      background: const Color(0xFFFDECEA),
      icon: status == 'REJECTED' ? Icons.call_end_rounded : Icons.call_missed_rounded,
    );
  }
  if (status == 'MISSED' || status == 'REJECTED' || status == 'CANCELLED') {
    return (
      label: status == 'MISSED'
          ? 'No answer'
          : status == 'REJECTED'
              ? (video ? 'Video call declined' : 'Call declined')
              : 'Cancelled',
      color: const Color(0xFF9A6700),
      background: const Color(0xFFFFF4D6),
      icon: incoming ? Icons.call_received_rounded : Icons.call_made_rounded,
    );
  }
  if (status == 'FAILED') {
    return (
      label: video ? 'Video call failed' : 'Failed',
      color: const Color(0xFFC0392B),
      background: const Color(0xFFFDECEA),
      icon: Icons.call_missed_rounded,
    );
  }
  return (
    label: '${incoming ? 'Incoming' : 'Outgoing'}$kindLabel · $status',
    color: const Color(0xFF4A4F5A),
    background: const Color(0xFFF0F1F5),
    icon: incoming ? Icons.call_received_rounded : Icons.call_made_rounded,
  );
}

/// Formats a call timestamp for history rows, e.g. `Today · 14:05`.
String formatCallHistoryDate(dynamic raw, {DateTime? now}) {
  final date = raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
  if (date == null) return 'Unknown date';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final current = now ?? DateTime.now();
  final hh = date.hour.toString().padLeft(2, '0');
  final mm = date.minute.toString().padLeft(2, '0');
  final time = '$hh:$mm';
  final today = DateTime(current.year, current.month, current.day);
  final day = DateTime(date.year, date.month, date.day);
  final diffDays = today.difference(day).inDays;
  if (diffDays == 0) return 'Today · $time';
  if (diffDays == 1) return 'Yesterday · $time';
  final year = date.year == current.year ? '' : ', ${date.year}';
  return '${months[date.month - 1]} ${date.day}$year · $time';
}

/// Page 26 (voice) & Page 29 (video, [kind] = 'video') — Call History.
///
/// Lists incoming, outgoing and missed calls of one kind with their duration,
/// date and a real "Return call" / "Video call" action that places a new WebRTC
/// call via [CallManager].
class CallHistoryScreen extends StatefulWidget {
  const CallHistoryScreen({super.key, this.kind = 'voice'});

  /// 'voice' for voice call history, 'video' for video call history.
  final String kind;

  @override
  State<CallHistoryScreen> createState() => _CallHistoryScreenState();
}

class _CallHistoryScreenState extends State<CallHistoryScreen> {
  bool get _isVideo => widget.kind == 'video';

  static const _filters = [
    ('all', 'All'),
    ('missed', 'Missed'),
    ('incoming', 'Incoming'),
    ('outgoing', 'Outgoing'),
  ];

  String _filter = 'all';
  List<Map<String, dynamic>> _calls = [];
  Map<String, int> _counts = {'all': 0, 'missed': 0, 'incoming': 0, 'outgoing': 0};
  bool _loading = true;
  Object? _error;
  int _requestSeq = 0;

  final List<StreamSubscription<dynamic>> _subs = [];
  ChatRealtime? _realtime;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_realtime != null) return;
    final realtime = context.read<ChatRealtime>();
    _realtime = realtime;
    _subs.add(realtime.callIncoming.listen((_) => _load(silent: true)));
    _subs.add(realtime.callAccepted.listen((_) => _load(silent: true)));
    _subs.add(realtime.callEnded.listen((_) => _load(silent: true)));
    _load();
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      sub.cancel();
    }
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    final seq = ++_requestSeq;
    final filter = _filter;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context
          .read<PulseApi>()
          .getCallHistory(filter: filter, kind: widget.kind);
      if (!mounted || seq != _requestSeq) return;
      final rawCalls = data['calls'];
      final calls = rawCalls is List
          ? rawCalls
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      final counts = <String, int>{..._counts};
      final rawCounts = data['counts'];
      if (rawCounts is Map) {
        for (final key in ['all', 'missed', 'incoming', 'outgoing']) {
          final value = rawCounts[key];
          if (value is num) counts[key] = value.toInt();
        }
      }
      setState(() {
        _calls = calls;
        _counts = counts;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loading = false;
        if (!silent || _calls.isEmpty) _error = error;
      });
    }
  }

  void _selectFilter(String filter) {
    if (_filter == filter) return;
    setState(() {
      _filter = filter;
      _calls = [];
      _loading = true;
      _error = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _historyBackground,
      appBar: AppBar(
        backgroundColor: _historyBackground,
        surfaceTintColor: Colors.transparent,
        title: Text(
          _isVideo ? 'Video call history' : 'Call history',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: _isVideo ? 'Refresh video call history' : 'Refresh call history',
            onPressed: _loading ? null : () => _load(silent: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            _buildFilters(),
            const SizedBox(height: 14),
            if (_loading)
              _buildLoading()
            else if (_error != null && _calls.isEmpty)
              _buildError()
            else if (_calls.isEmpty)
              _buildEmpty()
            else
              ..._calls.map(_buildCallCard),
          ],
        ),
      ),
    );
  }

  Widget _buildFilters() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final entry in _filters)
          ChoiceChip(
            label: Text('${entry.$2} · ${_counts[entry.$1] ?? 0}'),
            selected: _filter == entry.$1,
            onSelected: (_) => _selectFilter(entry.$1),
            showCheckmark: false,
            selectedColor: const Color(0xFFE8E4FF),
            backgroundColor: Colors.white,
            side: BorderSide(
              color: _filter == entry.$1
                  ? _historyPrimary
                  : const Color(0xFFDDE0E6),
            ),
            labelStyle: TextStyle(
              color: _filter == entry.$1
                  ? const Color(0xFF4B43A8)
                  : const Color(0xFF4A4F5A),
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
      ],
    );
  }

  Widget _buildLoading() {
    return const Padding(
      padding: EdgeInsets.only(top: 110),
      child: Center(child: CircularProgressIndicator()),
    );
  }

  Widget _buildError() {
    return Padding(
      padding: const EdgeInsets.only(top: 70),
      child: Column(
        children: [
          const Icon(Icons.cloud_off_rounded, size: 48, color: Color(0xFF969BA7)),
          const SizedBox(height: 12),
          const Text(
            'Could not load call history',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
          ),

          const SizedBox(height: 6),
          Text(
            pulseErrorMessage(
              _error ?? Object(),
              fallback: 'Check your connection and try again.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: _historyMuted, height: 1.4),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    final video = _isVideo;
    final String title;
    final String subtitle;
    switch (_filter) {
      case 'missed':
        title = video ? 'No missed video calls' : 'No missed calls';
        subtitle = video
            ? 'Incoming video calls you miss or decline will show up here.'
            : 'Incoming calls you miss or decline will show up here.';
        break;
      case 'incoming':
        title = video ? 'No incoming video calls' : 'No incoming calls';
        subtitle = video
            ? 'Video calls you receive on Pulse will show up here.'
            : 'Calls you receive on Pulse will show up here.';
        break;
      case 'outgoing':
        title = video ? 'No outgoing video calls' : 'No outgoing calls';
        subtitle = video
            ? 'Video calls you make on Pulse will show up here.'
            : 'Calls you make on Pulse will show up here.';
        break;
      default:
        title = video ? 'No video calls yet' : 'No calls yet';
        subtitle = video
            ? 'Video calls you make and receive on Pulse will appear here with their duration and date.'
            : 'Voice calls you make and receive on Pulse will appear here with their duration and date.';
    }
    return Padding(
      padding: const EdgeInsets.only(top: 64),
      child: Column(
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: const BoxDecoration(
              color: Color(0xFFEDEAFD),
              shape: BoxShape.circle,
            ),
            child: Icon(
              video ? Icons.videocam_rounded : Icons.call_rounded,
              size: 36,
              color: _historyPrimary,
            ),
          ),
          const SizedBox(height: 16),
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _historyMuted, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCallCard(Map<String, dynamic> call) {
    final video = _isVideo;
    final otherRaw = call['otherUser'];
    final other = otherRaw is Map ? Map<String, dynamic>.from(otherRaw) : null;
    final name = callUserName(other);
    final handle = callUserHandle(other);
    final createdAt = call['startedAt'] ?? call['createdAt'];
    final dateLabel = formatCallHistoryDate(createdAt);

    final outcome = callHistoryOutcome(call, kind: widget.kind);
    final outcomeColor = outcome.color;
    final outcomeBackground = outcome.background;
    final directionIcon = outcome.icon;
    final outcomeLabel = outcome.label;

    final canCallBack = other != null && other['id'] is String;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _historyCardBorder),
      ),
      child: Row(
        children: [
          PersonAvatar(user: other ?? const <String, dynamic>{}, radius: 25, showOnlineDot: false),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
                ),
                if (handle.isNotEmpty)
                  Text(
                    handle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _historyMuted, fontSize: 12.5),
                  ),
                const SizedBox(height: 7),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: outcomeBackground,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(directionIcon, size: 14, color: outcomeColor),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          outcomeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: outcomeColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.schedule_rounded, size: 13, color: _historyMuted),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        dateLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _historyMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          canCallBack
              ? TextButton.icon(
                  onPressed: () => video
                      ? startVideoCallFromUi(context, other)
                      : startVoiceCallFromUi(context, other),
                  style: TextButton.styleFrom(
                    foregroundColor: _historyPrimary,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    minimumSize: const Size(0, 44),
                    tapTargetSize: MaterialTapTargetSize.padded,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: Icon(
                    video ? Icons.videocam_rounded : Icons.call_rounded,
                    size: 17,
                  ),
                  label: Text(
                    video ? 'Video call' : 'Return call',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                  ),
                )
              : const SizedBox.shrink(),
        ],
      ),
    );
  }
}
