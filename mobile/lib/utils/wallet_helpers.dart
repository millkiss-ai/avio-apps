import 'package:flutter/material.dart';

import '../widgets/gift_visuals.dart' show formatCoins;

/// Where coin purchases are completed for the current build/platform.
enum WalletPurchaseChannel { web, googlePlay, appStore, unsupported }

WalletPurchaseChannel resolveWalletPurchaseChannel({
  required bool isWeb,
  required TargetPlatform platform,
}) {
  if (isWeb) return WalletPurchaseChannel.web;
  switch (platform) {
    case TargetPlatform.android:
      return WalletPurchaseChannel.googlePlay;
    case TargetPlatform.iOS:
      return WalletPurchaseChannel.appStore;
    default:
      return WalletPurchaseChannel.unsupported;
  }
}

String? walletChannelMethodId(WalletPurchaseChannel channel) {
  switch (channel) {
    case WalletPurchaseChannel.web:
      return 'web_gateway';
    case WalletPurchaseChannel.googlePlay:
      return 'google_play';
    case WalletPurchaseChannel.appStore:
      return 'app_store';
    case WalletPurchaseChannel.unsupported:
      return null;
  }
}

String? walletChannelProvider(WalletPurchaseChannel channel) {
  switch (channel) {
    case WalletPurchaseChannel.web:
      return 'WEB_GATEWAY';
    case WalletPurchaseChannel.googlePlay:
      return 'GOOGLE_PLAY';
    case WalletPurchaseChannel.appStore:
      return 'APP_STORE';
    case WalletPurchaseChannel.unsupported:
      return null;
  }
}

String walletChannelLabel(WalletPurchaseChannel channel) {
  switch (channel) {
    case WalletPurchaseChannel.web:
      return 'Web card checkout';
    case WalletPurchaseChannel.googlePlay:
      return 'Google Play Billing';
    case WalletPurchaseChannel.appStore:
      return 'Apple In-App Purchase';
    case WalletPurchaseChannel.unsupported:
      return 'Not available on this device';
  }
}

