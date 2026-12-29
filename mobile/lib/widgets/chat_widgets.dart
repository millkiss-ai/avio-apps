import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/chat_socket.dart';
import 'person_widgets.dart';

const Map<String, String> chatLanguageLabels = {
  'en': 'English',
  'es': 'Spanish',
  'fr': 'French',
  'de': 'German',
  'pt': 'Portuguese',
  'it': 'Italian',
  'nl': 'Dutch',
  'ru': 'Russian',
  'uk': 'Ukrainian',
  'pl': 'Polish',
  'tr': 'Turkish',
  'id': 'Indonesian',
  'vi': 'Vietnamese',
  'th': 'Thai',
  'ja': 'Japanese',
  'ko': 'Korean',
  'zh': 'Chinese',
  'ar': 'Arabic',
  'hi': 'Hindi',
  'he': 'Hebrew',
  'sv': 'Swedish',
  'ro': 'Romanian',
  'el': 'Greek',
  'fa': 'Persian',
  'bn': 'Bengali',
  'sw': 'Swahili',
};

String chatLanguageLabel(String? code) {
  if (code == null || code.isEmpty) return 'Unknown';
  return chatLanguageLabels[code] ?? code.toUpperCase();
}

String chatUserName(Map<String, dynamic>? user) {
  if (user == null) return 'Pulse user';
  final profile = user['profile'] is Map ? Map<String, dynamic>.from(user['profile'] as Map) : const <String, dynamic>{};
  final name = (profile['displayName'] as String?)?.trim() ?? '';
  if (name.isNotEmpty) return name;
  final username = (user['username'] as String?)?.trim() ?? '';
  return username.isNotEmpty ? username : 'Pulse user';
}

Map<String, dynamic> chatOtherUser(Map<String, dynamic> conversation) {
  final other = conversation['otherUser'];
  if (other is Map) return Map<String, dynamic>.from(other);
  return <String, dynamic>{};
}

/// Merges live socket presence into a user map for [PersonAvatar].
Map<String, dynamic> chatUserWithPresence(
  Map<String, dynamic> user,
  ChatRealtime? realtime,
) {
  if (realtime == null) return user;
  final id = user['id'] as String?;
  if (id == null) return user;
  final live = realtime.presenceOf(id);
  if (live == null) return user;
  return {...user, 'isOnline': live};
}

bool chatIsOnline(Map<String, dynamic> user, ChatRealtime? realtime) {
  final id = user['id'] as String?;
  if (realtime != null && id != null) {
    final live = realtime.presenceOf(id);
    if (live != null) return live;
  }
  return user['isOnline'] == true;
}

const List<String> _chatMonths = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

DateTime? _parseDate(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value.toLocal();
  return DateTime.tryParse(value.toString())?.toLocal();
}

