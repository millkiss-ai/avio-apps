import 'dart:async';

import 'package:dio/dio.dart' show DioException;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show BuildContext, ScaffoldMessenger, SnackBar, Text;
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:provider/provider.dart';

import 'chat_socket.dart';
import 'pulse_api.dart';

/// Lifecycle phase of the single call Pulse keeps on screen (voice or video).
enum CallPhase {
  idle,
  incomingRinging,
  outgoingRinging,
  connecting,
  active,
  ended,
  failed,
}

/// Whether the active call carries audio only or audio and camera video.
enum CallKind { voice, video }

/// Reads the server's `kind` field (`VOICE` or `VIDEO`), defaulting to voice.
CallKind callKindFromWire(dynamic raw) {
  return raw is String && raw.trim().toUpperCase() == 'VIDEO'
      ? CallKind.video
      : CallKind.voice;
}

/// Wire value understood by the calls API for [kind].
String callKindToWire(CallKind kind) => kind == CallKind.video ? 'VIDEO' : 'VOICE';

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
) {
  return _startCallFromUi(
    context,
    user,
    CallKind.voice,
    fallback: 'Could not place the call. Please try again.',
  );
}

/// Starts a video call from a screen tap and surfaces any failure as a snackbar.
Future<void> startVideoCallFromUi(
  BuildContext context,
  Map<String, dynamic> user,
) {
  return _startCallFromUi(
    context,
    user,
    CallKind.video,
    fallback: 'Could not place the video call. Please try again.',
  );
}

