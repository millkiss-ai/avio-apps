import 'package:flutter/material.dart';

const Color kCallBackground = Color(0xFF15131F);
const LinearGradient kCallGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFF2A2342), Color(0xFF15131F)],
);

/// Full-screen dark backdrop shared by the call screens.
class CallBackdrop extends StatelessWidget {
  const CallBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: kCallBackground,
      child: Container(
        decoration: const BoxDecoration(gradient: kCallGradient),
        child: SafeArea(child: child),
      ),
    );
  }
}

/// Circular call action button with a caption underneath.
class CallRoundButton extends StatelessWidget {
  const CallRoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
    this.busy = false,
    this.selected = false,
    this.foreground = Colors.white,
    this.size = 68,
    this.labelSize = 12.5,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool busy;
  final bool selected;
  final Color foreground;
  final double size;
  final double labelSize;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: enabled ? onTap : null,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Opacity(
            opacity: enabled || busy ? 1 : 0.45,
            child: Material(
              color: color,
              shape: CircleBorder(
                side: selected
                    ? const BorderSide(color: Colors.white, width: 2)
                    : BorderSide.none,
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: enabled ? onTap : null,
                child: SizedBox(
                  width: size,
                  height: size,
                  child: Center(
                    child: busy
                        ? SizedBox(
                            width: size * 0.36,
                            height: size * 0.36,
                            child: const CircularProgressIndicator(
                              strokeWidth: 2.6,
                              color: Colors.white,
                            ),
                          )
                        : Icon(icon, color: foreground, size: size * 0.42),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white70,
              fontSize: labelSize,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Small translucent banner used for errors / call state notes.
class CallNotice extends StatelessWidget {
  const CallNotice({
    super.key,
    required this.icon,
    required this.text,
    this.color = const Color(0xFFFFC857),
    this.background = const Color(0x33FFC857),
  });

  final IconData icon;
  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              style: TextStyle(color: color, fontSize: 13, height: 1.35, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
