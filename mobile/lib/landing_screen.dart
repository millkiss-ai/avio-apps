import 'package:flutter/material.dart';

import 'screens/onboarding_screen.dart';
import 'theme/pulse_theme.dart';

const _sky = PulseColors.sky;
const _skyDeep = Color(0xFF1B8CD3);
const _yellow = PulseColors.yellow;
const _ink = PulseColors.ink;

class LandingScreen extends StatelessWidget {
  const LandingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 860;
    return Scaffold(
      backgroundColor: _sky,
      body: SingleChildScrollView(
        child: Column(
          children: [
            Stack(
              children: [
                Positioned(
                  top: -110,
                  right: -70,
                  child: Container(
                    width: 300,
                    height: 300,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.10),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Positioned(
                  top: 120,
                  left: -90,
                  child: Container(
                    width: 220,
                    height: 220,
                    decoration: BoxDecoration(
                      color: _yellow.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                SafeArea(
                  bottom: false,
                  child: Column(
                    children: [
                      _LandingHeader(narrow: narrow),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          narrow ? 20 : 56,
                          narrow ? 10 : 26,
                          narrow ? 20 : 56,
                          10,
                        ),
                        child: narrow
                            ? Column(
                                children: const [
                                  _LandingCopy(narrow: true),
                                  SizedBox(height: 30),
                                  _PhoneStage(),
                                ],
                              )
                            : Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: const [
                                  Expanded(flex: 11, child: _LandingCopy(narrow: false)),
                                  SizedBox(width: 28),
                                  Expanded(flex: 10, child: _PhoneStage()),
                                ],
                              ),
                      ),
                      const SizedBox(height: 26),
                    ],
                  ),
                ),
              ],
            ),
            const _FeatureHighlights(),
            const _DownloadBanner(),
            _LandingFooter(),
          ],
        ),
      ),
    );
  }
}

class _LandingHeader extends StatelessWidget {
  const _LandingHeader({required this.narrow});

  final bool narrow;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(narrow ? 20 : 56, 16, narrow ? 20 : 56, 8),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: _yellow,
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [
                BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 6)),
              ],
            ),
            alignment: Alignment.center,
            child: const Text(
              'P',
              style: TextStyle(
                fontFamily: 'Poppins',
                color: _ink,
                fontSize: 30,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                height: 1,
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'Pulse',
            style: TextStyle(
              fontFamily: 'Poppins',
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              letterSpacing: -0.6,
            ),
          ),
          const Spacer(),
          if (!narrow)
            TextButton(
              onPressed: () => _openWelcome(context),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: const Text('Features', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
          const SizedBox(width: 6),
          FilledButton(
            onPressed: () => _openWelcome(context),
            style: FilledButton.styleFrom(
              backgroundColor: _ink,
              foregroundColor: Colors.white,
              padding: EdgeInsets.symmetric(horizontal: narrow ? 16 : 22, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
            ),
            child: const Text('Open Pulse', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

void _openWelcome(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const WelcomeScreen()),
  );
}

class _LandingCopy extends StatelessWidget {
  const _LandingCopy({required this.narrow});
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: narrow ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_awesome_rounded, color: _yellow, size: 16),
              SizedBox(width: 6),
              Text(
                'Explore a galaxy of friendship',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text.rich(
          TextSpan(
            style: TextStyle(
              color: Colors.white,
              fontSize: narrow ? 46 : 66,
              height: 1.04,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              letterSpacing: -2.2,
            ),
            children: [
              const TextSpan(text: 'Meet New\n'),
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: _HighlightWord('Friends', background: _yellow, color: _ink, size: narrow ? 40 : 58),
              ),
            ],
          ),
          textAlign: narrow ? TextAlign.center : TextAlign.left,
        ),
        const SizedBox(height: 16),
        Text(
          'Quick Match, real-time chat, voice & video calls, live rooms and amazing gifts — '
          'all in one bright, playful social app.',
          textAlign: narrow ? TextAlign.center : TextAlign.left,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.94),
            fontSize: narrow ? 15.5 : 18,
            height: 1.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 24),
        Wrap(
          alignment: narrow ? WrapAlignment.center : WrapAlignment.start,
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              key: const ValueKey('landing-open-pulse'),
              onPressed: () => _openWelcome(context),
              style: FilledButton.styleFrom(
                backgroundColor: _yellow,
                foregroundColor: _ink,
                padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 17),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                textStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w900, fontSize: 16),
              ),
              icon: const Icon(Icons.rocket_launch_rounded, size: 20),
              label: const Text('Open Pulse — it’s free'),
            ),
            OutlinedButton.icon(
              onPressed: () => _showDownload(context, 'Pulse mobile app'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white, width: 1.8),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 17),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
              ),
              icon: const Icon(Icons.storefront_rounded, size: 19),
              label: const Text('Get the app', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Wrap(
          alignment: narrow ? WrapAlignment.center : WrapAlignment.start,
          spacing: 16,
          runSpacing: 8,
          children: const [
            _TrustMark(icon: Icons.verified_user_rounded, label: 'Real profiles'),
            _TrustMark(icon: Icons.bolt_rounded, label: 'Quick Match'),
            _TrustMark(icon: Icons.card_giftcard_rounded, label: 'Virtual gifts'),
            _TrustMark(icon: Icons.workspace_premium_rounded, label: 'VIP perks'),
          ],
        ),
      ],
    );
  }
}