Future<void> _startCallFromUi(
  BuildContext context,
  Map<String, dynamic> user,
  CallKind kind, {
  required String fallback,
}) async {
  final manager = context.read<CallManager>();
  final messenger = ScaffoldMessenger.of(context);
  try {
    await manager.startCall(user, kind: kind);
  } catch (error) {
    final message = error is CallException
        ? error.message
        : pulseErrorMessage(error, fallback: fallback);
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

/// Owns the single active voice or video call for the signed-in user.
///
/// It negotiates a real WebRTC session (audio only, or audio + camera video
/// for [CallKind.video]) using the REST call API and Socket.IO signaling
/// forwarded by [ChatRealtime]. Screens listen to this manager; the app
/// overlay host shows the incoming/active call UI globally.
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
  CallKind _kind = CallKind.voice;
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
  bool _cameraOn = true;
  bool _switchingCamera = false;
  bool _localMirror = true;
  bool _busy = false;
  String? _busyAction;
  bool _startBusy = false;
  bool _startingOutgoing = false;
  bool _failingConnection = false;

  rtc.RTCPeerConnection? _pc;
  rtc.MediaStream? _localStream;
  rtc.MediaStream? _remoteStream;
  rtc.RTCVideoRenderer? _remoteRenderer;
  rtc.RTCVideoRenderer? _localRenderer;
  int _mediaGeneration = 0;
  Future<void> _remoteAttachChain = Future<void>.value();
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

  CallKind get kind => _kind;

  bool get isVideo => _kind == CallKind.video;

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

  bool get cameraOn => _cameraOn;

  bool get switchingCamera => _switchingCamera;

  /// Whether the local self-preview should be mirrored (front camera).
  bool get localMirror => _localMirror;

  /// The local camera preview renderer, once the camera stream is attached.
  rtc.RTCVideoRenderer? get localRenderer => _localRenderer;

  /// The remote renderer, once the other participant's stream is attached.
  rtc.RTCVideoRenderer? get remoteRenderer => _remoteRenderer;

  /// True when the local camera is live and its preview renderer is ready.
  bool get localVideoReady =>
      _localRenderer != null && _localStream?.getVideoTracks().isNotEmpty == true;

  /// True only when a real remote video track has been received and attached.
  bool get remoteVideoReady =>
      _remoteRenderer != null && _remoteStream?.getVideoTracks().isNotEmpty == true;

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
        return isVideo ? 'Incoming video call' : 'Incoming voice call';
      case CallPhase.outgoingRinging:
        return 'is waiting for answer…';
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
  // Outgoing call (Page 24 voice / Page 27 video)
  // ---------------------------------------------------------------------------

  /// Acquires the microphone (and camera for [CallKind.video]), creates a real
  /// SDP offer and rings [user].
  ///
  /// Throws [CallException] or a Dio error so the caller's screen can show why
  /// the call was not placed. On success the global call overlay takes over.
  Future<void> startCall(
    Map<String, dynamic> user, {
    CallKind kind = CallKind.voice,
  }) async {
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

    final isVideo = kind == CallKind.video;
    final prepareError =
        isVideo ? 'Could not prepare the video call.' : 'Could not prepare the call audio.';
    rtc.MediaStream? stream;
    try {
      final options = await _loadCallOptions();
      try {
        stream = await _openMedia(kind);
      } on CallException {
        rethrow;
      } catch (error) {
        throw CallException(_mediaErrorMessage(error, video: isVideo));
      }
      if (_disposed) {
        await _stopStream(stream);
        return;
      }

      _kind = kind;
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
      _cameraOn = true;
      _switchingCamera = false;
      _localMirror = true;
      _callId = null;
      _remoteDescriptionSet = false;
      _pendingLocalIce.clear();
      _pendingRemoteIce.clear();
      _earlyEvents.clear();
      _iceServers = options.servers;
      _ringTimeoutMs = options.ringTimeoutMs;
      _localStream = stream;
      _startingOutgoing = true;

      if (isVideo) {
        await _attachLocalVideo(stream);
      }

      await _createPeerConnection();
      final pc = _pc;
      if (pc == null) throw CallException(prepareError);
      for (final track in stream.getTracks()) {
        await pc.addTrack(track, stream);
      }
      final offer = await pc.createOffer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': isVideo,
      });
      final offerSdp = offer.sdp;
      if (offerSdp == null || offerSdp.trim().isEmpty) {
        throw CallException(prepareError);
      }
      await pc.setLocalDescription(offer);

      final response = await _api.startCall(
        calleeId: calleeId,
        kind: callKindToWire(kind),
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
        _kind = CallKind.voice;
        _cameraOn = true;
        _switchingCamera = false;
        _localMirror = true;
      }
      _notify();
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
    final video = isVideo;
    final prepareError =
        video ? 'Could not prepare the video call.' : 'Could not prepare the call audio.';

    rtc.MediaStream? stream;
    try {
      stream = await _openMedia(_kind);
    } catch (error) {
      if (_disposed) return;
      _busy = false;
      _busyAction = null;
      _errorMessage = error is CallException
          ? error.message
          : _mediaErrorMessage(error, video: video);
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
      _cameraOn = true;
      _switchingCamera = false;
      _localMirror = true;
      if (video) {
        await _attachLocalVideo(stream);
      }
      await _createPeerConnection();
      final pc = _pc;
      if (pc == null) throw CallException(prepareError);
      for (final track in stream.getTracks()) {
        await pc.addTrack(track, stream);
      }
      await pc.setRemoteDescription(rtc.RTCSessionDescription(_wireSdp(offer), 'offer'));
      _remoteDescriptionSet = true;
      await _flushPendingRemoteIce();
      final answer = await pc.createAnswer({
        'offerToReceiveAudio': video,
        'offerToReceiveVideo': video,
      });
      final answerSdp = answer.sdp;
      if (answerSdp == null || answerSdp.trim().isEmpty) {
        throw CallException(prepareError);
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

      final response = await _api.acceptCall(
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
            : _mediaErrorMessage(error, video: video);
        _notify();
        return;
      }
      // The accept request failed after negotiation started. Release the call
      // so neither participant stays stuck in a half-open call.
      try {
        await _api.endCall(callId);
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
      await _api.rejectCall(callId);
      if (_disposed || _callId != callId) return;
      await _finalizeTerminal(
        title: isVideo ? 'Video call declined' : 'Call declined',
        message: 'You declined the ${isVideo ? 'video ' : ''}call from $otherName.',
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
    final video = isVideo;
    try {
      final response = await _api.endCall(callId);
      if (_disposed || _callId != callId) return;
      if (_phase == CallPhase.ended || _phase == CallPhase.failed) return;
      final call = response['call'] is Map
          ? Map<String, dynamic>.from(response['call'] as Map)
          : const <String, dynamic>{};
      final status = call['status'] as String? ?? (wasRinging ? 'CANCELLED' : 'ENDED');
      final duration = (call['durationSeconds'] as num?)?.toInt() ?? seconds;
      if (status == 'CANCELLED') {
        await _finalizeTerminal(
          title: video ? 'Video call cancelled' : 'Call cancelled',
          message: 'You cancelled the ${video ? 'video ' : ''}call.',
          status: 'CANCELLED',
          durationSeconds: 0,
          autoDismiss: true,
        );
      } else if (status == 'REJECTED' || status == 'MISSED') {
        await _finalizeTerminal(
          title: video ? 'Video call ended' : 'Call ended',
          message: 'The ${video ? 'video ' : ''}call is no longer active.',
          status: status,
          durationSeconds: duration,
          autoDismiss: true,
        );
      } else {
        await _finalizeTerminal(
          title: video ? 'Video call ended' : 'Call ended',
          message: '${video ? 'Video call' : 'Call'} with $otherName ended.',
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
          title: video ? 'Video call ended' : 'Call ended',
          message: 'The ${video ? 'video ' : ''}call has already ended.',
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
  ///
  /// Only audio tracks are touched so a video call keeps sending camera frames.
  void toggleMic() {
    if (!canToggleControls || _localStream == null) return;
    final audioTracks = _localStream!.getAudioTracks();
    if (audioTracks.isEmpty) return;
    _micOn = !_micOn;
    for (final track in audioTracks) {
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

  /// Turns the camera capture track on or off during a video call.
  ///
  /// Only video tracks are touched so the microphone keeps working.
  void toggleCamera() {
    if (!isVideo || !canToggleControls || _localStream == null) return;
    final videoTracks = _localStream!.getVideoTracks();
    if (videoTracks.isEmpty) return;
    _cameraOn = !_cameraOn;
    for (final track in videoTracks) {
      track.enabled = _cameraOn;
    }
    _errorMessage = null;
    _notify();
  }

  /// Switches to another camera when the device has one.
  ///
  /// Native platforms use the WebRTC camera switch; on web the next available
  /// `videoinput` device is opened and swapped into the video sender. When no
  /// other camera exists an inline notice says so instead of pretending.
  Future<void> switchCamera() async {
    if (_disposed || !isVideo || !canToggleControls || _switchingCamera) return;
    final stream = _localStream;
    final pc = _pc;
    if (stream == null || pc == null) return;
    _switchingCamera = true;
    _errorMessage = null;
    _notify();
    try {
      if (kIsWeb) {
        await _switchWebCamera(stream, pc);
      } else {
        final tracks = stream.getVideoTracks();
        if (tracks.isEmpty) throw CallException('No camera is active.');
        final switched = await rtc.Helper.switchCamera(tracks.first);
        if (!switched) throw CallException('Could not switch cameras on this device.');
        _localMirror = !_localMirror;
      }
    } on CallException catch (error) {
      _errorMessage = error.message;
    } catch (_) {
      _errorMessage = 'Could not switch cameras on this device.';
    } finally {
      if (!_disposed) {
        _switchingCamera = false;
        _notify();
      }
    }
  }

  Future<void> _switchWebCamera(
    rtc.MediaStream stream,
    rtc.RTCPeerConnection pc,
  ) async {
    final devices = await rtc.navigator.mediaDevices.enumerateDevices();
    final cameras = devices
        .where((device) => device.kind == 'videoinput')
        .toList(growable: false);
    if (cameras.length < 2) {
      throw CallException('No other camera was found on this device.');
    }
    final currentTracks = stream.getVideoTracks();
    if (currentTracks.isEmpty) throw CallException('No camera is active.');
    final currentId = currentTracks.first.getSettings()['deviceId'];
    final currentIndex = cameras.indexWhere((camera) => camera.deviceId == currentId);
    final next = cameras[(currentIndex + 1) % cameras.length];
    final fresh = await rtc.navigator.mediaDevices.getUserMedia({
      'audio': false,
      'video': {'deviceId': {'exact': next.deviceId}},
    });
    final newTracks = fresh.getVideoTracks();
    if (newTracks.isEmpty) throw CallException('Could not switch cameras on this device.');
    final newTrack = newTracks.first;
    rtc.RTCRtpSender? sender;
    final senders = await pc.getSenders();
    for (final candidate in senders) {
      if (candidate.track?.kind == 'video') {
        sender = candidate;
        break;
      }
    }
    if (sender == null) throw CallException('No camera is active.');
    await sender.replaceTrack(newTrack);
    for (final old in currentTracks) {
      await stream.removeTrack(old);
      await old.stop();
    }
    await stream.addTrack(newTrack);
    if (_localRenderer != null) {
      _localRenderer!.srcObject = stream;
    }
    // A rear/environment camera should not be mirrored in the self preview.
    final label = next.label.toLowerCase();
    _localMirror =
        !(label.contains('back') || label.contains('rear') || label.contains('environment'));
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
      await _api.rejectCall(callId);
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
    _kind = callKindFromWire(call['kind']);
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
    _cameraOn = true;
    _switchingCamera = false;
    _localMirror = true;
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
    final establishError = isVideo
        ? 'The video call could not be established.'
        : 'The call audio could not be established.';
    if (answer is! String || answer.trim().isEmpty) {
      await _handleConnectionFailure(establishError);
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
      await _handleConnectionFailure(establishError);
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

    final video = isVideo;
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
          title = video ? 'Missed video call' : 'Missed call';
          message = 'Missed ${video ? 'video ' : ''}call from $name.';
        }
        break;
      case 'REJECTED':
        title = video ? 'Video call declined' : 'Call declined';
        message = _isCaller
            ? '$name declined the ${video ? 'video ' : ''}call.'
            : 'You declined the ${video ? 'video ' : ''}call.';
        break;
      case 'CANCELLED':
        if (_isCaller) {
          title = video ? 'Video call cancelled' : 'Call cancelled';
          message = 'You cancelled the ${video ? 'video ' : ''}call.';
        } else {
          title = video ? 'Missed video call' : 'Missed call';
          message = 'Missed ${video ? 'video ' : ''}call from $name.';
        }
        break;
      case 'ENDED':
        title = video ? 'Video call ended' : 'Call ended';
        message = reason == 'disconnected'
            ? '$name lost connection.'
            : '${video ? 'Video call' : 'Call'} with $name ended.';
        break;
      default:
        title = video ? 'Video call ended' : 'Call ended';
        message = 'The ${video ? 'video ' : ''}call with $name ended.';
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

  /// Opens the microphone, plus the front camera for video calls.
  Future<rtc.MediaStream> _openMedia(CallKind kind) async {
    final video = kind == CallKind.video;
    final stream = await rtc.navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': video
          ? {
              'facingMode': 'user',
              'width': {'ideal': 1280},
              'height': {'ideal': 720},
            }
          : false,
    });
    if (video && stream.getVideoTracks().isEmpty) {
      await _stopStream(stream);
      throw CallException('No camera was found on this device.');
    }
    return stream;
  }

  /// Creates the self-preview renderer for a video call's local camera stream.
  Future<void> _attachLocalVideo(rtc.MediaStream stream) async {
    if (!isVideo) return;
    final generation = _mediaGeneration;
    rtc.RTCVideoRenderer? renderer;
    try {
      renderer = rtc.RTCVideoRenderer();
      await renderer.initialize();
      if (_disposed || generation != _mediaGeneration || _localStream != stream) {
        await renderer.dispose();
        return;
      }
      _localRenderer = renderer;
      renderer.srcObject = stream;
      // The preview never plays local audio: muted on web, untouched on native
      // (native `muted` controls the microphone, not playback).
      if (kIsWeb) renderer.muted = true;
    } catch (_) {
      if (_localRenderer == renderer) _localRenderer = null;
      try {
        renderer?.srcObject = null;
        await renderer?.dispose();
      } catch (_) {
        // Renderer was never fully created.
      }
      throw CallException('Could not start your camera preview.');
    }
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
        _queueRemoteStream(event.streams.first);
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

  /// Serializes remote stream attachment so audio and video `onTrack` events
  /// cannot race each other into creating two renderers.
  void _queueRemoteStream(rtc.MediaStream stream) {
    final generation = _mediaGeneration;
    _remoteAttachChain = _remoteAttachChain.then(
      (_) => _attachRemoteStream(stream, generation),
    );
  }

  Future<void> _attachRemoteStream(rtc.MediaStream stream, int generation) async {
    if (_disposed || generation != _mediaGeneration) return;
    _remoteStream = stream;
    // Native voice calls play remote audio through the WebRTC audio session;
    // only web needs a renderer for them. Video calls always render.
    if (!isVideo && !kIsWeb) return;
    rtc.RTCVideoRenderer? created;
    try {
      if (_remoteRenderer == null) {
        created = rtc.RTCVideoRenderer();
        await created.initialize();
        if (_disposed || generation != _mediaGeneration) {
          await created.dispose();
          return;
        }
        _remoteRenderer = created;
        created = null;
      }
      final renderer = _remoteRenderer!;
      renderer.srcObject = stream;
      // On web the renderer's audio element plays remote sound, so muting it
      // implements the speaker toggle. Native routing uses _applySpeaker().
      if (kIsWeb) renderer.muted = !_speakerOn;
      _notify();
    } catch (_) {
      if (created != null) {
        try {
          await created.dispose();
        } catch (_) {
          // Renderer was never fully created.
        }
      }
      // The call stays up even if the platform refuses to render the stream.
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
    final video = isVideo;
    if (callId != null) {
      try {
        await _api.endCall(callId);
      } catch (_) {
        // Release is best-effort; the socket event or ring timer also cleans up.
      }
    }
    if (_disposed || _callId != callId) return;
    if (_phase != CallPhase.connecting && _phase != CallPhase.active) return;
    await _finalizeTerminal(
      title: video ? 'Video call failed' : 'Call failed',
      message: message ??
          (video
              ? 'Could not keep the video call connected with $name. Check your network and try again.'
              : 'Could not keep the audio connected with $name. Check your network and try again.'),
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
          title: isVideo ? 'Missed video call' : 'Missed call',
          message: 'Missed ${isVideo ? 'video ' : ''}call from $otherName.',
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
    _mediaGeneration++;
    final pc = _pc;
    _pc = null;
    final stream = _localStream;
    _localStream = null;
    final renderer = _remoteRenderer;
    _remoteRenderer = null;
    final localRenderer = _localRenderer;
    _localRenderer = null;
    _remoteStream = null;
    _remoteAttachChain = Future<void>.value();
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
    if (localRenderer != null) {
      try {
        localRenderer.srcObject = null;
        await localRenderer.dispose();
      } catch (_) {
        // Renderer already disposed.
      }
    }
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
    _kind = CallKind.voice;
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
    _cameraOn = true;
    _switchingCamera = false;
    _localMirror = true;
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
      final video = isVideo;
      unawaited(_finalizeTerminal(
        title: video ? 'Video call ended' : 'Call ended',
        message:
            'Your live connection dropped, so the ${video ? 'video ' : ''}call with $name ended.',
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

  String _mediaErrorMessage(Object error, {bool video = false}) {
    final text = error.toString();
    final lower = text.toLowerCase();
    if (lower.contains('notallowed') ||
        lower.contains('permission') ||
        lower.contains('denied') ||
        lower.contains('dismissed')) {
      return video
          ? 'Camera and microphone access is required for video calls. Allow camera and microphone permissions and try again.'
          : 'Microphone access is required for voice calls. Allow microphone permission and try again.';
    }
    if (lower.contains('notfound') ||
        lower.contains('devicesnotfound') ||
        lower.contains('no microphone') ||
        lower.contains('no camera') ||
        lower.contains('requested device not found')) {
      return video
          ? 'No camera or microphone was found on this device.'
          : 'No microphone was found on this device.';
    }
    if (lower.contains('notreadable') ||
        lower.contains('could not start audio source') ||
        lower.contains('in use') ||
        lower.contains('busy')) {
      return video
          ? 'Your camera or microphone is busy or unavailable. Close other apps using it and try again.'
          : 'Your microphone is busy or unavailable. Close other apps using it and try again.';
    }
    return video
        ? 'Could not access your camera and microphone. Check your camera and microphone permissions and try again.'
        : 'Could not access your microphone. Check your microphone permission and try again.';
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
