import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../utils/economy_helpers.dart';
import '../widgets/diamond_transaction_tile.dart';

const _pageBg = Color(0xFFF2F7FC);
const _cardBorder = Color(0xFFE2ECF6);
const _ink = Color(0xFF142133);
const _muted = Color(0xFF777C86);
const _sky = Color(0xFF2AA4E8);

/// Full diamond ledger with filters. Amounts and balances come straight from
/// `/api/economy/diamonds/transactions`.
class DiamondTransactionsScreen extends StatefulWidget {
  const DiamondTransactionsScreen({super.key});

  @override
  State<DiamondTransactionsScreen> createState() => _DiamondTransactionsScreenState();
}

class _DiamondTransactionsScreenState extends State<DiamondTransactionsScreen> {
  static const _filters = <String, String>{
    'ALL': 'All',
    'EARNING': 'Chat & calls',
    'GIFT_EARNING': 'Gifts',
    'WITHDRAWAL': 'Withdrawals',
    'WITHDRAWAL_REFUND': 'Refunds',
    'ADJUSTMENT': 'Adjustments',
  };

  String _type = 'ALL';
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  List<Map<String, dynamic>> _items = const [];
  int _total = 0;
  bool _hasMore = false;
  Map<String, dynamic> _wallet = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool append = false}) async {
    if (append) {
      if (_loadingMore || !_hasMore) return;
      setState(() => _loadingMore = true);
    } else {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<PulseApi>().getDiamondTransactions(
            type: _type,
            take: 30,
            skip: append ? _items.length : 0,
          );
      if (!mounted) return;
      final items = mapListOf(data['items']);
      setState(() {
        _items = append ? [..._items, ...items] : items;
        _wallet = mapOf(data['wallet']);
        _total = intOf(data['total']);
        _hasMore = boolOf(data['hasMore']);
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = pulseErrorMessage(e, fallback: 'Could not load diamond transactions.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final balance = intOf(_wallet['balance']);
    final pending = intOf(_wallet['pending']);
    return Scaffold(
      backgroundColor: _pageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Diamond transactions', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: _cardBorder)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${formatDiamonds(balance)} diamonds available${pending > 0 ? ' \u2022 ${formatDiamonds(pending)} pending' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w900, color: _ink, fontSize: 14.5),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final entry in _filters.entries) ...[
                        ChoiceChip(
                          key: ValueKey('diamond-filter-${entry.key}'),
                          label: Text(entry.value),
                          selected: _type == entry.key,
                          onSelected: (_) {
                            if (_type == entry.key) return;
                            setState(() => _type = entry.key);
                            _load();
                          },
                          selectedColor: const Color(0xFFE3F3FD),
                          labelStyle: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                            color: _type == entry.key ? const Color(0xFF1577B5) : _ink,
                          ),
                          side: const BorderSide(color: _cardBorder),
                          showCheckmark: false,
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 40, color: _muted),
              const SizedBox(height: 10),
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: _ink, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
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
              decoration: BoxDecoration(
                color: const Color(0xFFFDECEA),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(_error!, style: const TextStyle(color: Color(0xFFD93025), fontWeight: FontWeight.w700, fontSize: 12.5)),
            ),
          if (_items.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _cardBorder),
              ),
              child: Column(
                children: [
                  const Icon(Icons.diamond_outlined, size: 34, color: _sky),
                  const SizedBox(height: 8),
                  const Text('No diamond transactions', style: TextStyle(fontWeight: FontWeight.w900, color: _ink)),
                  const SizedBox(height: 4),
                  Text(
                    'No ${_filters[_type]!.toLowerCase()} diamond activity has been recorded yet.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _muted, fontSize: 12.5),
                  ),
                ],
              ),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Showing ${_items.length} of $_total',
                style: const TextStyle(color: _muted, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
            for (final item in _items) ...[
              DiamondTransactionTile(item: item),
              const SizedBox(height: 10),
            ],
            if (_hasMore)
              OutlinedButton(
                key: const ValueKey('diamond-transactions-load-more'),
                onPressed: _loadingMore ? null : () => _load(append: true),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                child: _loadingMore
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Load more'),
              ),
          ],
        ],
      ),
    );
  }
}
