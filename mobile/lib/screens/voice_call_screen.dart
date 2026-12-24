import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/call_manager.dart';
import '../widgets/call_widgets.dart';
import '../widgets/person_widgets.dart';

/// Page 24 — Voice Call Interface.
///
/// Shown in the global call overlay once an outgoing call starts ringing and
/// throughout the real WebRTC audio session. It never shows a fake connection:
/// the duration only ticks while the call is actually connected, and failures
/// are reported with what actually happened.
class VoiceCallScreen extends StatelessWidget {
  const VoiceCallScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final call = context.watch<CallManager>();
    final user = call.otherUser ?? const <String, dynamic>{};
    final name = call.otherName;
    final handle = call.otherHandle;
    final phase = call.phase;
    final terminal = phase == CallPhase.ended || phase == CallPhase.failed;
    final connected = phase == CallPhase.active;
    final showDuration = connected ||
        (phase == CallPhase.ended && call.terminalStatus == 'ENDED') ||
        (phase == CallPhase.failed && call.elapsedSeconds > 0);
    final ringing = phase == CallPhase.outgoingRinging;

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
                          const Icon(Icons.call_rounded, color: Colors.white70, size: 17),
                          const SizedBox(width: 7),
                          Text(
                            'Voice call',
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
                              color: connected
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
                      if (terminal) ...[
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
                      ] else ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (connected) ...[
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF34C77B),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Text(
                              call.statusLabel,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: connected ? const Color(0xFF7FE0AC) : Colors.white70,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        if (showDuration) ...[
                          const SizedBox(height: 8),
                          Text(
                            formatCallDuration(call.elapsedSeconds),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Call duration',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white54, fontSize: 12.5),
                          ),
                        ],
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
                      if (terminal) ...[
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
                      ] else
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CallRoundButton(
                              icon: call.micOn ? Icons.mic_rounded : Icons.mic_off_rounded,
                              label: call.micOn ? 'Mic on' : 'Mic off',
                              color: call.micOn
                                  ? const Color(0xFF3B365A)
                                  : const Color(0xFF7A3E48),
                              selected: call.micOn,
                              onTap: call.busy || !call.canToggleControls ? null : call.toggleMic,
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
                              onTap: call.busy || !call.canToggleControls
                                  ? null
                                  : call.toggleSpeaker,
                            ),
                            CallRoundButton(
                              icon: Icons.call_end_rounded,
                              label: ringing ? 'Cancel call' : 'End call',
                              color: const Color(0xFFE5484D),
                              busy: call.ending,
                              onTap: call.busy ? null : () => call.endCall(),
                            ),
                          ],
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
