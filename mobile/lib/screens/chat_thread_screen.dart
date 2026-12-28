import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';

import '../api/call_manager.dart';
import '../api/chat_socket.dart';
import '../api/pulse_api.dart';
import '../utils/chat_platform.dart';
import '../widgets/chat_composer.dart';
import '../widgets/chat_message_bubble.dart';
import '../widgets/chat_widgets.dart';
import '../widgets/person_widgets.dart';
import 'conversation_info_screen.dart';
import 'translation_settings_screen.dart';

/// Page 20: private chat with text, emojis, stickers, photos, videos, voice
/// messages, files, reactions, replies, deletion, copy, read receipts, typing
/// indicators, online presence and automatic translation with "Show original".
class ChatThreadScreen extends StatefulWidget {
  const ChatThreadScreen({
    super.key,
    required this.conversation,
    this.highlightMessageId,
  });

  final Map<String, dynamic> conversation;
  final String? highlightMessageId;

  @override
  State<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends State<ChatThreadScreen> {
  static const int _maxVoiceSeconds = 80;
  static const List<String> _defaultReactions = [
    '❤️', '😂', '😮', '😢', '😡', '👍', '🔥', '👏', '🥰', '💯',
  ];

  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _picker = ImagePicker();
  final AudioRecorder _recorder = AudioRecorder();

  late Map<String, dynamic> _conversation;
  Map<String, dynamic> _otherUser = <String, dynamic>{};
  List<Map<String, dynamic>> _messages = [];
  String _partnerLanguage = 'en';
  String? _myId;
  String? _otherLastReadAt;
  bool _loading = true;
  Object? _error;
  bool _sending = false;
  bool _attachmentBusy = false;
  bool _canSend = true;
  bool _incomingRequest = false;
  String _requestStatus = 'ACCEPTED';
  bool _requestBusy = false;
  bool _closing = false;

  Map<String, dynamic>? _replyTo;
  final Set<String> _showOriginalIds = {};
  final Set<String> _translatingIds = {};
  String? _highlightId;
  Timer? _highlightTimer;
  final Map<String, GlobalKey> _messageKeys = {};

  bool _partnerTyping = false;
  Timer? _partnerTypingTimer;
  bool _typingSent = false;
  DateTime? _lastTypingEmit;
  Timer? _typingStopTimer;

  // Voice recording.
  bool _recording = false;
  bool _recordingBusy = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;

  // Catalog & limits from /chat/options (defaults mirror the server).
  List<Map<String, dynamic>> _stickerPacks = [];
  List<String> _reactionEmojis = [..._defaultReactions];
  List<String> _reportReasons = [...defaultReportReasons];
  int _maxPhotoBytes = 5 * 1024 * 1024;
  int _maxVideoBytes = 12 * 1024 * 1024;
  int _maxAudioBytes = 8 * 1024 * 1024;
  int _maxFileBytes = 10 * 1024 * 1024;

  ChatRealtime? _realtime;
  final List<StreamSubscription<dynamic>> _subs = [];
  Timer? _markReadTimer;

  String get _conversationId => widget.conversation['id'] as String;

  @override
  void initState() {
    super.initState();
    _conversation = Map<String, dynamic>.from(widget.conversation);
    _otherUser = chatOtherUser(_conversation);
    _requestStatus = _conversation['requestStatus'] as String? ?? 'ACCEPTED';
    _incomingRequest = _conversation['incomingRequest'] == true;
    _canSend = _conversation['canSend'] != false;
    _highlightId = widget.highlightMessageId;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_realtime != null) return;
    final api = context.read<PulseApi>();
    _myId = api.currentUser?['id'] as String?;
    final realtime = context.read<ChatRealtime>();
    _realtime = realtime;
    _subs.add(realtime.messages.listen(_onSocketMessage));
    _subs.add(realtime.messageUpdates.listen(_onMessageUpdated));
    _subs.add(realtime.typing.listen(_onTyping));
    _subs.add(realtime.reads.listen(_onRead));
    _subs.add(realtime.conversationEvents.listen(_onConversationEvent));
    _load();
    _loadOptions();
  }

