import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'gift_visuals.dart';

const Color liveBg = Color(0xFF0E0B1F);
const Color liveCard = Color(0xFF191532);
const Color liveMuted = Color(0xFFA7A3C2);
const Color livePink = Color(0xFFFF2D6F);
const Color livePurple = Color(0xFF7C4DFF);

const List<String> liveCategories = ['Chat', 'Music', 'Gaming', 'Dance', 'Lifestyle', 'Other'];

Color liveCategoryColor(String category) {
  switch (category) {
    case 'Music':
      return const Color(0xFF2F80ED);
    case 'Gaming':
      return const Color(0xFF8E44FF);
    case 'Dance':
      return const Color(0xFFFF2D6F);
    case 'Lifestyle':
      return const Color(0xFF1F9D7A);
    case 'Other':
      return const Color(0xFF7C6F9E);
    case 'Chat':
    default:
      return livePurple;
  }
}

IconData liveCategoryIcon(String category) {
  switch (category) {
    case 'Music':
      return Icons.music_note_rounded;
    case 'Gaming':
      return Icons.sports_esports_rounded;
    case 'Dance':
      return Icons.music_video_rounded;
    case 'Lifestyle':
      return Icons.spa_rounded;
    case 'Other':
      return Icons.tag_rounded;
    case 'Chat':
    default:
      return Icons.forum_rounded;
  }
}

/// Short relative label for when a live started, e.g. "5m ago".
String liveStartedLabel(String? iso, {DateTime? now}) {
  if (iso == null || iso.isEmpty) return '';
  final started = DateTime.tryParse(iso)?.toLocal();
  if (started == null) return '';
  final reference = now ?? DateTime.now();
  final diff = reference.difference(started);
  if (diff.isNegative || diff.inSeconds < 45) return 'just started';
  if (diff.inMinutes < 1) return 'just started';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  return '${diff.inDays}d ago';
}

/// Elapsed stream duration label, e.g. "12:04" or "1:02:09".
String liveElapsedLabel(String? iso, {DateTime? now}) {
  if (iso == null || iso.isEmpty) return '00:00';
  final started = DateTime.tryParse(iso)?.toLocal();
  if (started == null) return '00:00';
  var diff = (now ?? DateTime.now()).difference(started);
  if (diff.isNegative) diff = Duration.zero;
  final hours = diff.inHours;
  final minutes = diff.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = diff.inSeconds.remainder(60).toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
}

String liveHostName(Map<String, dynamic> room) {
  final host = room['host'];
  if (host is Map) {
    final display = '${host['displayName'] ?? ''}'.trim();
    if (display.isNotEmpty) return display;
    final username = '${host['username'] ?? ''}'.trim();
    if (username.isNotEmpty) return username;
  }
  return 'Host';
}

/// Full-screen animated gift effect shown to every viewer in a live room.
/// Plays once (about 2.4s) and then calls [onFinished].
class LiveGiftEffect extends StatefulWidget {
  const LiveGiftEffect({super.key, required this.event, required this.onFinished});

  /// `{roomId, sendId, gift, sender, recipient, createdAt}` from `live:gift`.
  final Map<String, dynamic> event;
  final VoidCallback onFinished;

  @override
  State<LiveGiftEffect> createState() => _LiveGiftEffectState();
}

