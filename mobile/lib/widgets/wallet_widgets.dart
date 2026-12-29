import 'package:flutter/material.dart';

import '../utils/wallet_helpers.dart';
import 'gift_visuals.dart' show formatCoins;

const _muted = Color(0xFF777C86);
const _border = Color(0xFFE2ECF6);
const _primary = Color(0xFF2AA4E8);
const _gold = Color(0xFFD99700);

/// Dark balance card shown on Wallet Dashboard and Buy Coins (Pages 39-40).
class WalletBalanceCard extends StatelessWidget {
  const WalletBalanceCard({
    super.key,
    required this.balance,
    this.caption,
    this.onBuyCoins,
    this.buyLabel = 'Buy coins',
  });

  final int balance;
  final String? caption;
  final VoidCallback? onBuyCoins;
  final String buyLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1577B5), Color(0xFF3BB5F0)],
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x332AA4E8), blurRadius: 18, offset: Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.toll_rounded, color: Color(0xFFFFD166)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Coin balance',
                      style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${formatCoins(balance)} coins',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 30,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (caption != null && caption!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(caption!, style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.35)),
          ],
          if (onBuyCoins != null) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onBuyCoins,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF3A2FA6),
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                textStyle: const TextStyle(fontWeight: FontWeight.w900),
              ),
              icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
              label: Text(buyLabel),
            ),
          ],
        ],
      ),
    );
  }
}

/// Small colored payment/transaction status pill.
class WalletStatusChip extends StatelessWidget {
  const WalletStatusChip({super.key, required this.status, this.label});

  final String status;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final color = walletStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label ?? walletStatusLabel(status),
        style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 11),
      ),
    );
  }
}

/// Inline notice used for honest API errors, setup hints and status messages.
class WalletNotice extends StatelessWidget {
  const WalletNotice({
    super.key,
    required this.message,
    this.isError = false,
    this.isSuccess = false,
    this.actionLabel,
    this.onAction,
    this.onDismiss,
    this.showSpinner = false,
  });

  final String message;
  final bool isError;
  final bool isSuccess;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onDismiss;
  final bool showSpinner;

  @override
  Widget build(BuildContext context) {
    final color = isSuccess
        ? const Color(0xFF1F8A5B)
        : isError
            ? const Color(0xFFD93025)
            : const Color(0xFFB26A00);
    final bg = isSuccess
        ? const Color(0xFFEAF7EF)
        : isError
            ? const Color(0xFFFDECEA)
            : const Color(0xFFFFF6E5);
    final icon = isSuccess
        ? Icons.check_circle_outline_rounded
        : isError
            ? Icons.error_outline_rounded
            : Icons.info_outline_rounded;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showSpinner)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: color),
                )
              else
                Icon(icon, color: color, size: 20),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13, height: 1.35),
                ),
              ),
              if (onDismiss != null)
                InkWell(
                  onTap: onDismiss,
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(Icons.close_rounded, size: 18, color: color),
                  ),
                ),
            ],
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: onAction,
              style: OutlinedButton.styleFrom(
                foregroundColor: color,
                side: BorderSide(color: color.withValues(alpha: 0.45)),
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

/// Daily / weekly reward row with a real claim action (Page 39).
class WalletRewardCard extends StatelessWidget {
  const WalletRewardCard({
    super.key,
    required this.reward,
    required this.busy,
    required this.onClaim,
  });

  final Map<String, dynamic> reward;
  final bool busy;
  final VoidCallback? onClaim;

  @override
  Widget build(BuildContext context) {
    final title = (reward['title'] as String?)?.trim() ?? 'Coin reward';
    final description = (reward['description'] as String?)?.trim() ?? '';
    final coins = (reward['coins'] as num?)?.toInt() ?? 0;
    final cadence = walletRewardCadenceLabel(reward['cadence'] as String?);
    final claimable = reward['claimable'] == true;
    final claimed = reward['claimed'] == true || !claimable;
    final nextAvailable = reward['nextAvailableAt'];
    String? footnote;
    if (claimed) {
      final nextDate = formatWalletDate(nextAvailable);
      footnote = nextDate.isEmpty ? 'Claimed for this period' : 'Claimed \u2022 Next $nextDate';
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: (claimable ? _gold : _muted).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              cadence == 'Weekly' ? Icons.calendar_view_week_rounded : Icons.today_rounded,
              color: claimable ? _gold : _muted,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5)),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(description, style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.35)),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.toll_rounded, size: 15, color: _gold),
                    const SizedBox(width: 4),
                    Text(
                      '${formatCoins(coins)} coins \u2022 $cadence',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: _gold),
                    ),
                  ],
                ),
                if (footnote != null) ...[
                  const SizedBox(height: 4),
                  Text(footnote, style: const TextStyle(color: _muted, fontSize: 11.5)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (claimable)
            FilledButton(
              onPressed: busy ? null : onClaim,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text('Claim +${formatCoins(coins)}'),
            )
          else
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Icon(Icons.check_circle_rounded, color: Color(0xFF1F8A5B), size: 24),
            ),
        ],
      ),
    );
  }
}

