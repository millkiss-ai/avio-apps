import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/gift_visuals.dart';
import '../widgets/person_widgets.dart';
import 'send_gift_screen.dart';
import 'user_profile_screen.dart';

const _bg = Color(0xFFF2F7FC);
const _border = Color(0xFFE2ECF6);
const _muted = Color(0xFF777C86);
const _primary = Color(0xFF2AA4E8);

class ReceivedGiftsScreen extends StatefulWidget {
  const ReceivedGiftsScreen({super.key});

  @override
  State<ReceivedGiftsScreen> createState() => _ReceivedGiftsScreenState();
}

class _ReceivedGiftsScreenState extends State<ReceivedGiftsScreen> {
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
      final data = await context.read<PulseApi>().getReceivedGifts(take: 50);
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
        _error = pulseErrorMessage(e, fallback: 'Could not load received gifts.');
        _loading = false;
      });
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Received gifts', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          if (_balance != null)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF8E7),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFFF3DCA8)),
                  ),
                  child: Text(
                    '${formatCoins(_balance!)} coins',
                    style: const TextStyle(color: Color(0xFF8A5A00), fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _errorView()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                    children: [
                      _summary(),
                      const SizedBox(height: 14),
                      if (_items.isEmpty)
                        _empty()
                      else
                        for (final item in _items) ...[
                          _giftTile(item),
                          const SizedBox(height: 10),
                        ],
                    ],
                  ),
                ),
    );
  }

  Widget _summary() {
    final totalCoins = _items.fold<int>(0, (sum, item) {
      final gift = item['gift'];
      final price = gift is Map ? (gift['priceCoins'] as num?)?.toInt() ?? 0 : 0;
      return sum + price;
    });
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: const Color(0xFFE9F6FE), borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.card_giftcard_rounded, color: _primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$_total received ${_total == 1 ? 'gift' : 'gifts'}',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                ),
                const SizedBox(height: 2),
                Text(
                  _items.isEmpty
                      ? 'Gifts you receive will appear here.'
                      : 'Total value shown: ${formatCoins(totalCoins)} coins',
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
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _border)),
      child: const Column(
        children: [
          Icon(Icons.redeem_outlined, size: 44, color: _muted),
          SizedBox(height: 10),
          Text('No gifts received yet', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          SizedBox(height: 6),
          Text(
            'When someone sends you a gift, it will show up here with the sender and date.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _giftTile(Map<String, dynamic> item) {
    final gift = item['gift'] is Map ? Map<String, dynamic>.from(item['gift'] as Map) : const <String, dynamic>{};
    final sender = item['sender'] is Map ? Map<String, dynamic>.from(item['sender'] as Map) : null;
    final senderName = sender == null
        ? 'Someone'
        : ((sender['displayName'] as String?) ?? (sender['username'] as String?) ?? 'Someone');
    final senderUsername = sender?['username'] as String?;
    final avatarUrl = sender?['avatarUrl'] as String?;
    final date = _formatDate(item['createdAt']);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: senderUsername == null
                ? null
                : () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => UserProfileScreen(username: senderUsername)),
                    ),
            child: PersonAvatar(avatarUrl: avatarUrl, radius: 24),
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
                            senderName,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                          if (senderUsername != null)
                            Text('@$senderUsername', style: const TextStyle(color: _muted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    GiftIcon(gift: gift, size: 46),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${gift['name'] ?? 'Gift'} · ${giftPriceLabel(gift)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(date, style: const TextStyle(color: _muted, fontSize: 12.5)),
                const SizedBox(height: 8),
                if (sender != null && sender['id'] != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => SendGiftScreen(
                              recipientId: sender['id'] as String,
                              recipientName: senderName,
                              recipientUsername: senderUsername,
                              recipientAvatarUrl: avatarUrl,
                            ),
                          ),
                        );
                        if (mounted) _load();
                      },
                      icon: const Icon(Icons.reply_rounded, size: 18),
                      label: const Text('Send a gift back'),
                      style: TextButton.styleFrom(foregroundColor: _primary),
                    ),
                  ),
              ],
            ),
          ),
        ],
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
            Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: _muted)),
            const SizedBox(height: 14),
            FilledButton(onPressed: _load, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}