  @override
  void dispose() {
    _markReadTimer?.cancel();
    _highlightTimer?.cancel();
    _partnerTypingTimer?.cancel();
    _typingStopTimer?.cancel();
    _recordTimer?.cancel();
    for (final sub in _subs) {
      sub.cancel();
    }
    _realtime?.leaveConversation(_conversationId);
    if (_recording) {
      _recorder.cancel().catchError((_) {});
    }
    _recorder.dispose();
    _inputController.dispose();
    _inputFocus.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Loading & realtime events
  // ---------------------------------------------------------------------------

  List<Map<String, dynamic>> _maps(dynamic value) {
    if (value is! List) return [];
    return value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<void> _load({bool silent = false}) async {
    final api = context.read<PulseApi>();
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await api.getChatMessages(_conversationId);
      if (!mounted) return;
      final messages = _maps(data['messages']);
      final summary = data['conversation'] is Map
          ? Map<String, dynamic>.from(data['conversation'] as Map)
          : null;
      final unread = summary == null ? 0 : ((summary['unreadCount'] as num?)?.toInt() ?? 0);
      final highlight = _highlightId;
      setState(() {
        _messages = messages;
        if (summary != null) _applySummaryInternal(summary);
        if (data['otherUser'] is Map) {
          _otherUser = Map<String, dynamic>.from(data['otherUser'] as Map);
        }
        _otherLastReadAt = data['otherLastReadAt'] as String?;
        _partnerLanguage = data['partnerLanguage'] as String? ?? _partnerLanguage;
        _canSend = data['canSend'] != false;
        _requestStatus = data['requestStatus'] as String? ?? _requestStatus;
        _incomingRequest = data['incomingRequest'] == true;
        _loading = false;
        _error = null;
      });
      _realtime?.joinConversation(_conversationId);
      if (unread > 0) _markReadSoon();
      if (highlight != null && highlight.isNotEmpty) {
        _revealMessage(highlight);
      } else if (!silent) {
        _scrollToBottom(animate: false);
      }
    } catch (error) {
      if (!mounted) return;
      if (silent && _messages.isNotEmpty) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _loadOptions() async {
    try {
      final data = await context.read<PulseApi>().getChatOptions();
      if (!mounted) return;
      final limits = data['limits'] is Map
          ? Map<String, dynamic>.from(data['limits'] as Map)
          : const <String, dynamic>{};
      int limit(String key, int fallback) => (limits[key] as num?)?.toInt() ?? fallback;
      final reactions = (data['reactionEmojis'] as List<dynamic>? ?? const []).whereType<String>().toList();
      final reasons = (data['reportReasons'] as List<dynamic>? ?? const []).whereType<String>().toList();
      setState(() {
        _stickerPacks = _maps(data['stickerPacks']);
        if (reactions.isNotEmpty) _reactionEmojis = reactions;
        if (reasons.isNotEmpty) _reportReasons = reasons;
        _maxPhotoBytes = limit('maxImageBytes', _maxPhotoBytes);
        _maxVideoBytes = limit('maxVideoBytes', _maxVideoBytes);
        _maxAudioBytes = limit('maxAudioBytes', _maxAudioBytes);
        _maxFileBytes = limit('maxFileBytes', _maxFileBytes);
      });
    } catch (_) {
      // Defaults already match the server catalog; the chat still works.
    }
  }

  void _applySummaryInternal(Map<String, dynamic> summary) {
    _conversation = {
      ..._conversation,
      ...summary,
      'otherUser': summary['otherUser'] ?? _conversation['otherUser'],
    };
    if (summary['otherUser'] is Map) {
      _otherUser = Map<String, dynamic>.from(summary['otherUser'] as Map);
    }
    _requestStatus = summary['requestStatus'] as String? ?? _requestStatus;
    _incomingRequest = summary['incomingRequest'] == true;
    _canSend = summary['canSend'] != false;
  }

  void _applySummary(Map<String, dynamic> summary) {
    if (!mounted) return;
    final id = summary['id'];
    if (id != null && id != _conversationId) return;
    setState(() => _applySummaryInternal(summary));
  }

  void _upsertMessage(Map<String, dynamic> message) {
    final id = message['id'] as String?;
    if (id == null) return;
    final index = _messages.indexWhere((item) => item['id'] == id);
    if (index >= 0) {
      final next = [..._messages];
      next[index] = message;
      _messages = next;
    } else {
      final next = [..._messages, message];
      next.sort((a, b) => '${a['createdAt'] ?? ''}'.compareTo('${b['createdAt'] ?? ''}'));
      _messages = next;
    }
    if (mounted) setState(() {});
  }

  void _onSocketMessage(Map<String, dynamic> payload) {
    if (payload['conversationId'] != _conversationId) return;
    final summary = payload['conversation'];
    final message = payload['message'];
    if (message is Map) _upsertMessage(Map<String, dynamic>.from(message));
    if (summary is Map) _applySummary(Map<String, dynamic>.from(summary));
    final senderId = message is Map ? message['senderId'] : null;
    if (senderId != null && senderId != _myId) {
      _partnerTypingTimer?.cancel();
      if (_partnerTyping && mounted) setState(() => _partnerTyping = false);
      _markReadSoon();
    }
    _scrollToBottom();
  }

  void _onMessageUpdated(Map<String, dynamic> payload) {
    if (payload['conversationId'] != _conversationId) return;
    final message = payload['message'];
    if (message is Map) _upsertMessage(Map<String, dynamic>.from(message));
  }

  void _onTyping(Map<String, dynamic> payload) {
    if (payload['conversationId'] != _conversationId) return;
    if (payload['userId'] == _myId) return;
    final typing = payload['typing'] == true;
    _partnerTypingTimer?.cancel();
    if (typing) {
      _partnerTypingTimer = Timer(const Duration(seconds: 6), () {
        if (mounted && _partnerTyping) setState(() => _partnerTyping = false);
      });
    }
    if (_partnerTyping != typing && mounted) setState(() => _partnerTyping = typing);
  }

  void _onRead(Map<String, dynamic> payload) {
    if (payload['conversationId'] != _conversationId) return;
    if (payload['userId'] == _myId) return;
    if (mounted) setState(() => _otherLastReadAt = payload['lastReadAt'] as String?);
  }

  void _onConversationEvent(Map<String, dynamic> payload) {
    final ids = payload['conversationIds'];
    final matchesId = payload['conversationId'] == _conversationId ||
        (ids is List && ids.contains(_conversationId));
    if (!matchesId) return;
    final removed = payload['removed'] == true || ids is List;
    final summary = payload['conversation'];
    if (summary is Map && !removed) {
      _applySummary(Map<String, dynamic>.from(summary));
    }
    if (removed) {
      final blocked = payload['blockedBy'] != null || payload['conversationId'] == null;
      _closeUnavailable(
        blocked ? 'This conversation is no longer available.' : 'This chat request is no longer available.',
      );
      return;
    }
    final status = payload['requestStatus'] as String?;
    if (status == 'ACCEPTED' && _requestStatus != 'ACCEPTED' && mounted) {
      setState(() {
        _requestStatus = 'ACCEPTED';
        _incomingRequest = false;
        _canSend = true;
        _conversation['requestStatus'] = 'ACCEPTED';
        _conversation['isRequest'] = false;
        _conversation['incomingRequest'] = false;
        _conversation['canSend'] = true;
      });
      chatSnack(context, 'Request accepted — you can chat now');
    }
  }

  void _closeUnavailable(String message) {
    if (_closing || !mounted) return;
    _closing = true;
    chatSnack(context, message);
    Navigator.of(context).maybePop();
  }

  void _markReadSoon() {
    _markReadTimer?.cancel();
    _markReadTimer = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _markRead();
    });
  }

  Future<void> _markRead() async {
    final id = _conversationId;
    try {
      await context.read<PulseApi>().markChatRead(id);
      if (!mounted) return;
      setState(() => _conversation['unreadCount'] = 0);
      _realtime?.setConversationRead(id);
    } catch (_) {
      // Read receipts are best-effort; the next refresh retries.
    }
  }

  // ---------------------------------------------------------------------------
  // Scrolling, typing indicator
  // ---------------------------------------------------------------------------

  void _scrollToBottom({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if (animate) {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      } else {
        _scrollController.jumpTo(target);
      }
    });
  }