class _LiveGiftEffectState extends State<LiveGiftEffect> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_BurstParticle> _particles;

  Map<String, dynamic> get _gift {
    final raw = widget.event['gift'];
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return const {};
  }

  Map<String, dynamic> get _sender {
    final raw = widget.event['sender'];
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return const {};
  }

  bool get _animated => _gift['animated'] == true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: _animated ? 2600 : 2200),
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onFinished();
    });
    final seed = '${widget.event['sendId'] ?? widget.event['createdAt'] ?? ''}'.hashCode;
    final random = math.Random(seed);
    _particles = List.generate(30, (index) {
      final angle = (index / 30) * math.pi * 2 + random.nextDouble() * 0.35;
      final distance = 0.42 + random.nextDouble() * 0.55;
      final palette = _animated
          ? const [Color(0xFFFFD54F), Color(0xFFFF6EC7), Color(0xFF7C4DFF), Color(0xFF64F4FF), Colors.white]
          : const [Color(0xFFFFD54F), Colors.white];
      return _BurstParticle(
        angle: angle,
        distance: distance,
        size: 5 + random.nextDouble() * 8,
        color: palette[random.nextInt(palette.length)],
        spin: (random.nextDouble() - 0.5) * 1.6,
      );
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gift = _gift;
    final name = '${gift['name'] ?? 'Gift'}';
    final senderName = '${_sender['displayName'] ?? _sender['username'] ?? 'Someone'}';
    final price = (gift['priceCoins'] as num?)?.toInt() ?? 0;
    final color = giftCategoryColor('${gift['category'] ?? ''}');
    final animated = _animated;

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value;
          // 0-0.16 fade/scale in, hold, 0.86-1 fade out.
          final fadeIn = Curves.easeOut.transform((t / 0.16).clamp(0.0, 1.0));
          final fadeOut = 1 - Curves.easeIn.transform(((t - 0.84) / 0.16).clamp(0.0, 1.0));
          final opacity = (fadeIn * fadeOut).clamp(0.0, 1.0);
          final pop = Curves.elasticOut.transform((t / 0.42).clamp(0.0, 1.0));
          final scale = (animated ? 0.55 : 0.7) + (animated ? 0.45 : 0.3) * pop + (t > 0.42 ? (t - 0.42) * 0.12 : 0);
          final shimmer = 0.5 + 0.5 * math.sin(t * math.pi * 6);
          final rotate = animated ? math.sin(t * math.pi * 4) * 0.035 : 0.0;

          return Opacity(
            opacity: opacity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Dim + glow background so the effect reads over any stream.
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.08),
                      radius: animated ? 1.05 : 0.8,
                      colors: [
                        color.withValues(alpha: animated ? 0.55 : 0.36),
                        const Color(0xFF0E0B1F).withValues(alpha: animated ? 0.72 : 0.5),
                        Colors.black.withValues(alpha: animated ? 0.78 : 0.6),
                      ],
                      stops: const [0.0, 0.55, 1.0],
                    ),
                  ),
                ),
                if (animated)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _BurstPainter(progress: t, particles: _particles, originY: 0.44),
                    ),
                  ),
                Center(
                  child: Transform.rotate(
                    angle: rotate,
                    child: Transform.scale(
                      scale: scale,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (animated)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text(
                                'FULL-SCREEN GIFT',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.85 + shimmer * 0.15),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 2.4,
                                ),
                              ),
                            ),
                          Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: color.withValues(alpha: 0.55 + shimmer * 0.2),
                                  blurRadius: animated ? 70 : 42,
                                  spreadRadius: animated ? 14 : 6,
                                ),
                                BoxShadow(
                                  color: const Color(0xFFFFD54F).withValues(alpha: 0.25 * shimmer),
                                  blurRadius: 90,
                                  spreadRadius: 10,
                                ),
                              ],
                            ),
                            child: GiftIcon(
                              gift: gift,
                              size: animated ? 190 : 132,
                              background: Colors.white.withValues(alpha: 0.14),
                              accent: color,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Container(
                            margin: const EdgeInsets.symmetric(horizontal: 28),
                            padding: EdgeInsets.symmetric(horizontal: animated ? 26 : 20, vertical: 12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(24),
                              gradient: LinearGradient(
                                colors: [
                                  color.withValues(alpha: 0.92),
                                  (animated ? const Color(0xFFFF2D6F) : color).withValues(alpha: 0.92),
                                ],
                              ),
                              boxShadow: const [
                                BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 8)),
                              ],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$senderName sent $name',
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: animated ? 21 : 16,
                                  ),
                                ),
                                if (price > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.toll_rounded, color: Color(0xFFFFE082), size: 16),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${formatCoins(price)} ${price == 1 ? 'coin' : 'coins'}',
                                          style: const TextStyle(
                                            color: Color(0xFFFFF3C4),
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13,
                                          ),
                                        ),
                                        if (animated) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(alpha: 0.2),
                                              borderRadius: BorderRadius.circular(999),
                                            ),
                                            child: const Text(
                                              'Animated',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 10.5,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _BurstParticle {
  const _BurstParticle({
    required this.angle,
    required this.distance,
    required this.size,
    required this.color,
    required this.spin,
  });

  final double angle;
  final double distance;
  final double size;
  final Color color;
  final double spin;
}

class _BurstPainter extends CustomPainter {
  _BurstPainter({required this.progress, required this.particles, required this.originY});

  final double progress;
  final List<_BurstParticle> particles;
  final double originY;

  @override
  void paint(Canvas canvas, Size size) {
    // Particles burst outward and fade during the first 70% of the effect.
    final burst = Curves.easeOutCubic.transform((progress / 0.7).clamp(0.0, 1.0));
    final alpha = (1 - ((progress - 0.45) / 0.4).clamp(0.0, 1.0)).clamp(0.0, 1.0);
    if (alpha <= 0) return;
    final origin = Offset(size.width / 2, size.height * originY);
    final maxRadius = math.max(size.width, size.height) * 0.62;
    for (final particle in particles) {
      final distance = maxRadius * particle.distance * burst;
      final center = origin + Offset(math.cos(particle.angle), math.sin(particle.angle)) * distance;
      final paint = Paint()..color = particle.color.withValues(alpha: alpha * 0.92);
      if (particle.size > 9) {
        // Diamond sparkles for the larger pieces.
        final s = particle.size * 0.9;
        final path = Path()
          ..moveTo(center.dx, center.dy - s)
          ..lineTo(center.dx + s * 0.55, center.dy)
          ..lineTo(center.dx, center.dy + s)
          ..lineTo(center.dx - s * 0.55, center.dy)
          ..close();
        canvas.drawPath(path, paint);
      } else {
        canvas.drawCircle(center, particle.size * 0.55, paint);
      }
    }
    // Expanding rings for the big-screen gifts.
    for (var i = 0; i < 2; i++) {
      final ringT = ((progress * 1.6 + i * 0.35) % 1.0).clamp(0.0, 1.0);
      final ringAlpha = (1 - ringT) * alpha * 0.45;
      if (ringAlpha <= 0) continue;
      final radius = maxRadius * 0.9 * ringT;
      canvas.drawCircle(
        origin,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5 - ringT * 2.5
          ..color = const Color(0xFFFFE082).withValues(alpha: ringAlpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BurstPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.particles != particles ||
      oldDelegate.originY != originY;
}

/// Small LIVE badge used on room cards and in the room header.
class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key, this.small = false});

  final bool small;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: small ? 6 : 8, vertical: small ? 2 : 3),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFFFF2D6F), Color(0xFFFF5E3A)]),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'LIVE',
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w900,
          fontSize: small ? 9.5 : 11,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}