class _TrustMark extends StatelessWidget {
  const _TrustMark({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: _yellow, size: 17),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5),
        ),
      ],
    );
  }
}

class _HighlightWord extends StatelessWidget {
  const _HighlightWord(this.text, {required this.background, required this.color, required this.size});

  final String text;
  final Color background;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Poppins',
          color: color,
          fontSize: size,
          fontWeight: FontWeight.w900,
          fontStyle: FontStyle.italic,
          letterSpacing: -1.5,
          height: 1.05,
        ),
      ),
    );
  }
}

void _showDownload(BuildContext context, String name) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('$name access'),
      content: Text(
        '$name download is ready for store configuration. You can use the full Pulse web app right now.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.pop(dialogContext);
            _openWelcome(context);
          },
          child: const Text('Use web app'),
        ),
      ],
    ),
  );
}

/// SOYO-style pastel phone mockup with stacked feature cards, orbit ring, blob
/// mascot and floating "Hi" bubble.
class _PhoneStage extends StatelessWidget {
  const _PhoneStage();

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: AspectRatio(
        aspectRatio: 0.98,
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            return Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                // Orbit curve.
                Positioned(
                  top: w * 0.04,
                  left: w * 0.02,
                  child: Container(
                    width: w * 0.96,
                    height: w * 0.72,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(w),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 2),
                    ),
                  ),
                ),
                // Back pastel cards.
                Positioned(
                  top: w * 0.16,
                  left: w * 0.02,
                  child: _FloatingTile(
                    color: const Color(0xFFFFE3EF),
                    icon: Icons.favorite_rounded,
                    iconColor: const Color(0xFFFF5C93),
                    label: 'Gifts',
                    rotate: -0.10,
                    width: w * 0.25,
                  ),
                ),
                Positioned(
                  top: w * 0.12,
                  right: w * 0.01,
                  child: _FloatingTile(
                    color: const Color(0xFFFFF3C9),
                    icon: Icons.bolt_rounded,
                    iconColor: const Color(0xFFF59E0B),
                    label: 'Quick Match',
                    rotate: 0.09,
                    width: w * 0.24,
                  ),
                ),
                Positioned(
                  bottom: w * 0.03,
                  right: w * 0.02,
                  child: _FloatingTile(
                    color: const Color(0xFFDDF8EC),
                    icon: Icons.sensors_rounded,
                    iconColor: const Color(0xFF16A37F),
                    label: 'Voice Rooms',
                    rotate: -0.06,
                    width: w * 0.25,
                  ),
                ),
                // Phone frame.
                Container(
                  width: w * 0.56,
                  height: w * 0.92,
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: _ink,
                    borderRadius: BorderRadius.circular(w * 0.085),
                    boxShadow: const [
                      BoxShadow(color: Color(0x40000000), blurRadius: 30, offset: Offset(0, 16)),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(w * 0.07),
                    child: Container(
                      color: const Color(0xFFF2F7FC),
                      padding: EdgeInsets.fromLTRB(w * 0.035, w * 0.045, w * 0.035, w * 0.03),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: w * 0.06,
                                height: w * 0.06,
                                decoration: BoxDecoration(
                                  color: _yellow,
                                  borderRadius: BorderRadius.circular(w * 0.02),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  'P',
                                  style: TextStyle(
                                    fontFamily: 'Poppins',
                                    fontWeight: FontWeight.w900,
                                    fontStyle: FontStyle.italic,
                                    fontSize: w * 0.036,
                                    color: _ink,
                                  ),
                                ),
                              ),
                              SizedBox(width: w * 0.018),
                              Text(
                                'Discover',
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontWeight: FontWeight.w900,
                                  fontSize: w * 0.04,
                                  color: _ink,
                                ),
                              ),
                              const Spacer(),
                              Icon(Icons.notifications_none_rounded, size: w * 0.05, color: _ink),
                            ],
                          ),
                          SizedBox(height: w * 0.035),
                          Container(
                            height: w * 0.075,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            padding: EdgeInsets.symmetric(horizontal: w * 0.03),
                            child: Row(
                              children: [
                                Icon(Icons.search_rounded, size: w * 0.042, color: _sky),
                                SizedBox(width: w * 0.015),
                                Text(
                                  'Search people…',
                                  style: TextStyle(fontSize: w * 0.028, color: const Color(0xFF7A8799), fontWeight: FontWeight.w500),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: w * 0.032),
                          Row(
                            children: [
                              _MiniTile(color: const Color(0xFFFF8A3D), icon: Icons.mic_rounded, label: 'Voice Chat'),
                              SizedBox(width: w * 0.018),
                              _MiniTile(color: const Color(0xFFFF5C93), icon: Icons.mail_rounded, label: 'Secret Note'),
                              SizedBox(width: w * 0.018),
                              _MiniTile(color: const Color(0xFF23C99A), icon: Icons.emoji_events_rounded, label: 'Tasks'),
                            ],
                          ),
                          SizedBox(height: w * 0.035),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                Text('Recommend', style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w900, fontSize: w * 0.034, color: _ink)),
                                SizedBox(width: w * 0.03),
                                Text('Nearby', style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w600, fontSize: w * 0.032, color: const Color(0xFF7A8799))),
                                SizedBox(width: w * 0.03),
                                Text('New', style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w600, fontSize: w * 0.032, color: const Color(0xFF7A8799))),
                              ],
                            ),
                          ),
                          SizedBox(height: w * 0.012),
                          Container(width: w * 0.13, height: w * 0.011, decoration: BoxDecoration(color: _sky, borderRadius: BorderRadius.circular(99))),
                          SizedBox(height: w * 0.03),
                          Expanded(
                            child: Container(
                              padding: EdgeInsets.all(w * 0.028),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(w * 0.045),
                                border: Border.all(color: _sky, width: 1.6),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        radius: w * 0.04,
                                        backgroundColor: const Color(0xFFCFEBFA),
                                        child: Icon(Icons.person_rounded, color: _skyDeep, size: w * 0.048),
                                      ),
                                      SizedBox(width: w * 0.02),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('Mia, 24', style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w900, fontSize: w * 0.035, color: _ink)),
                                            Container(
                                              margin: EdgeInsets.only(top: w * 0.006),
                                              padding: EdgeInsets.symmetric(horizontal: w * 0.014, vertical: w * 0.003),
                                              decoration: BoxDecoration(color: const Color(0xFFDDF8EC), borderRadius: BorderRadius.circular(99)),
                                              child: Text('Lv.4 · Gold', style: TextStyle(fontSize: w * 0.022, fontWeight: FontWeight.w800, color: const Color(0xFF12805F))),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: EdgeInsets.symmetric(horizontal: w * 0.024, vertical: w * 0.01),
                                        decoration: BoxDecoration(
                                          color: _sky,
                                          borderRadius: BorderRadius.circular(99),
                                        ),
                                        child: Text(
                                          'Hi',
                                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: w * 0.028),
                                        ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: w * 0.028),
                                  Expanded(
                                    child: Row(
                                      children: [
                                        Expanded(child: _MiniPhotoBox(color: const Color(0xFFB9E3FA), icon: Icons.photo_camera_front_rounded, w: w, rotate: -0.04)),
                                        SizedBox(width: w * 0.016),
                                        Expanded(child: _MiniPhotoBox(color: const Color(0xFFFFE0EC), icon: Icons.self_improvement_rounded, w: w, rotate: 0.03)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // "Hi" bubble.
                Positioned(
                  top: w * 0.02,
                  right: w * 0.20,
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: w * 0.036, vertical: w * 0.016),
                    decoration: BoxDecoration(
                      color: _yellow,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 5))],
                    ),
                    child: Text(
                      'Hi!',
                      style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w900, color: _ink, fontSize: w * 0.042, fontStyle: FontStyle.italic),
                    ),
                  ),
                ),
                // Blob mascot.
                Positioned(
                  bottom: w * 0.04,
                  left: w * 0.05,
                  child: Container(
                    width: w * 0.20,
                    height: w * 0.17,
                    decoration: BoxDecoration(
                      color: _yellow,
                      borderRadius: BorderRadius.circular(w * 0.10),
                      boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 6))],
                    ),
                    alignment: Alignment.center,
                    child: Icon(Icons.sentiment_very_satisfied_rounded, color: _ink, size: w * 0.10),
                  ),
                ),
                Positioned(
                  top: w * 0.06,
                  left: w * 0.20,
                  child: const Icon(Icons.auto_awesome_rounded, color: _yellow, size: 28),
                ),
                Positioned(
                  bottom: w * 0.22,
                  right: w * 0.02,
                  child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 22),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FloatingTile extends StatelessWidget {
  const _FloatingTile({
    required this.color,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.rotate,
    required this.width,
  });

  final Color color;
  final IconData icon;
  final Color iconColor;
  final String label;
  final double rotate;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: rotate,
      child: Container(
        width: width,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 14, offset: Offset(0, 8))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: iconColor, size: 26),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                style: const TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: _ink,
                  fontSize: 11.5,
                  height: 1.1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniTile extends StatelessWidget {
  const _MiniTile({required this.color, required this.icon, required this.label});

  final Color color;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final unit = (w < 860 ? w : 420).clamp(300, 520) / 520;
    return Expanded(
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 9 * unit, horizontal: 4 * unit),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(14 * unit),
        ),
        child: Column(
          children: [
            Icon(icon, color: Colors.white, size: 20 * unit),
            SizedBox(height: 3 * unit),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 8.5 * unit),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniPhotoBox extends StatelessWidget {
  const _MiniPhotoBox({required this.color, required this.icon, required this.w, required this.rotate});

  final Color color;
  final IconData icon;
  final double w;
  final double rotate;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: rotate,
      child: Container(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(w * 0.032),
        ),
        alignment: Alignment.center,
        child: Icon(icon, color: Colors.white.withValues(alpha: 0.9), size: w * 0.09),
      ),
    );
  }
}

