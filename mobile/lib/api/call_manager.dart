import 'dart:async';

import 'package:dio/dio.dart' show DioException;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show BuildContext, ScaffoldMessenger, SnackBar, Text;
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:provider/provider.dart';

import 'chat_socket.dart';
import 'pulse_api.dart';

/// Lifecycle phase of the single voice call Pulse keeps on screen.
enum CallPhase {
  idle,
  incomingRinging,
  outgoingRinging,
  connecting,
  active,
  ended,
  failed,
}

/// A call problem with a message that is safe to show to the user.
class CallException implements Exception {
  CallException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Display name for a user payload shaped like `{username, profile: {...}}`.
String callUserName(Map<String, dynamic>? user) {
  if (user == null) return 'Pulse member';
  final profile = user['profile'];
  final display = profile is Map ? profile['displayName'] : null;
  if (display is String && display.trim().isNotEmpty) return display.trim();
  final fullName = user['fullName'];
  if (fullName is String && fullName.trim().isNotEmpty) return fullName.trim();
  final username = user['username'];
  if (username is String && username.trim().isNotEmpty) return username.trim();
  return 'Pulse member';
}

String callUserHandle(Map<String, dynamic>? user) {
  final username = user?['username'];
  if (username is String && username.trim().isNotEmpty) return '@${username.trim()}';
  return '';
}

/// Formats a call duration as `mm:ss` or `h:mm:ss` for history and call UI.
String formatCallDuration(int seconds) {
  final total = seconds < 0 ? 0 : seconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final secs = total % 60;
  String two(int value) => value.toString().padLeft(2, '0');
  if (hours > 0) return '$hours:${two(minutes)}:${two(secs)}';
  return '${two(minutes)}:${two(secs)}';
}

/// Starts a voice call from a screen tap and surfaces any failure as a snackbar.
Future<void> startVoiceCallFromUi(
  BuildContext context,
  Map<String, dynamic> user,
) async {
  final manager = context.read<CallManager>();
  final messenger = ScaffoldMessenger.of(context);
  try {
    await manager.startCall(user);
  } catch (error) {
    final message = error is CallException
        ? error.message
        : pulseErrorMessage(error, fallback: 'Could not place the call. Please try again.');
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _CallOptions {
  const _CallOptions(this.servers, this.ringTimeoutMs);

  final List<Map<String, dynamic>> servers;
  final int ringTimeoutMs;
}

/// Owns the single active voice call for the signed-in user.
///
/// It negotiates a real WebRTC audio session using the REST call API and
/// Socket.IO signaling forwarded by [ChatRealtime]. Screens listen to this
/// manager; the app overlay host shows the incoming/active call UI globally.
class CallManager extends ChangeNotifier {
  CallManager(this._api, this._realtime) {
    _userId = _api.currentUser?['id'] as String?;
    _realtimeWasConnected = _realtime.connected;
    _api.addListener(_onApiChanged);
    _realtime.addListener(_onRealtimeChanged);
    _subs.add(_realtime.callIncoming.listen(_onIncoming));
    _subs.add(_realtime.callAccepted.listen(_onAccepted));
    _subs.add(_realtime.callEnded.listen(_onEnded));
    _subs.add(_realtime.callIce.listen(_onIce));
  }

  static const List<Map<String, dynamic>> _defaultIceServers = [
    {
      'urls': [
        'stun:stun.l.google.com:19302',
        'stun:stun1.l.google.com:19302',
      ],
    },
  ];

  static const int _defaultRingTimeoutMs = 35000;

  final PulseApi _api;
  final ChatRealtime _realtime;
  final List<StreamSubscription<Map<String, dynamic>>> _subs = [];

  bool _disposed = false;
  String? _userId;
  bool _realtimeWasConnected = false;

  CallPhase _phase = CallPhase.idle;
  String? _callId;
  bool _isCaller = false;
  Map<String, dynamic>? _otherUser;
  int _ringTimeoutMs = _defaultRingTimeoutMs;
  List<Map<String, dynamic>> _iceServers = _defaultIceServers;
  String? _offerSdp;
  DateTime? _answeredAt;
  int _elapsedSeconds = 0;
  int _finalDurationSeconds = 0;
  String _terminalTitle = '';
  String _terminalMessage = '';
  String _terminalStatus = '';
  String? _errorMessage;
  bool _micOn = true;
  bool _speakerOn = true;
  bool _busy = false;
  String? _busyAction;
  bool _startBusy = false;
  bool _startingOutgoing = false;
  bool _failingConnection = false;

  rtc.RTCPeerConnection? _pc;
  rtc.MediaStream? _localStream;
  rtc.MediaStream? _remoteStream;
  rtc.RTCVideoRenderer? _remoteRenderer;
  bool _remoteDescriptionSet = false;
  Future<void> _remoteIceChain = Future<void>.value();
  final List<Map<String, dynamic>> _pendingLocalIce = [];
  final List<Map<String, dynamic>> _pendingRemoteIce = [];
  final List<MapEntry<String, Map<String, dynamic>>> _earlyEvents = [];

  Timer? _ringTimer;
  Timer? _ticker;
  Timer? _dismissTimer;

  // ---------------------------------------------------------------------------
  // Read-only state for the call UI
  // ---------------------------------------------------------------------------

  CallPhase get phase => _phase;

  bool get inCall =>
      _phase == CallPhase.incomingRinging ||
      _phase == CallPhase.outgoingRinging ||
      _phase == CallPhase.connecting ||
      _phase == CallPhase.active;

  bool get hasOverlay => _phase != CallPhase.idle;

  bool get isCaller => _isCaller;

  Map<String, dynamic>? get otherUser => _otherUser;

  String get otherName => callUserName(_otherUser);

  String get otherHandle => callUserHandle(_otherUser);

  String? get errorMessage => _errorMessage;

  bool get busy => _busy;

  bool get accepting => _busy && _busyAction == 'accept';

  bool get rejecting => _busy && _busyAction == 'reject';

  bool get ending => _busy && _busyAction == 'end';

  bool get micOn => _micOn;

  bool get speakerOn => _speakerOn;

  String get terminalTitle => _terminalTitle;

  String get terminalMessage => _terminalMessage;

  String get terminalStatus => _terminalStatus;

  int get elapsedSeconds => _phase == CallPhase.ended || _phase == CallPhase.failed
      ? _finalDurationSeconds
      : _elapsedSeconds;

  bool get canToggleControls =>
      _phase == CallPhase.outgoingRinging ||
      _phase == CallPhase.connecting ||
      _phase == CallPhase.active;

  String get statusLabel {
    switch (_phase) {
      case CallPhase.incomingRinging:
        return 'Incoming voice call';
      case CallPhase.outgoingRinging:
        return 'Ringing…';
      case CallPhase.connecting:
        return 'Connecting…';
      case CallPhase.active:
        return 'Connected';
      case CallPhase.ended:
      case CallPhase.failed:
        return _terminalTitle;
      case CallPhase.idle:
        return '';
    }
  }

  // ---------------------------------------------------------------------------
  // Outgoing call (Page 24)
  // ---------------------------------------------------------------------------

  /// Acquires the microphone, creates a real SDP offer and rings [user].
  ///
  /// Throws [CallException] or a Dio error so the caller's screen can show why
  /// the call was not placed. On success the global call overlay takes over.
  Future<void> startCall(Map<String, dynamic> user) async {
    if (_disposed) return;
    if (inCall) throw CallException('You are already in a call.');
    if (_startBusy) return;
    final calleeId = user['id'];
    if (calleeId is! String || calleeId.trim().isEmpty) {
      throw CallException('This profile cannot be called.');
    }
    if (calleeId == _userId) throw CallException("You can't call yourself.");

    _startBusy = true;
    if (_phase == CallPhase.ended || _phase == CallPhase.failed) {
      _resetState(notify: false);
    }

    rtc.MediaStream? stream;
    try {
      final options = await _loadCallOptions();
      try {
        stream = await _openMicrophone();
      } catch (error) {
        throw CallException(_mediaErrorMessage(error));
      }
      if (_disposed) {
        await _stopStream(stream);
        return;
      }

      _isCaller = true;
      _otherUser = _normalizeUser(user);
      _offerSdp = null;
      _answeredAt = null;
      _elapsedSeconds = 0;
      _finalDurationSeconds = 0;
      _terminalTitle = '';
      _terminalMessage = '';
      _terminalStatus = '';
      _errorMessage = null;
      _micOn = true;
      _speakerOn = true;
      _callId = null;
      _remoteDescriptionSet = false;
      _pendingLocalIce.clear();
      _pendingRemoteIce.clear();
      _earlyEvents.clear();
      _iceServers = options.servers;
      _ringTimeoutMs = options.ringTimeoutMs;
      _localStream = stream;
      _startingOutgoing = true;

      await _createPeerConnection();
      final pc = _pc;
      if (pc == null) throw CallException('Could not prepare the call audio.');
      for (final track in stream.getTracks()) {
        await pc.addTrack(track, stream);
      }
      final offer = await pc.createOffer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': false,
      });
      final offerSdp = offer.sdp;
      if (offerSdp == null || offerSdp.trim().isEmpty) {
        throw CallException('Could not prepare the call audio.');
      }
      await pc.setLocalDescription(offer);

      final response = await _api.startVoiceCall(
        calleeId: calleeId,
        offer: {'sdp': offer.sdp ?? offerSdp, 'type': 'offer'},
      );
      if (_disposed) {
        await _cleanupMedia();
        return;
      }
      final call = response['call'] is Map
          ? Map<String, dynamic>.from(response['call'] as Map)
          : const <String, dynamic>{};
      final callId = call['id'];
      if (callId is! String || callId.isEmpty) {
        throw CallException('The call could not be started.');
      }
      final timeout = response['ringTimeoutMs'];
      _ringTimeoutMs = timeout is num && timeout > 0
          ? timeout.toInt()
          : options.ringTimeoutMs;
      _callId = callId;
      _otherUser = _mergeUser(_otherUser, call['otherUser']);
      _phase = CallPhase.outgoingRinging;
      _startingOutgoing = false;
      _startBusy = false;
      _startRingTimer();
      _notify();
      _flushPendingLocalIce();
      _flushEarlyEvents();
    } catch (error) {
      _startingOutgoing = false;
      _startBusy = false;
      final hadCall = _callId != null;
      await _cleanupMedia();
      if (!hadCall) {
        _phase = CallPhase.idle;
        _callId = null;
        _otherUser = null;
        _isCaller = false;
      }
      _notify();
      if (error is CallException) rethrow;
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // Incoming call (Page 25)
  // ---------------------------------------------------------------------------

  /// Answers the ringing call: prompts for the microphone, creates the SDP
  /// answer and starts the real WebRTC audio session.
  Future<void> acceptCall() async {
    if (_disposed || _phase != CallPhase.incomingRinging || _busy) return;
    final callId = _callId;
    final offer = _offerSdp;
    if (callId == null || offer == null) return;

    _busy = true;
    _busyAction = 'accept';
    _errorMessage = null;
    _notify();

    rtc.MediaStream? stream;
    try {
      stream = await _openMicrophone();
    } catch (error) {
      if (_disposed) return;
      _busy = false;
      _busyAction = null;
      _errorMessage = _mediaErrorMessage(error);
      _notify();
      return;
    }
    if (_disposed || _phase != CallPhase.incomingRinging || _callId != callId) {
      await _stopStream(stream);
      return;
    }

    try {
      _localStream = stream;
      _micOn = true;
      _speakerOn = true;
      await _createPeerConnection();
      final pc = _pc;
      if (pc == null) throw CallException('Could not prepare the call audio.');
      for (final track in stream.getTracks()) {
        await pc.addTrack(track, stream);
      }
      await pc.setRemoteDescription(rtc.RTCSessionDescription(_wireSdp(offer), 'offer'));
      _remoteDescriptionSet = true;
      await _flushPendingRemoteIce();
      final answer = await pc.createAnswer({
        'offerToReceiveAudio': false,
        'offerToReceiveVideo': false,
      });
      final answerSdp = answer.sdp;
      if (answerSdp == null || answerSdp.trim().isEmpty) {
        throw CallException('Could not prepare the call audio.');
      }
      await pc.setLocalDescription(answer);
      if (_disposed || _callId != callId || _phase != CallPhase.incomingRinging) {
        return;
      }

      _answeredAt = DateTime.now();
      _phase = CallPhase.connecting;
      _startTicker();
      _notify();
      unawaited(_applySpeaker());

      final response = await _api.acceptVoiceCall(
        callId,
        answer: {'sdp': answer.sdp ?? answerSdp, 'type': 'answer'},
      );
      if (_disposed || _callId != callId) return;
      if (_phase != CallPhase.connecting && _phase != CallPhase.active) return;
      final call = response['call'] is Map
          ? Map<String, dynamic>.from(response['call'] as Map)
          : const <String, dynamic>{};
      _answeredAt = _parseDate(call['answeredAt']) ?? _answeredAt;
      _otherUser = _mergeUser(_otherUser, call['otherUser']);
      _busy = false;
      _busyAction = null;
      _notify();
    } catch (error) {
      if (_disposed || _callId != callId) return;
      _busy = false;
      _busyAction = null;
      final stillRinging = _phase == CallPhase.incomingRinging;
      if (stillRinging) {
        await _cleanupMedia();
        if (_disposed || _callId != callId) return;
        _phase = CallPhase.incomingRinging;
        _errorMessage = error is CallException
            ? error.message
            : _mediaErrorMessage(error);
        _notify();
        return;
      }
      // The accept request failed after negotiation started. Release the call
      // so neither participant stays stuck in a half-open call.
      try {
        await _api.endVoiceCall(callId);
      } catch (_) {
        // The call may already be gone; the socket event handles that too.
      }
      if (_disposed || _callId != callId) return;
      final message = error is CallException
          ? error.message
          : pulseErrorMessage(
              error,
              fallback: 'Could not answer the call. It may have already ended.',
            );
      await _finalizeTerminal(
        title: 'Call not connected',
        message: message,
        status: 'FAILED',
        durationSeconds: 0,
        autoDismiss: false,
        failed: true,
      );
    }
  }

  /// Declines a ringing incoming call.
  Future<void> rejectCall() async {
    if (_disposed || _phase != CallPhase.incomingRinging || _busy) return;
    final callId = _callId;
    if (callId == null) return;
    _busy = true;
    _busyAction = 'reject';
    _errorMessage = null;
    _notify();
    try {
      await _api.rejectVoiceCall(callId);
      if (_disposed || _callId != callId) return;
      await _finalizeTerminal(
        title: 'Call declined',
        message: 'You declined the call from $otherName.',
        status: 'REJECTED',
        durationSeconds: 0,
        autoDismiss: true,
      );
    } catch (error) {
      if (_disposed || _callId != callId) return;
      _busy = false;
      _busyAction = null;
      final status = error is DioException ? error.response?.statusCode : null;
      if (status == 404 || status == 409) {
        await _finalizeTerminal(
          title: 'Call ended',
          message: 'This call is no longer ringing.',
          status: 'MISSED',
          durationSeconds: 0,
          autoDismiss: true,
        );
        return;
      }
      _errorMessage = pulseErrorMessage(
        error,
        fallback: 'Could not decline the call. Check your connection and try again.',
      );
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Ending a call / controls
  // ---------------------------------------------------------------------------

  /// Cancels a ringing call, declines an incoming call, or hangs up an active
  /// call. The server records duration and notifies the other participant.
  Future<void> endCall() async {
    if (_disposed) return;
    if (_phase == CallPhase.incomingRinging) {
      await rejectCall();
      return;
    }
    if (_phase != CallPhase.outgoingRinging &&
        _phase != CallPhase.connecting &&
        _phase != CallPhase.active) {
      return;
    }
    if (_busy) return;
    final callId = _callId;
    if (callId == null) return;

    _busy = true;
    _busyAction = 'end';
    _errorMessage = null;
    _notify();
    final wasRinging = _phase == CallPhase.outgoingRinging;
    final seconds = elapsedSeconds;
    try {
      final response = await _api.endVoiceCall(callId);
      if (_disposed || _callId != callId) return;
      if (_phase == CallPhase.ended || _phase == CallPhase.failed) return;
      final call = response['call'] is Map
          ? Map<String, dynamic>.from(response['call'] as Map)
          : const <String, dynamic>{};
      final status = call['status'] as String? ?? (wasRinging ? 'CANCELLED' : 'ENDED');
      final duration = (call['durationSeconds'] as num?)?.toInt() ?? seconds;
      if (status == 'CANCELLED') {
        await _finalizeTerminal(
          title: 'Call cancelled',
          message: 'You cancelled the call.',
          status: 'CANCELLED',
          durationSeconds: 0,
          autoDismiss: true,
        );
      } else if (status == 'REJECTED' || status == 'MISSED') {
        await _finalizeTerminal(
          title: 'Call ended',
          message: 'The call is no longer active.',
          status: status,
          durationSeconds: duration,
          autoDismiss: true,
        );
      } else {
        await _finalizeTerminal(
          title: 'Call ended',
          message: 'Call with $otherName ended.',
          status: 'ENDED',
          durationSeconds: duration,
          autoDismiss: true,
        );
      }
    } catch (error) {
      if (_disposed || _callId != callId) return;
      if (_phase == CallPhase.ended || _phase == CallPhase.failed) return;
      final status = error is DioException ? error.response?.statusCode : null;
      if (status == 404) {
        await _finalizeTerminal(
          title: 'Call ended',
          message: 'The call has already ended.',
          status: 'ENDED',
          durationSeconds: seconds,
          autoDismiss: true,
        );
        return;
      }
      _busy = false;
      _busyAction = null;
      _errorMessage = pulseErrorMessage(
        error,
        fallback: 'Could not end the call. Check your connection and try again.',
      );
      _notify();
    }
  }

  /// Mutes or unmutes the microphone track for the active call.
  void toggleMic() {
    if (!canToggleControls || _localStream == null) return;
    _micOn = !_micOn;
    for (final track in _localStream!.getTracks()) {
      track.enabled = _micOn;
    }
    _notify();
  }

  /// Switches between speaker/earpiece on native, or mutes remote playback on web.
  void toggleSpeaker() {
    if (!canToggleControls) return;
    _speakerOn = !_speakerOn;
    _notify();
    unawaited(_applySpeaker());
  }

  /// Closes the ended/failed call overlay.
  void dismissEnded() {
    if (_phase != CallPhase.ended && _phase != CallPhase.failed) return;
    _resetState(notify: true);
  }

  // ---------------------------------------------------------------------------
  // Signaling handlers
  // ---------------------------------------------------------------------------

  Future<void> _autoDecline(String callId) async {
    try {
      await _api.rejectVoiceCall(callId);
    } catch (_) {
      // The caller may already have cancelled.
    }
  }

  void _onIncoming(Map<String, dynamic> payload) {
    if (_disposed) return;
    final rawCall = payload['call'];
    if (rawCall is! Map) return;
    final call = Map<String, dynamic>.from(rawCall);
    final callId = call['id'];
    if (callId is! String || callId.isEmpty) return;
    if (inCall || _startBusy || _startingOutgoing) {
      unawaited(_autoDecline(callId));
      return;
    }
    final offer = call['offer'] ?? call['offerSdp'];
    if (offer is! String || offer.trim().isEmpty) {
      unawaited(_autoDecline(callId));
      return;
    }
    if (_phase == CallPhase.ended || _phase == CallPhase.failed) {
      _resetState(notify: false);
    }
    _callId = callId;
    _isCaller = false;
    _otherUser = _normalizeUser(call['otherUser']);
    _offerSdp = offer;
    _phase = CallPhase.incomingRinging;
    _terminalTitle = '';
    _terminalMessage = '';
    _terminalStatus = '';
    _errorMessage = null;
    _finalDurationSeconds = 0;
    _elapsedSeconds = 0;
    _answeredAt = null;
    _micOn = true;
    _speakerOn = true;
    _busy = false;
    final timeout = payload['ringTimeoutMs'];
    _ringTimeoutMs = timeout is num && timeout > 0
        ? timeout.toInt()
        : _defaultRingTimeoutMs;
    _startRingTimer();
    _notify();
  }

  void _onAccepted(Map<String, dynamic> payload) {
    if (_disposed) return;
    final rawCall = payload['call'];
    if (rawCall is! Map) return;
    final call = Map<String, dynamic>.from(rawCall);
    final callId = call['id'];
    if (callId is! String) return;
    if (_callId == null) {
      if (_startingOutgoing) _earlyEvents.add(MapEntry('accepted', payload));
      return;
    }
    if (callId != _callId || !_isCaller || _phase != CallPhase.outgoingRinging) {
      return;
    }
    unawaited(_applyAccepted(payload));
  }

  Future<void> _applyAccepted(Map<String, dynamic> payload) async {
    final rawCall = payload['call'];
    final call = rawCall is Map
        ? Map<String, dynamic>.from(rawCall)
        : const <String, dynamic>{};
    final answer = payload['answer'];
    final pc = _pc;
    if (pc == null) return;
    if (answer is! String || answer.trim().isEmpty) {
      await _handleConnectionFailure('The call audio could not be established.');
      return;
    }
    _ringTimer?.cancel();
    _ringTimer = null;
    _answeredAt = _parseDate(call['answeredAt']) ?? DateTime.now();
    _elapsedSeconds = 0;
    _errorMessage = null;
    _phase = CallPhase.connecting;
    _startTicker();
    _notify();
    try {
      await pc.setRemoteDescription(rtc.RTCSessionDescription(_wireSdp(answer), 'answer'));
      if (_pc != pc || _disposed) return;
      _remoteDescriptionSet = true;
      await _flushPendingRemoteIce();
      unawaited(_applySpeaker());
    } catch (_) {
      if (_pc != pc) return;
      await _handleConnectionFailure('The call audio could not be established.');
    }
  }

  void _onEnded(Map<String, dynamic> payload) {
    if (_disposed) return;
    final rawCall = payload['call'];
    if (rawCall is! Map) return;
    final call = Map<String, dynamic>.from(rawCall);
    final callId = call['id'];
    if (callId is! String) return;
    if (_callId == null) {
      if (_startingOutgoing) _earlyEvents.add(MapEntry('ended', payload));
      return;
    }
    if (callId != _callId) return;
    if (_phase == CallPhase.idle ||
        _phase == CallPhase.ended ||
        _phase == CallPhase.failed) {
      return;
    }
    final status = call['status'] as String? ?? payload['status'] as String? ?? 'ENDED';
    final reason = payload['reason'] as String? ?? '';
    final duration = (call['durationSeconds'] as num?)?.toInt() ?? elapsedSeconds;
    final name = otherName;

    String title;
    String message;
    switch (status) {
      case 'MISSED':
        if (_isCaller) {
          title = 'No answer';
          message = reason == 'disconnected'
              ? '$name went offline before answering.'
              : '$name did not answer.';
        } else {
          title = 'Missed call';
          message = 'Missed call from $name.';
        }
        break;
      case 'REJECTED':
        title = 'Call declined';
        message = _isCaller ? '$name declined the call.' : 'You declined the call.';
        break;
      case 'CANCELLED':
        if (_isCaller) {
          title = 'Call cancelled';
          message = 'You cancelled the call.';
        } else {
          title = 'Missed call';
          message = 'Missed call from $name.';
        }
        break;
      case 'ENDED':
        title = 'Call ended';
        message = reason == 'disconnected'
            ? '$name lost connection.'
            : 'Call with $name ended.';
        break;
      default:
        title = 'Call ended';
        message = 'The call with $name ended.';
    }

    unawaited(_finalizeTerminal(
      title: title,
      message: message,
      status: status,
      durationSeconds: duration,
      autoDismiss: true,
    ));
  }

  void _onIce(Map<String, dynamic> payload) {
    if (_disposed) return;
    final callId = payload['callId'];
    if (callId is! String) return;
    if (_callId == null) {
      if (_startingOutgoing) _earlyEvents.add(MapEntry('ice', payload));
      return;
    }
    if (callId != _callId) return;
    final rawCandidate = payload['candidate'];
    if (rawCandidate is! Map) return;
    final candidate = Map<String, dynamic>.from(rawCandidate);
    if (_pc == null || !_remoteDescriptionSet) {
      _pendingRemoteIce.add(candidate);
      return;
    }
    unawaited(_addRemoteIce(candidate));
  }

  void _flushEarlyEvents() {
    if (_earlyEvents.isEmpty) return;
    final events = List<MapEntry<String, Map<String, dynamic>>>.from(_earlyEvents);
    _earlyEvents.clear();
    for (final event in events) {
      final call = event.value['call'];
      final callId = call is Map ? call['id'] : event.value['callId'];
      if (callId != _callId) continue;
      switch (event.key) {
        case 'accepted':
          _onAccepted(event.value);
          break;
        case 'ended':
          _onEnded(event.value);
          break;
        case 'ice':
          _onIce(event.value);
          break;
      }
    }
  }

  // ---------------------------------------------------------------------------
  // WebRTC plumbing
  // ---------------------------------------------------------------------------

  Future<_CallOptions> _loadCallOptions() async {
    try {
      final data = await _api.getCallOptions();
      final rawServers = data['iceServers'];
      final servers = rawServers is List
          ? rawServers
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      final timeout = (data['ringTimeoutMs'] as num?)?.toInt();
      return _CallOptions(
        servers.isNotEmpty ? servers : _defaultIceServers,
        timeout != null && timeout > 0 ? timeout : _defaultRingTimeoutMs,
      );
    } catch (_) {
      // A failed options fetch should not block an otherwise valid call.
      return const _CallOptions(_defaultIceServers, _defaultRingTimeoutMs);
    }
  }

  Future<rtc.MediaStream> _openMicrophone() async {
    return rtc.navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': false,
    });
  }

  Future<void> _createPeerConnection() async {
    final pc = await rtc.createPeerConnection({
      'iceServers': _iceServers,
      'sdpSemantics': 'unified-plan',
    });
    _pc = pc;
    pc.onIceCandidate = (candidate) {
      if (!identical(_pc, pc)) return;
      final value = candidate.candidate;
      if (value == null || value.isEmpty) return;
      final payload = <String, dynamic>{
        'candidate': value,
        'sdpMid': candidate.sdpMid,
        'sdpMLineIndex': candidate.sdpMLineIndex,
      };
      if (_callId != null) {
        unawaited(_relayIce(payload));
      } else {
        _pendingLocalIce.add(payload);
      }
    };
    pc.onTrack = (event) {
      if (!identical(_pc, pc)) return;
      if (event.streams.isNotEmpty) {
        unawaited(_attachRemoteStream(event.streams.first));
      }
      _markActive();
    };
    pc.onConnectionState = (state) {
      if (!identical(_pc, pc)) return;
      if (state == rtc.RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _markActive();
      } else if (state == rtc.RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        unawaited(_handleConnectionFailure());
      }
    };
    pc.onIceConnectionState = (state) {
      if (!identical(_pc, pc)) return;
      if (state == rtc.RTCIceConnectionState.RTCIceConnectionStateConnected ||
          state == rtc.RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        _markActive();
      } else if (state == rtc.RTCIceConnectionState.RTCIceConnectionStateFailed) {
        unawaited(_handleConnectionFailure());
      }
    };
  }

  void _flushPendingLocalIce() {
    if (_pendingLocalIce.isEmpty) return;
    final pending = List<Map<String, dynamic>>.from(_pendingLocalIce);
    _pendingLocalIce.clear();
    for (final candidate in pending) {
      unawaited(_relayIce(candidate));
    }
  }

  Future<void> _relayIce(Map<String, dynamic> candidate) async {
    final callId = _callId;
    if (callId == null) {
      _pendingLocalIce.add(candidate);
      return;
    }
    try {
      await _api.sendCallIceCandidate(callId, candidate);
    } catch (_) {
      // Trickle ICE is best-effort; the connection state reports real failures.
    }
  }

  Future<void> _addRemoteIce(Map<String, dynamic> candidate) {
    final pc = _pc;
    if (pc == null) return Future<void>.value();
    _remoteIceChain = _remoteIceChain.then((_) async {
      if (!identical(_pc, pc) || _disposed) return;
      try {
        await pc.addCandidate(rtc.RTCIceCandidate(
          candidate['candidate'] as String?,
          candidate['sdpMid'] as String?,
          candidate['sdpMLineIndex'] is num
              ? (candidate['sdpMLineIndex'] as num).toInt()
              : null,
        ));
      } catch (_) {
        // A late or duplicate candidate is harmless.
      }
    });
    return _remoteIceChain;
  }

  Future<void> _flushPendingRemoteIce() async {
    if (_pendingRemoteIce.isEmpty) return;
    final pending = List<Map<String, dynamic>>.from(_pendingRemoteIce);
    _pendingRemoteIce.clear();
    for (final candidate in pending) {
      await _addRemoteIce(candidate);
    }
  }

  Future<void> _attachRemoteStream(rtc.MediaStream stream) async {
    _remoteStream = stream;
    if (!kIsWeb || _disposed) return;
    try {
      if (_remoteRenderer == null) {
        final renderer = rtc.RTCVideoRenderer();
        await renderer.initialize();
        if (_disposed || _remoteStream != stream) {
          await renderer.dispose();
          return;
        }
        _remoteRenderer = renderer;
      }
      final renderer = _remoteRenderer!;
      renderer.srcObject = stream;
      renderer.muted = !_speakerOn;
    } catch (_) {
      // The call stays up even if the browser refuses the audio element.
    }
  }

  Future<void> _applySpeaker() async {
    if (kIsWeb) {
      _remoteRenderer?.muted = !_speakerOn;
      return;
    }
    try {
      await rtc.Helper.setSpeakerphoneOn(_speakerOn);
    } catch (_) {
      // Earpiece switching is not available on every platform.
    }
  }

  void _markActive() {
    if (_phase != CallPhase.connecting) return;
    _phase = CallPhase.active;
    _answeredAt ??= DateTime.now();
    _startTicker();
    _notify();
  }

  Future<void> _handleConnectionFailure([String? message]) async {
    if (_failingConnection) return;
    if (_phase != CallPhase.connecting && _phase != CallPhase.active) return;
    _failingConnection = true;
    final callId = _callId;
    final name = otherName;
    if (callId != null) {
      try {
        await _api.endVoiceCall(callId);
      } catch (_) {
        // Release is best-effort; the socket event or ring timer also cleans up.
      }
    }
    if (_disposed || _callId != callId) return;
    if (_phase != CallPhase.connecting && _phase != CallPhase.active) return;
    await _finalizeTerminal(
      title: 'Call failed',
      message: message ??
          'Could not keep the audio connected with $name. Check your network and try again.',
      status: 'FAILED',
      durationSeconds: elapsedSeconds,
      autoDismiss: false,
      failed: true,
    );
  }

  // ---------------------------------------------------------------------------
  // Timers and terminal states
  // ---------------------------------------------------------------------------

  void _startRingTimer() {
    _ringTimer?.cancel();
    _ringTimer = Timer(Duration(milliseconds: _ringTimeoutMs + 1500), () {
      if (_disposed) return;
      if (_phase == CallPhase.outgoingRinging) {
        unawaited(_finalizeTerminal(
          title: 'No answer',
          message: '$otherName did not answer.',
          status: 'MISSED',
          durationSeconds: 0,
          autoDismiss: true,
        ));
      } else if (_phase == CallPhase.incomingRinging) {
        unawaited(_finalizeTerminal(
          title: 'Missed call',
          message: 'Missed call from $otherName.',
          status: 'MISSED',
          durationSeconds: 0,
          autoDismiss: true,
        ));
      }
    });
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _updateElapsed());
    _updateElapsed();
  }

  void _updateElapsed() {
    if (_phase != CallPhase.connecting && _phase != CallPhase.active) return;
    final start = _answeredAt;
    if (start == null) return;
    final next = DateTime.now().difference(start).inSeconds;
    final clamped = next < 0 ? 0 : next;
    if (clamped != _elapsedSeconds) {
      _elapsedSeconds = clamped;
      _notify();
    }
  }

  Future<void> _finalizeTerminal({
    required String title,
    required String message,
    required String status,
    required int durationSeconds,
    required bool autoDismiss,
    bool failed = false,
  }) async {
    if (_disposed) return;
    _ringTimer?.cancel();
    _ringTimer = null;
    _ticker?.cancel();
    _ticker = null;
    _dismissTimer?.cancel();
    _dismissTimer = null;
    final callId = _callId;
    await _cleanupMedia();
    if (_disposed) return;
    if (callId != _callId) return; // A different call replaced this one.
    _busy = false;
    _busyAction = null;
    _startBusy = false;
    _startingOutgoing = false;
    _finalDurationSeconds = durationSeconds < 0 ? 0 : durationSeconds;
    _elapsedSeconds = _finalDurationSeconds;
    _terminalTitle = title;
    _terminalMessage = message;
    _terminalStatus = status;
    _errorMessage = null;
    _phase = failed ? CallPhase.failed : CallPhase.ended;
    _notify();
    if (autoDismiss) {
      _dismissTimer = Timer(const Duration(milliseconds: 2800), () {
        if (_phase == CallPhase.ended || _phase == CallPhase.failed) {
          _resetState(notify: true);
        }
      });
    }
  }

  Future<void> _cleanupMedia() async {
    final pc = _pc;
    _pc = null;
    final stream = _localStream;
    _localStream = null;
    final renderer = _remoteRenderer;
    _remoteRenderer = null;
    _remoteStream = null;
    _remoteDescriptionSet = false;
    _remoteIceChain = Future<void>.value();
    _pendingLocalIce.clear();
    _pendingRemoteIce.clear();
    _earlyEvents.clear();
    _failingConnection = false;

    if (pc != null) {
      try {
        pc.onIceCandidate = null;
        pc.onTrack = null;
        pc.onConnectionState = null;
        pc.onIceConnectionState = null;
        await pc.close();
        await pc.dispose();
      } catch (_) {
        // Already closed.
      }
    }
    if (stream != null) await _stopStream(stream);
    if (renderer != null) {
      try {
        renderer.srcObject = null;
        await renderer.dispose();
      } catch (_) {
        // Renderer already disposed.
      }
    }
  }

  Future<void> _stopStream(rtc.MediaStream stream) async {
    for (final track in stream.getTracks()) {
      try {
        await track.stop();
      } catch (_) {
        // Track already stopped.
      }
    }
    try {
      await stream.dispose();
    } catch (_) {
      // Stream already disposed.
    }
  }

  void _resetState({required bool notify}) {
    _ringTimer?.cancel();
    _ringTimer = null;
    _ticker?.cancel();
    _ticker = null;
    _dismissTimer?.cancel();
    _dismissTimer = null;
    unawaited(_cleanupMedia());
    _phase = CallPhase.idle;
    _callId = null;
    _isCaller = false;
    _otherUser = null;
    _offerSdp = null;
    _answeredAt = null;
    _elapsedSeconds = 0;
    _finalDurationSeconds = 0;
    _terminalTitle = '';
    _terminalMessage = '';
    _terminalStatus = '';
    _errorMessage = null;
    _micOn = true;
    _speakerOn = true;
    _busy = false;
    _busyAction = null;
    _startBusy = false;
    _startingOutgoing = false;
    if (notify) _notify();
  }

  // ---------------------------------------------------------------------------
  // Session / realtime connection changes
  // ---------------------------------------------------------------------------

  void _onApiChanged() {
    if (_disposed) return;
    final id = _api.currentUser?['id'] as String?;
    if (id == null) {
      if (_userId != null || hasOverlay || _startBusy) {
        _userId = null;
        _resetState(notify: true);
      }
      return;
    }
    _userId = id;
  }

  void _onRealtimeChanged() {
    if (_disposed) return;
    final connected = _realtime.connected;
    final wasConnected = _realtimeWasConnected;
    _realtimeWasConnected = connected;
    if (!wasConnected || connected) return;
    if (!inCall && !_startBusy) return;
    if (_phase == CallPhase.incomingRinging) {
      // Without the live socket we cannot answer or decline this ring.
      _resetState(notify: true);
      return;
    }
    if (inCall) {
      final name = otherName;
      unawaited(_finalizeTerminal(
        title: 'Call ended',
        message: 'Your live connection dropped, so the call with $name ended.',
        status: 'ENDED',
        durationSeconds: elapsedSeconds,
        autoDismiss: true,
      ));
    }
  }

  // ---------------------------------------------------------------------------
  // Small helpers
  // ---------------------------------------------------------------------------

  Map<String, dynamic> _normalizeUser(dynamic raw) {
    if (raw is! Map) return <String, dynamic>{};
    final user = Map<String, dynamic>.from(raw);
    final rawProfile = user['profile'];
    final profile = rawProfile is Map
        ? Map<String, dynamic>.from(rawProfile)
        : <String, dynamic>{};
    final display = profile['displayName'];
    if (display is! String || display.trim().isEmpty) {
      final fallback = user['fullName'] ?? user['username'];
      if (fallback is String && fallback.trim().isNotEmpty) {
        profile['displayName'] = fallback.trim();
      }
    }
    user['profile'] = profile;
    return user;
  }

  Map<String, dynamic> _mergeUser(
    Map<String, dynamic>? current,
    dynamic fresh,
  ) {
    final base = current ?? <String, dynamic>{};
    if (fresh is! Map) return base;
    final incoming = _normalizeUser(fresh);
    final merged = Map<String, dynamic>.from(base)..addAll(incoming);
    final profile = base['profile'] is Map
        ? Map<String, dynamic>.from(base['profile'] as Map)
        : <String, dynamic>{};
    if (incoming['profile'] is Map) {
      for (final entry in (incoming['profile'] as Map).entries) {
        if (entry.value != null) profile['${entry.key}'] = entry.value;
      }
    }
    merged['profile'] = profile;
    return merged;
  }

  DateTime? _parseDate(dynamic raw) {
    if (raw is String) return DateTime.tryParse(raw)?.toLocal();
    return null;
  }

  /// Returns an SDP with the CRLF line endings and final CRLF that WebRTC
  /// parsers (Chrome/libwebrtc) require when applying a remote description.
  String _wireSdp(String sdp) {
    final normalized = sdp
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceFirst(RegExp(r'\n+$'), '');
    return '${normalized.replaceAll('\n', '\r\n')}\r\n';
  }

  String _mediaErrorMessage(Object error) {
    final text = error.toString();
    final lower = text.toLowerCase();
    if (lower.contains('notallowed') ||
        lower.contains('permission') ||
        lower.contains('denied') ||
        lower.contains('dismissed')) {
      return 'Microphone access is required for voice calls. Allow microphone permission and try again.';
    }
    if (lower.contains('notfound') ||
        lower.contains('devicesnotfound') ||
        lower.contains('no microphone') ||
        lower.contains('requested device not found')) {
      return 'No microphone was found on this device.';
    }
    if (lower.contains('notreadable') ||
        lower.contains('could not start audio source') ||
        lower.contains('in use') ||
        lower.contains('busy')) {
      return 'Your microphone is busy or unavailable. Close other apps using it and try again.';
    }
    return 'Could not access your microphone. Check your microphone permission and try again.';
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _api.removeListener(_onApiChanged);
    _realtime.removeListener(_onRealtimeChanged);
    for (final sub in _subs) {
      sub.cancel();
    }
    _subs.clear();
    _ringTimer?.cancel();
    _ticker?.cancel();
    _dismissTimer?.cancel();
    unawaited(_cleanupMedia());
    super.dispose();
  }
}
