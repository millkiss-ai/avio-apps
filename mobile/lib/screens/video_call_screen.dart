import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:provider/provider.dart';

import '../api/call_manager.dart';
import '../widgets/call_widgets.dart';
import '../widgets/person_widgets.dart';

/// Page 27 — Video Call Interface.
///
/// Shown in the global call overlay for an outgoing or active video call. The
/// remote camera fills the screen only once a real remote video track has been
/// received; until then (and if the peer's camera is off) an honest placeholder
/// shows who is being called and the real connection status. The local camera
/// preview sits in a draggable picture-in-picture tile above the controls.
class VideoCallScreen extends StatefulWidget {
  const VideoCallScreen({super.key});

  @override
  State<VideoCallScreen> createState() => _VideoCallScreenState();
}

class _VideoCallScreenState extends State<VideoCallScreen> {
  static const double _pipWidth = 108;
  static const double _pipHeight = 152;
  static const double _controlsReserve = 136;

  Offset? _pipOffset;

  double _clamp(double value, double max) {
    if (value < 0) return 0;
    if (value > max) return max;
    return value;
  }

  @override
  Widget build(BuildContext context) {
    final call = context.watch<CallManager>();
    final phase = call.phase;
    final terminal = phase == CallPhase.ended || phase == CallPhase.failed;
    if (terminal) return _TerminalVideoCallView(call: call);
    return _buildLive(context, call);
  }

