import 'package:flutter/material.dart';

Map<String, dynamic>? rankAsMap(dynamic raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) return Map<String, dynamic>.from(raw);
  return null;
}

List<Map<String, dynamic>> rankAsMapList(dynamic raw) {
  if (raw is! List) return const [];
  return raw
      .whereType<Map>()
      .map((item) => Map<String, dynamic>.from(item))
      .toList();
}

int rankAsInt(dynamic raw) {
  if (raw is num) return raw.toInt();
  return int.tryParse('$raw') ?? 0;
}

String rankFormatNumber(int value) {
  final raw = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    final remaining = raw.length - i;
    buffer.write(raw[i]);
    if (remaining > 1 && remaining % 3 == 1 && raw[i] != '-') {
      buffer.write(',');
    }
  }
  return buffer.toString();
}

Color rankMedalColor(int position) {
  switch (position) {
    case 1:
      return const Color(0xFFD99700);
    case 2:
      return const Color(0xFF7B8794);
    case 3:
      return const Color(0xFFB56B38);
    default:
      return const Color(0xFF6B7280);
  }
}

Color rankHexColor(String? hex, {Color fallback = const Color(0xFF6C63FF)}) {
  if (hex == null || hex.isEmpty) return fallback;
  final clean = hex.replaceFirst('#', '');
  if (clean.length != 6) return fallback;
  final value = int.tryParse('FF$clean', radix: 16);
  return value == null ? fallback : Color(value);
}

IconData rankAchievementIcon(String? iconKey) {
  switch (iconKey) {
    case 'verified':
      return Icons.verified_rounded;
    case 'badge':
      return Icons.badge_outlined;
    case 'article':
      return Icons.article_outlined;
    case 'auto_stories':
      return Icons.auto_stories_outlined;
    case 'star':
      return Icons.star_rounded;
    case 'favorite':
      return Icons.favorite_rounded;
    case 'redeem':
      return Icons.redeem_rounded;
    case 'card_giftcard':
      return Icons.card_giftcard_rounded;
    case 'sensors':
      return Icons.sensors_rounded;
    case 'workspace_premium':
      return Icons.workspace_premium_rounded;
    case 'military_tech':
      return Icons.military_tech_rounded;
    case 'diamond':
      return Icons.diamond_rounded;
    default:
      return Icons.emoji_events_rounded;
  }
}

String rankPeriodLabel(String? period) {
  switch ((period ?? '').trim().toLowerCase()) {
    case 'daily':
      return 'Daily';
    case 'weekly':
      return 'Weekly';
    case 'monthly':
      return 'Monthly';
    case 'country':
      return 'Country';
    case 'global':
    default:
      return 'Global';
  }
}

String rankCategoryLabel(String? category) {
  switch ((category ?? '').trim().toLowerCase()) {
    case 'popular':
      return 'Popular';
    case 'gifters':
      return 'Gift receivers';
    case 'active':
      return 'Most active';
    case 'vip':
      return 'VIP';
    case 'top':
    default:
      return 'Top users';
  }
}

String rankFormatDate(dynamic raw, {String fallback = '—'}) {
  if (raw == null) return fallback;
  final date = raw is DateTime
      ? raw.toLocal()
      : DateTime.tryParse(raw.toString())?.toLocal();
  if (date == null) return fallback;
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[date.month - 1]} ${date.day}, ${date.year}';
}

String rankPositionLabel(int? position) {
  if (position == null || position <= 0) return 'Unranked';
  return '#$position';
}