/// One coin package card on Buy Coins (Page 40).
class CoinPackageCard extends StatelessWidget {
  const CoinPackageCard({
    super.key,
    required this.package,
    required this.actionLabel,
    required this.enabled,
    required this.busy,
    required this.onBuy,
  });

  final Map<String, dynamic> package;
  final String actionLabel;
  final bool enabled;
  final bool busy;
  final VoidCallback? onBuy;

  @override
  Widget build(BuildContext context) {
    final id = package['id'] as String? ?? '';
    final name = (package['name'] as String?)?.trim() ?? 'Coin package';
    final description = (package['description'] as String?)?.trim() ?? '';
    final coins = (package['coins'] as num?)?.toInt() ?? 0;
    final bonus = (package['bonusCoins'] as num?)?.toInt() ?? 0;
    final total = (package['totalCoins'] as num?)?.toInt() ?? coins;
    final priceLabel = (package['priceLabel'] as String?)?.trim() ?? '';
    final currency = (package['currency'] as String?)?.trim().toUpperCase() ?? 'USD';
    final popular = package['popular'] == true;

    return Container(
      key: ValueKey('coin-package-$id'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: popular ? _primary.withValues(alpha: 0.5) : _border, width: popular ? 1.4 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                          ),
                        ),
                        if (popular) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE7E4FF),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'Most popular',
                              style: TextStyle(color: Color(0xFF126696), fontWeight: FontWeight.w800, fontSize: 10.5),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(description, style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.35)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    priceLabel,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22, height: 1.1),
                  ),
                  const SizedBox(height: 2),
                  Text(currency, style: const TextStyle(color: _muted, fontSize: 10.5, fontWeight: FontWeight.w700)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F6FF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(Icons.toll_rounded, color: _gold, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${formatCoins(total)} coins',
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        coinPackageBreakdown(package),
                        style: const TextStyle(color: _muted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                if (bonus > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF7EF),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '+${formatCoins(bonus)} bonus',
                      style: const TextStyle(color: Color(0xFF1F8A5B), fontWeight: FontWeight.w800, fontSize: 11),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: enabled && !busy ? onBuy : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                textStyle: const TextStyle(fontWeight: FontWeight.w900),
              ),
              child: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(actionLabel),
            ),
          ),
        ],
      ),
    );
  }
}

/// Unified transaction row for Pages 39 & 41 and the Gift History Transactions tab.
class WalletTransactionTile extends StatelessWidget {
  const WalletTransactionTile({super.key, required this.item, this.onTap});

  final Map<String, dynamic> item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final status = walletTransactionStatus(item);
    final credited = walletTransactionIsCredited(item);
    final amount = (item['amount'] as num?)?.toInt() ?? 0;
    final amountLabel = walletTransactionAmountLabel(item);
    final color = walletTransactionColor(item);
    final icon = walletTransactionIcon(item);
    final title = walletTransactionTitle(item);
    final details = walletTransactionDetails(item);
    final date = formatWalletDateTime(item['createdAt']);
    final balanceAfter = (item['balanceAfter'] as num?)?.toInt();
    final amountColor = !credited
        ? const Color(0xFFB26A00)
        : amount >= 0
            ? const Color(0xFF1F8A5B)
            : const Color(0xFFD93025);

