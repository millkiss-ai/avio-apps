import 'package:flutter/material.dart';

/// Formats a whole diamond amount with thousands separators.
String formatDiamonds(num value) {
  final n = value.round();
  final negative = n < 0;
  final digits = n.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return '${negative ? '-' : ''}$buffer';
}

/// Formats USD cents as `$1.23` (always two decimals, never negative).
String formatUsdCents(num cents) {
  final safe = cents.isFinite ? cents.round() : 0;
  final clamped = safe < 0 ? 0 : safe;
  final whole = clamped ~/ 100;
  final rest = (clamped % 100).toString().padLeft(2, '0');
  final wholeText = whole.toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => ',',
      );
  return '\$$wholeText.$rest';
}

/// Mirrors the server's floor-rounded withdrawal maths so the user sees the
/// exact same estimate before submitting. The server response is authoritative.
Map<String, int> estimateWithdrawal({
  required int diamonds,
  required int diamondsPerUsd,
  required int feeBps,
}) {
  final safeDiamonds = diamonds < 0 ? 0 : diamonds;
  final perUsd = diamondsPerUsd < 1 ? 1 : diamondsPerUsd;
  final fee = feeBps.clamp(0, 10000);
  final feeDiamonds = (safeDiamonds * fee) ~/ 10000;
  final netDiamonds = safeDiamonds - feeDiamonds;
  return {
    'feeDiamonds': feeDiamonds,
    'netDiamonds': netDiamonds,
    'payoutUsdCents': (netDiamonds * 100) ~/ perUsd,
  };
}

/// Formats an ISO date string for compact transaction/request rows.
String formatEconomyDate(dynamic raw) {
  if (raw is! String || raw.isEmpty) return '';
  final date = DateTime.tryParse(raw)?.toLocal();
  if (date == null) return '';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  final suffix = date.hour >= 12 ? 'PM' : 'AM';
  return '${months[date.month - 1]} ${date.day}, ${date.year} \u2022 $hour:$minute $suffix';
}

String diamondTypeLabel(String? type) {
  switch ((type ?? '').trim().toUpperCase()) {
    case 'EARNING':
      return 'Chat & call earnings';
    case 'GIFT_EARNING':
      return 'Gift earnings';
    case 'WITHDRAWAL':
      return 'Withdrawal reserved';
    case 'WITHDRAWAL_REFUND':
      return 'Withdrawal returned';
    case 'ADJUSTMENT':
      return 'Admin adjustment';
    default:
      return 'Diamond activity';
  }
}

IconData diamondTypeIcon(String? type) {
  switch ((type ?? '').trim().toUpperCase()) {
    case 'EARNING':
      return Icons.forum_rounded;
    case 'GIFT_EARNING':
      return Icons.card_giftcard_rounded;
    case 'WITHDRAWAL':
      return Icons.account_balance_outlined;
    case 'WITHDRAWAL_REFUND':
      return Icons.undo_rounded;
    case 'ADJUSTMENT':
      return Icons.tune_rounded;
    default:
      return Icons.diamond_outlined;
  }
}

String kycStatusLabel(String? status) {
  switch ((status ?? '').trim().toUpperCase()) {
    case 'PENDING':
      return 'Under review';
    case 'VERIFIED':
      return 'Verified';
    case 'REJECTED':
      return 'Rejected';
    default:
      return 'Not submitted';
  }
}

Color kycStatusColor(String? status) {
  switch ((status ?? '').trim().toUpperCase()) {
    case 'VERIFIED':
      return const Color(0xFF1F8A5B);
    case 'PENDING':
      return const Color(0xFFB26A00);
    case 'REJECTED':
      return const Color(0xFFD93025);
    default:
      return const Color(0xFF777C86);
  }
}

String withdrawalStatusLabel(String? status) {
  switch ((status ?? '').trim().toUpperCase()) {
    case 'PENDING':
      return 'Pending review';
    case 'APPROVED':
      return 'Approved \u2022 awaiting payout';
    case 'PAID':
      return 'Paid';
    case 'REJECTED':
      return 'Rejected';
    case 'CANCELLED':
      return 'Cancelled';
    default:
      return 'Unknown';
  }
}

Color withdrawalStatusColor(String? status) {
  switch ((status ?? '').trim().toUpperCase()) {
    case 'PAID':
      return const Color(0xFF1F8A5B);
    case 'APPROVED':
      return const Color(0xFF2563EB);
    case 'PENDING':
      return const Color(0xFFB26A00);
    case 'REJECTED':
      return const Color(0xFFD93025);
    default:
      return const Color(0xFF777C86);
  }
}

String kycIdTypeLabel(String? type) {
  switch ((type ?? '').trim().toUpperCase()) {
    case 'PASSPORT':
      return 'Passport';
    case 'NATIONAL_ID':
      return 'National ID';
    case 'DRIVERS_LICENSE':
      return "Driver's licence";
    default:
      return 'ID document';
  }
}

String? stringOrNull(dynamic value) {
  if (value == null) return null;
  final text = '$value'.trim();
  return text.isEmpty ? null : text;
}

int intOf(dynamic value, {int fallback = 0}) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

bool boolOf(dynamic value, {bool fallback = false}) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    if (normalized == 'true') return true;
    if (normalized == 'false') return false;
  }
  return fallback;
}

Map<String, dynamic> mapOf(dynamic value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  return <String, dynamic>{};
}

List<Map<String, dynamic>> mapListOf(dynamic value) {
  if (value is! List) return const [];
  return value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
}