  Widget _buildLive(BuildContext context, CallManager call) {
    final user = call.otherUser ?? const <String, dynamic>{};
    final name = call.otherName;
    final handle = call.otherHandle;
    final phase = call.phase;
    final connected = phase == CallPhase.active;
    final ringing = phase == CallPhase.outgoingRinging;
    final showDuration = connected || call.elapsedSeconds > 0;

    return CallBackdrop(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxLeft = constraints.maxWidth - _pipWidth - 12 < 0
              ? 0.0
              : constraints.maxWidth - _pipWidth - 12;
          final maxTop = constraints.maxHeight - _pipHeight - _controlsReserve < 0
              ? 0.0
              : constraints.maxHeight - _pipHeight - _controlsReserve;
          final rawPip = _pipOffset ?? Offset(maxLeft, maxTop);
          final pipOffset = Offset(
            _clamp(rawPip.dx, maxLeft),
            _clamp(rawPip.dy, maxTop),
          );

          return Stack(
            fit: StackFit.expand,
            children: [
              // Remote camera (or the honest waiting placeholder).
              Positioned.fill(
                child: call.remoteVideoReady
                    ? rtc.RTCVideoView(
                        call.remoteRenderer!,
                        objectFit: rtc.RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                      )
                    : _buildRemotePlaceholder(call, user, name, handle, connected, showDuration),
              ),
              // Subtle scrims keep the top pills and bottom controls readable.
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.42),
                          Colors.transparent,
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.62),
                        ],
                        stops: const [0.0, 0.22, 0.68, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
              // Draggable local camera preview (picture-in-picture).
              Positioned(
                left: pipOffset.dx,
                top: pipOffset.dy,
                width: _pipWidth,
                height: _pipHeight,
                child: _buildPip(call, maxLeft, maxTop),
              ),
              // Top info pills and bottom controls.
              Positioned.fill(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                      child: Row(
                        children: [
                          Flexible(
                            child: _OverlayPill(
                              icon: Icons.videocam_rounded,
                              text: name.isEmpty ? 'Video call' : 'Video call · $name',
                            ),
                          ),
                          const SizedBox(width: 8),
                          _OverlayPill(
                            statusDot: connected,
                            text: showDuration
                                ? '${call.statusLabel} · ${formatCallDuration(call.elapsedSeconds)}'
                                : call.statusLabel,
                            boldValue: connected,
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (call.errorMessage != null) ...[
                            Center(
                              child: CallNotice(
                                icon: Icons.error_outline_rounded,
                                text: call.errorMessage!,
                                color: const Color(0xFFFFB4B4),
                                background: const Color(0x33E5484D),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CallRoundButton(
                                icon: call.cameraOn
                                    ? Icons.videocam_rounded
                                    : Icons.videocam_off_rounded,
                                label: call.cameraOn ? 'Camera on' : 'Camera off',
                                color: call.cameraOn
                                    ? const Color(0xFF3B365A)
                                    : const Color(0xFF7A3E48),
                                selected: call.cameraOn,
                                size: 54,
                                labelSize: 10.5,
                                onTap: call.busy || !call.canToggleControls
                                    ? null
                                    : call.toggleCamera,
                              ),
                              CallRoundButton(
                                icon: call.micOn ? Icons.mic_rounded : Icons.mic_off_rounded,
                                label: call.micOn ? 'Mic on' : 'Mic off',
                                color: call.micOn
                                    ? const Color(0xFF3B365A)
                                    : const Color(0xFF7A3E48),
                                selected: call.micOn,
                                size: 54,
                                labelSize: 10.5,
                                onTap: call.busy || !call.canToggleControls
                                    ? null
                                    : call.toggleMic,
                              ),
                              CallRoundButton(
                                icon: Icons.cameraswitch_rounded,
                                label: call.switchingCamera ? 'Switching…' : 'Flip camera',
                                color: const Color(0xFF3B365A),
                                size: 54,
                                labelSize: 10.5,
                                busy: call.switchingCamera,
                                selected: call.switchingCamera,
                                onTap: call.busy || !call.canToggleControls
                                    ? null
                                    : call.switchCamera,
                              ),
                              CallRoundButton(
                                icon: call.speakerOn
                                    ? Icons.volume_up_rounded
                                    : Icons.volume_off_rounded,
                                label: call.speakerOn ? 'Speaker on' : 'Speaker off',
                                color: call.speakerOn
                                    ? const Color(0xFF3B365A)
                                    : const Color(0xFF7A3E48),
                                selected: call.speakerOn,
                                size: 54,
                                labelSize: 10.5,
                                onTap: call.busy || !call.canToggleControls
                                    ? null
                                    : call.toggleSpeaker,
                              ),
                              CallRoundButton(
                                icon: Icons.call_end_rounded,
                                label: ringing ? 'Cancel call' : 'End call',
                                color: const Color(0xFFE5484D),
                                size: 54,
                                labelSize: 10.5,
                                busy: call.ending,
                                onTap: call.busy ? null : () => call.endCall(),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildRemotePlaceholder(
    CallManager call,
    Map<String, dynamic> user,
    String name,
    String handle,
    bool connected,
    bool showDuration,
  ) {
    return Container(
      decoration: const BoxDecoration(gradient: kCallGradient),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.05),
                  border: Border.all(
                    color: connected
                        ? const Color(0xFF34C77B).withValues(alpha: 0.7)
                        : Colors.white.withValues(alpha: 0.14),
                    width: 2,
                  ),
                ),
                child: PersonAvatar(user: user, radius: 66, showOnlineDot: false),
              ),
              const SizedBox(height: 20),
              Text(
                name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 27,
                  fontWeight: FontWeight.w900,
                  height: 1.15,
                ),
              ),
              if (handle.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  handle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white54, fontSize: 14.5),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                call.statusLabel,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: connected ? const Color(0xFF7FE0AC) : Colors.white70,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (showDuration) ...[
                const SizedBox(height: 6),
                Text(
                  formatCallDuration(call.elapsedSeconds),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Call duration',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPip(CallManager call, double maxLeft, double maxTop) {
    final previewing = call.localVideoReady && call.cameraOn;
    return Semantics(
      container: true,
      label: 'Your camera preview. Drag to move.',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanUpdate: (details) {
          setState(() {
            final base = _pipOffset ?? Offset(maxLeft, maxTop);
            _pipOffset = Offset(
              _clamp(base.dx + details.delta.dx, maxLeft),
              _clamp(base.dy + details.delta.dy, maxTop),
            );
          });
        },
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14.5),
            child: ColoredBox(
              color: const Color(0xFF221E36),
              child: previewing
                  ? rtc.RTCVideoView(
                      call.localRenderer!,
                      objectFit: rtc.RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                      mirror: call.localMirror,
                    )
                  : Center(
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              call.cameraOn
                                  ? Icons.videocam_rounded
                                  : Icons.videocam_off_rounded,
                              color: Colors.white60,
                              size: 26,
                            ),
                            const SizedBox(height: 5),
                            Text(
                              call.cameraOn ? 'Starting camera…' : 'Camera off',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small translucent pill overlaid on the video feed.
class _OverlayPill extends StatelessWidget {
  const _OverlayPill({
    this.icon,
    required this.text,
    this.statusDot = false,
    this.boldValue = false,
  });

  final IconData? icon;
  final String text;
  final bool statusDot;
  final bool boldValue;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: Colors.white70, size: 14),
            const SizedBox(width: 5),
          ],
          if (statusDot) ...[
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: Color(0xFF34C77B),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: boldValue ? const Color(0xFFB6F2D2) : Colors.white70,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Terminal state for a video call: ended, missed, declined, cancelled, failed.
class _TerminalVideoCallView extends StatelessWidget {
  const _TerminalVideoCallView({required this.call});

  final CallManager call;

  @override
  Widget build(BuildContext context) {
    final user = call.otherUser ?? const <String, dynamic>{};
    final name = call.otherName;
    final handle = call.otherHandle;
    final ended = call.terminalStatus == 'ENDED';
    final showDuration =
        (ended && call.phase == CallPhase.ended) ||
        (call.phase == CallPhase.failed && call.elapsedSeconds > 0);

    return CallBackdrop(
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.videocam_rounded, color: Colors.white70, size: 17),
                          const SizedBox(width: 7),
                          Text(
                            'Video call',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.05),
                            border: Border.all(
                              color: ended
                                  ? const Color(0xFF34C77B).withValues(alpha: 0.7)
                                  : Colors.white.withValues(alpha: 0.14),
                              width: 2,
                            ),
                          ),
                          child: PersonAvatar(user: user, radius: 64, showOnlineDot: false),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        name,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          height: 1.15,
                        ),
                      ),
                      if (handle.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          handle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white54, fontSize: 14.5),
                        ),
                      ],
                      const SizedBox(height: 22),
                      Text(
                        call.terminalTitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        call.terminalMessage,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.4),
                      ),
                      if (showDuration) ...[
                        const SizedBox(height: 12),
                        Text(
                          formatCallDuration(call.elapsedSeconds),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                      if (call.errorMessage != null) ...[
                        const SizedBox(height: 18),
                        Center(
                          child: CallNotice(
                            icon: Icons.error_outline_rounded,
                            text: call.errorMessage!,
                            color: const Color(0xFFFFB4B4),
                            background: const Color(0x33E5484D),
                          ),
                        ),
                      ],
                      const Spacer(),
                      const SizedBox(height: 24),
                      Center(
                        child: FilledButton.icon(
                          onPressed: call.dismissEnded,
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xFF15131F),
                            minimumSize: const Size(180, 50),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          icon: const Icon(Icons.check_rounded),
                          label: const Text(
                            'Close',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