class _FeatureHighlights extends StatelessWidget {
  const _FeatureHighlights();

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 860;
    const cards = [
      (
        title: 'Real-Time Chat',
        body: 'Match, say hi and keep the conversation going with messages, voice notes and live translation.',
        color: Color(0xFFDDF1FF),
        accent: Color(0xFF2AA4E8),
        icon: Icons.chat_bubble_rounded,
      ),
      (
        title: 'Voice & Video Call',
        body: 'Hop on a private call with a tap. Accept or decline with one big friendly button.',
        color: Color(0xFFFFF4CC),
        accent: Color(0xFFF59E0B),
        icon: Icons.call_rounded,
      ),
      (
        title: 'Share Your Moment',
        body: 'Post photos to the community feed, follow people you like and collect reactions.',
        color: Color(0xFFDDF8EC),
        accent: Color(0xFF16A37F),
        icon: Icons.photo_camera_front_rounded,
      ),
      (
        title: 'Amazing Gifts',
        body: 'Send virtual gifts in chats and LIVE rooms to stand out and make someone’s day.',
        color: Color(0xFFFFE3EF),
        accent: Color(0xFFFF5C93),
        icon: Icons.card_giftcard_rounded,
      ),
    ];
    return Container(
      width: double.infinity,
      color: const Color(0xFFF2F7FC),
      padding: EdgeInsets.symmetric(horizontal: narrow ? 20 : 56, vertical: narrow ? 34 : 56),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'More ways to\nmake friends',
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: narrow ? 30 : 42,
              height: 1.08,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              color: _ink,
              letterSpacing: -1.2,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Everything you need to discover people, chat and share — with real accounts and real data.',
            style: TextStyle(color: PulseColors.inkSoft, fontSize: 15, height: 1.5),
          ),
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, box) {
              final columns = box.maxWidth >= 1040 ? 4 : (box.maxWidth >= 640 ? 2 : 1);
              final spacing = 16.0;
              final itemWidth = (box.maxWidth - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final card in cards)
                    SizedBox(
                      width: itemWidth,
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: card.color,
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: card.accent,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Icon(card.icon, color: Colors.white, size: 28),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              card.title,
                              style: const TextStyle(
                                fontFamily: 'Poppins',
                                fontWeight: FontWeight.w900,
                                fontStyle: FontStyle.italic,
                                fontSize: 20,
                                color: _ink,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              card.body,
                              style: const TextStyle(color: Color(0xFF4A5A70), fontSize: 13.5, height: 1.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DownloadBanner extends StatelessWidget {
  const _DownloadBanner();

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 760;
    return Container(
      width: double.infinity,
      color: const Color(0xFFF2F7FC),
      padding: EdgeInsets.fromLTRB(narrow ? 20 : 56, 0, narrow ? 20 : 56, 44),
      child: Container(
        padding: EdgeInsets.all(narrow ? 22 : 32),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF2AA4E8), Color(0xFF1679B8)]),
          borderRadius: BorderRadius.circular(30),
        ),
        child: narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _BannerCopy(),
                  const SizedBox(height: 18),
                  _StoreButton(icon: Icons.android_rounded, top: 'Get it on', bottom: 'Android', onTap: () => _showDownload(context, 'Android app')),
                  const SizedBox(height: 8),
                  _StoreButton(icon: Icons.phone_iphone_rounded, top: 'Download on the', bottom: 'iPhone', onTap: () => _showDownload(context, 'iPhone app')),
                ],
              )
            : Row(
                children: [
                  const Expanded(child: _BannerCopy()),
                  const SizedBox(width: 24),
                  _StoreButton(icon: Icons.android_rounded, top: 'Get it on', bottom: 'Android', onTap: () => _showDownload(context, 'Android app')),
                  const SizedBox(width: 10),
                  _StoreButton(icon: Icons.phone_iphone_rounded, top: 'Download on the', bottom: 'iPhone', onTap: () => _showDownload(context, 'iPhone app')),
                ],
              ),
      ),
    );
  }
}

