import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/call_manager.dart';
import '../widgets/call_widgets.dart';
import '../widgets/person_widgets.dart';

/// Page 25 — Incoming Voice Call.
///
/// Appears over any screen when the server rings this user. Accept prompts for
/// microphone access and answers with a real WebRTC SDP; Reject declines the
/// call. No microphone is opened until Accept is tapped.
class IncomingVoiceCallScreen extends StatelessWidget {
  const IncomingVoiceCallScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final call = context.watch<CallManager>();
    final user = call.otherUser ?? const <String, dynamic>{};
    final name = call.otherName;
    final handle = call.otherHandle;

    return CallBackdrop(
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.call_received_rounded,
                            color: Colors.white70,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Incoming voice call',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.05),
                            border: Border.all(
                              color: const Color(0xFF8F7BFF).withValues(alpha: 0.7),
                              width: 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF6C63FF).withValues(alpha: 0.3),
                                blurRadius: 36,
                                spreadRadius: 4,
                              ),
                            ],
                          ),
                          child: PersonAvatar(user: user, radius: 76, showOnlineDot: false),
                        ),
                      ),
                      const SizedBox(height: 26),
                      Text(
                        name,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          height: 1.15,
                        ),
                      ),
                      if (handle.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          handle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white54, fontSize: 15),
                        ),
                      ],
                      const SizedBox(height: 12),
                      const Text(
                        'is calling you on Pulse',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (call.errorMessage != null) ...[
                        const SizedBox(height: 20),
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
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CallRoundButton(
                            icon: Icons.call_end_rounded,
                            label: 'Reject',
                            color: const Color(0xFFE5484D),
                            size: 74,
                            busy: call.rejecting,
                            onTap: call.busy ? null : () => call.rejectCall(),
                          ),
                          CallRoundButton(
                            icon: Icons.call_rounded,
                            label: 'Accept',
                            color: const Color(0xFF22B573),
                            size: 74,
                            busy: call.accepting,
                            onTap: call.busy ? null : () => call.acceptCall(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Accepting opens your microphone for this call.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white38, fontSize: 12),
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
