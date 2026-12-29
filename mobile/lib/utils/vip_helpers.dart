import 'package:flutter/material.dart';

import 'wallet_helpers.dart';

/// Helpers for Module 11 (Pages 43-45): VIP plans, benefits, subscription
/// state and payment history. All values come from the server; these helpers
/// only translate ids and statuses into labels, colours and icons.

const vipBasicColor = Color(0xFF64748B);
const vipSilverColor = Color(0xFF64748B);
const vipSilverAccent = Color(0xFF8B98A8);
const vipGoldColor = Color(0xFFB77900);
const vipGoldAccent = Color(0xFFE2A325);
const vipPremiumColor = Color(0xFF7C3AED);
const vipPremiumAccent = Color(0xFFC026D3);

Map<String, dynamic>? vipMap(dynamic value) => walletAsMap(value);

List<Map<String, dynamic>> vipMapList(dynamic value) => walletAsMapList(value);

Map<String, dynamic>? vipCurrentPlan(Map<String, dynamic> data) => walletAsMap(data['currentPlan']);

Map<String, dynamic>? vipSubscription(Map<String, dynamic> data) => walletAsMap(data['subscription']);

Map<String, dynamic>? vipPaymentMethod(Map<String, dynamic> data) =>
    walletAsMap(data['paymentMethod']);

Map<String, dynamic>? vipPendingPayment(Map<String, dynamic> data) =>
    walletAsMap(data['pendingPayment']);

Map<String, dynamic>? vipLastExpired(Map<String, dynamic> data) => walletAsMap(data['lastExpired']);

Color vipPlanColor(String? planId) {
  switch ((planId ?? '').trim().toLowerCase()) {
    case 'silver':
      return vipSilverColor;
    case 'gold':
      return vipGoldColor;
    case 'premium':
      return vipPremiumColor;
    default:
      return vipBasicColor;
  }
}

Color vipPlanAccent(String? planId) {
  switch ((planId ?? '').trim().toLowerCase()) {
    case 'silver':
      return vipSilverAccent;
    case 'gold':
      return vipGoldAccent;
    case 'premium':
      return vipPremiumAccent;
    default:
      return const Color(0xFF94A3B8);
  }
}

List<Color> vipPlanGradient(String? planId) {
  switch ((planId ?? '').trim().toLowerCase()) {
    case 'silver':
      return const [Color(0xFF334155), Color(0xFF64748B)];
    case 'gold':
      return const [Color(0xFFB77900), Color(0xFFF2B01E)];
    case 'premium':
      return const [Color(0xFF4C2BB8), Color(0xFF9B6BFF)];
    default:
      return const [Color(0xFF1577B5), Color(0xFF3BB5F0)];
  }
}

IconData vipPlanIcon(String? planId) {
  switch ((planId ?? '').trim().toLowerCase()) {
    case 'silver':
      return Icons.star_half_rounded;
    case 'gold':
      return Icons.workspace_premium_rounded;
    case 'premium':
      return Icons.diamond_rounded;
    default:
      return Icons.person_outline_rounded;
  }
}

IconData vipBenefitIcon(String? key) {
  switch ((key ?? '').trim().toLowerCase()) {
    case 'vip_badge':
      return Icons.verified_rounded;
    case 'visibility_boost':
      return Icons.trending_up_rounded;
    case 'advanced_discovery_filters':
      return Icons.tune_rounded;
    case 'profile_customisation':
      return Icons.palette_outlined;
    case 'exclusive_gifts':
      return Icons.card_giftcard_rounded;
    case 'daily_matching':
      return Icons.favorite_rounded;
    default:
      return Icons.auto_awesome_rounded;
  }
}

String vipPlanName(dynamic plan) {
  if (plan is Map) {
    final name = (plan['name'] as String?)?.trim() ?? '';
    if (name.isNotEmpty) return name;
    final id = (plan['id'] as String?)?.trim() ?? '';
    if (id.isNotEmpty) return vipPlanTitle(id);
  }
  return 'Basic';
}

String vipPlanTitle(String? planId) {
  switch ((planId ?? '').trim().toLowerCase()) {
    case 'silver':
      return 'Silver';
    case 'gold':
      return 'Gold';
    case 'premium':
      return 'Premium';
    default:
      return 'Basic';
  }
}

int vipPlanRank(String? planId) {
  switch ((planId ?? '').trim().toLowerCase()) {
    case 'silver':
      return 1;
    case 'gold':
      return 2;
    case 'premium':
      return 3;
    default:
      return 0;
  }
}

bool vipPlanIsBasic(dynamic plan) {
  if (plan is Map) {
    if (plan['isFree'] == true) return true;
    return (plan['id'] as String?)?.trim().toLowerCase() == 'basic';
  }
  return (plan as String?)?.trim().toLowerCase() == 'basic';
}

String vipPlanPriceCaption(Map<String, dynamic> plan) {
  final caption = (plan['priceCaption'] as String?)?.trim() ?? '';
  if (caption.isNotEmpty) return caption;
  final label = (plan['priceLabel'] as String?)?.trim() ?? '';
  if (label.isEmpty) return '';
  if (vipPlanIsBasic(plan)) return 'Free forever';
  return '$label / month';
}

