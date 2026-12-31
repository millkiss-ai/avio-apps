import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../utils/wallet_helpers.dart';
import '../utils/wallet_platform.dart';
import '../widgets/gift_visuals.dart' show formatCoins;
import '../widgets/wallet_widgets.dart';

const _bg = Color(0xFFF2F7FC);
const _border = Color(0xFFE2ECF6);
const _muted = Color(0xFF777C86);
const _pageSize = 20;

/// Page 41 - Transactions: coin purchases, gift activity, rewards, refunds and
/// call charges (when enabled), each with payment status and reference.
class WalletTransactionsScreen extends StatefulWidget {
  const WalletTransactionsScreen({super.key});

  @override
  State<WalletTransactionsScreen> createState() => _WalletTransactionsScreenState();
}

class _WalletTransactionsScreenState extends State<WalletTransactionsScreen> {
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  String _type = 'ALL';
  List<String> _filters = const ['ALL', 'COIN_PURCHASE', 'GIFT_SENT', 'GIFT_RECEIVED', 'REWARD', 'REFUND'];
  List<Map<String, dynamic>> _items = const [];
  int _total = 0;
  int? _balance;
  bool _hasMore = false;
  bool _callChargesEnabled = false;
  bool _chatChargesEnabled = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final type = _type;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<PulseApi>().getWalletTransactions(type: type, take: _pageSize, skip: 0);
      if (!mounted) return;
      final items = walletAsMapList(data['items']);
      final rawFilters = (data['filters'] as List? ?? const []).whereType<String>().toList();
      final features = walletAsMap(data['features']);
      setState(() {
        if (_type != type) return;
        _items = items;
        _total = (data['total'] as num?)?.toInt() ?? items.length;
        _balance = (data['balance'] as num?)?.toInt();
        _hasMore = data['hasMore'] == true;
        _callChargesEnabled = features?['callChargesEnabled'] == true;
        _chatChargesEnabled = features?['chatChargesEnabled'] == true;
        if (rawFilters.isNotEmpty) _filters = rawFilters;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (_type != type) return;
        _loading = false;
        _error = pulseErrorMessage(e, fallback: 'Could not load transactions.');
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _loading) return;
    final type = _type;
    setState(() => _loadingMore = true);
    try {
      final data = await context.read<PulseApi>().getWalletTransactions(
            type: type,
            take: _pageSize,
            skip: _items.length,
          );
      if (!mounted) return;
      final next = walletAsMapList(data['items']);
      setState(() {
        if (_type != type) return;
        _items = [..._items, ...next];
        _total = (data['total'] as num?)?.toInt() ?? _items.length;
        _hasMore = data['hasMore'] == true;
        if (data['balance'] is num) _balance = (data['balance'] as num).toInt();
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(pulseErrorMessage(e, fallback: 'Could not load more transactions.'))),
      );
    }
  }

  void _selectType(String type) {
    if (_type == type) return;
    setState(() => _type = type);
    _load();
  }

