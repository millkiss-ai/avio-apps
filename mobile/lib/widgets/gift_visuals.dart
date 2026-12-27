import 'package:flutter/material.dart';

const Color _muted = Color(0xFF777C86);
const Color _border = Color(0xFFE6E8EF);
const Color _primary = Color(0xFF6C63FF);
const Color _warning = Color(0xFFB54708);
const Color _warningBg = Color(0xFFFFF4E5);

/// Formats coin values with thousands separators (e.g. 29999 -> "29,999").
String formatCoins(num value) {
  final digits = value.round().abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return value < 0 ? '-$buffer' : buffer.toString();
}

/// Human-readable price for a gift map, honest about unverified prices.
String giftPriceLabel(Map<String, dynamic> gift) {
  final price = (gift['priceCoins'] as num?)?.toInt();
  final verified = gift['verified'] != false;
  if (verified && price != null) {
    return '${formatCoins(price)} ${price == 1 ? 'coin' : 'coins'}';
  }
  if (price != null) {
    return '${formatCoins(price)} coins · unconfirmed';
  }
  return 'Price unverified';
}

String giftCategoryIconName(String id) {
  switch (id) {
    case 'popular':
      return 'local_fire_department';
    case 'love':
      return 'favorite';
    case 'animals':
      return 'pets';
    case 'fantasy':
      return 'auto_awesome';
    case 'luxury':
      return 'diamond';
    case 'fanclub':
      return 'volunteer_activism';
    default:
      return 'card_giftcard';
  }
}

IconData giftCategoryIcon(String id) {
  switch (id) {
    case 'popular':
      return Icons.local_fire_department_rounded;
    case 'love':
      return Icons.favorite_rounded;
    case 'animals':
      return Icons.pets_rounded;
    case 'fantasy':
      return Icons.auto_awesome_rounded;
    case 'luxury':
      return Icons.diamond_rounded;
    case 'fanclub':
      return Icons.volunteer_activism_rounded;
    default:
      return Icons.card_giftcard_rounded;
  }
}

Color giftCategoryColor(String id) {
  switch (id) {
    case 'popular':
      return const Color(0xFFFF6B35);
    case 'love':
      return const Color(0xFFFF4D6D);
    case 'animals':
      return const Color(0xFF2E9E9E);
    case 'fantasy':
      return const Color(0xFF7C4DFF);
    case 'luxury':
      return const Color(0xFFD99700);
    case 'fanclub':
      return const Color(0xFF2F80ED);
    default:
      return _primary;
  }
}

/// Client-side filter matching the backend search rules: every word must
/// appear in the gift name, code, category, description or coin price.
List<Map<String, dynamic>> filterGiftCatalog(
  List<Map<String, dynamic>> items, {
  String category = 'all',
  String query = '',
}) {
  final tokens = query.trim().toLowerCase().split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
  return items.where((gift) {
    if (category != 'all' && gift['category'] != category) return false;
    if (tokens.isEmpty) return true;
    final haystack = [
      gift['name'],
      '${gift['code'] ?? ''}'.replaceAll('_', ' '),
      gift['category'],
      gift['categoryLabel'],
      gift['description'],
      '${gift['priceCoins'] ?? ''}',
    ].join(' ').toLowerCase();
    return tokens.every(haystack.contains);
  }).toList();
}

/// Real TikTok gift icon (bundled asset) with emoji fallback when no verified
/// official icon is available or the image cannot be decoded.
class GiftIcon extends StatelessWidget {
  const GiftIcon({
    super.key,
    required this.gift,
    this.size = 48,
    this.accent,
    this.background,
  });

  final Map<String, dynamic> gift;
  final double size;
  final Color? accent;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final icon = gift['icon'] as String?;
    final emoji = (gift['emoji'] as String?) ?? '🎁';
    final color = accent ?? giftCategoryColor('${gift['category'] ?? ''}');
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: icon != null && icon.isNotEmpty
          ? Image.asset(
              icon,
              width: size * 0.86,
              height: size * 0.86,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => Text(emoji, style: TextStyle(fontSize: size * 0.5)),
            )
          : Text(emoji, style: TextStyle(fontSize: size * 0.5)),
    );
  }
}

/// Small "Unverified" pill used on gift cards when a coin price has not been
/// confirmed by public sources.
class UnverifiedBadge extends StatelessWidget {
  const UnverifiedBadge({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: compact ? 2 : 4),
      decoration: BoxDecoration(color: _warningBg, borderRadius: BorderRadius.circular(999)),
      child: Text(
        'Unverified',
        style: TextStyle(color: _warning, fontSize: compact ? 9 : 10, fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// Explains why a gift is flagged and lists the public sources checked.
Future<void> showGiftVerificationSheet(BuildContext context, Map<String, dynamic> gift) {
  final name = gift['name'] as String? ?? 'Gift';
  final description = gift['description'] as String? ?? '';
  final note = gift['verificationNote'] as String?;
  final sources = (gift['sources'] as List? ?? const []).map((e) => '$e').toList();
  final verified = gift['verified'] != false;
  final status = gift['verificationStatus'] as String? ?? (verified ? 'verified' : 'unverified');
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(color: const Color(0xFFD6D9E0), borderRadius: BorderRadius.circular(999)),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                GiftIcon(gift: gift, size: 60),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 2),
                      Text(
                        '${gift['categoryLabel'] ?? 'Gift'} · ${giftPriceLabel(gift)}',
                        style: const TextStyle(color: _muted, fontWeight: FontWeight.w600, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (description.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(description, style: const TextStyle(color: Color(0xFF4A4F58), height: 1.4)),
            ],
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: verified ? const Color(0xFFEAF8F1) : _warningBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: verified ? const Color(0xFFB7E4CC) : const Color(0xFFF3D4A6)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        verified ? Icons.verified_rounded : Icons.report_problem_rounded,
                        size: 18,
                        color: verified ? const Color(0xFF1F8A5B) : _warning,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        verified ? 'Price verified' : 'Price not verified ($status)',
                        style: TextStyle(
                          color: verified ? const Color(0xFF1F8A5B) : _warning,
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    verified
                        ? 'Cross-checked against: ${sources.isEmpty ? 'public TikTok LIVE catalogues' : sources.join(', ')}.'
                        : (note?.trim().isNotEmpty == true
                            ? note!
                            : 'This gift cannot be sent until its TikTok coin price is confirmed.'),
                    style: const TextStyle(color: Color(0xFF4A4F58), fontSize: 12.5, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  backgroundColor: verified ? _primary : const Color(0xFFE9EBF0),
                  foregroundColor: verified ? Colors.white : const Color(0xFF4A4F58),
                ),
                child: Text(verified ? 'Close' : 'Sending disabled until verified'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Standard card border colour shared by the gift screens.
const Color giftCardBorder = _border;
