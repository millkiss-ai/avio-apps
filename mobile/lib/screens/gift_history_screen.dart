import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/gift_visuals.dart';
import '../widgets/person_widgets.dart';
import 'user_profile_screen.dart';

const _bg = Color(0xFFF6F7FB);
const _border = Color(0xFFE6E8EF);
const _muted = Color(0xFF777C86);
const _primary = Color(0xFF6C63FF);

class GiftHistoryScreen extends StatelessWidget {
  const GiftHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          title: const Text('Gift history', style: TextStyle(fontWeight: FontWeight.w900)),
          bottom: const TabBar(
            labelColor: _primary,
            indicatorColor: _primary,
            tabs: [
              Tab(text: 'Sent'),
              Tab(text: 'Received'),
              Tab(text: 'Transactions'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _GiftHistoryList(type: 'sent', formatDate: _formatDate),
            _GiftHistoryList(type: 'received', formatDate: _formatDate),
            _TransactionsList(formatDate: _formatDate),
          ],
        ),
      ),
    );
  }
}

String _formatDate(dynamic raw) {
  final dt = raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
  if (dt == null) return '';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final minute = dt.minute.toString().padLeft(2, '0');
  final ampm = dt.hour >= 12 ? 'PM' : 'AM';
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year} · $hour:$minute $ampm';
}

class _GiftHistoryList extends StatefulWidget {
  const _GiftHistoryList({required this.type, required this.formatDate});
  final String type;
  final String Function(dynamic) formatDate;

  @override
  State<_GiftHistoryList> createState() => _GiftHistoryListState();
}

