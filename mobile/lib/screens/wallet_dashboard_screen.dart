import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/chat_socket.dart';
import '../api/pulse_api.dart';
import '../utils/economy_helpers.dart';
import '../utils/wallet_helpers.dart';
import '../widgets/gift_visuals.dart' show formatCoins;
import '../widgets/wallet_widgets.dart';
import 'buy_coins_screen.dart';
import 'diamond_wallet_screen.dart';
import 'payment_methods_screen.dart';
import 'vip_membership_screen.dart';
import 'wallet_transactions_screen.dart';

const _bg = Color(0xFFF2F7FC);
const _muted = Color(0xFF777C86);

/// Page 39 - Wallet Dashboard: real coin balance, claimable rewards,
/// buy-coins entry point and recent wallet transactions.
class WalletDashboardScreen extends StatefulWidget {
  const WalletDashboardScreen({super.key});

  @override
  State<WalletDashboardScreen> createState() => _WalletDashboardScreenState();
}

class _WalletDashboardScreenState extends State<WalletDashboardScreen> {
  bool _loading = true;
  bool _loadedOnce = false;
  String? _error;
  String? _actionError;
  int _balance = 0;
  int _availableRewards = 0;
  int _availableRewardCoins = 0;
  List<Map<String, dynamic>> _rewards = const [];
  List<Map<String, dynamic>> _recent = const [];
  int _recentTotal = 0;
  bool _callChargesEnabled = false;
  String? _claimingId;
  Map<String, dynamic>? _diamond;
  String? _diamondError;
  ChatRealtime? _realtime;
  StreamSubscription<Map<String, dynamic>>? _walletSub;
  StreamSubscription<Map<String, dynamic>>? _diamondSub;

  @override
  void initState() {
    super.initState();
    _load(initial: true);
    _bindRealtime();
  }

  void _bindRealtime() {
    try {
      _realtime = context.read<ChatRealtime?>();
    } catch (_) {
      _realtime = null;
    }
    _walletSub = _realtime?.walletUpdates.listen((payload) {
      final balance = (payload['balance'] as num?)?.toInt();
      if (balance != null && mounted) setState(() => _balance = balance);
    });
    _diamondSub = _realtime?.diamondUpdates.listen((payload) {
      final balance = (payload['balance'] as num?)?.toInt();
      if (balance != null && mounted && _diamond != null) {
        final wallet = Map<String, dynamic>.from(mapOf(_diamond!['wallet']));
        wallet['balance'] = balance;
        setState(() => _diamond = {..._diamond!, 'wallet': wallet});
      }
    });
  }

  @override
  void dispose() {
    _walletSub?.cancel();
    _diamondSub?.cancel();
    super.dispose();
  }

  Future<void> _load({bool initial = false}) async {
    if (!initial && !_loadedOnce && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final api = context.read<PulseApi>();
      final data = await api.getWalletDashboard();
      Map<String, dynamic>? diamond;
      String? diamondError;
      try {
        diamond = await api.getDiamondDashboard();
      } catch (e) {
        diamondError = pulseErrorMessage(e, fallback: 'Could not load diamond balance.');
      }
      if (!mounted) return;
      final rewardsMap = walletAsMap(data['rewards']) ?? const <String, dynamic>{};
      final rewards = walletAsMapList(rewardsMap['items']);
      final recent = walletAsMapList(data['recentTransactions']);
      final features = walletAsMap(data['features']);
      setState(() {
        _balance = (data['balance'] as num?)?.toInt() ?? 0;
        _diamond = diamond;
        _diamondError = diamondError;
        _rewards = rewards;
        _availableRewards =
            (rewardsMap['availableCount'] as num?)?.toInt() ?? rewards.where((r) => r['claimable'] == true).length;
        _availableRewardCoins = (rewardsMap['availableCoins'] as num?)?.toInt() ??
            rewards
                .where((r) => r['claimable'] == true)
                .fold<int>(0, (sum, r) => sum + ((r['coins'] as num?)?.toInt() ?? 0));
        _recent = recent;
        _recentTotal = (data['recentTotal'] as num?)?.toInt() ?? recent.length;
        _callChargesEnabled = features?['callChargesEnabled'] == true;
        _error = null;
        _actionError = null;
        _loading = false;
        _loadedOnce = true;
      });
    } catch (e) {
      if (!mounted) return;
      final message = pulseErrorMessage(e, fallback: 'Could not load your wallet.');
      setState(() {
        _loading = false;
        if (_loadedOnce) {
          _actionError = message;
        } else {
          _error = message;
        }
      });
    }
  }

