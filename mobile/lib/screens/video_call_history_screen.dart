import 'package:flutter/material.dart';

import 'call_history_screen.dart';

/// Page 29 — Video Call History.
///
/// Uses the shared call history screen scoped to video calls: incoming,
/// outgoing and missed video calls with their real duration and date.
class VideoCallHistoryScreen extends StatelessWidget {
  const VideoCallHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const CallHistoryScreen(kind: 'video');
  }
}
