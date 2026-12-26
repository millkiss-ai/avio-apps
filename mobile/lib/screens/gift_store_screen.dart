import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import 'send_gift_screen.dart';
import 'received_gifts_screen.dart';
import 'gift_history_screen.dart';

const _bg = Color(0xFFF6F7FB);
const _border = Color(0xFFE6E8EF);
const _muted = Color(0xFF777C86);
const _primary = Color(0xFF6C63FF);

class GiftStoreScreen extends StatefulWidget {
  const GiftStoreScreen({
    super.key,
    this.recipientId,
    this.recipientName,
    this.recipientUsername,
  });

  /// When provided, picking a gift continues to Send Gift for this recipient.
  final String? recipientId;
  final String? recipientName;
  final String? recipientUsername;

  @override
  State<GiftStoreScreen> createState() => _GiftStoreScreenState();
}

class _GiftStoreScreenState extends State<GiftStoreScreen> {
  Future<Map<String, dynamic>>? _future;
  String _category = 'all';
  Map<String, dynamic>? _catalog;
  int? _balance;
  String? _balanceError;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _loadBalance();
  }

  Future<Map<String, dynamic>> _load() async {
    final data = await context.read<PulseApi>().getGiftCatalog();
    if (!mounted) return data;
    setState(() => _catalog = data);
    return data;
  }

  Future<void> _loadBalance() async {
    try {
      final data = await context.read<PulseApi>().getGiftBalance();
      if (!mounted) return;
      setState(() {
        _balance = (data['balance'] as num?)?.toInt();
        _balanceError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _balanceError = pulseErrorMessage(e, fallback: 'Could not load coin balance.');
      });
    }
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future;
    await _loadBalance();
  }

  List<Map<String, dynamic>> _categories() {
    final raw = _catalog?['categories'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  List<Map<String, dynamic>> _items() {
    final raw = _catalog?['items'];
    if (raw is! List) return const [];
    final items = raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    if (_category == 'all') return items;
    return items.where((g) => g['category'] == _category).toList();
  }

  IconData _categoryIcon(String id) {
    switch (id) {
      case 'flowers':
        return Icons.local_florist_rounded;
      case 'hearts':
        return Icons.favorite_rounded;
      case 'romantic':
        return Icons.volunteer_activism_rounded;
      case 'luxury':
        return Icons.diamond_rounded;
      case 'animated':
        return Icons.auto_awesome_rounded;
      case 'special':
        return Icons.celebration_rounded;
      default:
        return Icons.card_giftcard_rounded;
    }
  }

  Color _categoryColor(String id) {
    switch (id) {
      case 'flowers':
        return const Color(0xFFE85D75);
      case 'hearts':
        return const Color(0xFFFF4D6D);
      case 'romantic':
        return const Color(0xFFB24BC8);
      case 'luxury':
        return const Color(0xFFD99700);
      case 'animated':
        return const Color(0xFF2E9E9E);
      case 'special':
        return const Color(0xFF6C63FF);
      default:
        return _primary;
    }
  }

  void _openSendGift({Map<String, dynamic>? gift}) async {
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => SendGiftScreen(
          recipientId: widget.recipientId,
          recipientName: widget.recipientName,
          recipientUsername: widget.recipientUsername,
          initialGiftCode: gift?['code'] as String?,
        ),
      ),
    );
    if (!mounted) return;
    if (result != null && result['balance'] is num) {
      setState(() => _balance = (result['balance'] as num).toInt());
    } else {
      _loadBalance();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Gift store', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: 'Received gifts',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ReceivedGiftsScreen()),
            ),
            icon: const Icon(Icons.inbox_outlined),
          ),
          IconButton(
            tooltip: 'Gift history',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const GiftHistoryScreen()),
            ),
            icon: const Icon(Icons.history_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<Map<String, dynamic>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting && _catalog == null) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError && _catalog == null) {
              return ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 80),
                  const Icon(Icons.error_outline_rounded, size: 44, color: _muted),
                  const SizedBox(height: 12),
                  Text(
                    pulseErrorMessage(snapshot.error!, fallback: 'Could not load the gift store.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _muted, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: FilledButton(onPressed: _refresh, child: const Text('Try again')),
                  ),
                ],
              );
            }
            final categories = _categories();
            final items = _items();
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: [
                _balanceCard(),
                if (widget.recipientName != null || widget.recipientUsername != null) ...[
                  const SizedBox(height: 10),
                  _recipientBanner(),
                ],
                const SizedBox(height: 16),
                const Text(
                  'Categories',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 42,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: const Text('All'),
                          selected: _category == 'all',
                          onSelected: (_) => setState(() => _category = 'all'),
                          selectedColor: const Color(0xFFE7E4FF),
                          labelStyle: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: _category == 'all' ? _primary : const Color(0xFF4A4F58),
                          ),
                        ),
                      ),
                      for (final cat in categories)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            avatar: Icon(
                              _categoryIcon('${cat['id']}'),
                              size: 16,
                              color: _category == cat['id']
                                  ? _categoryColor('${cat['id']}')
                                  : _muted,
                            ),
                            label: Text('${cat['label']}'),
                            selected: _category == cat['id'],
                            onSelected: (_) => setState(() => _category = '${cat['id']}'),
                            selectedColor: const Color(0xFFE7E4FF),
                            labelStyle: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: _category == cat['id'] ? _primary : const Color(0xFF4A4F58),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _category == 'all'
                            ? 'All gifts'
                            : (categories.firstWhere(
                                (c) => c['id'] == _category,
                                orElse: () => {'label': 'Gifts'},
                              )['label'] as String? ?? 'Gifts'),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                      ),
                    ),
                    Text(
                      '${items.length} ${items.length == 1 ? 'gift' : 'gifts'}',
                      style: const TextStyle(color: _muted, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (items.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _border),
                    ),
                    child: const Text(
                      'No gifts in this category yet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _muted),
                    ),
                  )
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: items.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.86,
                    ),
                    itemBuilder: (context, index) => _GiftCard(
                      gift: items[index],
                      accent: _categoryColor('${items[index]['category']}'),
                      onTap: () => _openSendGift(gift: items[index]),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _balanceCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF6C63FF), Color(0xFF8A7CFF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(color: Color(0x226C63FF), blurRadius: 18, offset: Offset(0, 8)),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0x33FFFFFF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.toll_rounded, color: Colors.white, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your coin balance',
                  style: TextStyle(color: Color(0xE6FFFFFF), fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  _balance != null
                      ? '$_balance coins'
                      : (_balanceError != null ? 'Unavailable' : 'Loading...'),
                  style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900),
                ),
                if (_balanceError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      _balanceError!,
                      style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
          FilledButton.tonal(
            onPressed: _openSendGift,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: _primary,
            ),
            child: const Text('Send gift', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  Widget _recipientBanner() {
    final name = (widget.recipientName ?? '').trim().isNotEmpty
        ? widget.recipientName!.trim()
        : (widget.recipientUsername ?? 'recipient');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF0EEFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD8D3FF)),
      ),
      child: Row(
        children: [
          const Icon(Icons.card_giftcard_rounded, color: _primary, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Choose a gift for $name.',
              style: const TextStyle(color: Color(0xFF4B43A8), fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _GiftCard extends StatelessWidget {
  const _GiftCard({required this.gift, required this.accent, required this.onTap});

  final Map<String, dynamic> gift;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = gift['name'] as String? ?? 'Gift';
    final emoji = gift['emoji'] as String? ?? '🎁';
    final price = (gift['priceCoins'] as num?)?.toInt() ?? 0;
    final animated = gift['animated'] == true;
    final description = gift['description'] as String? ?? '';

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    alignment: Alignment.center,
                    child: Text(emoji, style: const TextStyle(fontSize: 28)),
                  ),
                  const Spacer(),
                  if (animated)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF8F7),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Animated',
                        style: TextStyle(
                          color: Color(0xFF1F8A82),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _muted, fontSize: 12, height: 1.3),
              ),
              const Spacer(),
              Row(
                children: [
                  const Icon(Icons.toll_rounded, size: 16, color: Color(0xFFD99700)),
                  const SizedBox(width: 4),
                  Text(
                    '$price coins',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                  const Spacer(),
                  Icon(Icons.arrow_forward_rounded, size: 18, color: accent),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