String chatFormatClock(dynamic value) {
  final dt = _parseDate(value);
  if (dt == null) return '';
  final h = dt.hour.toString().padLeft(2, '0');
  final m = dt.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

/// Compact timestamp for conversation lists: clock today, `Yesterday`, or date.
String chatFormatListTime(dynamic value) {
  final dt = _parseDate(value);
  if (dt == null) return '';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(dt.year, dt.month, dt.day);
  final diff = today.difference(day).inDays;
  if (diff <= 0) return chatFormatClock(dt);
  if (diff == 1) return 'Yesterday';
  if (dt.year == now.year) return '${_chatMonths[dt.month - 1]} ${dt.day}';
  return '${_chatMonths[dt.month - 1]} ${dt.day}, ${dt.year}';
}

String chatFormatFullTime(dynamic value) {
  final dt = _parseDate(value);
  if (dt == null) return '';
  final now = DateTime.now();
  final clock = chatFormatClock(dt);
  if (dt.year == now.year) return '${_chatMonths[dt.month - 1]} ${dt.day}, $clock';
  return '${_chatMonths[dt.month - 1]} ${dt.day}, ${dt.year}, $clock';
}

String chatPresenceText(
  Map<String, dynamic> user,
  ChatRealtime? realtime, {
  bool compact = false,
}) {
  if (chatIsOnline(user, realtime)) return 'Online';
  final id = user['id'] as String?;
  final seen = (id != null ? realtime?.lastSeenOf(id) : null) ?? user['lastSeenAt']?.toString();
  final dt = _parseDate(seen);
  if (dt == null) return 'Offline';
  final now = DateTime.now();
  final diff = now.difference(dt);
  if (diff.inMinutes < 1) return 'Last seen just now';
  if (diff.inHours < 1) return 'Last seen ${diff.inMinutes} min ago';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(dt.year, dt.month, dt.day);
  final dayDiff = today.difference(day).inDays;
  if (dayDiff == 0) return 'Last seen today at ${chatFormatClock(dt)}';
  if (dayDiff == 1) return 'Last seen yesterday at ${chatFormatClock(dt)}';
  if (compact) return 'Last seen ${_chatMonths[dt.month - 1]} ${dt.day}';
  return 'Last seen ${chatFormatFullTime(dt)}';
}

String chatFormatDuration(num? milliseconds) {
  final ms = milliseconds ?? 0;
  final totalSeconds = (ms / 1000).round();
  final m = totalSeconds ~/ 60;
  final s = totalSeconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

String chatFormatBytes(num? bytes) {
  final value = bytes ?? 0;
  if (value >= 1024 * 1024) return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
  if (value >= 1024) return '${(value / 1024).round()} KB';
  return '${value.round()} B';
}

IconData chatFileIcon(String? mime, String? name) {
  final value = (mime ?? '').toLowerCase();
  final lower = (name ?? '').toLowerCase();
  if (value.startsWith('image/')) return Icons.image_outlined;
  if (value.startsWith('video/')) return Icons.movie_outlined;
  if (value.startsWith('audio/')) return Icons.audiotrack_rounded;
  if (value == 'application/pdf' || lower.endsWith('.pdf')) return Icons.picture_as_pdf_outlined;
  if (value.startsWith('text/') || lower.endsWith('.txt') || lower.endsWith('.md')) return Icons.description_outlined;
  if (value.contains('zip') || value.contains('rar') || value.contains('compressed')) return Icons.folder_zip_outlined;
  if (value.contains('spreadsheet') || value.contains('excel') || lower.endsWith('.csv') || lower.endsWith('.xlsx')) {
    return Icons.table_chart_outlined;
  }
  if (value.contains('word') || value.contains('document')) return Icons.article_outlined;
  return Icons.insert_drive_file_outlined;
}

/// Decodes any base64 `data:` URL (image, audio, file) into bytes.
Uint8List? decodeDataUrlBytes(String? url) {
  if (url == null) return null;
  final comma = url.indexOf(',');
  if (!url.startsWith('data:') || comma < 0) return null;
  final header = url.substring(0, comma).toLowerCase();
  if (!header.contains(';base64')) return null;
  try {
    return base64Decode(url.substring(comma + 1));
  } catch (_) {
    return null;
  }
}

bool isRemoteUrl(String? url) =>
    url != null && (url.startsWith('http://') || url.startsWith('https://'));

Future<void> copyChatText(BuildContext context, String text, {String label = 'Message copied'}) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(label)));
}

void chatSnack(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Renders an inline base64 or remote image with a neutral fallback box.
Widget chatImageFromUrl(
  String? url, {
  BoxFit fit = BoxFit.cover,
  double? width,
  double? height,
}) {
  Widget fallback() => Container(
        width: width,
        height: height,
        color: const Color(0xFF22252E),
        alignment: Alignment.center,
        child: const Icon(Icons.broken_image_outlined, color: Color(0xFF9AA0AC), size: 36),
      );
  if (url == null || url.isEmpty) return fallback();
  if (isRemoteUrl(url)) {
    return Image.network(
      url,
      fit: fit,
      width: width,
      height: height,
      errorBuilder: (_, __, ___) => fallback(),
    );
  }
  final bytes = decodeDataUrlBytes(url);
  if (bytes == null) return fallback();
  return Image.memory(
    bytes,
    fit: fit,
    width: width,
    height: height,
    gaplessPlayback: true,
    errorBuilder: (_, __, ___) => fallback(),
  );
}

/// Opens a full-screen, zoomable image viewer.
Future<void> openChatImageViewer(BuildContext context, String? url) {
  if (url == null || url.isEmpty) return Future<void>.value();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => ChatImageViewer(mediaUrl: url)),
  );
}

class ChatImageViewer extends StatelessWidget {
  const ChatImageViewer({super.key, required this.mediaUrl});

