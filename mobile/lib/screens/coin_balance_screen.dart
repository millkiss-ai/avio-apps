import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/chat_socket.dart';
import '../api/pulse_api.dart';
import '../widgets/wallet_widgets.dart';

const _bg = Color(0xFFF2F7FC);

/// Minimal coin screen shown to men from their profile.
///
/// It displays only the signed-in user's remaining available coin balance.
class CoinBalanceScreen extends StatefulWidget {
  const CoinBalanceScreen({super.key});

  @override
  State<CoinBalanceScreen> createState() => _CoinBalanceScreenState();
}

class _CoinBalanceScreenState extends State<CoinBalanceScreen> {
  bool _loading = true;
  String? _error;
  int _balance = 0;
  ChatRealtime? _realtime;
  StreamSubscription<Map<String, dynamic>>? _walletSub;

  @override
  void initState() {
    super.initState();
    _load();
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
  }

  @override
  void dispose() {
    _walletSub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<PulseApi>().getWalletDashboard();
      if (!mounted) return;
      setState(() {
        _balance = (data['balance'] as num?)?.toInt() ?? 0;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = pulseErrorMessage(e, fallback: 'Could not load your coin balance.');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Coins', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return WalletErrorState(message: _error!, onRetry: _load);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
        children: [
          WalletBalanceCard(
            key: const ValueKey('coin-balance-card'),
            balance: _balance,
          ),
        ],
      ),
    );
  }
}
