import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/pulse_api.dart';
import '../../utils/economy_helpers.dart';
import 'admin_dashboard_screen.dart';

const _coinTypes = [
  'ALL',
  'COIN_PURCHASE',
  'GIFT_SENT',
  'GIFT_RECEIVED',
  'CALL_CHARGE',
  'CHAT_CHARGE',
  'REWARD',
  'REFUND',
  'WITHDRAWAL',
  'SUBSCRIPTION',
  'ADJUSTMENT',
];
const _diamondTypes = ['ALL', 'EARNING', 'GIFT_EARNING', 'WITHDRAWAL', 'WITHDRAWAL_REFUND', 'ADJUSTMENT'];
const _purchaseStatuses = ['ALL', 'PAID', 'PENDING', 'FAILED', 'CANCELLED', 'REFUNDED'];

String adminTransactionTypeLabel(String? raw) {
  final value = (raw ?? '').trim().toUpperCase();
  switch (value) {
    case 'COIN_PURCHASE':
      return 'Coin purchase';
    case 'GIFT_SENT':
      return 'Gift sent';
    case 'GIFT_RECEIVED':
      return 'Gift received';
    case 'CALL_CHARGE':
      return 'Call charge';
    case 'CHAT_CHARGE':
      return 'Chat charge';
    case 'REWARD':
      return 'Coin reward';
    case 'REFUND':
      return 'Refund';
    case 'WITHDRAWAL':
      return 'Withdrawal';
    case 'SUBSCRIPTION':
      return 'Subscription';
    case 'ADJUSTMENT':
      return 'Admin adjustment';
    case 'EARNING':
      return 'Chat/call earning';
    case 'GIFT_EARNING':
      return 'Gift earning';
    case 'WITHDRAWAL_REFUND':
      return 'Withdrawal refund';
    default:
      if (value.isEmpty) return 'Transaction';
      final lower = value.replaceAll('_', ' ').toLowerCase();
      return lower[0].toUpperCase() + lower.substring(1);
  }
}

String _providerLabel(String? raw) {
  switch ((raw ?? '').trim().toUpperCase()) {
    case 'GOOGLE_PLAY':
      return 'Google Play';
    case 'APP_STORE':
      return 'App Store';
    case 'WEB_GATEWAY':
      return 'Web checkout (Stripe)';
    default:
      return raw ?? '';
  }
}

/// Admin: global coin ledger, diamond ledger and coin purchase history.
class AdminTransactionsTab extends StatefulWidget {
  const AdminTransactionsTab({super.key});

  @override
  State<AdminTransactionsTab> createState() => _AdminTransactionsTabState();
}

class _AdminTransactionsTabState extends State<AdminTransactionsTab> {
  final _search = TextEditingController();
  String _currency = 'COINS';
  String _type = 'ALL';
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  List<Map<String, dynamic>> _items = const [];
  List<String> _types = _coinTypes;
  int _total = 0;
  bool _hasMore = false;
  int _skip = 0;
  static const _pageSize = 30;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<String> _defaultTypes() {
    if (_currency == 'DIAMONDS') return _diamondTypes;
    if (_currency == 'PURCHASES') return _purchaseStatuses;
    return _coinTypes;
  }

