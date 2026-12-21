import 'package:flutter/material.dart';

import '../widgets/person_widgets.dart';

/// Call shell for voice/video actions from Match Results.
///
/// Pulse has no media/call server yet, so this screen never pretends a call
/// connected. It shows who you are trying to reach and clearly explains that
/// calling is not available yet.
class CallScreen extends StatelessWidget {
  const CallScreen({super.key, required this.user, required this.video});

  final Map<String, dynamic> user;
  final bool video;

  @override
  Widget build(BuildContext context) {
    final profile = user['profile'] as Map<String, dynamic>? ?? const {};
    final name = (profile['displayName'] as String?) ?? (user['username'] as String?) ?? 'User';
    final modeLabel = video ? 'Video call' : 'Voice call';

    return Scaffold(
      backgroundColor: const Color(0xFF15131F),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF2A2342), Color(0xFF15131F)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      video ? Icons.videocam_rounded : Icons.call_rounded,
                      color: Colors.white70,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      modeLabel,
                      style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const Spacer(),
                PersonAvatar(user: user, radius: 64, showOnlineDot: false),
                const SizedBox(height: 20),
                Text(
                  name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '@${user['username'] ?? ''}',
                  style: const TextStyle(color: Colors.white54),
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                  ),
                  child: Column(
                    children: [
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.info_outline_rounded, color: Colors.amberAccent, size: 18),
                          SizedBox(width: 8),
                          Text(
                            'Calling is not available yet',
                            style: TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Pulse has no call/media service connected yet, so no $modeLabel was placed. '
                        'Send $name a message instead.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70, height: 1.4),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _CallControl(
                      icon: Icons.mic_off_rounded,
                      label: 'Muted',
                      enabled: false,
                    ),
                    _CallControl(
                      icon: video ? Icons.videocam_off_rounded : Icons.volume_up_rounded,
                      label: video ? 'Camera off' : 'Speaker',
                      enabled: false,
                    ),
                    _CallControl(
                      icon: Icons.call_end_rounded,
                      label: 'Close',
                      color: const Color(0xFFE5484D),
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CallControl extends StatelessWidget {
  const _CallControl({
    required this.icon,
    required this.label,
    this.color = const Color(0xFF2B2838),
    this.enabled = true,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Opacity(
          opacity: enabled ? 1 : 0.4,
          child: Material(
            color: color,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: enabled ? onTap : null,
              child: SizedBox(
                width: 64,
                height: 64,
                child: Icon(icon, color: Colors.white, size: 28),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
      ],
    );
  }
}