  final String mediaUrl;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Photo'),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: chatImageFromUrl(mediaUrl, fit: BoxFit.contain),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Small shared widgets
// ---------------------------------------------------------------------------

// ChatUnreadBadge now renders the SOYO-style red unread badge.
class ChatUnreadBadge extends StatelessWidget {
  const ChatUnreadBadge({super.key, required this.count, this.muted = false});

  final int count;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    return Container(
      constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: muted ? const Color(0xFF9AA0AC) : const Color(0xFFFF3B5C),
        borderRadius: BorderRadius.circular(999),
        boxShadow: muted
            ? null
            : const [BoxShadow(color: Color(0x33FF3B5C), blurRadius: 8, offset: Offset(0, 3))],
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w900),
      ),
    );
  }
}

class ChatEmptyState extends StatelessWidget {
  const ChatEmptyState({super.key, required this.icon, required this.title, this.subtitle});

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 56, 28, 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 54, color: const Color(0xFF9AA0AC)),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF777C86), fontSize: 13, height: 1.35),
            ),
          ],
        ],
      ),
    );
  }
}

class ChatErrorState extends StatelessWidget {
  const ChatErrorState({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 56, 28, 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_rounded, size: 52, color: Color(0xFF9AA0AC)),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF4A4F5A), height: 1.35),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Three animated dots shown in the app bar while the partner is typing.
class ChatTypingDots extends StatefulWidget {
  const ChatTypingDots({super.key, this.color = const Color(0xFF2AA4E8)});

  final Color color;

  @override
  State<ChatTypingDots> createState() => _ChatTypingDotsState();
}

