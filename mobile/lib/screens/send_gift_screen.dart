import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/gift_visuals.dart';
import '../widgets/person_widgets.dart';

const _bg = Color(0xFFF2F7FC);
const _border = Color(0xFFE2ECF6);
const _muted = Color(0xFF777C86);
const _primary = Color(0xFF2AA4E8);

class SendGiftScreen extends StatefulWidget {
  const SendGiftScreen({
    super.key,
    this.recipientId,
    this.recipientName,
    this.recipientUsername,
    this.recipientAvatarUrl,
    this.initialGiftCode,
  });

  final String? recipientId;
  final String? recipientName;
  final String? recipientUsername;
  final String? recipientAvatarUrl;
  final String? initialGiftCode;

  @override
  State<SendGiftScreen> createState() => _SendGiftScreenState();
}

class _SendGiftScreenState extends State<SendGiftScreen> {
  bool _loading = true;
  String? _loadError;
  List<Map<String, dynamic>> _categories = const [];
  List<Map<String, dynamic>> _items = const [];
  int? _balance;
  String _category = 'all';
  String _query = '';
  String? _selectedGiftCode;
  Map<String, dynamic>? _recipient;
  bool _sending = false;
  String? _sendError;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedGiftCode = widget.initialGiftCode;
    if (widget.recipientId != null) {
      _recipient = {
        'id': widget.recipientId,
        'displayName': widget.recipientName ?? widget.recipientUsername ?? 'User',
        'username': widget.recipientUsername,
        'avatarUrl': widget.recipientAvatarUrl,
      };
    }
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
      final results = await Future.wait([
        api.getGiftCatalog(),
        api.getGiftBalance(),
      ]);
      final catalog = Map<String, dynamic>.from(results[0]);
      final balance = Map<String, dynamic>.from(results[1]);
      final categories = (catalog['categories'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final items = (catalog['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _items = items;
        _balance = (balance['balance'] as num?)?.toInt();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = pulseErrorMessage(e, fallback: 'Could not load gifts.');
        _loading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _visibleItems {
    return filterGiftCatalog(_items, category: _category, query: _query);
  }

  Map<String, dynamic>? get _selectedGift {
    if (_selectedGiftCode == null) return null;
    for (final g in _items) {
      if (g['code'] == _selectedGiftCode) return g;
    }
    return null;
  }

  int get _price => (_selectedGift?['priceCoins'] as num?)?.toInt() ?? 0;

  bool get _selectedVerified => _selectedGift != null && _selectedGift!['verified'] != false;

  bool get _canAfford =>
      _balance != null && _selectedGift != null && _selectedVerified && _balance! >= _price;

  bool get _canSend =>
      !_sending && _recipient != null && _selectedGift != null && _selectedVerified && _canAfford;

  Future<void> _pickRecipient() async {
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => const _RecipientPickerSheet(),
    );
    if (picked != null && mounted) {
      setState(() {
        _recipient = picked;
        _sendError = null;
      });
    }
  }

  Future<void> _confirmAndSend() async {
    final gift = _selectedGift;
    final recipient = _recipient;
    if (gift == null || recipient == null) return;
    if (gift['verified'] == false) {
      setState(() => _sendError = 'This gift is flagged: its TikTok coin price is not verified, so sending is disabled.');
      return;
    }
    if (_balance != null && _balance! < _price) {
      setState(() => _sendError = 'You do not have enough coins for this gift.');
      return;
    }

    final name = (recipient['displayName'] as String?) ?? (recipient['username'] as String?) ?? 'this person';
    final verified = gift['verified'] != false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm gift'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GiftIcon(gift: gift, size: 52),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${gift['name'] ?? 'Gift'}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                      const SizedBox(height: 2),
                      Text('${gift['categoryLabel'] ?? 'Gift'} · ${giftPriceLabel(gift)}', style: const TextStyle(color: _muted, fontSize: 12.5)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              verified
                  ? 'Send ${gift['name']} to $name for ${formatCoins(_price)} ${_price == 1 ? 'coin' : 'coins'}?\n\n'
                      'This will be deducted from your coin balance.'
                  : 'This gift is flagged as unverified and cannot be sent.',
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: verified ? () => Navigator.pop(ctx, true) : null,
            child: const Text('Send gift'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _sending = true;
      _sendError = null;
    });
    try {
      final result = await context.read<PulseApi>().sendGift(
            recipientId: recipient['id'] as String,
            giftCode: gift['code'] as String,
          );
      if (!mounted) return;
      final newBalance = (result['balance'] as num?)?.toInt();
      setState(() {
        _balance = newBalance ?? _balance;
        _sending = false;
      });
      final message = result['message'] as String? ?? 'Gift sent.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      Navigator.of(context).pop({'sent': true, 'balance': newBalance, 'send': result['send']});
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _sendError = pulseErrorMessage(e, fallback: 'Could not send gift.');
      });
      // refresh balance in case server state changed
      _refreshBalanceOnly();
    }
  }

  Future<void> _refreshBalanceOnly() async {
    try {
      final data = await context.read<PulseApi>().getGiftBalance();
      if (!mounted) return;
      setState(() => _balance = (data['balance'] as num?)?.toInt());
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Send gift', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? _errorView()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
                    children: [
                      _balanceRow(),
                      const SizedBox(height: 14),
                      _sectionTitle('Recipient'),
                      const SizedBox(height: 8),
                      _recipientCard(),
                      const SizedBox(height: 18),
                      _sectionTitle('Choose a gift'),
                      const SizedBox(height: 10),
                      _searchField(),
                      const SizedBox(height: 10),
                      _categoryChips(),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '${_visibleItems.length} ${_visibleItems.length == 1 ? 'gift' : 'gifts'} · cheapest first',
                          style: const TextStyle(color: _muted, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                      _giftGrid(),
                      const SizedBox(height: 18),
                      _summaryCard(),
                      if (_sendError != null) ...[
                        const SizedBox(height: 12),
                        _errorBanner(_sendError!),
                      ],
                    ],
                  ),
                ),
      bottomNavigationBar: _loading || _loadError != null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: FilledButton.icon(
                onPressed: _canSend ? _confirmAndSend : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: _primary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                icon: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.card_giftcard_rounded),
                label: Text(_sending ? 'Sending...' : 'Confirm and send'),
              ),
            ),
    );
  }

  Widget _errorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 44, color: _muted),
            const SizedBox(height: 12),
            Text(_loadError!, textAlign: TextAlign.center, style: const TextStyle(color: _muted)),
            const SizedBox(height: 14),
            FilledButton(onPressed: _load, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }

  Widget _balanceRow() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          const Icon(Icons.toll_rounded, color: Color(0xFFD99700)),
          const SizedBox(width: 8),
          const Text('Your balance', style: TextStyle(fontWeight: FontWeight.w700)),
          const Spacer(),
          Text(
            _balance == null ? '—' : '${formatCoins(_balance!)} coins',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900));
  }

  Widget _recipientCard() {
    final r = _recipient;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          if (r != null)
            PersonAvatar(avatarUrl: r['avatarUrl'] as String?, radius: 24)
          else
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFFE9F6FE),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.person_add_alt_1_rounded, color: _primary),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: r == null
                ? const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('No recipient selected', style: TextStyle(fontWeight: FontWeight.w800)),
                      SizedBox(height: 2),
                      Text('Choose who should receive this gift.', style: TextStyle(color: _muted, fontSize: 12.5)),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (r['displayName'] as String?) ?? (r['username'] as String?) ?? 'User',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                      if (r['username'] != null)
                        Text('@${r['username']}', style: const TextStyle(color: _muted, fontSize: 12.5)),
                    ],
                  ),
          ),
          TextButton(
            onPressed: _sending ? null : _pickRecipient,
            child: Text(r == null ? 'Select' : 'Change'),
          ),
        ],
      ),
    );
  }

  Widget _searchField() {
    return TextField(
      key: const Key('send-gift-search'),
      controller: _searchController,
      textInputAction: TextInputAction.search,
      onChanged: (value) => setState(() => _query = value),
      decoration: InputDecoration(
        hintText: 'Search gifts (e.g. Lion, Heart, 500)',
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
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _primary, width: 1.5)),
      ),
    );
  }

  Widget _categoryChips() {
    return SizedBox(
      height: 40,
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
    );
  }

  Widget _giftGrid() {
    final items = _visibleItems;
    if (items.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _border)),
        child: Column(
          children: [
            const Icon(Icons.search_off_rounded, color: _muted, size: 32),
            const SizedBox(height: 6),
            Text(
              _query.trim().isNotEmpty
                  ? 'No gifts match “${_query.trim()}”.'
                  : 'No gifts in this category.',
              style: const TextStyle(color: _muted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.74,
      ),
      itemBuilder: (context, index) {
        final gift = items[index];
        final code = gift['code'] as String?;
        final selected = code == _selectedGiftCode;
        final price = (gift['priceCoins'] as num?)?.toInt();
        final verified = gift['verified'] != false;
        final tooExpensive = verified && price != null && _balance != null && price > _balance!;
        return Opacity(
          opacity: verified ? 1 : 0.72,
          child: Material(
            color: selected ? const Color(0xFFE9F6FE) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                if (!verified) {
                  showGiftVerificationSheet(context, gift);
                  return;
                }
                setState(() {
                  _selectedGiftCode = code;
                  _sendError = null;
                });
              },
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: selected ? _primary : _border, width: selected ? 1.6 : 1),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GiftIcon(gift: gift, size: 40),
                    const SizedBox(height: 6),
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
                        child: Text('Animated', style: TextStyle(fontSize: 9, color: Color(0xFF1F8A82), fontWeight: FontWeight.w700)),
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

  Widget _summaryCard() {
    final gift = _selectedGift;
    final recipient = _recipient;
    final recipientName = recipient == null
        ? null
        : ((recipient['displayName'] as String?) ?? (recipient['username'] as String?) ?? 'Selected user');
    final verified = gift == null || gift['verified'] != false;
    final canAfford = _balance == null || gift == null || (gift['priceCoins'] as num?) == null || _balance! >= _price;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Gift summary', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
          const SizedBox(height: 12),
          Row(
            children: [
              if (gift != null) GiftIcon(gift: gift, size: 42) else _giftPlaceholder(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      gift == null ? 'No gift selected' : '${gift['name'] ?? 'Gift'}',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      gift == null
                          ? 'Pick a gift from the catalogue above.'
                          : '${gift['categoryLabel'] ?? 'Gift'}${gift['animated'] == true ? ' · Animated' : ''}',
                      style: const TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: _border),
          const SizedBox(height: 12),
          _summaryRow('Recipient', recipientName ?? 'Not selected'),
          const SizedBox(height: 8),
          _summaryRow('Price', gift == null ? '—' : giftPriceLabel(gift)),
          const SizedBox(height: 8),
          _summaryRow('Your balance', _balance == null ? '—' : '${formatCoins(_balance!)} coins'),
          if (gift != null && !verified) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4E5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'This gift is flagged as unverified: its TikTok coin price could not be confirmed, so sending is disabled.',
                style: TextStyle(color: Color(0xFFB54708), fontSize: 12.5, height: 1.35),
              ),
            ),
          ] else if (gift != null && !canAfford) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFDEBEC),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'Not enough coins for this gift. Choose a different gift or top up later.',
                style: TextStyle(color: Color(0xFFB42318), fontSize: 12.5, height: 1.35),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _giftPlaceholder() {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(color: const Color(0xFFE9F6FE), borderRadius: BorderRadius.circular(12)),
      child: const Icon(Icons.card_giftcard_rounded, color: _primary, size: 22),
    );
  }

  Widget _summaryRow(String label, String value) {
    return Row(
      children: [
        Text(label, style: const TextStyle(color: _muted)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(value, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }

  Widget _errorBanner(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFFDEBEC), borderRadius: BorderRadius.circular(12)),
      child: Text(message, style: const TextStyle(color: Color(0xFFB42318), fontWeight: FontWeight.w600)),
    );
  }
}

class _RecipientPickerSheet extends StatefulWidget {
  const _RecipientPickerSheet();

  @override
  State<_RecipientPickerSheet> createState() => _RecipientPickerSheetState();
}

class _RecipientPickerSheetState extends State<_RecipientPickerSheet> {
  final _search = TextEditingController();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _people = const [];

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

  Future<void> _load({String? q}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<PulseApi>();
      final Map<String, dynamic> data;
      final query = (q ?? _search.text).trim();
      if (query.isEmpty) {
        data = await api.getFollowing('me');
        final items = (data['items'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        if (!mounted) return;
        setState(() {
          _people = items;
          _loading = false;
        });
      } else {
        data = await api.searchUsers(username: query);
        final items = (data['items'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        if (!mounted) return;
        setState(() {
          _people = items;
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = pulseErrorMessage(e, fallback: 'Could not load people.');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(width: 42, height: 4, decoration: BoxDecoration(color: const Color(0xFFD6D9E0), borderRadius: BorderRadius.circular(999))),
            const SizedBox(height: 14),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Select recipient', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _load(),
                decoration: InputDecoration(
                  hintText: 'Search by username...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward_rounded),
                    onPressed: () => _load(),
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF7F7FA),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _border)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _search.text.trim().isEmpty ? 'People you follow' : 'Search results',
                  style: const TextStyle(color: _muted, fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
              ),
            ),
            const SizedBox(height: 6),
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
                      : _people.isEmpty
                          ? const Center(
                              child: Padding(
                                padding: EdgeInsets.all(24),
                                child: Text(
                                  'No people found. Try searching by username.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: _muted),
                                ),
                              ),
                            )
                          : ListView.separated(
                              itemCount: _people.length,
                              separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
                              itemBuilder: (context, index) {
                                final p = _people[index];
                                final name = (p['displayName'] as String?) ?? (p['username'] as String?) ?? 'User';
                                final username = p['username'] as String?;
                                return ListTile(
                                  leading: PersonAvatar(avatarUrl: p['avatarUrl'] as String?, radius: 22),
                                  title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  subtitle: username == null ? null : Text('@$username', style: const TextStyle(color: _muted)),
                                  trailing: const Icon(Icons.chevron_right_rounded, color: _muted),
                                  onTap: () => Navigator.of(context).pop({
                                    'id': p['id'],
                                    'displayName': name,
                                    'username': username,
                                    'avatarUrl': p['avatarUrl'],
                                  }),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
