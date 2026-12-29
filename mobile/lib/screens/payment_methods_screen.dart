import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../utils/countries.dart';
import '../utils/wallet_helpers.dart';
import '../widgets/wallet_widgets.dart';
import 'buy_coins_screen.dart';
import 'wallet_transactions_screen.dart';

const _bg = Color(0xFFF2F7FC);
const _border = Color(0xFFE2ECF6);
const _muted = Color(0xFF777C86);
const _primary = Color(0xFF2AA4E8);

/// Page 42 - Payment Methods: Google Play Billing, Apple In-App Purchase and
/// the web Stripe Checkout gateway worldwide (all countries and continents),
/// with honest server configuration status (never showing an unconfigured
/// provider as ready).
class PaymentMethodsScreen extends StatefulWidget {
  const PaymentMethodsScreen({super.key});

  @override
  State<PaymentMethodsScreen> createState() => _PaymentMethodsScreenState();
}

class _PaymentMethodsScreenState extends State<PaymentMethodsScreen> {
  bool _loading = true;
  bool _loadedOnce = false;
  String? _error;
  String? _actionError;
  List<Map<String, dynamic>> _methods = const [];
  List<Map<String, dynamic>> _countries = const [];
  String _note = '';
  bool _callChargesEnabled = false;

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
      final data = await context.read<PulseApi>().getPaymentMethods();
      if (!mounted) return;
      final features = walletAsMap(data['features']);
      setState(() {
        _methods = walletAsMapList(data['methods']);
        _countries = walletAsMapList(data['launchCountries']);
        _note = (data['note'] as String?)?.trim() ?? '';
        _callChargesEnabled = features?['callChargesEnabled'] == true;
        _error = null;
        _actionError = null;
        _loading = false;
        _loadedOnce = true;
      });
    } catch (e) {
      if (!mounted) return;
      final message = pulseErrorMessage(e, fallback: 'Could not load payment methods.');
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

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) await _load();
  }

  Widget _worldwideCoverage() {
    final groups = groupCountriesByContinent(_countries);
    final continents = groups.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Available worldwide', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(
          _countries.isEmpty
              ? 'Pulse wallet payments are available worldwide, across every continent.'
              : 'Google Play Billing, Apple In-App Purchase and web checkout are available in all '
                  '${_countries.length} countries across $continents continents. '
                  'Tap a continent to see every country.',
          style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.35),
        ),
        const SizedBox(height: 10),
        Material(
          color: Colors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: _border),
          ),
          child: _countries.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(14),
                  child: Text(
                    'No countries returned by the server.',
                    style: TextStyle(color: _muted),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < groups.length; i++) ...[
                      if (i > 0) const Divider(height: 1, color: _border),
                      _ContinentCoverage(
                        key: ValueKey('wallet-continent-${groups[i]['name']}'),
                        name: groups[i]['name'] as String,
                        countries: (groups[i]['countries'] as List).cast<Map<String, dynamic>>(),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final configuredCount = _methods.where((method) => method['configured'] == true).length;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Payment methods', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _buildBody(configuredCount),
    );
  }

  Widget _buildBody(int configuredCount) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return WalletErrorState(message: _error!, onRetry: _load);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: _primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.verified_user_outlined, color: _primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Store-verified payments', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
                      const SizedBox(height: 4),
                      Text(
                        '$configuredCount of ${_methods.length} payment methods are connected on this server. Coins are credited only after the provider confirms payment; a method without credentials stays disabled with setup instructions instead of faking success.',
                        style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_actionError != null)
            WalletNotice(
              message: _actionError!,
              isError: true,
              onDismiss: () => setState(() => _actionError = null),
            ),
          const SizedBox(height: 6),
          const Text('Supported payment methods', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          if (_methods.isEmpty)
            const WalletEmptyState(
              icon: Icons.credit_card_off_outlined,
              title: 'No payment methods returned',
              message: 'The server did not return any payment method definitions.',
            )
          else
            for (final method in _methods) WalletPaymentMethodCard(method: method),
          if (_note.isNotEmpty) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline_rounded, size: 15, color: _muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(_note, style: const TextStyle(color: _muted, fontSize: 11.5, height: 1.35)),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          _worldwideCoverage(),
          const SizedBox(height: 18),
          const Text('Wallet features', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _border),
            ),
            child: Column(
              children: [
                const _FeatureRow(
                  icon: Icons.toll_rounded,
                  title: 'Coin purchases',
                  detail: 'Verified server-side before coins are credited',
                  enabled: true,
                ),
                const Divider(height: 20, color: _border),
                _FeatureRow(
                  icon: Icons.call_rounded,
                  title: 'Call charging',
                  detail: _callChargesEnabled
                      ? 'Enabled \u2014 call charges appear in your transaction history'
                      : 'Not enabled yet \u2014 no call charges are recorded',
                  enabled: _callChargesEnabled,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: () => _open(const BuyCoinsScreen()),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              textStyle: const TextStyle(fontWeight: FontWeight.w900),
            ),
            icon: const Icon(Icons.toll_rounded),
            label: const Text('Buy coins'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _open(const WalletTransactionsScreen()),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('View transactions'),
          ),
        ],
      ),
    );
  }
}

class _ContinentCoverage extends StatelessWidget {
  const _ContinentCoverage({
    super.key,
    required this.name,
    required this.countries,
  });

  final String name;
  final List<Map<String, dynamic>> countries;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: PageStorageKey<String>('wallet-continent-expansion-$name'),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        leading: const Icon(Icons.public_rounded, size: 20, color: _primary),
        iconColor: _primary,
        collapsedIconColor: _muted,
        title: Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
        subtitle: Text(
          '${countries.length} countr${countries.length == 1 ? 'y' : 'ies'}',
          style: const TextStyle(color: _muted, fontSize: 12, fontWeight: FontWeight.w600),
        ),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final country in countries)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    backgroundColor: const Color(0xFFF5F4FF),
                    side: const BorderSide(color: Color(0xFFDCD8FF)),
                    label: Text(
                      '${country['name'] ?? country['code']} (${country['code'] ?? ''})',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.icon,
    required this.title,
    required this.detail,
    required this.enabled,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final color = enabled ? const Color(0xFF1F8A5B) : _muted;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(11)),
          child: Icon(icon, color: color, size: 19),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
              const SizedBox(height: 2),
              Text(detail, style: const TextStyle(color: _muted, fontSize: 12, height: 1.35)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        WalletStatusChip(status: enabled ? 'READY' : 'NOT_CONFIGURED', label: enabled ? 'Enabled' : 'Disabled'),
      ],
    );
  }
}