class _ChatTypingDotsState extends State<ChatTypingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (index) {
            final phase = (_controller.value - index * 0.2) % 1.0;
            final lift = phase < 0.5 ? (1 - (phase * 4 - 1).abs()).clamp(0.0, 1.0) : 0.0;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1.5),
              child: Transform.translate(
                offset: Offset(0, -3 * lift),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: widget.color.withValues(alpha: 0.45 + 0.55 * lift),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

class ChatSectionLabel extends StatelessWidget {
  const ChatSectionLabel({super.key, required this.text, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 12.5,
                letterSpacing: 0.4,
                color: Color(0xFF6B7180),
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Voice note playback
// ---------------------------------------------------------------------------

/// Playable voice-message bubble content backed by `audioplayers`. Works for
/// inline base64 recordings (`BytesSource`) and https links (`UrlSource`).
class VoiceNotePlayer extends StatefulWidget {
  const VoiceNotePlayer({
    super.key,
    required this.mediaUrl,
    this.mime,
    this.durationMs,
    this.foreground = const Color(0xFF142133),
    this.accent = const Color(0xFF2AA4E8),
    this.trackColor = const Color(0xFFD9DCE6),
  });

  final String? mediaUrl;
  final String? mime;
  final int? durationMs;
  final Color foreground;
  final Color accent;
  final Color trackColor;

  @override
  State<VoiceNotePlayer> createState() => _VoiceNotePlayerState();
}

class _VoiceNotePlayerState extends State<VoiceNotePlayer> {
  final AudioPlayer _player = AudioPlayer();
  final List<StreamSubscription<dynamic>> _subs = [];
  bool _playing = false;
  bool _loading = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _duration = Duration(milliseconds: widget.durationMs ?? 0);
    _subs.add(_player.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      final playing = state == PlayerState.playing;
      if (playing != _playing) setState(() => _playing = playing);
    }));
    _subs.add(_player.onPlayerComplete.listen((_) {
      if (!mounted) return;
      setState(() {
        _playing = false;
        _position = Duration.zero;
      });
    }));
    _subs.add(_player.onPositionChanged.listen((position) {
      if (!mounted) return;
      setState(() => _position = position);
    }));
    _subs.add(_player.onDurationChanged.listen((duration) {
      if (!mounted) return;
      if (duration > Duration.zero) setState(() => _duration = duration);
    }));
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      sub.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  Future<Source?> _buildSource() async {
    final url = widget.mediaUrl;
    if (url == null || url.isEmpty) return null;
    if (isRemoteUrl(url)) return UrlSource(url, mimeType: widget.mime);
    final bytes = decodeDataUrlBytes(url);
    if (bytes == null || bytes.isEmpty) return null;
    return BytesSource(bytes, mimeType: widget.mime ?? 'audio/wav');
  }

  Future<void> _toggle() async {
    if (_loading) return;
    if (_playing) {
      await _player.pause();
      if (mounted) setState(() => _playing = false);
      return;
    }
    setState(() => _loading = true);
    try {
      final source = await _buildSource();
      if (source == null) {
        if (mounted) {
          setState(() => _loading = false);
          chatSnack(context, 'This voice message cannot be played');
        }
        return;
      }
      if (_position > Duration.zero && _duration > Duration.zero && _position >= _duration) {
        await _player.seek(Duration.zero);
      }
      await _player.play(source);
      if (mounted) setState(() => _playing = true);
    } catch (_) {
      if (mounted) {
        setState(() => _playing = false);
        chatSnack(context, 'Could not play this voice message');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = _duration.inMilliseconds > 0 ? _duration.inMilliseconds : (widget.durationMs ?? 0);
    final posMs = _position.inMilliseconds.clamp(0, totalMs > 0 ? totalMs : 1);
    final progress = totalMs > 0 ? posMs / totalMs : 0.0;
    final remaining = _playing || _position > Duration.zero
        ? chatFormatDuration(totalMs - posMs)
        : chatFormatDuration(totalMs);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 40,
          height: 40,
          child: IconButton(
            padding: EdgeInsets.zero,
            tooltip: _playing ? 'Pause voice message' : 'Play voice message',
            onPressed: _toggle,
            icon: _loading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: widget.accent),
                  )
                : Icon(
                    _playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
                    size: 38,
                    color: widget.accent,
                  ),
          ),
        ),
        const SizedBox(width: 4),
        SizedBox(
          width: 120,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              minHeight: 5,
              backgroundColor: widget.trackColor,
              valueColor: AlwaysStoppedAnimation<Color>(widget.accent),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          remaining,
          style: TextStyle(color: widget.foreground, fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Report dialog (Pages 21 & 22)
// ---------------------------------------------------------------------------

const List<String> defaultReportReasons = [
  'Harassment or bullying',
  'Spam',
  'Scam or fraud',
  'Inappropriate content',
  'Impersonation',
  'Other',
];

/// Shows the report form. Resolves to true when the report was submitted.
Future<bool> showChatReportSheet(
  BuildContext context, {
  required String targetName,
  required Future<void> Function(String reason, String details, bool block) onSubmit,
  List<String> reasons = defaultReportReasons,
  bool allowBlock = true,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => _ReportSheet(
      targetName: targetName,
      reasons: reasons,
      allowBlock: allowBlock,
      onSubmit: onSubmit,
    ),
  );
  return result == true;
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({
    required this.targetName,
    required this.reasons,
    required this.allowBlock,
    required this.onSubmit,
  });

  final String targetName;
  final List<String> reasons;
  final bool allowBlock;
  final Future<void> Function(String reason, String details, bool block) onSubmit;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final _details = TextEditingController();
  late String _reason = widget.reasons.isNotEmpty ? widget.reasons.first : 'Other';
  bool _block = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_reason, _details.text.trim(), _block);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not send the report. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Report ${widget.targetName}',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 4),
              const Text(
                'Reports are confidential. Tell us what happened so the Pulse team can review it.',
                style: TextStyle(color: Color(0xFF6B7180), fontSize: 13, height: 1.35),
              ),
              const SizedBox(height: 12),
              RadioGroup<String>(
                groupValue: _reason,
                onChanged: (value) {
                  if (value != null && !_busy) setState(() => _reason = value);
                },
                child: Column(
                  children: [
                    for (final reason in widget.reasons)
                      RadioListTile<String>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: reason,
                        enabled: !_busy,
                        title: Text(reason, style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _details,
                enabled: !_busy,
                maxLines: 3,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Details (optional)',
                  hintText: 'Add anything that helps explain the problem',
                  border: OutlineInputBorder(),
                ),
              ),
              if (widget.allowBlock)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _block,
                  onChanged: _busy ? null : (value) => setState(() => _block = value ?? false),
                  title: const Text('Also block this user'),
                  subtitle: const Text('They will no longer be able to message you'),
                ),
              if (_error != null) ...[
                const SizedBox(height: 4),
                Text(_error!, style: const TextStyle(color: Color(0xFFC0392B), fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _submit,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: const Color(0xFFC0392B),
                      ),
                      icon: _busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.flag_rounded),
                      label: const Text('Submit report'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