  Future<void> _claimReward(Map<String, dynamic> reward) async {
    final id = (reward['id'] as String?)?.trim() ?? '';
    if (id.isEmpty || _claimingId != null) return;
    setState(() {
      _claimingId = id;
      _actionError = null;
    });
    try {
      final result = await context.read<PulseApi>().claimWalletReward(id);
      if (!mounted) return;
      final claimed = result['claimed'] == true;
      final coins = (result['coins'] as num?)?.toInt() ?? 0;
      final balance = (result['balance'] as num?)?.toInt();
      setState(() {
        _claimingId = null;
        if (balance != null) _balance = balance;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            claimed
                ? 'Claimed ${formatCoins(coins)} coins.'
                : 'This reward was already claimed for this period.',
          ),
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _claimingId = null;
        _actionError = pulseErrorMessage(e, fallback: 'Could not claim this reward.');
      });
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Coins & wallet', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: 'Transactions',
            onPressed: () => _open(const WalletTransactionsScreen()),
            icon: const Icon(Icons.receipt_long_outlined),
          ),
          IconButton(
            tooltip: 'Payment methods',
            onPressed: () => _open(const PaymentMethodsScreen()),
            icon: const Icon(Icons.credit_card_rounded),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildDiamondCard() {
    if (_diamond == null) {
      if (_diamondError == null) return const SizedBox.shrink();
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF6E5),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFF0D9A8)),
        ),
        child: Row(
          children: [
            const Icon(Icons.diamond_outlined, color: Color(0xFFB26A00), size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _diamondError!,
                style: const TextStyle(color: Color(0xFF8A5200), fontWeight: FontWeight.w700, fontSize: 12.5),
              ),
            ),
            TextButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }
    final wallet = mapOf(_diamond!['wallet']);
    final conversion = mapOf(_diamond!['conversion']);
    final eligibility = mapOf(_diamond!['eligibility']);
    final balance = intOf(wallet['balance']);
    final pending = intOf(wallet['pending']);
    final usdCents = intOf(conversion['balanceUsdCents']);
    final isWoman = boolOf(eligibility['isWoman']);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFF8E1), Color(0xFFFFE9A8)],
        ),
        border: Border.all(color: const Color(0xFFF2D68B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.diamond_rounded, color: Color(0xFFD99700)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Diamond wallet',
                      style: TextStyle(color: Color(0xFF7A5410), fontWeight: FontWeight.w800, fontSize: 12.5),
                    ),
                    const SizedBox(height: 1),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${formatDiamonds(balance)} diamonds',
                        style: const TextStyle(color: Color(0xFF3D2B05), fontWeight: FontWeight.w900, fontSize: 22, height: 1.1),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '\u2248 ${formatUsdCents(usdCents)} cash-out value'
            '${pending > 0 ? ' \u2022 ${formatDiamonds(pending)} pending' : ''}'
            '${isWoman ? '' : ' \u2022 women earn diamonds from paid chats, calls and gifts'}',
            style: const TextStyle(color: Color(0xFF6B4E12), fontSize: 12, fontWeight: FontWeight.w700, height: 1.35),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const ValueKey('wallet-diamond-wallet'),
            onPressed: () => _open(const DiamondWalletScreen()),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(42),
              backgroundColor: Colors.white.withValues(alpha: 0.75),
              foregroundColor: const Color(0xFF5C4108),
              side: const BorderSide(color: Color(0xFFE2C16A)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            ),
            icon: const Icon(Icons.diamond_outlined, size: 18),
            label: Text(
              isWoman ? 'Diamonds, KYC & withdrawals' : 'View diamond wallet & rates',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return WalletErrorState(message: _error!, onRetry: _load);
    }
    final rewardCaption = _availableRewards > 0
        ? '$_availableRewards reward${_availableRewards == 1 ? '' : 's'} ready \u2022 ${formatCoins(_availableRewardCoins)} coins available'
        : 'Rewards claimed \u2022 new daily and weekly rewards refresh automatically';
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          WalletBalanceCard(
            balance: _balance,
            caption: rewardCaption,
            onBuyCoins: () => _open(const BuyCoinsScreen()),
          ),
          const SizedBox(height: 12),
          _buildDiamondCard(),
          const SizedBox(height: 12),
          if (_actionError != null)
            WalletNotice(
              message: _actionError!,
              isError: true,
              onDismiss: () => setState(() => _actionError = null),
            ),
          Column(
            children: [
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _open(const WalletTransactionsScreen()),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    alignment: Alignment.centerLeft,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.receipt_long_outlined, size: 19),
                  label: const Text('Transactions'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _open(const PaymentMethodsScreen()),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    alignment: Alignment.centerLeft,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.credit_card_rounded, size: 19),
                  label: const Text('Payment methods'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const ValueKey('wallet-vip-membership'),
                  onPressed: () => _open(const VipMembershipScreen()),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    alignment: Alignment.centerLeft,
                    foregroundColor: const Color(0xFF7A4E00),
                    side: const BorderSide(color: Color(0xFFF2D49B)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.workspace_premium_rounded, size: 19),
                  label: const Text('VIP membership & benefits'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Expanded(
                child: Text('Rewards', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              ),
              if (_availableRewardCoins > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF4DC),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '+${formatCoins(_availableRewardCoins)} coins ready',
                    style: const TextStyle(color: Color(0xFF9A6A00), fontWeight: FontWeight.w800, fontSize: 11.5),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (_rewards.isEmpty)
            const WalletEmptyState(
              icon: Icons.emoji_events_outlined,
              title: 'No rewards available',
              message: 'Daily and weekly coin rewards will appear here.',
            )
          else
            for (final reward in _rewards)
              WalletRewardCard(
                reward: reward,
                busy: _claimingId == (reward['id'] as String?),
                onClaim: () => _claimReward(reward),
              ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Expanded(
                child: Text('Recent activity', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              ),
              TextButton(
                onPressed: () => _open(const WalletTransactionsScreen()),
                child: Text(_recentTotal > _recent.length ? 'See all ($_recentTotal)' : 'See all'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (_recent.isEmpty)
            const WalletEmptyState(
              icon: Icons.account_balance_wallet_outlined,
              title: 'No wallet activity yet',
              message: 'Buy coins or claim a reward and your transactions will show up here with status and reference.',
            )
          else
            for (final item in _recent) ...[
              WalletTransactionTile(
                item: item,
                onTap: () => _open(const WalletTransactionsScreen()),
              ),
              const SizedBox(height: 10),
            ],
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline_rounded, size: 15, color: _muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _callChargesEnabled
                      ? 'Call charges are enabled and appear in your transaction history.'
                      : 'Call charging is not enabled yet, so call charges will not appear in your history.',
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
