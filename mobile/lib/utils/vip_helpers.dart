import 'package:flutter/material.dart';

Map<String, dynamic>? vipAsMap(dynamic raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) return Map<String, dynamic>.from(raw);
  return null;
}

List<Map<String, dynamic>> vipAsMapList(dynamic raw) {
  if (raw is! List) return const [];
  return raw
      .whereType<Map>()
      .map((item) => Map<String, dynamic>.from(item))
      .toList();
}

int vipPlanTier(String? planId) {
  switch ((planId ?? '').trim().toUpperCase()) {
    case 'BASIC':
      return 1;
    case 'SILVER':
      return 2;
    case 'GOLD':
      return 3;
    case 'PREMIUM':
      return 4;
    default:
      return 0;
  }
}

Color vipPlanColor(String? planId) {
  switch ((planId ?? '').trim().toUpperCase()) {
    case 'BASIC':
      return const Color(0xFF4F6BED);
    case 'SILVER':
      return const Color(0xFF6B7785);
    case 'GOLD':
      return const Color(0xFFC98A00);
    case 'PREMIUM':
      return const Color(0xFF6C3CE9);
    default:
      return const Color(0xFF777C86);
  }
}

List<Color> vipPlanGradient(String? planId) {
  switch ((planId ?? '').trim().toUpperCase()) {
    case 'BASIC':
      return const [Color(0xFF3E5CE6), Color(0xFF6982FF)];
    case 'SILVER':
      return const [Color(0xFF4F5B69), Color(0xFF8391A1)];
    case 'GOLD':
      return const [Color(0xFFB37400), Color(0xFFE5A922)];
    case 'PREMIUM':
      return const [Color(0xFF3A1C71), Color(0xFF6C3CE9)];
    default:
      return const [Color(0xFF2B2358), Color(0xFF5448D8)];
  }
}

IconData vipPlanIcon(String? planId) {
  switch ((planId ?? '').trim().toUpperCase()) {
    case 'BASIC':
      return Icons.star_rounded;
    case 'SILVER':
      return Icons.workspace_premium_rounded;
    case 'GOLD':
      return Icons.military_tech_rounded;
    case 'PREMIUM':
      return Icons.diamond_rounded;
    default:
      return Icons.person_outline_rounded;
  }
}

IconData vipBenefitIcon(String? iconKey) {
  switch (iconKey) {
    case 'workspace_premium':
      return Icons.workspace_premium_rounded;
    case 'trending_up':
      return Icons.trending_up_rounded;
    case 'tune':
      return Icons.tune_rounded;
    case 'palette':
      return Icons.palette_outlined;
    case 'card_giftcard':
      return Icons.card_giftcard_rounded;
    case 'bolt':
      return Icons.bolt_rounded;
    default:
      return Icons.auto_awesome_rounded;
  }
}

String vipSubscriptionStatusLabel(String? status, {bool cancelAtPeriodEnd = false}) {
  final normalized = (status ?? '').trim().toUpperCase();
  if (normalized == 'ACTIVE' && cancelAtPeriodEnd) return 'Cancels at period end';
  switch (normalized) {
    case 'ACTIVE':
      return 'Active';
    case 'PENDING':
      return 'Pending payment';
    case 'CANCELLED':
      return 'Cancelled';
    case 'EXPIRED':
      return 'Expired';
    case 'FAILED':
      return 'Failed';
    default:
      return 'Free plan';
  }
}

Color vipSubscriptionStatusColor(String? status, {bool cancelAtPeriodEnd = false}) {
  final normalized = (status ?? '').trim().toUpperCase();
  if (normalized == 'ACTIVE' && cancelAtPeriodEnd) return const Color(0xFFD97706);
  switch (normalized) {
    case 'ACTIVE':
      return const Color(0xFF1E8E55);
    case 'PENDING':
      return const Color(0xFF2563EB);
    case 'CANCELLED':
    case 'EXPIRED':
      return const Color(0xFF6B7280);
    case 'FAILED':
      return const Color(0xFFD14343);
    default:
      return const Color(0xFF6B7280);
  }
}

String vipPaymentStatusLabel(String? status) {
  switch ((status ?? '').trim().toUpperCase()) {
    case 'PAID':
      return 'Paid';
    case 'PENDING':
      return 'Pending';
    case 'FAILED':
      return 'Failed';
    case 'CANCELLED':
      return 'Cancelled';
    case 'REFUNDED':
      return 'Refunded';
    default:
      return 'Unknown';
  }
}

Color vipPaymentStatusColor(String? status) {
  switch ((status ?? '').trim().toUpperCase()) {
    case 'PAID':
      return const Color(0xFF1E8E55);
    case 'PENDING':
      return const Color(0xFF2563EB);
    case 'FAILED':
      return const Color(0xFFD14343);
    case 'CANCELLED':
      return const Color(0xFF6B7280);
    case 'REFUNDED':
      return const Color(0xFFD97706);
    default:
      return const Color(0xFF6B7280);
  }
}

String vipPaymentKindLabel(String? kind) {
  switch ((kind ?? '').trim().toUpperCase()) {
    case 'UPGRADE':
      return 'Upgrade';
    case 'RENEWAL':
      return 'Renewal';
    case 'REFUND':
      return 'Refund';
    case 'SUBSCRIPTION':
    default:
      return 'Subscription';
  }
}

String vipProviderLabel(String? provider) {
  switch ((provider ?? '').trim().toUpperCase()) {
    case 'GOOGLE_PLAY':
      return 'Google Play';
    case 'APP_STORE':
      return 'App Store';
    case 'WEB_GATEWAY':
      return 'Stripe Checkout';
    default:
      return 'Payment';
  }
}

String vipFormatDate(dynamic raw, {String fallback = '—'}) {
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

String vipFormatUsd(int cents) {
  final fixed = (cents / 100).toStringAsFixed(2);
  return '\$$fixed';
}

bool vipCanUpgradeTo(String? currentPlanId, String targetPlanId) {
  return vipPlanTier(targetPlanId) > vipPlanTier(currentPlanId);
}

Color vipParseHexColor(String? hex, {Color fallback = const Color(0xFF6C63FF)}) {
  if (hex == null || hex.isEmpty) return fallback;
  final clean = hex.replaceFirst('#', '');
  if (clean.length != 6) return fallback;
  final value = int.tryParse('FF$clean', radix: 16);
  if (value == null) return fallback;
  return Color(value);
}

/// Returns the first configured payment method, or null when none are ready.
Map<String, dynamic>? vipWebMethod(List<Map<String, dynamic>> methods) {
  for (final method in methods) {
    if (method['id'] == 'web_gateway' || method['provider'] == 'WEB_GATEWAY') {
      return method;
    }
  }
  return null;
}