String vipPlanBenefitCountLabel(Map<String, dynamic> plan) {
  final benefits = vipMapList(plan['benefits']);
  if (benefits.isNotEmpty) {
    return '${benefits.length} benefit${benefits.length == 1 ? '' : 's'}';
  }
  final keys = plan['benefitKeys'];
  if (keys is List) {
    if (keys.isEmpty) return 'No VIP benefits';
    return '${keys.length} benefit${keys.length == 1 ? '' : 's'}';
  }
  return 'No VIP benefits';
}

String vipSubscriptionStatusLabel(String? status, {bool cancelAtPeriodEnd = false}) {
  final normalized = (status ?? '').trim().toUpperCase();
  if (normalized == 'ACTIVE' && cancelAtPeriodEnd) return 'Cancels at period end';
  switch (normalized) {
    case 'ACTIVE':
      return 'Active';
    case 'CANCELLED':
      return 'Cancelled';
    case 'EXPIRED':
      return 'Expired';
    default:
      return normalized.isEmpty
          ? 'Unknown'
          : normalized[0] + normalized.substring(1).toLowerCase();
  }
}

Color vipSubscriptionStatusColor(String? status, {bool cancelAtPeriodEnd = false}) {
  final normalized = (status ?? '').trim().toUpperCase();
  if (normalized == 'ACTIVE' && !cancelAtPeriodEnd) return const Color(0xFF1F8A5B);
  if (normalized == 'ACTIVE' || normalized == 'CANCELLED') return const Color(0xFFB26A00);
  return const Color(0xFF777C86);
}

String vipPaymentKindLabel(String? kind) {
  switch ((kind ?? '').trim().toUpperCase()) {
    case 'NEW':
      return 'New subscription';
    case 'UPGRADE':
      return 'Plan upgrade';
    case 'RENEWAL':
      return 'Monthly renewal';
    default:
      final raw = (kind ?? '').trim();
      if (raw.isEmpty) return 'VIP payment';
      return raw[0] + raw.substring(1).toLowerCase();
  }
}

String vipPaymentStatusLabel(String? status) {
  switch ((status ?? '').trim().toUpperCase()) {
    case 'PENDING':
      return 'Pending';
    case 'PAID':
      return 'Paid';
    case 'FAILED':
      return 'Failed';
    case 'CANCELLED':
      return 'Cancelled';
    case 'REFUNDED':
      return 'Refunded';
    case '':
      return 'Unknown';
    default:
      final raw = (status ?? '').trim();
      return raw[0] + raw.substring(1).toLowerCase();
  }
}

String vipExpiryLabel(Map<String, dynamic>? subscription) {
  if (subscription == null) return 'No expiry';
  final expiresAt = formatWalletDate(subscription['expiresAt']);
  if (expiresAt.isEmpty) return 'No expiry';
  return expiresAt;
}

String vipRenewalLabel(Map<String, dynamic>? subscription) {
  if (subscription == null) return 'No renewal';
  final isVip = subscription['isVip'] == true;
  if (!isVip) return 'No renewal';
  final cancelAtPeriodEnd = subscription['cancelAtPeriodEnd'] == true ||
      (subscription['status'] as String?)?.trim().toUpperCase() == 'CANCELLED';
  if (cancelAtPeriodEnd) return 'Will not renew';
  final renewal = formatWalletDate(subscription['renewalDate']);
  return renewal.isEmpty ? 'Will not renew' : renewal;
}

String vipDaysRemainingLabel(Map<String, dynamic>? subscription) {
  final days = (subscription?['daysRemaining'] as num?)?.toInt();
  if (days == null) return '';
  if (days <= 0) return 'Expires today';
  return '$days day${days == 1 ? '' : 's'} remaining';
}

String vipPaymentDateLabel(Map<String, dynamic> payment) {
  final paid = formatWalletDateTime(payment['paidAt']);
  if (paid.isNotEmpty) return paid;
  final created = formatWalletDateTime(payment['createdAt']);
  return created.isEmpty ? 'Date unknown' : 'Started $created';
}

String vipPaymentPeriodLabel(Map<String, dynamic> payment) {
  final start = formatWalletDate(payment['periodStart']);
  final end = formatWalletDate(payment['periodEnd']);
  if (start.isEmpty || end.isEmpty) return '';
  return '$start \u2013 $end';
}

String vipBenefitPlanLabel(List<Map<String, dynamic>> availableIn) {
  if (availableIn.isEmpty) return 'Not included in any plan';
  return availableIn.map((plan) => vipPlanName(plan)).join(', ');
}

/// Pending checkout URL carried by a VIP payment map, if any.
String vipPendingCheckoutUrl(Map<String, dynamic>? payment) {
  if (payment == null) return '';
  if ((payment['status'] as String?)?.trim().toUpperCase() != 'PENDING') return '';
  return (payment['checkoutUrl'] as String?)?.trim() ?? '';
}

bool vipPaymentIsPending(Map<String, dynamic> payment) =>
    (payment['status'] as String?)?.trim().toUpperCase() == 'PENDING';