  void _revealMessage(String id) {
    _highlightTimer?.cancel();
    if (mounted) setState(() => _highlightId = id);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (!mounted) return;
      final targetContext = _messageKeys[id]?.currentContext;
      if (targetContext != null && targetContext.mounted) {
        await Scrollable.ensureVisible(
          targetContext,
          duration: const Duration(milliseconds: 280),
          alignment: 0.32,
          curve: Curves.easeOut,
        );
      }
      if (!mounted) return;
      _highlightTimer?.cancel();
      _highlightTimer = Timer(const Duration(milliseconds: 2800), () {
        if (mounted && _highlightId == id) setState(() => _highlightId = null);
      });
    });
  }

  void _emitTyping(bool typing) {
    if (!mounted) return;
    final realtime = _realtime;
    if (realtime != null && realtime.connected) {
      realtime.sendTyping(_conversationId, typing);
    } else {
      context.read<PulseApi>().sendChatTyping(_conversationId, typing).catchError((_) {});
    }
  }

  void _onComposerTyping(bool hasText) {
    if (!hasText) {
      _stopTyping();
      return;
    }
    final now = DateTime.now();
    _typingStopTimer?.cancel();
    if (!_typingSent ||
        _lastTypingEmit == null ||
        now.difference(_lastTypingEmit!) > const Duration(milliseconds: 1800)) {
      _typingSent = true;
      _lastTypingEmit = now;
      _emitTyping(true);
    }
    _typingStopTimer = Timer(const Duration(milliseconds: 2600), () {
      if (_typingSent) {
        _typingSent = false;
        _emitTyping(false);
      }
    });
  }

  void _stopTyping() {
    _typingStopTimer?.cancel();
    if (_typingSent) {
      _typingSent = false;
      _emitTyping(false);
    }
  }

  // ---------------------------------------------------------------------------
  // Sending messages & attachments
  // ---------------------------------------------------------------------------

  Future<bool> _sendPayload(
    Map<String, dynamic> payload, {
    String fallback = 'Message could not be sent.',
  }) async {
    if (_sending) return false;
    setState(() => _sending = true);
    try {
      final res = await context.read<PulseApi>().sendChatMessage(_conversationId, payload);
      if (!mounted) return true;
      final message = res['message'];
      if (message is Map) _upsertMessage(Map<String, dynamic>.from(message));
      final summary = res['conversation'];
      if (summary is Map) _applySummary(Map<String, dynamic>.from(summary));
      if (mounted) setState(() => _replyTo = null);
      _stopTyping();
      _scrollToBottom();
      return true;
    } catch (error) {
      if (mounted) chatSnack(context, pulseErrorMessage(error, fallback: fallback));
      return false;
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendText() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _sending) return;
    final replyId = _replyTo?['id'] as String?;
    final ok = await _sendPayload({
      'type': 'TEXT',
      'text': text,
      if (replyId != null) 'replyToId': replyId,
    });
    if (ok && mounted) _inputController.clear();
  }

  Future<void> _sendSticker(String stickerId) async {
    if (_sending) return;
    final replyId = _replyTo?['id'] as String?;
    await _sendPayload(
      {
        'type': 'STICKER',
        'stickerId': stickerId,
        if (replyId != null) 'replyToId': replyId,
      },
      fallback: 'Could not send the sticker.',
    );
  }

  Future<void> _sendGift() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final recipientId = _otherUser['id'] as String?;
      if (recipientId == null) return;
      await context.read<PulseApi>().sendGift(
        recipientId: recipientId,
        giftCode: 'rose',
        conversationId: _conversationId,
      );
      await _load();
      if (mounted) _scrollToBottom();
    } catch (error) {
      if (mounted) chatSnack(context, pulseErrorMessage(error, fallback: 'Could not send the gift.'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendMedia({
    required String type,
    required String dataUrl,
    required String name,
    String? mime,
    int? durationMs,
  }) async {
    final replyId = _replyTo?['id'] as String?;
    await _sendPayload(
      {
        'type': type,
        'mediaUrl': dataUrl,
        'mediaName': name,
        if (mime != null && mime.isNotEmpty) 'mediaMime': mime,
        if (durationMs != null) 'durationMs': durationMs,
        if (replyId != null) 'replyToId': replyId,
      },
      fallback: 'Could not send the attachment.',
    );
  }

  String _mimeForFile(String name, String? provided, {required String fallback}) {
    final value = (provided ?? '').trim().toLowerCase();
    if (value.isNotEmpty && value != 'application/octet-stream') {
      // Image picker sometimes reports HEIC; the server accepts png/jpeg/webp/gif.
      if (value != 'image/heic' && value != 'image/heif') return value;
    }
    final dot = name.lastIndexOf('.');
    final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
    const map = {
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'webp': 'image/webp',
      'gif': 'image/gif',
      'mp4': 'video/mp4',
      'm4v': 'video/mp4',
      'webm': 'video/webm',
      'mov': 'video/quicktime',
      'ogv': 'video/ogg',
      'mkv': 'video/x-matroska',
      'pdf': 'application/pdf',
      'txt': 'text/plain',
      'md': 'text/markdown',
      'csv': 'text/csv',
      'json': 'application/json',
      'zip': 'application/zip',
      'mp3': 'audio/mpeg',
      'wav': 'audio/wav',
      'm4a': 'audio/mp4',
      'ogg': 'audio/ogg',
      'doc': 'application/msword',
      'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xls': 'application/vnd.ms-excel',
      'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'ppt': 'application/vnd.ms-powerpoint',
      'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    };
    return map[ext] ?? (value.isNotEmpty ? value : fallback);
  }

  Future<void> _pickImage() async {
    if (_sending || _attachmentBusy || _recording) return;
    setState(() => _attachmentBusy = true);
    try {
      final XFile? file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty) {
        chatSnack(context, 'Could not read that photo.');
        return;
      }
      if (bytes.length > _maxPhotoBytes) {
        chatSnack(context, 'Photo is too large. Choose one under ${chatFormatBytes(_maxPhotoBytes)}.');
        return;
      }
      var name = file.name;
      var mime = _mimeForFile(name, file.mimeType, fallback: 'image/jpeg');
      if (mime == 'image/heic' || mime == 'image/heif') {
        chatSnack(context, 'That photo format isn\'t supported. Choose a JPEG, PNG, WebP or GIF photo.');
        return;
      }
      if (!mime.startsWith('image/')) {
        mime = 'image/jpeg';
        if (!name.contains('.')) name = '$name.jpg';
      }
      await _sendMedia(
        type: 'IMAGE',
        dataUrl: 'data:$mime;base64,${base64Encode(bytes)}',
        name: name,
        mime: mime,
      );
    } catch (error) {
      if (mounted) chatSnack(context, pulseErrorMessage(error, fallback: 'Could not pick that photo.'));
    } finally {
      if (mounted) setState(() => _attachmentBusy = false);
    }
  }

  Future<void> _pickVideo() async {
    if (_sending || _attachmentBusy || _recording) return;
    setState(() => _attachmentBusy = true);
    try {
      final XFile? file = await _picker.pickVideo(source: ImageSource.gallery);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty) {
        chatSnack(context, 'Could not read that video.');
        return;
      }
      if (bytes.length > _maxVideoBytes) {
        chatSnack(context, 'Video is too large. Choose one under ${chatFormatBytes(_maxVideoBytes)}.');
        return;
      }
      final mime = _mimeForFile(file.name, file.mimeType, fallback: 'video/mp4');
      await _sendMedia(
        type: 'VIDEO',
        dataUrl: 'data:$mime;base64,${base64Encode(bytes)}',
        name: file.name,
        mime: mime,
      );
    } catch (error) {
      if (mounted) chatSnack(context, pulseErrorMessage(error, fallback: 'Could not pick that video.'));
    } finally {
      if (mounted) setState(() => _attachmentBusy = false);
    }
  }

  Future<void> _pickFile() async {
    if (_sending || _attachmentBusy || _recording) return;
    setState(() => _attachmentBusy = true);
    try {
      final result = await FilePicker.pickFiles(withData: true);
      final file = result?.files.isNotEmpty == true ? result!.files.first : null;
      if (file == null) return;
      final bytes = file.bytes;
      if (!mounted) return;
      if (bytes == null || bytes.isEmpty) {
        chatSnack(context, 'Could not read that file.');
        return;
      }
      if (bytes.length > _maxFileBytes) {
        chatSnack(context, 'File is too large. Choose one under ${chatFormatBytes(_maxFileBytes)}.');
        return;
      }
      final mime = _mimeForFile(file.name, null, fallback: 'application/octet-stream');
      await _sendMedia(
        type: 'FILE',
        dataUrl: 'data:$mime;base64,${base64Encode(bytes)}',
        name: file.name,
        mime: mime,
      );
    } catch (error) {
      if (mounted) chatSnack(context, pulseErrorMessage(error, fallback: 'Could not pick that file.'));
    } finally {
      if (mounted) setState(() => _attachmentBusy = false);
    }
  }

  // ---------------------------------------------------------------------------
  // Voice messages
  // ---------------------------------------------------------------------------

  Future<void> _startRecording() async {
    if (_recording || _recordingBusy || _sending || _attachmentBusy) return;
    setState(() => _recordingBusy = true);
    try {
      final allowed = await _recorder.hasPermission();
      if (!mounted) return;
      if (!allowed) {
        setState(() => _recordingBusy = false);
        chatSnack(context, 'Microphone permission is needed to record voice messages.');
        return;
      }
      final stamp = DateTime.now().millisecondsSinceEpoch;
      String path;
      if (kIsWeb) {
        path = 'pulse_voice_$stamp.wav';
      } else {
        final dir = await getTemporaryDirectory();
        path = '${dir.path}/pulse_voice_$stamp.m4a';
      }
      await _recorder.start(
        RecordConfig(
          encoder: kIsWeb ? AudioEncoder.wav : AudioEncoder.aacLc,
          sampleRate: 44100,
          numChannels: 1,
          bitRate: 64000,
        ),
        path: path,
      );
      if (!mounted) {
        await _recorder.cancel();
        return;
      }
      _inputFocus.unfocus();
      setState(() {
        _recording = true;
        _recordingBusy = false;
        _recordSeconds = 0;
      });
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || !_recording) {
          timer.cancel();
          return;
        }
        setState(() => _recordSeconds += 1);
        if (_recordSeconds >= _maxVoiceSeconds) {
          timer.cancel();
          _stopRecording();
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _recordingBusy = false;
        _recording = false;
      });
      chatSnack(context, 'Could not start recording on this device.');
    }
  }

  Future<void> _stopRecording() async {
    if (!_recording || _recordingBusy) return;
    _recordTimer?.cancel();
    setState(() => _recordingBusy = true);
    final seconds = _recordSeconds;
    String? path;
    try {
      path = await _recorder.stop();
    } catch (_) {
      path = null;
    }
    if (!mounted) {
      if (path != null) await cleanupRecorded(path);
      return;
    }
    setState(() {
      _recording = false;
      _recordingBusy = false;
      _recordSeconds = 0;
    });
    if (path == null || path.isEmpty) {
      chatSnack(context, 'Recording failed. Please try again.');
      return;
    }
    if (seconds < 1) {
      await cleanupRecorded(path);
      if (mounted) chatSnack(context, 'Voice message is too short.');
      return;
    }
    setState(() => _attachmentBusy = true);
    try {
      final bytes = await readRecordedBytes(path);
      if (!mounted) return;
      if (bytes == null || bytes.isEmpty) {
        chatSnack(context, 'Could not read the recording.');
        return;
      }
      if (bytes.length > _maxAudioBytes) {
        chatSnack(context, 'Voice message is too large. Try a shorter one.');
        return;
      }
      final mime = kIsWeb ? 'audio/wav' : 'audio/mp4';
      final ext = kIsWeb ? 'wav' : 'm4a';
      final durationMs = (seconds * 1000).clamp(0, 300000);
      await _sendMedia(
        type: 'AUDIO',
        dataUrl: 'data:$mime;base64,${base64Encode(bytes)}',
        name: 'voice-message.$ext',
        mime: mime,
        durationMs: durationMs,
      );
    } catch (error) {
      if (mounted) chatSnack(context, pulseErrorMessage(error, fallback: 'Could not send the voice message.'));
    } finally {
      await cleanupRecorded(path);
      if (mounted) setState(() => _attachmentBusy = false);
    }
  }

  Future<void> _cancelRecording() async {
    if (!_recording || _recordingBusy) return;
    _recordTimer?.cancel();
    setState(() => _recordingBusy = true);
    try {
      await _recorder.cancel();
    } catch (_) {
      // Ignore cancellation errors.
    }
    if (!mounted) return;
    setState(() {
      _recording = false;
      _recordingBusy = false;
      _recordSeconds = 0;
    });
  }

  // ---------------------------------------------------------------------------
  // Navigation & request actions
  // ---------------------------------------------------------------------------

  Future<void> _openInfo() async {
    final result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute<dynamic>(
        builder: (_) => ConversationInfoScreen(
          conversationId: _conversationId,
          initialSummary: _conversation,
        ),
      ),
    );
    if (!mounted) return;
    if (result == 'deleted' || result == 'blocked') {
      if (!_closing) {
        _closing = true;
        Navigator.of(context).pop();
      }
      return;
    }
    if (result is Map && result['highlightMessageId'] is String) {
      await _load(silent: true);
      if (!mounted) return;
      _revealMessage(result['highlightMessageId'] as String);
      return;
    }
    await _load(silent: true);
  }

  Future<void> _openTranslationSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const TranslationSettingsScreen()),
    );
    if (mounted) await _load(silent: true);
  }

  Future<void> _acceptRequest() async {
    if (_requestBusy) return;
    setState(() => _requestBusy = true);
    try {
      final info = await context.read<PulseApi>().acceptChatRequest(_conversationId);
      if (!mounted) return;
      final summary = info['conversation'] is Map
          ? Map<String, dynamic>.from(info['conversation'] as Map)
          : null;
      setState(() {
        _requestBusy = false;
        _requestStatus = 'ACCEPTED';
        _incomingRequest = false;
        _canSend = true;
        _conversation['requestStatus'] = 'ACCEPTED';
        _conversation['isRequest'] = false;
        _conversation['incomingRequest'] = false;
        _conversation['canSend'] = true;
        if (summary != null) _applySummaryInternal(summary);
      });
      chatSnack(context, 'Request accepted — say hello to ${chatUserName(_otherUser)}');
      await _load(silent: true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _requestBusy = false);
      chatSnack(context, pulseErrorMessage(error, fallback: 'Could not accept the request.'));
    }
  }

  Future<void> _declineRequest() async {
    final name = chatUserName(_otherUser);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Decline request?'),
        content: Text('$name will not be able to message you unless you message them first.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Decline')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _requestBusy = true);
    try {
      await context.read<PulseApi>().declineChatRequest(_conversationId);
      if (!mounted) return;
      context.read<ChatRealtime>().removeConversation(_conversationId);
      _closing = true;
      chatSnack(context, 'Request declined');
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _requestBusy = false);
      chatSnack(context, pulseErrorMessage(error, fallback: 'Could not decline the request.'));
    }
  }

  Future<void> _withdrawRequest() async {
    final name = chatUserName(_otherUser);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Withdraw request?'),
        content: Text('Your message request to $name will be removed.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Withdraw')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _requestBusy = true);
    try {
      await context.read<PulseApi>().deleteConversation(_conversationId);
      if (!mounted) return;
      context.read<ChatRealtime>().removeConversation(_conversationId);
      _closing = true;
      chatSnack(context, 'Request withdrawn');
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _requestBusy = false);
      chatSnack(context, pulseErrorMessage(error, fallback: 'Could not withdraw the request.'));
    }
  }

  Future<void> _blockFromBanner() async {
    final name = chatUserName(_otherUser);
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
    setState(() => _requestBusy = true);
    try {
      await context.read<PulseApi>().blockConversationUser(_conversationId);
      if (!mounted) return;
      context.read<ChatRealtime>().removeConversation(_conversationId);
      _closing = true;
      chatSnack(context, '$name has been blocked');
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _requestBusy = false);
      chatSnack(context, pulseErrorMessage(error, fallback: 'Could not block this user.'));
    }
  }

  bool _reportedWithBlock = false;

  Future<void> _reportFromBanner() async {
    final name = chatUserName(_otherUser);
    final api = context.read<PulseApi>();
    final realtime = context.read<ChatRealtime>();
    _reportedWithBlock = false;
    final submitted = await showChatReportSheet(
      context,
      targetName: name,
      reasons: _reportReasons,
      onSubmit: (reason, details, block) async {
        await api.reportConversationUser(
          _conversationId,
          reason: reason,
          details: details,
          block: block,
        );
        _reportedWithBlock = block;
        if (block) realtime.removeConversation(_conversationId);
      },
    );
    if (!submitted || !mounted) return;
    if (_reportedWithBlock) {
      _closing = true;
      chatSnack(context, 'Report submitted. $name has been blocked.');
      Navigator.of(context).pop();
      return;
    }
    chatSnack(context, 'Report submitted. Thank you for keeping Pulse safe.');
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  String _messagePreview(Map<String, dynamic> message) {
    if (message['deleted'] == true) return 'Deleted message';
    final type = '${message['type'] ?? 'TEXT'}';
    final text = (message['text'] as String? ?? '').trim();
    switch (type) {
      case 'STICKER':
        final sticker = message['sticker'];
        if (sticker is Map) return '${sticker['emoji'] ?? '🙂'} ${sticker['label'] ?? 'Sticker'}';
        return 'Sticker';
      case 'IMAGE':
        return text.isEmpty ? '📷 Photo' : '📷 $text';
      case 'VIDEO':
        return '🎥 Video';
      case 'AUDIO':
        return '🎤 Voice message';
      case 'FILE':
        return '📎 ${message['mediaName'] ?? 'File'}';
      default:
        return text.isEmpty ? 'Message' : text;
    }
  }

  String _dayKey(dynamic value) {
    final dt = DateTime.tryParse('${value ?? ''}')?.toLocal();
    if (dt == null) return '';
    return '${dt.year}-${dt.month}-${dt.day}';
  }

  String _dateLabel(dynamic value) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final dt = DateTime.tryParse('${value ?? ''}')?.toLocal();
    if (dt == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (dt.year == now.year) return '${months[dt.month - 1]} ${dt.day}';
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  List<Object> _buildEntries() {
    final entries = <Object>[];
    String? lastDay;
    for (final message in _messages) {
      final day = _dayKey(message['createdAt']);
      if (day != lastDay) {
        entries.add(_dateLabel(message['createdAt']));
        lastDay = day;
      }
      entries.add(message);
    }
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final realtime = context.watch<ChatRealtime>();
    final user = chatUserWithPresence(_otherUser, realtime);
    final name = chatUserName(user);
    final online = chatIsOnline(_otherUser, realtime);
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _openInfo,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Row(
              children: [
                PersonAvatar(user: user, radius: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 1),
                      if (_partnerTyping)
                        const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ChatTypingDots(),
                            SizedBox(width: 6),
                            Text(
                              'typing…',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF6C63FF),
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        )
                      else
                        Text(
                          chatPresenceText(_otherUser, realtime, compact: true),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: online ? const Color(0xFF1F7A4D) : const Color(0xFF777C86),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Video call',
            onPressed: () => startVideoCallFromUi(context, _otherUser),
            icon: const Icon(Icons.videocam_rounded),
          ),
          IconButton(
            tooltip: 'Voice call',
            onPressed: () => startVoiceCallFromUi(context, _otherUser),
            icon: const Icon(Icons.call_rounded),
          ),
          IconButton(
            tooltip: 'Translation settings',
            onPressed: _openTranslationSettings,
            icon: const Icon(Icons.translate_rounded),
          ),
          IconButton(
            tooltip: 'Conversation info',
            onPressed: _openInfo,
            icon: const Icon(Icons.info_outline_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_requestStatus == 'PENDING') _buildRequestBanner(dark, name),
          if (_conversation['muted'] == true)
            Container(
              width: double.infinity,
              color: dark ? const Color(0xFF232733) : const Color(0xFFF3F4F8),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              child: const Row(
                children: [
                  Icon(Icons.notifications_off_outlined, size: 14, color: Color(0xFF777C86)),
                  SizedBox(width: 6),
                  Text(
                    'Notifications are muted for this chat',
                    style: TextStyle(fontSize: 11.5, color: Color(0xFF777C86), fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          Expanded(child: _buildMessageArea(name, realtime, dark)),
          ChatComposer(
            controller: _inputController,
            focusNode: _inputFocus,
            enabled: _canSend,
            sending: _sending,
            attachmentBusy: _attachmentBusy,
            recording: _recording,
            recordSeconds: _recordSeconds,
            recordingBusy: _recordingBusy,
            stickerPacks: _stickerPacks,
            replyPreview: _replyTo == null
                ? null
                : {
                    'name': _replyTo!['senderId'] == _myId ? 'You' : name,
                    'preview': _messagePreview(_replyTo!),
                  },
            onCancelReply: () => setState(() => _replyTo = null),
            onSendText: _sendText,
            onSendSticker: _sendSticker,
            onSendGift: _sendGift,
            onPickImage: _pickImage,
            onPickVideo: _pickVideo,
            onPickFile: _pickFile,
            onStartRecording: _startRecording,
            onStopRecording: _stopRecording,
            onCancelRecording: _cancelRecording,
            onTypingChanged: _onComposerTyping,
            maxVoiceSeconds: _maxVoiceSeconds,
            disabledMessage: _incomingRequest
                ? 'Accept ${chatUserName(_otherUser)}\'s request above to reply.'
                : 'You can\'t send messages in this conversation right now.',
          ),
        ],
      ),
    );
  }

  Widget _buildRequestBanner(bool dark, String name) {
    final busy = _requestBusy;
    if (_incomingRequest) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF272348) : const Color(0xFFF1EFFF),
          border: Border(
            bottom: BorderSide(color: const Color(0xFF6C63FF).withValues(alpha: 0.25)),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.shield_outlined, size: 19, color: Color(0xFF5A50C9)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$name sent you a message request. Accept to reply, or decline, block or report them.',
                    style: TextStyle(
                      color: dark ? const Color(0xFFD9D5FF) : const Color(0xFF4A4470),
                      fontSize: 12.8,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.icon(
                  onPressed: busy ? null : _acceptRequest,
                  style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                  icon: busy
                      ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Accept'),
                ),
                OutlinedButton.icon(
                  onPressed: busy ? null : _declineRequest,
                  style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Decline'),
                ),
                OutlinedButton.icon(
                  onPressed: busy ? null : _blockFromBanner,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: const Color(0xFFC0392B),
                  ),
                  icon: const Icon(Icons.block_rounded, size: 17),
                  label: const Text('Block'),
                ),
                OutlinedButton.icon(
                  onPressed: busy ? null : _reportFromBanner,
                  style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                  icon: const Icon(Icons.flag_outlined, size: 17),
                  label: const Text('Report'),
                ),
              ],
            ),
          ],
        ),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF2A2D3A) : const Color(0xFFF3F4F8),
        border: Border(
          bottom: BorderSide(color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.hourglass_top_rounded, size: 18, color: Color(0xFF8A9099)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Waiting for $name to accept your message request. You can keep adding messages while you wait.',
              style: const TextStyle(color: Color(0xFF6B7180), fontSize: 12.3, height: 1.32, fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(
            onPressed: busy ? null : _withdrawRequest,
            child: const Text('Withdraw'),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageArea(String name, ChatRealtime realtime, bool dark) {
    if (_loading && _messages.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _messages.isEmpty) {
      return Center(
        child: ChatErrorState(
          message: pulseErrorMessage(_error!, fallback: 'Could not load messages.'),
          onRetry: _load,
        ),
      );
    }
    final entries = _buildEntries();
    if (entries.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(vertical: 40),
          children: [
            ChatEmptyState(
              icon: Icons.waving_hand_outlined,
              title: 'Say hello to $name',
              subtitle: _requestStatus == 'PENDING' && _incomingRequest
                  ? 'Accept the request above to start chatting.'
                  : 'Send a message, sticker, photo or voice note to start the conversation.',
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView.builder(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        itemCount: entries.length,
        itemBuilder: (context, index) {
          final entry = entries[index];
          if (entry is String) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: dark ? const Color(0xFF2B2F3C) : const Color(0xFFEDEFF5),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    entry,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF6B7180)),
                  ),
                ),
              ),
            );
          }
          final message = entry as Map<String, dynamic>;
          final id = message['id'] as String? ?? '';
          final mine = message['senderId'] == _myId;
          final reply = message['replyTo'];
          final replyId = reply is Map ? reply['id'] as String? : null;
          return KeyedSubtree(
            key: _messageKeys.putIfAbsent(id, () => GlobalKey()),
            child: ChatMessageBubble(
              message: message,
              mine: mine,
              otherName: name,
              showOriginal: _showOriginalIds.contains(id),
              onToggleOriginal: () => setState(() {
                if (!_showOriginalIds.add(id)) _showOriginalIds.remove(id);
              }),
              onLongPress: () => _showMessageActions(message, mine),
              onReactionTap: (emoji) => _toggleReaction(message, emoji),
              onReplyTap: replyId == null ? null : () => _revealMessage(replyId),
              highlighted: _highlightId == id,
              translating: _translatingIds.contains(id),
              otherLastReadAt: _otherLastReadAt,
            ),
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Message actions: react, copy, reply, translate, delete, report
  // ---------------------------------------------------------------------------

  Future<void> _toggleReaction(Map<String, dynamic> message, String emoji) async {
    final id = message['id'] as String?;
    if (id == null) return;
    try {
      final res = await context.read<PulseApi>().toggleChatReaction(id, emoji);
      final updated = res['message'];
      if (updated is Map && mounted) _upsertMessage(Map<String, dynamic>.from(updated));
    } catch (error) {
      if (mounted) chatSnack(context, pulseErrorMessage(error, fallback: 'Could not update the reaction.'));
    }
  }

  Future<void> _translateMessage(Map<String, dynamic> message) async {
    final id = message['id'] as String?;
    if (id == null || _translatingIds.contains(id)) return;
    setState(() => _translatingIds.add(id));
    try {
      final res = await context.read<PulseApi>().translateChatMessage(id);
      if (!mounted) return;
      final text = res['text'] as String? ?? '';
      final original = message['text'] as String? ?? '';
      final unchanged = res['unchanged'] == true;
      if (unchanged || text.trim().toLowerCase() == original.trim().toLowerCase()) {
        chatSnack(context, 'This message is already in ${chatLanguageLabel(res['language'] as String?)}.');
        return;
      }
      final updated = {
        ...message,
        'translation': {
          'language': res['language'] as String? ?? '',
          'text': text,
          'provider': res['provider'] ?? 'unknown',
        },
        'translationUnavailable': false,
      };
      _upsertMessage(updated);
      if (mounted) setState(() => _showOriginalIds.remove(id));
    } catch (error) {
      if (mounted) chatSnack(context, pulseErrorMessage(error, fallback: 'Translation is unavailable right now.'));
    } finally {
      if (mounted) setState(() => _translatingIds.remove(id));
    }
  }

  Future<void> _deleteMessage(Map<String, dynamic> message, String scope) async {
    final id = message['id'] as String?;
    if (id == null) return;
    if (scope == 'everyone') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Delete for everyone?'),
          content: const Text('This message will be replaced with "This message was deleted" for both of you.'),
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
    }
    try {
      await context.read<PulseApi>().deleteChatMessage(id, scope: scope);
      if (!mounted) return;
      if (scope == 'me') {
        setState(() {
          _messages = _messages.where((item) => item['id'] != id).toList();
          if (_replyTo?['id'] == id) _replyTo = null;
        });
        chatSnack(context, 'Message deleted for you');
      } else {
        chatSnack(context, 'Message deleted for everyone');
        final realtime = _realtime;
        if (realtime == null || !realtime.connected) await _load(silent: true);
      }
    } catch (error) {
      if (mounted) chatSnack(context, pulseErrorMessage(error, fallback: 'Could not delete the message.'));
    }
  }

  Future<void> _reportMessage(Map<String, dynamic> message) async {
    final name = chatUserName(_otherUser);
    final api = context.read<PulseApi>();
    final realtime = context.read<ChatRealtime>();
    _reportedWithBlock = false;
    final submitted = await showChatReportSheet(
      context,
      targetName: name,
      reasons: _reportReasons,
      onSubmit: (reason, details, block) async {
        await api.reportConversationUser(
          _conversationId,
          reason: reason,
          details: details,
          messageId: message['id'] as String?,
          block: block,
        );
        _reportedWithBlock = block;
        if (block) realtime.removeConversation(_conversationId);
      },
    );
    if (!submitted || !mounted) return;
    if (_reportedWithBlock) {
      _closing = true;
      chatSnack(context, 'Report submitted. $name has been blocked.');
      Navigator.of(context).pop();
      return;
    }
    chatSnack(context, 'Report submitted. Thank you for keeping Pulse safe.');
  }

  Future<void> _showMessageActions(Map<String, dynamic> message, bool mine) async {
    if (message['deleted'] == true) return;
    final id = message['id'] as String?;
    if (id == null) return;
    final type = '${message['type'] ?? 'TEXT'}';
    final text = message['text'] as String? ?? '';
    final canCopy = text.trim().isNotEmpty;
    final translation = message['translation'];
    final hasTranslation = translation is Map && '${translation['text'] ?? ''}'.isNotEmpty;
    final canTranslate = type == 'TEXT' &&
        text.trim().isNotEmpty &&
        (!hasTranslation || message['translationUnavailable'] == true);
    final preview = _messagePreview(message);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final reactions = (message['reactions'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        void run(Future<void> Function() action) {
          Navigator.of(sheetContext).pop();
          action();
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  decoration: BoxDecoration(
                    color: dark ? const Color(0xFF232733) : const Color(0xFFF3F4F8),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    preview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: Color(0xFF4A4F5A), height: 1.3),
                  ),
                ),
                const SizedBox(height: 10),
                const Padding(
                  padding: EdgeInsets.only(left: 4, bottom: 6),
                  child: Text(
                    'REACT',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.5, color: Color(0xFF6B7180)),
                  ),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _reactionEmojis.map((emoji) {
                    final mineReaction = reactions.any(
                      (reaction) => reaction['emoji'] == emoji && reaction['reactedByMe'] == true,
                    );
                    return InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => run(() => _toggleReaction(message, emoji)),
                      child: Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: mineReaction
                              ? const Color(0xFF6C63FF).withValues(alpha: 0.18)
                              : (dark ? const Color(0xFF232733) : const Color(0xFFF3F4F8)),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: mineReaction
                                ? const Color(0xFF6C63FF)
                                : theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Text(emoji, style: const TextStyle(fontSize: 22)),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                const Divider(height: 1),
                if (canCopy)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.copy_rounded),
                    title: const Text('Copy text', style: TextStyle(fontWeight: FontWeight.w600)),
                    onTap: () => run(() => copyChatText(context, text)),
                  ),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.reply_rounded),
                  title: const Text('Reply', style: TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () => run(() async {
                    if (!mounted) return;
                    setState(() => _replyTo = message);
                    _inputFocus.requestFocus();
                  }),
                ),
                if (hasTranslation)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.translate_rounded),
                    title: Text(
                      _showOriginalIds.contains(id) ? 'Show translation' : 'Show original',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    onTap: () => run(() async {
                      if (!mounted) return;
                      setState(() {
                        if (!_showOriginalIds.add(id)) _showOriginalIds.remove(id);
                      });
                    }),
                  ),
                if (canTranslate)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.translate_rounded),
                    title: Text(
                      message['translationUnavailable'] == true ? 'Retry translation' : 'Translate',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    onTap: () => run(() => _translateMessage(message)),
                  ),
                if (mine) ...[
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFC0392B)),
                    title: const Text(
                      'Delete for everyone',
                      style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFFC0392B)),
                    ),
                    onTap: () => run(() => _deleteMessage(message, 'everyone')),
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.delete_sweep_outlined),
                    title: const Text('Delete for me', style: TextStyle(fontWeight: FontWeight.w600)),
                    onTap: () => run(() => _deleteMessage(message, 'me')),
                  ),
                ] else ...[
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.delete_outline_rounded),
                    title: const Text('Delete for me', style: TextStyle(fontWeight: FontWeight.w600)),
                    onTap: () => run(() => _deleteMessage(message, 'me')),
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.flag_outlined, color: Color(0xFFC0392B)),
                    title: const Text(
                      'Report message',
                      style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFFC0392B)),
                    ),
                    onTap: () => run(() => _reportMessage(message)),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