  void _showDetails(Map<String, dynamic> item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _TransactionDetailsSheet(
        item: item,
        onRefresh: () {
          Navigator.of(sheetContext).pop();
          _load();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleFilters = visibleWalletFilters(
      _filters,
      callChargesEnabled: _callChargesEnabled,
      chatChargesEnabled: _chatChargesEnabled,
    );
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Transactions', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.toll_rounded, color: Color(0xFFD99700), size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Coin balance', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        Text(
                          '$_total transaction${_total == 1 ? '' : 's'}${_type == 'ALL' ? '' : ' \u2022 ${walletFilterLabel(_type)}'}',
                          style: const TextStyle(color: _muted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    _balance == null ? '\u2014' : '${formatCoins(_balance!)} coins',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final filter in visibleFilters)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(walletFilterLabel(filter)),
                        selected: _type == filter,
                        onSelected: (_) => _selectType(filter),
                        selectedColor: const Color(0xFFE7E4FF),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return WalletErrorState(message: _error!, onRetry: _load);
    final showEmpty = _items.isEmpty;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          if (showEmpty)
            WalletEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No transactions found',
              message: _type == 'ALL'
                  ? 'Coin purchases, gifts, rewards and refunds will appear here with their payment status and reference.'
                  : 'No ${walletFilterLabel(_type).toLowerCase()} records yet.',
            )
          else
            for (final item in _items) ...[
              WalletTransactionTile(item: item, onTap: () => _showDetails(item)),
              const SizedBox(height: 10),
            ],
          if (!showEmpty && _hasMore)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: OutlinedButton(
                onPressed: _loadingMore ? null : _loadMore,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _loadingMore
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Load more'),
              ),
            ),
          if (!showEmpty && !_hasMore)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Center(
                child: Text(
                  'Showing all $_total transaction${_total == 1 ? '' : 's'}',
                  style: const TextStyle(color: _muted, fontSize: 11.5),
                ),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline_rounded, size: 15, color: _muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _callChargesEnabled
                      ? 'Call charges are enabled. Pending or failed purchases are shown for tracking and are never counted as credited coins.'
                      : 'Call charging is not enabled yet, so no call charges are recorded. Pending or failed purchases are shown for tracking and are never counted as credited coins.',
                  style: const TextStyle(color: _muted, fontSize: 11.5, height: 1.35),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TransactionDetailsSheet extends StatelessWidget {
  const _TransactionDetailsSheet({required this.item, required this.onRefresh});

  final Map<String, dynamic> item;
  final VoidCallback onRefresh;

  Future<void> _openCheckout(BuildContext context, String url) async {
    final opened = await openWalletCheckoutUrl(url);
    if (!context.mounted) return;
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open a browser from this build. Open the checkout link from the Buy Coins screen.'),
        ),
      );
    }
  }

  Future<void> _copyReference(BuildContext context, String reference) async {
    await Clipboard.setData(ClipboardData(text: reference));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Transaction reference copied.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = walletTransactionStatus(item);
    final credited = walletTransactionIsCredited(item);
    final amount = (item['amount'] as num?)?.toInt() ?? 0;
    final amountLabel = walletTransactionAmountLabel(item);
    final purchase = walletAsMap(item['purchase']);
    final reward = walletAsMap(item['reward']);
    final gift = walletAsMap(item['gift']);
    final provider = (purchase?['provider'] as String?) ?? (item['provider'] as String?);
    final reference = walletTransactionReference(item);
    final balanceAfter = (item['balanceAfter'] as num?)?.toInt();
    final checkoutUrl = (purchase?['checkoutUrl'] as String?)?.trim() ?? '';
    final pendingPurchase = (purchase?['status'] as String?)?.toUpperCase() == 'PENDING';
    final failureReason = (purchase?['failureReason'] as String?)?.trim() ?? '';
    final createdAt = formatWalletDateTime(item['createdAt']);

    final rows = <Widget>[];
    void addRow(String label, String value) {
      if (value.trim().isEmpty) return;
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 104,
              child: Text(label, style: const TextStyle(color: _muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
            Expanded(
              child: Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, height: 1.35)),
            ),
          ],
        ),
      ));
    }

    addRow(
      'Amount',
      credited
          ? '$amountLabel coins'
          : '$amountLabel (${formatCoins((purchase?['totalCoins'] as num?)?.toInt() ?? amount)} coins)',
    );
    if (credited && balanceAfter != null) addRow('Balance after', '${formatCoins(balanceAfter)} coins');
    addRow('Type', walletFilterLabel((item['type'] as String? ?? '').trim().toUpperCase()));
    if (provider != null && provider.trim().isNotEmpty) addRow('Provider', walletProviderLabel(provider));
    if (purchase != null) {
      final packageName = (purchase['packageName'] as String?)?.trim() ?? '';
      final priceLabel = (purchase['priceLabel'] as String?)?.trim() ?? '';
      final breakdown = '${formatCoins((purchase['coins'] as num?)?.toInt() ?? 0)}'
          '${((purchase['bonusCoins'] as num?)?.toInt() ?? 0) > 0 ? ' + ${formatCoins((purchase['bonusCoins'] as num?)?.toInt() ?? 0)} bonus' : ''}'
          ' = ${formatCoins((purchase['totalCoins'] as num?)?.toInt() ?? 0)} coins';
      addRow('Package', '$packageName\n$breakdown${priceLabel.isEmpty ? '' : ' \u2022 $priceLabel'}');
    }
    if (reward != null) {
      final period = (reward['period'] as String?)?.trim() ?? '';
      if (period.isNotEmpty) addRow('Reward period', period);
    }
    if (gift != null) {
      final giftName = (gift['name'] as String?)?.trim() ?? '';
      final category = (gift['category'] as String?)?.trim() ?? '';
      if (giftName.isNotEmpty) addRow('Gift', category.isEmpty ? giftName : '$giftName ($category)');
    }
    addRow('Reference', reference);
    addRow('Date', createdAt);
    if (failureReason.isNotEmpty) addRow('Failure reason', failureReason);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + MediaQuery.of(context).viewPadding.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(color: _border, borderRadius: BorderRadius.circular(999)),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: walletTransactionColor(item).withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(walletTransactionIcon(item), color: walletTransactionColor(item), size: 23),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        walletTransactionTitle(item),
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                      ),
                      const SizedBox(height: 6),
                      WalletStatusChip(status: status),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...rows,
            const SizedBox(height: 6),
            if (pendingPurchase && checkoutUrl.isNotEmpty) ...[
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _openCheckout(context, checkoutUrl),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Open Stripe Checkout'),
                ),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                if (reference.isNotEmpty)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _copyReference(context, reference),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                      ),
                      icon: const Icon(Icons.copy_rounded, size: 17),
                      label: const Text('Copy reference'),
                    ),
                  ),
                if (reference.isNotEmpty) const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onRefresh,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: const Text('Refresh status'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
