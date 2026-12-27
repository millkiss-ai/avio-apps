import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/gift_visuals.dart';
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
  final TextEditingController _searchController = TextEditingController();

  Future<Map<String, dynamic>>? _future;
  String _category = 'all';
  String _query = '';
  Map<String, dynamic>? _catalog;
  int? _balance;
  String? _balanceError;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _loadBalance();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

  List<Map<String, dynamic>> _allItems() {
    final raw = _catalog?['items'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  List<Map<String, dynamic>> _items() {
    return filterGiftCatalog(_allItems(), category: _category, query: _query);
  }

  String _categoryLabel(List<Map<String, dynamic>> categories) {
    if (_category == 'all') return 'All gifts';
    return categories.firstWhere(
      (c) => c['id'] == _category,
      orElse: () => {'label': 'Gifts'},
    )['label'] as String? ?? 'Gifts';
  }

  String _categoryDescription(List<Map<String, dynamic>> categories) {
    if (_category == 'all') return '';
    return categories.firstWhere(
      (c) => c['id'] == _category,
      orElse: () => {'description': ''},
    )['description'] as String? ?? '';
  }

  void _openGift(Map<String, dynamic> gift) {
    if (gift['verified'] == false) {
      showGiftVerificationSheet(context, gift);
      return;
    }
    _openSendGift(gift: gift);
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
            final categoryLabel = _categoryLabel(categories);
            final categoryDescription = _categoryDescription(categories);
            final searching = _query.trim().isNotEmpty;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: [
                _balanceCard(),
                if (widget.recipientName != null || widget.recipientUsername != null) ...[
                  const SizedBox(height: 10),
                  _recipientBanner(),
                ],
                const SizedBox(height: 12),
                _catalogInfoCard(),
                const SizedBox(height: 12),
                _searchField(),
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
                              giftCategoryIcon('${cat['id']}'),
                              size: 16,
                              color: _category == cat['id']
                                  ? giftCategoryColor('${cat['id']}')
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
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            categoryLabel,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                          ),
                          if (searching)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                'Search results for “${_query.trim()}”',
                                style: const TextStyle(color: _muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                            )
                          else if (categoryDescription.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                categoryDescription,
                                style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.3),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${items.length} ${items.length == 1 ? 'gift' : 'gifts'}',
                      style: const TextStyle(color: _muted, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (items.isEmpty)
                  _emptyState(searching: searching)
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: items.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.8,
                    ),
                    itemBuilder: (context, index) => _GiftCard(
                      gift: items[index],
                      onTap: () => _openGift(items[index]),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _searchField() {
    return TextField(
      key: const Key('gift-store-search'),
      controller: _searchController,
      textInputAction: TextInputAction.search,
      onChanged: (value) => setState(() => _query = value),
      decoration: InputDecoration(
        hintText: 'Search TikTok gifts (e.g. Lion, Rose, 500)',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _query = '');
                },
              ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _primary, width: 1.5)),
      ),
    );
  }

  Widget _emptyState({required bool searching}) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          const Icon(Icons.search_off_rounded, size: 36, color: _muted),
          const SizedBox(height: 8),
          Text(
            searching ? 'No gifts match “${_query.trim()}”.' : 'No gifts in this category yet.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted),
          ),
          if (searching) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: () {
                _searchController.clear();
                setState(() => _query = '');
              },
              child: const Text('Clear search'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _catalogInfoCard() {
    final version = _catalog?['version'] as String?;
    final checkedAt = _catalog?['checkedAt'] as String?;
    final note = _catalog?['priceSourceNote'] as String?;
    final flagged = (_catalog?['unverifiedCount'] as num?)?.toInt() ?? 0;
    final total = (_catalog?['total'] as num?)?.toInt() ?? _allItems().length;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.verified_outlined, size: 18, color: Color(0xFF1F8A82)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TikTok LIVE gift catalogue${version != null ? ' · v$version' : ''}${checkedAt != null ? ' · checked $checkedAt' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                ),
                const SizedBox(height: 3),
                Text(
                  note?.trim().isNotEmpty == true
                      ? note!
                      : 'Prices are cross-checked against public TikTok LIVE catalogues; TikTok does not publish an official price list.',
                  style: const TextStyle(color: _muted, fontSize: 11.5, height: 1.35),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _InfoPill(label: '$total gifts', color: _primary, background: const Color(0xFFF0EEFF)),
                    if (flagged > 0)
                      _InfoPill(label: '$flagged price${flagged == 1 ? '' : 's'} flagged', color: const Color(0xFFB54708), background: const Color(0xFFFFF4E5)),
                  ],
                ),
              ],
            ),
          ),
        ],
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
                      ? '${formatCoins(_balance!)} coins'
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

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.label, required this.color, required this.background});

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w800)),
    );
  }
}

class _GiftCard extends StatelessWidget {
  const _GiftCard({required this.gift, required this.onTap});

  final Map<String, dynamic> gift;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = gift['name'] as String? ?? 'Gift';
    final verified = gift['verified'] != false;
    final animated = gift['animated'] == true;
    final description = gift['description'] as String? ?? '';
    final category = '${gift['category'] ?? ''}';
    final categoryLabel = gift['categoryLabel'] as String? ?? '';
    final accent = giftCategoryColor(category);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GiftIcon(gift: gift, size: 54, accent: accent),
                  const Spacer(),
                  if (!verified)
                    const UnverifiedBadge(compact: true)
                  else if (animated)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF8F7),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Animated',
                        style: TextStyle(
                          color: Color(0xFF1F8A82),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5),
              ),
              const SizedBox(height: 2),
              Text(
                categoryLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: accent, fontSize: 10.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _muted, fontSize: 11.5, height: 1.3),
              ),
              const Spacer(),
              Row(
                children: [
                  Icon(
                    verified ? Icons.toll_rounded : Icons.report_problem_outlined,
                    size: 15,
                    color: verified ? const Color(0xFFD99700) : const Color(0xFFB54708),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      giftPriceLabel(gift),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: verified ? 12.5 : 11,
                        color: verified ? const Color(0xFF1F2430) : const Color(0xFFB54708),
                      ),
                    ),
                  ),
                  Icon(
                    verified ? Icons.arrow_forward_rounded : Icons.info_outline_rounded,
                    size: 17,
                    color: verified ? accent : const Color(0xFFB54708),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