    final content = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    details,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _muted, fontSize: 12, height: 1.3),
                  ),
                ],
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    WalletStatusChip(status: status),
                    if (date.isNotEmpty)
                      Text(date, style: const TextStyle(color: _muted, fontSize: 11.5)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const SizedBox(height: 1),
              Text(
                amountLabel,
                style: TextStyle(
                  color: amountColor,
                  fontWeight: FontWeight.w900,
                  fontSize: credited ? 15 : 12.5,
                ),
              ),
              if (credited) ...[
                const SizedBox(height: 1),
                const Text('coins', style: TextStyle(color: _muted, fontSize: 11)),
              ],
              if (credited && balanceAfter != null) ...[
                const SizedBox(height: 3),
                Text('Bal. ${formatCoins(balanceAfter)}', style: const TextStyle(color: _muted, fontSize: 11)),
              ],
            ],
          ),
        ],
      ),
    );

    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: content,
      ),
    );
  }
}

/// One payment-provider card on Page 42 with real configuration status.
class WalletPaymentMethodCard extends StatelessWidget {
  const WalletPaymentMethodCard({super.key, required this.method});

  final Map<String, dynamic> method;

  @override
  Widget build(BuildContext context) {
    final provider = (method['provider'] as String?)?.trim() ?? '';
    final name = (method['name'] as String?)?.trim() ?? walletProviderLabel(provider);
    final description = (method['description'] as String?)?.trim() ?? '';
    final badge = (method['badge'] as String?)?.trim() ?? '';
    final configured = method['configured'] == true;
    final reason = (method['reason'] as String?)?.trim() ?? '';
    final setupHint = (method['setupHint'] as String?)?.trim() ?? '';
    final status = configured ? 'READY' : 'NOT_CONFIGURED';

    IconData icon;
    switch (provider.toUpperCase()) {
      case 'GOOGLE_PLAY':
        icon = Icons.android_rounded;
        break;
      case 'APP_STORE':
        icon = Icons.phone_iphone_rounded;
        break;
      case 'WEB_GATEWAY':
        icon = Icons.credit_card_rounded;
        break;
      default:
        icon = Icons.account_balance_wallet_outlined;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: _primary, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                        ),
                        const SizedBox(width: 8),
                        WalletStatusChip(status: status),
                      ],
                    ),
                    if (badge.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(badge, style: const TextStyle(color: _muted, fontSize: 12, fontWeight: FontWeight.w700)),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(description, style: const TextStyle(color: _muted, fontSize: 13, height: 1.4)),
          ],
          const SizedBox(height: 10),
          if (configured)
            const Row(
              children: [
                Icon(Icons.verified_rounded, color: Color(0xFF1F8A5B), size: 17),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Connected on the server. Purchases are verified before coins are credited.',
                    style: TextStyle(color: Color(0xFF1F8A5B), fontSize: 12, fontWeight: FontWeight.w700, height: 1.3),
                  ),
                ),
              ],
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF6E5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (reason.isNotEmpty)
                    Text(reason, style: const TextStyle(color: Color(0xFF8A5A00), fontWeight: FontWeight.w800, fontSize: 12.5)),
                  if (setupHint.isNotEmpty) ...[
                    if (reason.isNotEmpty) const SizedBox(height: 4),
                    Text(setupHint, style: const TextStyle(color: Color(0xFF8A5A00), fontSize: 12, height: 1.35)),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class WalletErrorState extends StatelessWidget {
  const WalletErrorState({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 44, color: _muted),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: _muted, height: 1.4)),
            const SizedBox(height: 14),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

class WalletEmptyState extends StatelessWidget {
  const WalletEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          Icon(icon, size: 42, color: _muted),
          const SizedBox(height: 10),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
          const SizedBox(height: 6),
          Text(message, textAlign: TextAlign.center, style: const TextStyle(color: _muted, height: 1.4, fontSize: 13)),
        ],
      ),
    );
  }
}
