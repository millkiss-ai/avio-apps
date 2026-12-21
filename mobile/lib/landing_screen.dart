import 'package:flutter/material.dart';
import 'screens/onboarding_screen.dart';

class LandingScreen extends StatelessWidget {
  const LandingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 760;
    return Scaffold(
      backgroundColor: const Color(0xFF4CA9D8),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(narrow ? 20 : 48, 18, narrow ? 20 : 48, 16),
                child: Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF55A),
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: const [
                          BoxShadow(color: Colors.black12, blurRadius: 12, offset: Offset(0, 5)),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'P',
                        style: TextStyle(
                          color: Color(0xFF202038),
                          fontSize: 31,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: narrow ? 20 : 48),
                child: narrow
                    ? Column(
                        children: [
                          _LandingCopy(narrow: true),
                          const SizedBox(height: 28),
                          const _AppPreview(),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(child: _LandingCopy(narrow: false)),
                          const SizedBox(width: 40),
                          const Expanded(child: _AppPreview()),
                        ],
                      ),
              ),
              const SizedBox(height: 24),
              _LandingFooter(),
            ],
          ),
        ),
      ),
    );
  }
}

class _LandingCopy extends StatelessWidget {
  const _LandingCopy({required this.narrow});
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: narrow ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Text(
          'Meet people who\nfeel close',
          textAlign: narrow ? TextAlign.center : TextAlign.left,
          style: TextStyle(
            color: Colors.white,
            fontSize: narrow ? 38 : 58,
            height: 1.02,
            fontWeight: FontWeight.w900,
            letterSpacing: -2,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Discover, chat and share moments with people around you.',
          textAlign: narrow ? TextAlign.center : TextAlign.left,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.92),
            fontSize: narrow ? 16 : 20,
          ),
        ),
        const SizedBox(height: 26),
        Wrap(
          alignment: narrow ? WrapAlignment.center : WrapAlignment.start,
          spacing: 12,
          runSpacing: 12,
          children: [
            _DownloadButton(
              icon: Icons.android_rounded,
              label: 'Android',
              onTap: () => _openAction(context, 'Android app'),
            ),
            _DownloadButton(
              icon: Icons.phone_iphone_rounded,
              label: 'iPhone',
              onTap: () => _openAction(context, 'iPhone app'),
            ),
          ],
        ),
        const SizedBox(height: 18),
        OutlinedButton(
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const WelcomeScreen()),
            );
          },
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: const BorderSide(color: Colors.white70, width: 2),
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: const Text('Open Pulse', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }

  void _openAction(BuildContext context, String name) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('$name access'),
        content: Text('$name download is ready for store configuration.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const WelcomeScreen()),
              );
            },
            child: const Text('Use web app'),
          ),
        ],
      ),
    );
  }
}

class _DownloadButton extends StatelessWidget {
  const _DownloadButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFF20243A),
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: Icon(icon),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
    );
  }
}

class _AppPreview extends StatelessWidget {
  const _AppPreview();

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 470),
      child: AspectRatio(
        aspectRatio: 1.05,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFFEFFBFF),
            borderRadius: BorderRadius.circular(32),
          ),
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Positioned(
                top: 18,
                left: 24,
                child: Text(
                  'Voice Call',
                  style: TextStyle(
                    color: const Color(0xFF20243A),
                    fontSize: MediaQuery.sizeOf(context).width < 760 ? 30 : 38,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Positioned(
                bottom: -24,
                width: 300,
                height: 350,
                child: Transform.rotate(
                  angle: -0.12,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF6555A7),
                      borderRadius: BorderRadius.circular(34),
                      boxShadow: const [
                        BoxShadow(color: Colors.black26, blurRadius: 18, offset: Offset(0, 10)),
                      ],
                    ),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 34),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 74,
                              height: 74,
                              decoration: const BoxDecoration(
                                color: Color(0xFF252B48),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.person_rounded, color: Colors.white, size: 48),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Sara',
                              style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900),
                            ),
                            const Text(
                              'Waiting for answer...',
                              style: TextStyle(color: Colors.white70),
                            ),
                            const SizedBox(height: 16),
                            const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircleAvatar(
                                  radius: 27,
                                  backgroundColor: Color(0xFFEF6A68),
                                  child: Icon(Icons.call_end_rounded, color: Colors.white),
                                ),
                                SizedBox(width: 22),
                                CircleAvatar(
                                  radius: 27,
                                  backgroundColor: Color(0xFF4DCB80),
                                  child: Icon(Icons.call_rounded, color: Colors.white),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 28,
                top: 50,
                child: Container(
                  width: 88,
                  height: 88,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFFD95A),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Text('Hi', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LandingFooter extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: const Color(0xFF4A9FC8),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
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
