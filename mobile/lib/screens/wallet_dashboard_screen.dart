import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../utils/wallet_helpers.dart';
import '../widgets/gift_visuals.dart' show formatCoins;
import '../widgets/wallet_widgets.dart';
import 'buy_coins_screen.dart';
import 'payment_methods_screen.dart';
import 'vip_membership_screen.dart';
import 'wallet_transactions_screen.dart';

const _bg = Color(0xFFF6F7FB);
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

  @override
  void initState() {
    super.initState();
    _load(initial: true);
  }

  Future<void> _load({bool initial = false}) async {
    if (!initial && !_loadedOnce && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<PulseApi>().getWalletDashboard();
      if (!mounted) return;
      final rewardsMap = walletAsMap(data['rewards']) ?? const <String, dynamic>{};
      final rewards = walletAsMapList(rewardsMap['items']);
      final recent = walletAsMapList(data['recentTransactions']);
      final features = walletAsMap(data['features']);
      setState(() {
        _balance = (data['balance'] as num?)?.toInt() ?? 0;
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