class _GiftHistoryListState extends State<_GiftHistoryList> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = const [];
  int _total = 0;
  int? _balance;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<PulseApi>().getGiftHistory(type: widget.type, take: 50);
      final items = (data['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _items = items;
        _total = (data['total'] as num?)?.toInt() ?? items.length;
        _balance = (data['balance'] as num?)?.toInt();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = pulseErrorMessage(e, fallback: 'Could not load gift history.');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, size: 44, color: _muted),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: _muted)),
              const SizedBox(height: 14),
              FilledButton(onPressed: _load, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          _summaryCard(),
          const SizedBox(height: 14),
          if (_items.isEmpty)
            _empty()
          else
            for (final item in _items) ...[
              _tile(item),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }

  Widget _summaryCard() {
    final label = widget.type == 'sent' ? 'Sent gifts' : 'Received gifts';
    final icon = widget.type == 'sent' ? Icons.north_east_rounded : Icons.south_west_rounded;
    final color = widget.type == 'sent' ? const Color(0xFFE85D75) : const Color(0xFF2E9E9E);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _border)),
      child: Row(
        children: [
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$label ($_total)', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                const SizedBox(height: 2),
                Text(
                  _balance == null ? 'Your gift activity.' : 'Current balance: ${formatCoins(_balance!)} coins',
                  style: const TextStyle(color: _muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty() {
    final sent = widget.type == 'sent';
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _border)),
      child: Column(
        children: [
          Icon(sent ? Icons.card_giftcard_outlined : Icons.redeem_outlined, size: 44, color: _muted),
          const SizedBox(height: 10),
          Text(sent ? 'No gifts sent yet' : 'No gifts received yet', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 6),
          Text(
            sent
                ? 'Gifts you send will appear here with the recipient and price.'
                : 'Gifts you receive will appear here with the sender and date.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _tile(Map<String, dynamic> item) {
    final gift = item['gift'] is Map ? Map<String, dynamic>.from(item['gift'] as Map) : const <String, dynamic>{};
    final isSent = widget.type == 'sent' || item['direction'] == 'sent';
    final person = (isSent ? item['recipient'] : item['sender']) is Map
        ? Map<String, dynamic>.from((isSent ? item['recipient'] : item['sender']) as Map)
        : null;
    final name = person == null
        ? (isSent ? 'Recipient' : 'Someone')
        : ((person['displayName'] as String?) ?? (person['username'] as String?) ?? 'User');
    final username = person?['username'] as String?;
    final avatarUrl = person?['avatarUrl'] as String?;
    final price = (gift['priceCoins'] as num?)?.toInt() ?? 0;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _border)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: username == null
                ? null
                : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => UserProfileScreen(username: username))),
            child: PersonAvatar(avatarUrl: avatarUrl, radius: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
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
                          Text(
                            isSent ? 'To $name' : 'From $name',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                          ),
                          if (username != null)
                            Text('@$username', style: const TextStyle(color: _muted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    GiftIcon(gift: gift, size: 40),
                  ],
                ),
                const SizedBox(height: 6),
                Text('${gift['name'] ?? 'Gift'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(widget.formatDate(item['createdAt']), style: const TextStyle(color: _muted, fontSize: 12.5)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const SizedBox(height: 2),
              Text(
                isSent ? '-${formatCoins(price)}' : '+${formatCoins(price)}',
                style: TextStyle(
                  color: isSent ? const Color(0xFFD93025) : const Color(0xFF1F8A5B),
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 2),
              const Text('coins', style: TextStyle(color: _muted, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}

class _TransactionsList extends StatefulWidget {
  const _TransactionsList({required this.formatDate});
  final String Function(dynamic) formatDate;

  @override
  State<_TransactionsList> createState() => _TransactionsListState();
}

class _TransactionsListState extends State<_TransactionsList> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = const [];
  int? _balance;
  String _type = 'ALL';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<PulseApi>().getWalletTransactions(type: _type, take: 50);
      final items = (data['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _items = items;
        _balance = (data['balance'] as num?)?.toInt();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = pulseErrorMessage(e, fallback: 'Could not load transactions.');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: _border)),
                  child: Row(
                    children: [
                      const Icon(Icons.toll_rounded, color: Color(0xFFD99700), size: 20),
                      const SizedBox(width: 8),
                      const Text('Balance', style: TextStyle(fontWeight: FontWeight.w700)),
                      const Spacer(),
                      Text(_balance == null ? '—' : '${formatCoins(_balance!)} coins', style: const TextStyle(fontWeight: FontWeight.w900)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final entry in const [
                  ('ALL', 'All'),
                  ('GIFT_SENT', 'Sent'),
                  ('GIFT_RECEIVED', 'Received'),
                  ('COIN_PURCHASE', 'Purchases'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(entry.$2),
                      selected: _type == entry.$1,
                      onSelected: (_) {
                        setState(() => _type = entry.$1);
                        _load();
                      },
                      selectedColor: const Color(0xFFE7E4FF),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: _muted)),
                            const SizedBox(height: 10),
                            TextButton(onPressed: _load, child: const Text('Try again')),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: _items.isEmpty
                          ? ListView(
                              children: const [
                                SizedBox(height: 80),
                                Icon(Icons.receipt_long_outlined, size: 44, color: _muted),
                                SizedBox(height: 10),
                                Center(child: Text('No transaction records yet.', style: TextStyle(color: _muted))),
                              ],
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                              itemCount: _items.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (context, index) => _txTile(_items[index]),
                            ),
                    ),
        ),
      ],
    );
  }

  Widget _txTile(Map<String, dynamic> item) {
    final type = item['type'] as String? ?? '';
    final amount = (item['amount'] as num?)?.toInt() ?? 0;
    final isCredit = amount >= 0;
    final gift = item['gift'] is Map ? Map<String, dynamic>.from(item['gift'] as Map) : null;
    final counterparty = item['counterparty'] is Map ? Map<String, dynamic>.from(item['counterparty'] as Map) : null;
    final name = counterparty == null
        ? null
        : ((counterparty['displayName'] as String?) ?? (counterparty['username'] as String?) ?? 'User');

    String title;
    IconData icon;
    Color color;
    switch (type) {
      case 'GIFT_SENT':
        title = name == null ? 'Gift sent' : 'Gift sent to $name';
        icon = Icons.card_giftcard_rounded;
        color = const Color(0xFFE85D75);
        break;
      case 'GIFT_RECEIVED':
        title = name == null ? 'Gift received' : 'Gift received from $name';
        icon = Icons.redeem_rounded;
        color = const Color(0xFF2E9E9E);
        break;
      case 'COIN_PURCHASE':
        title = 'Coin purchase';
        icon = Icons.toll_rounded;
        color = const Color(0xFFD99700);
        break;
      default:
        title = type.replaceAll('_', ' ').toLowerCase();
        if (title.isNotEmpty) title = title[0].toUpperCase() + title.substring(1);
        icon = Icons.receipt_long_outlined;
        color = _primary;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _border)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                if (gift != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      children: [
                        GiftIcon(gift: gift, size: 20),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '${gift['name'] ?? 'Gift'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: _muted, fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                Text(widget.formatDate(item['createdAt']), style: const TextStyle(color: _muted, fontSize: 12)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${isCredit ? '+' : ''}${formatCoins(amount)}',
                style: TextStyle(
                  color: isCredit ? const Color(0xFF1F8A5B) : const Color(0xFFD93025),
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 2),
              Text('Bal. ${(item['balanceAfter'] as num?)?.toInt() ?? 0}', style: const TextStyle(color: _muted, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}