Map<String, dynamic>? walletAsMap(dynamic value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

List<Map<String, dynamic>> walletAsMapList(dynamic value) {
  if (value is! List) return const [];
  return value.whereType<Map>().map((entry) => Map<String, dynamic>.from(entry)).toList();
}

Map<String, dynamic>? findPaymentMethod(List<dynamic> methods, String? id) {
  if (id == null || id.isEmpty) return null;
  for (final raw in methods) {
    final method = walletAsMap(raw);
    if (method != null && method['id'] == id) return method;
  }
  return null;
}

String walletProviderLabel(String? provider) {
  switch ((provider ?? '').trim().toUpperCase()) {
    case 'GOOGLE_PLAY':
      return 'Google Play Billing';
    case 'APP_STORE':
      return 'Apple In-App Purchase';
    case 'WEB_GATEWAY':
      return 'Card & wallet checkout';
    default:
      return 'Pulse wallet';
  }
}

String walletStatusLabel(String? status) {
  final normalized = (status ?? '').trim().toUpperCase();
  switch (normalized) {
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
    case 'COMPLETED':
      return 'Completed';
    case 'READY':
      return 'Ready';
    case 'NOT_CONFIGURED':
      return 'Not configured';
    case '':
      return 'Unknown';
    default:
      return normalized[0] + normalized.substring(1).toLowerCase();
  }
}

Color walletStatusColor(String? status) {
  switch ((status ?? '').trim().toUpperCase()) {
    case 'PAID':
    case 'COMPLETED':
    case 'READY':
      return const Color(0xFF1F8A5B);
    case 'PENDING':
    case 'NOT_CONFIGURED':
      return const Color(0xFFB26A00);
    case 'FAILED':
      return const Color(0xFFD93025);
    case 'REFUNDED':
      return const Color(0xFF2563EB);
    case 'CANCELLED':
    case 'UNKNOWN':
    default:
      return const Color(0xFF777C86);
  }
}

String walletRewardCadenceLabel(String? cadence) {
  return (cadence ?? '').toLowerCase() == 'weekly' ? 'Weekly' : 'Daily';
}

String walletFilterLabel(String filter) {
  switch (filter) {
    case 'ALL':
      return 'All';
    case 'COIN_PURCHASE':
      return 'Purchases';
    case 'GIFT_SENT':
      return 'Gifts sent';
    case 'GIFT_RECEIVED':
      return 'Gifts received';
    case 'REWARD':
      return 'Rewards';
    case 'REFUND':
      return 'Refunds';
    case 'CALL_CHARGE':
      return 'Call charges';
    case 'CHAT_CHARGE':
      return 'Chat charges';
    case 'WITHDRAWAL':
      return 'Withdrawals';
    case 'SUBSCRIPTION':
      return 'Subscriptions';
    case 'ADJUSTMENT':
      return 'Admin adjustments';
    default:
      return filter.isEmpty ? 'All' : filter[0] + filter.substring(1).toLowerCase();
  }
}

/// Filters returned by the API, hiding call/chat charges unless the matching
/// billing feature is enabled.
List<String> visibleWalletFilters(
  List<dynamic> filters, {
  required bool callChargesEnabled,
  bool chatChargesEnabled = false,
}) {
  final result = <String>[];
  for (final raw in filters) {
    if (raw is! String || raw.trim().isEmpty) continue;
    final filter = raw.trim().toUpperCase();
    if (filter == 'CALL_CHARGE' && !callChargesEnabled) continue;
    if (filter == 'CHAT_CHARGE' && !chatChargesEnabled) continue;
    if (!result.contains(filter)) result.add(filter);
  }
  if (result.isEmpty) result.add('ALL');
  if (!result.contains('ALL')) result.insert(0, 'ALL');
  return result;
}

String coinPackageTotalLabel(Map<String, dynamic> package) {
  final total = (package['totalCoins'] as num?)?.toInt() ?? (package['coins'] as num?)?.toInt() ?? 0;
  return '${formatCoins(total)} coins';
}

String coinPackageBreakdown(Map<String, dynamic> package) {
  final coins = (package['coins'] as num?)?.toInt() ?? 0;
  final bonus = (package['bonusCoins'] as num?)?.toInt() ?? 0;
  if (bonus > 0) {
    return '${formatCoins(coins)} coins + ${formatCoins(bonus)} bonus coins';
  }
  return '${formatCoins(coins)} base coins';
}

bool walletTransactionIsCredited(Map<String, dynamic> item) {
  final status = (item['status'] as String?)?.trim().toUpperCase() ?? '';
  final purchase = walletAsMap(item['purchase']);
  final source = (item['source'] as String?)?.trim();
  // Unpaid purchase rows are listed for visibility only; they never add coins.
  if (source == 'purchase') return status == 'PAID' && purchase != null;
  return true;
}

String walletTransactionStatus(Map<String, dynamic> item) {
  final status = (item['status'] as String?)?.trim();
  return status == null || status.isEmpty ? 'COMPLETED' : status;
}

String walletTransactionReference(Map<String, dynamic> item) {
  final purchase = walletAsMap(item['purchase']);
  final reference =
      (item['reference'] as String?)?.trim() ?? (purchase?['reference'] as String?)?.trim() ?? '';
  return reference;
}

String walletTransactionTitle(Map<String, dynamic> item) {
  final type = (item['type'] as String? ?? '').trim().toUpperCase();
  final purchase = walletAsMap(item['purchase']);
  final reward = walletAsMap(item['reward']);
  final counterparty = walletAsMap(item['counterparty']);
  final name = counterparty == null
      ? null
      : [
          counterparty['displayName'],
          counterparty['username'],
        ].whereType<String>().map((value) => value.trim()).firstWhere(
              (value) => value.isNotEmpty,
              orElse: () => '',
            );
  final cleanName = name == null || name.isEmpty ? null : name;
  switch (type) {
    case 'COIN_PURCHASE':
      final packageName = (purchase?['packageName'] as String?)?.trim() ?? '';
      return packageName.isEmpty ? 'Coin purchase' : 'Coin purchase \u2022 $packageName';
    case 'GIFT_SENT':
      return cleanName == null ? 'Gift sent' : 'Gift sent to $cleanName';
    case 'GIFT_RECEIVED':
      return cleanName == null ? 'Gift received' : 'Gift received from $cleanName';
    case 'REWARD':
      final title = (reward?['title'] as String?)?.trim() ?? '';
      return title.isEmpty ? 'Coin reward' : title;
    case 'REFUND':
      return 'Coin purchase refund';
    case 'CALL_CHARGE':
      return 'Call charge';
    case 'CHAT_CHARGE':
      return 'Chat message charge';
    case 'WITHDRAWAL':
      return 'Withdrawal';
    case 'SUBSCRIPTION':
      return 'Subscription';
    case 'ADJUSTMENT':
      return 'Admin balance adjustment';
    default:
      if (type.isEmpty) return 'Wallet transaction';
      final lower = type.replaceAll('_', ' ').toLowerCase();
      return lower[0].toUpperCase() + lower.substring(1);
  }
}

String walletTransactionDetails(Map<String, dynamic> item) {
  final parts = <String>[];
  final type = (item['type'] as String? ?? '').trim().toUpperCase();
  final purchase = walletAsMap(item['purchase']);
  final gift = walletAsMap(item['gift']);
  final reward = walletAsMap(item['reward']);
  final provider =
      (purchase?['provider'] as String?)?.trim() ?? (item['provider'] as String?)?.trim() ?? '';

  final giftName = (gift?['name'] as String?)?.trim() ?? '';
  if (giftName.isNotEmpty) parts.add(giftName);

  if (type == 'REWARD' && reward != null) {
    final period = (reward['period'] as String?)?.trim() ?? '';
    if (period.isNotEmpty) parts.add('Period $period');
  }

  if (type == 'COIN_PURCHASE' && item['source'] == 'purchase' && !walletTransactionIsCredited(item)) {
    final total = (purchase?['totalCoins'] as num?)?.toInt() ?? (item['amount'] as num?)?.toInt() ?? 0;
    parts.add('${formatCoins(total)} coins not credited');
  }

  if (provider.isNotEmpty) parts.add(walletProviderLabel(provider));

  if (purchase != null) {
    final priceLabel = (purchase['priceLabel'] as String?)?.trim() ?? '';
    if (priceLabel.isNotEmpty) parts.add(priceLabel);
  }

  final reference = walletTransactionReference(item);
  if (reference.isNotEmpty) parts.add('Ref $reference');

  return parts.join(' \u2022 ');
}

String walletTransactionAmountLabel(Map<String, dynamic> item) {
  if (!walletTransactionIsCredited(item)) return 'Not credited';
  final amount = (item['amount'] as num?)?.toInt() ?? 0;
  final sign = amount >= 0 ? '+' : '-';
  return '$sign${formatCoins(amount.abs())}';
}

IconData walletTransactionIcon(Map<String, dynamic> item) {
  switch ((item['type'] as String? ?? '').trim().toUpperCase()) {
    case 'COIN_PURCHASE':
      return Icons.toll_rounded;
    case 'GIFT_SENT':
      return Icons.card_giftcard_rounded;
    case 'GIFT_RECEIVED':
      return Icons.redeem_rounded;
    case 'REWARD':
      return Icons.emoji_events_rounded;
    case 'REFUND':
      return Icons.undo_rounded;
    case 'CALL_CHARGE':
      return Icons.call_rounded;
    case 'CHAT_CHARGE':
      return Icons.chat_bubble_rounded;
    case 'ADJUSTMENT':
      return Icons.tune_rounded;
    default:
      return Icons.receipt_long_rounded;
  }
}

Color walletTransactionColor(Map<String, dynamic> item) {
  switch ((item['type'] as String? ?? '').trim().toUpperCase()) {
    case 'COIN_PURCHASE':
      return const Color(0xFFD99700);
    case 'GIFT_SENT':
      return const Color(0xFFE85D75);
    case 'GIFT_RECEIVED':
      return const Color(0xFF2E9E9E);
    case 'REWARD':
      return const Color(0xFF2AA4E8);
    case 'REFUND':
      return const Color(0xFF2563EB);
    case 'CALL_CHARGE':
      return const Color(0xFF0F766E);
    case 'CHAT_CHARGE':
      return const Color(0xFF2AA4E8);
    case 'ADJUSTMENT':
      return const Color(0xFF6B4A00);
    default:
      return const Color(0xFF777C86);
  }
}

String formatWalletDateTime(dynamic raw) {
  final dt = raw is String
      ? DateTime.tryParse(raw)?.toLocal()
      : raw is DateTime
          ? raw.toLocal()
          : null;
  if (dt == null) return '';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final minute = dt.minute.toString().padLeft(2, '0');
  final ampm = dt.hour >= 12 ? 'PM' : 'AM';
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year} at $hour:$minute $ampm';
}

String formatWalletDate(dynamic raw) {
  final dt = raw is String
      ? DateTime.tryParse(raw)?.toLocal()
      : raw is DateTime
          ? raw.toLocal()
          : null;
  if (dt == null) return '';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
}
