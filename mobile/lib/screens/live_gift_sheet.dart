import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/gift_visuals.dart';

const Color _muted = Color(0xFF777C86);
const Color _border = Color(0xFFE2ECF6);
const Color _primary = Color(0xFF2AA4E8);
const Color _pink = Color(0xFFFF2D6F);

/// Bottom sheet used inside a LIVE room to pick and send a TikTok gift to the
/// host. Resolves with the successful send payload (`{send, balance, ...}`) or
/// `null` when dismissed.
Future<Map<String, dynamic>?> showLiveGiftSheet(
  BuildContext context, {
  required String roomId,
  required String hostId,
  required String hostName,
}) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: FractionallySizedBox(
        heightFactor: 0.84,
        child: _LiveGiftSheet(roomId: roomId, hostId: hostId, hostName: hostName),
      ),
    ),
  );
}

class _LiveGiftSheet extends StatefulWidget {
  const _LiveGiftSheet({required this.roomId, required this.hostId, required this.hostName});

  final String roomId;
  final String hostId;
  final String hostName;

  @override
  State<_LiveGiftSheet> createState() => _LiveGiftSheetState();
}

class _LiveGiftSheetState extends State<_LiveGiftSheet> {
  final TextEditingController _searchController = TextEditingController();
  bool _loading = true;
  String? _loadError;
  List<Map<String, dynamic>> _categories = const [];
  List<Map<String, dynamic>> _items = const [];
  int? _balance;
  String _category = 'all';
  String _query = '';
  String? _sendingCode;
  String? _sendError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final api = context.read<PulseApi>();
      final results = await Future.wait([api.getGiftCatalog(), api.getGiftBalance()]);
      final catalog = Map<String, dynamic>.from(results[0]);
      final balance = Map<String, dynamic>.from(results[1]);
      if (!mounted) return;
      setState(() {
        _categories = (catalog['categories'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _items = (catalog['items'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _balance = (balance['balance'] as num?)?.toInt();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = pulseErrorMessage(e, fallback: 'Could not load the gift catalogue.');
        _loading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _visibleItems =>
      filterGiftCatalog(_items, category: _category, query: _query);

  Future<void> _send(Map<String, dynamic> gift) async {
    if (_sendingCode != null) return;
    final code = '${gift['code'] ?? ''}';
    final name = '${gift['name'] ?? 'Gift'}';
    final price = (gift['priceCoins'] as num?)?.toInt() ?? 0;
    if (gift['verified'] == false || price <= 0) {
      showGiftVerificationSheet(context, gift);
      return;
    }
    if (widget.hostId.isEmpty) {
      setState(() => _sendError = 'This live room is missing its host details. Refresh and try again.');
      return;
    }
    if (_balance != null && _balance! < price) {
      setState(() => _sendError = 'Not enough coins for $name (${formatCoins(price)} coins). Choose a smaller gift.');
      return;
    }
    final after = _balance == null ? null : _balance! - price;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send this gift?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GiftIcon(gift: gift, size: 54),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                      const SizedBox(height: 2),
                      Text(
                        '${gift['categoryLabel'] ?? 'Gift'} · ${formatCoins(price)} ${price == 1 ? 'coin' : 'coins'}',
                        style: const TextStyle(color: _muted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Send $name to ${widget.hostName} for ${formatCoins(price)} ${price == 1 ? 'coin' : 'coins'}? '
              'Everyone in the LIVE will see the animated gift.'
              '${after != null ? '\n\nBalance after: ${formatCoins(after)} coins.' : ''}',
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _pink, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send gift'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _sendingCode = code;
      _sendError = null;
    });
    try {
      final result = await context.read<PulseApi>().sendGift(
            recipientId: widget.hostId,
            giftCode: code,
            liveRoomId: widget.roomId,
          );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sendingCode = null;
        _sendError = pulseErrorMessage(e, fallback: 'Could not send the gift. No coins were deducted.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _visibleItems;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 8, 6),
            child: Column(
              children: [
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD6D9E0),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [_pink, Color(0xFFFF7A45)]),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.card_giftcard_rounded, color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Send a gift to ${widget.hostName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5),
                          ),
                          const SizedBox(height: 1),
                          const Text(
                            'Real TikTok gifts · icons and coin prices from the catalogue',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: _muted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF6DF),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0xFFF2DEA6)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.toll_rounded, size: 14, color: Color(0xFFD99700)),
                          const SizedBox(width: 4),
                          Text(
                            _balance == null ? '—' : '${formatCoins(_balance!)} coins',
                            style: const TextStyle(
                              color: Color(0xFF8A5A00),
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: _sendingCode == null ? () => Navigator.of(context).pop() : null,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              key: const Key('live-gift-search'),
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: 'Search gifts (e.g. Lion, Rose, 500)',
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
                fillColor: const Color(0xFFF2F7FC),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _primary, width: 1.5),
                ),
              ),
            ),
          ),
          if (_categories.isNotEmpty)
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text('All'),
                      selected: _category == 'all',
                      onSelected: (_) => setState(() => _category = 'all'),
                      selectedColor: const Color(0xFFE7E4FF),
                    ),
                  ),
                  for (final cat in _categories)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: Icon(
                          giftCategoryIcon('${cat['id']}'),
                          size: 16,
                          color: _category == cat['id'] ? giftCategoryColor('${cat['id']}') : _muted,
                        ),
                        label: Text('${cat['label']}'),
                        selected: _category == cat['id'],
                        onSelected: (_) => setState(() => _category = '${cat['id']}'),
                        selectedColor: const Color(0xFFE7E4FF),
                      ),
                    ),
                ],
              ),
            ),
          if (_sendError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFDEBEC),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 17, color: Color(0xFFB42318)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _sendError!,
                        style: const TextStyle(color: Color(0xFFB42318), fontSize: 12.5, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Row(
              children: [
                Text(
                  _loading || _loadError != null
                      ? 'TikTok LIVE gifts'
                      : '${items.length} ${items.length == 1 ? 'gift' : 'gifts'} · cheapest first',
                  style: const TextStyle(color: _muted, fontSize: 12, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                if (_sendingCode != null)
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 2, color: _pink),
                      ),
                      SizedBox(width: 6),
                      Text('Sending…', style: TextStyle(color: _muted, fontSize: 12, fontWeight: FontWeight.w700)),
                    ],
                  ),
              ],
            ),
          ),
          Expanded(child: _body(items)),
        ],
      ),
    );
  }

  Widget _body(List<Map<String, dynamic>> items) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, size: 40, color: _muted),
              const SizedBox(height: 10),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted, height: 1.4),
              ),
              const SizedBox(height: 14),
              FilledButton(onPressed: _load, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.search_off_rounded, size: 40, color: _muted),
              const SizedBox(height: 8),
              Text(
                _query.trim().isNotEmpty
                    ? 'No gifts match “${_query.trim()}”.'
                    : 'No gifts in this category yet.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted),
              ),
              if (_query.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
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
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.76,
      ),
      itemBuilder: (context, index) {
        final gift = items[index];
        final code = '${gift['code'] ?? ''}';
        final verified = gift['verified'] != false;
        final price = (gift['priceCoins'] as num?)?.toInt();
        final tooExpensive = verified && price != null && _balance != null && price > _balance!;
        final sending = _sendingCode == code;
        final busy = _sendingCode != null;
        return Opacity(
          opacity: verified ? (busy && !sending ? 0.55 : 1) : 0.72,
          child: Material(
            color: const Color(0xFFFBFBFE),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: busy
                  ? null
                  : () {
                      if (!verified) {
                        showGiftVerificationSheet(context, gift);
                      } else {
                        _send(gift);
                      }
                    },
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: sending ? _pink : _border, width: sending ? 1.6 : 1),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (sending)
                      const SizedBox(
                        width: 40,
                        height: 40,
                        child: Padding(
                          padding: EdgeInsets.all(9),
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: _pink),
                        ),
                      )
                    else
                      GiftIcon(gift: gift, size: 46),
                    const SizedBox(height: 7),
                    Text(
                      '${gift['name'] ?? 'Gift'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5),
                    ),
                    const SizedBox(height: 3),
                    if (verified)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.toll_rounded,
                            size: 12,
                            color: tooExpensive ? const Color(0xFFD93025) : const Color(0xFFD99700),
                          ),
                          const SizedBox(width: 2),
                          Flexible(
                            child: Text(
                              price == null ? '—' : formatCoins(price),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: tooExpensive ? const Color(0xFFD93025) : const Color(0xFF4A4F58),
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      const Text(
                        'Unverified',
                        maxLines: 1,
                        style: TextStyle(fontSize: 9.5, color: Color(0xFFB54708), fontWeight: FontWeight.w800),
                      ),
                    if (verified && gift['animated'] == true)
                      const Padding(
                        padding: EdgeInsets.only(top: 3),
                        child: Text(
                          'Animated',
                          style: TextStyle(fontSize: 9, color: Color(0xFF1F8A82), fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