class _BannerCopy extends StatelessWidget {
  const _BannerCopy();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Your next friend\nis one tap away',
          style: TextStyle(
            fontFamily: 'Poppins',
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.w900,
            fontStyle: FontStyle.italic,
            height: 1.12,
            letterSpacing: -0.6,
          ),
        ),
        SizedBox(height: 8),
        Text(
          'Open the web app on any device — no download required.',
          style: TextStyle(color: Colors.white70, fontSize: 13.5),
        ),
      ],
    );
  }
}

class _StoreButton extends StatelessWidget {
  const _StoreButton({required this.icon, required this.top, required this.bottom, required this.onTap});

  final IconData icon;
  final String top;
  final String bottom;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: _ink,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      icon: Icon(icon, size: 26),
      label: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(top, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w500, height: 1.1)),
          Text(bottom, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, height: 1.15)),
        ],
      ),
    );
  }
}

class _LandingFooter extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: const Color(0xFF1F90D2),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          const Text(
            '© Pulse',
            style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700, fontSize: 12.5),
          ),
          TextButton(
            onPressed: () => _showInfo(context, 'Terms of Service'),
            child: const Text('Terms of Service', style: TextStyle(color: Colors.white)),
          ),
          TextButton(
            onPressed: () => _showInfo(context, 'Privacy Policy'),
            child: const Text('Privacy Policy', style: TextStyle(color: Colors.white)),
          ),
          TextButton(
            onPressed: () => _showInfo(context, 'Contact Us'),
            child: const Text('Contact Us', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showInfo(BuildContext context, String title) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text('$title information is available from the app support center.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
