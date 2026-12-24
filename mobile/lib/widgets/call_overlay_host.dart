import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/call_manager.dart';
import '../screens/incoming_video_call_screen.dart';
import '../screens/incoming_voice_call_screen.dart';
import '../screens/video_call_screen.dart';
import '../screens/voice_call_screen.dart';

/// Sits above the whole navigator so incoming calls ring on any screen and
/// outgoing/active calls stay visible even if the user changes pages.
class CallOverlayHost extends StatelessWidget {
  const CallOverlayHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    CallManager? call;
    try {
      call = Provider.of<CallManager>(context);
    } on ProviderNotFoundException {
      // Allows embedding PulseApp without the call provider (e.g. tests).
      return child;
    }
    final hasOtherUser = call.otherUser != null;
    Widget? overlay;
    if (hasOtherUser) {
      if (call.phase == CallPhase.incomingRinging) {
        overlay = call.isVideo
            ? const IncomingVideoCallScreen()
            : const IncomingVoiceCallScreen();
      } else if (call.phase != CallPhase.idle) {
        overlay = call.isVideo ? const VideoCallScreen() : const VoiceCallScreen();
      }
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        // While a call overlay is up, the page underneath is covered visually
        // and should not stay reachable by screen readers or keyboard focus.
        ExcludeSemantics(
          excluding: overlay != null,
          child: ExcludeFocus(
            excluding: overlay != null,
            child: child,
          ),
        ),
        if (overlay != null) Positioned.fill(child: overlay),
      ],
    );
  }
}