  Future<void> _load({bool append = false}) async {
    final currency = _currency;
    final type = _type;
    final q = _search.text.trim();
    setState(() {
      if (append) {
        _loadingMore = true;
      } else {
        _loading = true;
        _skip = 0;
      }
      _error = null;
    });
    try {
      final api = context.read<PulseApi>();
      final Map<String, dynamic> data;
      if (currency == 'PURCHASES') {
        data = await api.adminListPurchases(status: type, take: _pageSize, skip: append ? _skip : 0);
      } else {
        data = await api.adminListTransactions(
          currency: currency,
          type: type,
          q: q,
          take: _pageSize,
          skip: append ? _skip : 0,
        );
      }
      if (!mounted || currency != _currency || type != _type) return;
      final items = mapListOf(data['items']);
      final rawTypes = (data['types'] as List? ?? const []).whereType<String>().toList();
      final total = intOf(data['total'], fallback: items.length);
      setState(() {
        _items = append ? [..._items, ...items] : items;
        _total = total;
        _hasMore = data['hasMore'] == true;
        _skip = _items.length;
        if (rawTypes.isNotEmpty) _types = rawTypes;
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || currency != _currency || type != _type) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = pulseErrorMessage(e, fallback: 'Could not load transactions.');
      });
    }
  }

  void _switchCurrency(String currency) {
    if (_currency == currency) return;
    setState(() {
      _currency = currency;
      _type = 'ALL';
      _types = _defaultTypes();
      _items = const [];
      _skip = 0;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final entry in const {
                    'COINS': 'Coins ledger',
                    'DIAMONDS': 'Diamonds ledger',
                    'PURCHASES': 'Coin purchases',
                  }.entries)
                    ChoiceChip(
                      key: ValueKey('admin-tx-currency-${entry.key}'),
                      label: Text(entry.value),
                      selected: _currency == entry.key,
                      onSelected: (_) => _switchCurrency(entry.key),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _currency == 'PURCHASES'
                        ? DropdownButtonFormField<String>(
                            key: const ValueKey('admin-tx-type'),
                            initialValue: _type,
                            decoration: const InputDecoration(
                              labelText: 'Payment status',
                              border: OutlineInputBorder(),
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            ),
                            items: [
                              for (final t in _types) DropdownMenuItem(value: t, child: Text(t == 'ALL' ? 'All statuses' : t)),
                            ],
                            onChanged: (value) {
                              if (value == null) return;
                              setState(() => _type = value);
                              _load();
                            },
                          )
                        : DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(color: adminCardBorder),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  key: const ValueKey('admin-tx-type'),
                                  value: _types.contains(_type) ? _type : 'ALL',
                                  isExpanded: true,
                                  items: [
                                    for (final t in _types)
                                      DropdownMenuItem(
                                        value: t,
                                        child: Text(
                                          t == 'ALL' ? 'All types' : adminTransactionTypeLabel(t),
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ),
                                  ],
                                  onChanged: (value) {
                                    if (value == null) return;
                                    setState(() => _type = value);
                                    _load();
                                  },
                                ),
                              ),
                            ),
                          ),
                  ),
                  if (_currency != 'PURCHASES') ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('admin-tx-search'),
                        controller: _search,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _load(),
                        decoration: const InputDecoration(
                          hintText: 'Search user',
                          prefixIcon: Icon(Icons.search_rounded, size: 18),
                          border: OutlineInputBorder(),
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                        ),
                      ),
                    ),
                  ],
                  IconButton(
                    key: const ValueKey('admin-tx-refresh'),
                    tooltip: 'Apply / refresh',
                    onPressed: _loading ? null : () => _load(),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(child: _buildBody()),
      ],
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          if (_error != null)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: const Color(0xFFFDECEA), borderRadius: BorderRadius.circular(14)),
              child: Text(_error!, style: const TextStyle(color: Color(0xFFD93025), fontWeight: FontWeight.w700, fontSize: 12.5)),
            ),
          if (_items.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: adminCardBorder),
              ),
              child: const Text(
                'No transactions found for this filter.',
                textAlign: TextAlign.center,
                style: TextStyle(color: adminMuted, fontWeight: FontWeight.w700),
              ),
            )
          else ...[
            Text(
              'Showing ${_items.length} of $_total ${_currency == 'PURCHASES' ? 'purchase' : 'ledger entr'}${_total == 1 ? (_currency == 'PURCHASES' ? '' : 'y') : (_currency == 'PURCHASES' ? 's' : 'ies')}',
              style: const TextStyle(color: adminMuted, fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (final item in _items) ...[
              _currency == 'PURCHASES' ? _PurchaseRow(item: item) : _LedgerRow(item: item),
              const SizedBox(height: 8),
            ],
            if (_hasMore)
              Center(
                child: OutlinedButton(
                  key: const ValueKey('admin-tx-load-more'),
                  onPressed: _loadingMore ? null : () => _load(append: true),
                  child: Text(_loadingMore ? 'Loading…' : 'Load more'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final credit = (item['direction'] ?? '') == 'credit';
    final amount = intOf(item['amount']).abs();
    final currency = stringOrNull(item['currency']) ?? 'COINS';
    final unit = currency == 'DIAMONDS' ? 'diamonds' : 'coins';
    final user = mapOf(item['user']);
    final description = stringOrNull(item['description']);
    final actor = mapOf(item['actor']);
    final actorName = stringOrNull(actor['username']);
    final color = credit ? const Color(0xFF1F8A5B) : const Color(0xFFD93025);
    return Container(
      key: ValueKey('admin-tx-row-${item['id']}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: adminCardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.1), shape: BoxShape.circle),
            child: Icon(
              currency == 'DIAMONDS' ? Icons.diamond_rounded : Icons.toll_rounded,
              size: 17,
              color: currency == 'DIAMONDS' ? const Color(0xFFD99700) : color,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${adminTransactionTypeLabel(stringOrNull(item['type']))} \u2022 @${stringOrNull(user['username']) ?? 'user'}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: adminInk),
                ),
                if (description != null && description.isNotEmpty)
                  Text(description, style: const TextStyle(color: adminInk, fontSize: 11.5)),
                if (actorName != null)
                  Text('Recorded by @$actorName', style: const TextStyle(color: adminMuted, fontSize: 11)),
                Text(
                  '${formatEconomyDate(item['createdAt'])} \u2022 ref ${stringOrNull(item['reference']) ?? '-'}',
                  style: const TextStyle(color: adminMuted, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${credit ? '+' : '-'}${formatDiamonds(amount)} $unit',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: color),
              ),
              Text(
                'bal ${formatDiamonds(intOf(item['balanceAfter']))}',
                style: const TextStyle(color: adminMuted, fontSize: 10.5),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PurchaseRow extends StatelessWidget {
  const _PurchaseRow({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final status = stringOrNull(item['status']) ?? 'PENDING';
    final statusColor = switch (status) {
      'PAID' => const Color(0xFF1F8A5B),
      'PENDING' => const Color(0xFFB26A00),
      'REFUNDED' => const Color(0xFF2AA4E8),
      _ => const Color(0xFFD93025),
    };
    final user = mapOf(item['user']);
    return Container(
      key: ValueKey('admin-tx-purchase-${item['id']}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: adminCardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: const Color(0xFFFFF8D6), shape: BoxShape.circle),
            child: const Icon(Icons.shopping_bag_rounded, size: 17, color: Color(0xFF6B4A00)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${stringOrNull(item['packageName']) ?? 'Coin package'} \u2022 @${stringOrNull(user['username']) ?? 'user'}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: adminInk),
                ),
                Text(
                  '${_providerLabel(stringOrNull(item['provider']))} \u2022 ref ${stringOrNull(item['reference']) ?? '-'}',
                  style: const TextStyle(color: adminMuted, fontSize: 11),
                ),
                Text(
                  formatEconomyDate(item['paidAt'] ?? item['createdAt']),
                  style: const TextStyle(color: adminMuted, fontSize: 11),
                ),
                if (stringOrNull(item['failureReason']) != null)
                  Text(
                    stringOrNull(item['failureReason'])!,
                    style: const TextStyle(color: Color(0xFFD93025), fontSize: 11),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                stringOrNull(item['priceLabel']) ?? formatUsdCents(intOf(item['priceCents'])),
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: adminInk),
              ),
              Text(
                '${formatDiamonds(intOf(item['totalCoins']))} coins',
                style: const TextStyle(color: adminMuted, fontSize: 10.5),
              ),
              const SizedBox(height: 3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.11), borderRadius: BorderRadius.circular(999)),
                child: Text(status, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: statusColor)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
