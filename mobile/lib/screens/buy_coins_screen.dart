import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../utils/coin_billing.dart';
import '../utils/wallet_helpers.dart';
import '../utils/wallet_platform.dart';
import '../widgets/gift_visuals.dart' show formatCoins;
import '../widgets/wallet_widgets.dart';
import 'payment_methods_screen.dart';
import 'wallet_transactions_screen.dart';

const _bg = Color(0xFFF2F7FC);
const _muted = Color(0xFF777C86);
const _primary = Color(0xFF2AA4E8);

/// Page 40 - Buy Coins: server-priced Starter, Standard, Premium and VIP coin
/// packages. Web uses Stripe Checkout; Android uses Google Play Billing; iOS
/// uses Apple In-App Purchase. Every purchase is verified server-side before
/// coins appear in the wallet, and unconfigured providers fail honestly.
class BuyCoinsScreen extends StatefulWidget {
  const BuyCoinsScreen({super.key, this.channelOverride, this.billing});

  /// Test-only override for choosing web / Google Play / App Store routing.
  final WalletPurchaseChannel? channelOverride;

  /// Test-only injected billing client (native builds create the real one).
  final CoinBilling? billing;

  @override
  State<BuyCoinsScreen> createState() => _BuyCoinsScreenState();
}

class _BuyCoinsScreenState extends State<BuyCoinsScreen> with WidgetsBindingObserver {
  late final WalletPurchaseChannel _channel;
  CoinBilling? _billing;
  bool _ownsBilling = false;
  StreamSubscription<StorePurchase>? _billingSub;
  final Set<String> _processedStoreEvents = {};

  bool _loading = true;
  bool _loadedOnce = false;
  String? _error;
  String? _actionError;
  int _balance = 0;
  List<Map<String, dynamic>> _packages = const [];
  List<Map<String, dynamic>> _methods = const [];
  String _note = '';
  bool _callChargesEnabled = false;

  String? _busyPackageId;
  bool _verifyingStore = false;
  StorePurchase? _storePurchase;
  String? _storeMessage;

  Map<String, dynamic>? _pendingWebPurchase;
  bool _checkingStatus = false;
  Map<String, dynamic>? _lastCompleted;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _channel = widget.channelOverride ??
        resolveWalletPurchaseChannel(isWeb: kIsWeb, platform: defaultTargetPlatform);
    _setupBilling();
    _load(initial: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_billingSub?.cancel());
    if (_ownsBilling) _billing?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _pendingWebPurchase != null &&
        !_checkingStatus &&
        mounted) {
      _checkPendingWebPurchase(quietIfPending: true);
    }
  }

  void _setupBilling() {
    if (_channel != WalletPurchaseChannel.googlePlay && _channel != WalletPurchaseChannel.appStore) {
      return;
    }
    final billing = widget.billing ?? createCoinBilling();
    _billing = billing;
    _ownsBilling = widget.billing == null;
    if (!billing.supported) return;
    _billingSub = billing.purchases.listen(
      _onStorePurchase,
      onError: (Object error) {
        if (!mounted) return;
        setState(() {
          _busyPackageId = null;
          _storeMessage = null;
          _actionError = '${billing.storeLabel} purchase stream error: $error';
        });
      },
    );
    unawaited(
      billing.initialize().catchError((Object error) {
        if (mounted) {
          setState(() => _actionError = 'Could not start ${billing.storeLabel} billing: $error');
        }
      }),
    );
  }

  bool get _channelSupported {
    if (_channel == WalletPurchaseChannel.web) return true;
    if (_channel == WalletPurchaseChannel.unsupported) return false;
    return _billing?.supported ?? false;
  }

  Map<String, dynamic>? get _activeMethod =>
      findPaymentMethod(_methods, walletChannelMethodId(_channel));

  bool get _activeMethodConfigured => _activeMethod?['configured'] == true;

  bool get _canStartPurchase =>
      _channelSupported &&
      _activeMethodConfigured &&
      _busyPackageId == null &&
      !_verifyingStore &&
      _storePurchase == null;

  Future<void> _load({bool initial = false, bool showSpinner = true}) async {
    if (!initial && showSpinner && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final api = context.read<PulseApi>();
      final data = await api.getWalletStore();
      if (!mounted) return;
      final features = walletAsMap(data['features']);
      setState(() {
        _balance = (data['balance'] as num?)?.toInt() ?? _balance;
        _packages = walletAsMapList(data['packages']);
        _methods = walletAsMapList(data['methods']);
        _note = (data['note'] as String?)?.trim() ?? '';
        _callChargesEnabled = features?['callChargesEnabled'] == true;
        _error = null;
        _loading = false;
        _loadedOnce = true;
      });
      if (_channel == WalletPurchaseChannel.web && _pendingWebPurchase == null) {
        await _resumePendingWebPurchase(api);
      }
    } catch (e) {
      if (!mounted) return;
      final message = pulseErrorMessage(e, fallback: 'Could not load the coin store.');
      setState(() {
        _loading = false;
        if (_loadedOnce && _packages.isNotEmpty) {
          _actionError = message;
        } else {
          _error = message;
        }
      });
    }
  }

  Future<void> _resumePendingWebPurchase(PulseApi api) async {
    try {
      final data = await api.getWalletTransactions(type: 'COIN_PURCHASE', take: 10);
      if (!mounted || _pendingWebPurchase != null) return;
      for (final item in walletAsMapList(data['items'])) {
        if (item['source'] != 'purchase') continue;
        final purchase = walletAsMap(item['purchase']);
        if (purchase == null) continue;
        final status = (purchase['status'] as String?)?.trim().toUpperCase();
        final url = (purchase['checkoutUrl'] as String?)?.trim() ?? '';
        if (status == 'PENDING' && url.isNotEmpty) {
          setState(() => _pendingWebPurchase = purchase);
          return;
        }
      }
    } catch (_) {
      // Resuming a pending checkout is best-effort; the store still loads.
    }
  }

  Future<void> _openCheckout(String url, {bool quiet = false}) async {
    final opened = await openWalletCheckoutUrl(url);
    if (!mounted || opened) return;
    if (quiet) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not open a browser tab. Copy the checkout link and open it in your browser.'),
      ),
    );
  }

  Future<void> _copyCheckoutLink(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Checkout link copied.')),
    );
  }

  Future<void> _buyWeb(Map<String, dynamic> package) async {
    final pkgId = (package['id'] as String?)?.trim() ?? '';
    if (pkgId.isEmpty || _busyPackageId != null) return;
    setState(() {
      _busyPackageId = pkgId;
      _actionError = null;
      _lastCompleted = null;
    });
    try {
      final data = await context.read<PulseApi>().createCoinPurchase(
            packageId: pkgId,
            provider: 'WEB_GATEWAY',
          );
      if (!mounted) return;
      final purchase = walletAsMap(data['purchase']);
      final url = (data['checkoutUrl'] as String?)?.trim() ??
          (purchase?['checkoutUrl'] as String?)?.trim() ??
          '';
      setState(() {
        _busyPackageId = null;
        _pendingWebPurchase = purchase == null ? null : {...purchase, 'checkoutUrl': url};
        if (data['balance'] is num) _balance = (data['balance'] as num).toInt();
      });
      if (purchase == null || url.isEmpty) {
        setState(() {
          _actionError =
              'The server created the order but did not return a Stripe Checkout link. Open Transactions to check its status.';
        });
        return;
      }
      await _openCheckout(url, quiet: true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyPackageId = null;
        _actionError = pulseErrorMessage(e, fallback: 'Could not start Stripe Checkout.');
      });
    }
  }

  Future<void> _checkPendingWebPurchase({bool quietIfPending = false}) async {
    final pending = _pendingWebPurchase;
    if (pending == null || _checkingStatus) return;
    final id = (pending['id'] as String?)?.trim() ?? '';
    final reference = (pending['reference'] as String?)?.trim() ?? '';
    final idOrReference = id.isNotEmpty ? id : reference;
    if (idOrReference.isEmpty) return;
    setState(() {
      _checkingStatus = true;
      _actionError = null;
    });
    try {
      final data = await context.read<PulseApi>().getCoinPurchase(idOrReference);
      if (!mounted) return;
      final purchase = walletAsMap(data['purchase']);
      final balance = (data['balance'] as num?)?.toInt();
      final status = (purchase?['status'] as String?)?.trim().toUpperCase() ?? '';
      final totalCoins = (purchase?['totalCoins'] as num?)?.toInt() ?? 0;
      final reason = (purchase?['failureReason'] as String?)?.trim() ?? '';
      if (status == 'PAID') {
        setState(() {
          _checkingStatus = false;
          _pendingWebPurchase = null;
          _lastCompleted = purchase;
          _actionError = null;
          if (balance != null) _balance = balance;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Payment confirmed. ${formatCoins(totalCoins)} coins added to your wallet.')),
        );
        await _load(showSpinner: false);
        return;
      }
      if (status == 'PENDING') {
        setState(() {
          _checkingStatus = false;
          _pendingWebPurchase = {...pending, ...?purchase};
        });
        if (!quietIfPending) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Payment is still pending. Finish paying in Stripe Checkout, then check again.'),
            ),
          );
        }
        return;
      }
      setState(() {
        _checkingStatus = false;
        _pendingWebPurchase = null;
        _actionError = status == 'REFUNDED'
            ? 'This purchase was refunded. The coins were removed from your wallet.'
            : 'Payment ${walletStatusLabel(status).toLowerCase()}${reason.isEmpty ? '.' : ': $reason'}';
        if (balance != null) _balance = balance;
      });
      await _load(showSpinner: false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checkingStatus = false;
        _actionError = pulseErrorMessage(e, fallback: 'Could not check the payment status.');
      });
    }
  }

  Map<String, dynamic>? _packageForProduct(String productId) {
    final wanted = productId.trim();
    for (final package in _packages) {
      if ((package['productId'] as String?)?.trim() == wanted) return package;
    }
    return null;
  }

  String _storeEventKey(StorePurchase event) {
    final proof = event.purchaseToken.trim().isNotEmpty
        ? event.purchaseToken.trim()
        : event.transactionId.trim().isNotEmpty
            ? event.transactionId.trim()
            : event.receipt.trim();
    return '${event.provider}:${proof.isEmpty ? event.productId : proof}';
  }

  Future<void> _buyWithStore(Map<String, dynamic> package) async {
    final billing = _billing;
    final pkgId = (package['id'] as String?)?.trim() ?? '';
    final productId = (package['productId'] as String?)?.trim() ?? '';
    if (billing == null || !billing.supported) {
      setState(() {
        _actionError =
            'In-app purchases are not available on this build. Use the Android or iOS Pulse app, or the web app for card checkout.';
      });
      return;
    }
    if (pkgId.isEmpty || productId.isEmpty) {
      setState(() => _actionError = 'This coin package is missing its store product id.');
      return;
    }
    if (_busyPackageId != null || _verifyingStore) return;
    setState(() {
      _busyPackageId = pkgId;
      _actionError = null;
      _lastCompleted = null;
      _storeMessage = null;
      _storePurchase = null;
    });
    final error = await billing.buyConsumable(productId);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busyPackageId = null;
        _actionError = error;
      });
      return;
    }
    setState(() {
      _storeMessage = 'Waiting for ${billing.storeLabel} to confirm your purchase...';
    });
  }

  void _onStorePurchase(StorePurchase event) {
    if (!mounted) return;
    final storeLabel = _billing?.storeLabel ?? walletProviderLabel(event.provider);
    if (event.status == StorePurchaseStatus.error) {
      setState(() {
        _busyPackageId = null;
        _storeMessage = null;
        _actionError = event.error ?? '$storeLabel purchase failed.';
      });
      return;
    }
    if (event.status == StorePurchaseStatus.cancelled) {
      setState(() {
        _busyPackageId = null;
        _storeMessage = null;
        _storePurchase = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Purchase cancelled. No coins were added.')),
      );
      return;
    }
    if (event.status == StorePurchaseStatus.pending) {
      setState(() {
        _busyPackageId = null;
        _storeMessage =
            '$storeLabel marked this purchase as pending. Coins are credited after the store confirms payment.';
      });
      return;
    }
    if (!event.isPurchased) return;
    final key = _storeEventKey(event);
    if (_processedStoreEvents.contains(key)) return;
    final package = _packageForProduct(event.productId);
    if (package == null) {
      setState(() {
        _busyPackageId = null;
        _storeMessage = null;
        _actionError =
            'The store returned product "${event.productId}", which is not part of the Pulse coin store. No coins were added.';
      });
      return;
    }
    setState(() {
      _storeMessage = null;
      _storePurchase = event;
      _actionError = null;
    });
    unawaited(_verifyStorePurchase(event, package));
  }

  Future<void> _verifyStorePurchase(StorePurchase event, Map<String, dynamic> package) async {
    if (_verifyingStore) return;
    final billing = _billing;
    final pkgId = (package['id'] as String?)?.trim() ?? '';
    setState(() {
      _verifyingStore = true;
      _busyPackageId = pkgId;
      _actionError = null;
      _storeMessage =
          'Verifying your ${billing?.storeLabel ?? walletProviderLabel(event.provider)} purchase with Pulse...';
    });
    try {
      final api = context.read<PulseApi>();
      final Map<String, dynamic> data;
      switch (event.provider) {
        case 'GOOGLE_PLAY':
          data = await api.completeGooglePlayPurchase(
            packageId: pkgId,
            productId: event.productId,
            purchaseToken: event.purchaseToken,
          );
          break;
        case 'APP_STORE':
          data = await api.completeAppStorePurchase(
            packageId: pkgId,
            transactionId: event.transactionId,
            receipt: event.receipt,
          );
          break;
        default:
          throw StateError('Unsupported store provider ${event.provider}');
      }
      if (!mounted) return;
      final purchase = walletAsMap(data['purchase']);
      final balance = (data['balance'] as num?)?.toInt();
      final alreadyProcessed = data['alreadyProcessed'] == true;
      var finishWarning = '';
      try {
        await billing?.finishPurchase(event);
      } catch (error) {
        finishWarning = 'Coins were added, but the store transaction could not be finished: $error';
      }
      if (!mounted) return;
      _processedStoreEvents.add(_storeEventKey(event));
      setState(() {
        _verifyingStore = false;
        _busyPackageId = null;
        _storePurchase = null;
        _storeMessage = null;
        _actionError = finishWarning.isEmpty ? null : finishWarning;
        _lastCompleted = purchase;
        if (balance != null) _balance = balance;
      });
      final total = (purchase?['totalCoins'] as num?)?.toInt() ?? 0;
      final message = alreadyProcessed
          ? 'This purchase was already credited to your wallet.'
          : 'Added ${formatCoins(total)} coins to your wallet.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(finishWarning.isEmpty ? message : '$message $finishWarning')),
      );
      await _load(showSpinner: false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _verifyingStore = false;
        _busyPackageId = null;
        _storeMessage = null;
        _storePurchase = event;
        _actionError = pulseErrorMessage(
          e,
          fallback: 'Could not verify this purchase with Pulse. No coins were added.',
        );
      });
    }
  }

  void _retryStoreVerification() {
    final event = _storePurchase;
    if (event == null || !event.isPurchased) return;
    final package = _packageForProduct(event.productId);
    if (package == null) {
      setState(() => _actionError = 'The coin package for this store purchase is no longer available.');
      return;
    }
    unawaited(_verifyStorePurchase(event, package));
  }

  String _buyLabelFor(Map<String, dynamic> package) {
    if (!_channelSupported) return 'Unavailable';
    if (!_activeMethodConfigured) return 'Not configured';
    if (_busyPackageId != null || _verifyingStore) return 'Please wait...';
    if (_storePurchase != null) return 'Verification required';
    switch (_channel) {
      case WalletPurchaseChannel.web:
        return 'Buy with card';
      case WalletPurchaseChannel.googlePlay:
        return 'Buy with Google Play';
      case WalletPurchaseChannel.appStore:
        return 'Buy with App Store';
      case WalletPurchaseChannel.unsupported:
        return 'Unavailable';
    }
  }

  Future<void> _handleBuy(Map<String, dynamic> package) async {
    if (!_canStartPurchase) return;
    switch (_channel) {
      case WalletPurchaseChannel.web:
        await _buyWeb(package);
        break;
      case WalletPurchaseChannel.googlePlay:
      case WalletPurchaseChannel.appStore:
        await _buyWithStore(package);
        break;
      case WalletPurchaseChannel.unsupported:
        setState(() => _actionError = 'Coin purchases are not available on this device.');
        break;
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) await _load(showSpinner: false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Buy coins', style: TextStyle(fontWeight: FontWeight.w900)),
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
    if (_error != null) return WalletErrorState(message: _error!, onRetry: _load);
    final canRetryStore = _storePurchase != null && _storePurchase!.isPurchased;
    return RefreshIndicator(
      onRefresh: () => _load(showSpinner: false),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          WalletBalanceCard(
            balance: _balance,
            caption: 'Coins are used for LIVE gifts. ${walletChannelLabel(_channel)} is used for purchases on this ${kIsWeb ? 'browser' : 'device'}.',
          ),
          const SizedBox(height: 12),
          if (_lastCompleted != null) _successCard(),
          if (_actionError != null)
            WalletNotice(
              message: _actionError!,
              isError: true,
              actionLabel: canRetryStore ? 'Retry verification' : null,
              onAction: canRetryStore ? _retryStoreVerification : null,
              onDismiss: canRetryStore ? null : () => setState(() => _actionError = null),
            ),
          if (_pendingWebPurchase != null) _pendingWebCard(),
          if (_storeMessage != null)
            WalletNotice(
              message: _storeMessage!,
              showSpinner: _busyPackageId != null || _verifyingStore,
            ),
          _methodStatusNotice(),
          Row(
            children: [
              const Expanded(
                child: Text('Choose a coin package', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              ),
              TextButton(
                onPressed: () => _open(const WalletTransactionsScreen()),
                child: const Text('History'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (_packages.isEmpty)
            const WalletEmptyState(
              icon: Icons.toll_outlined,
              title: 'No coin packages returned',
              message: 'The server did not return any coin packages. Pull to refresh or check the API.',
            )
          else
            for (final package in _packages)
              CoinPackageCard(
                package: package,
                actionLabel: _buyLabelFor(package),
                enabled: _canStartPurchase,
                busy: _busyPackageId == (package['id'] as String?),
                onBuy: () => _handleBuy(package),
              ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline_rounded, size: 15, color: _muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _callChargesEnabled
                      ? 'Purchases are verified before coins are credited. Call charging is enabled and uses your coin balance.'
                      : 'Purchases are verified before coins are credited. Call charging is not enabled yet.',
                  style: const TextStyle(color: _muted, fontSize: 11.5, height: 1.35),
                ),
              ),
            ],
          ),
          if (_note.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(_note, style: const TextStyle(color: _muted, fontSize: 11.5, height: 1.35)),
          ],
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () => _open(const PaymentMethodsScreen()),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.credit_card_rounded, size: 19),
            label: const Text('Payment methods & setup'),
          ),
        ],
      ),
    );
  }

  Widget _methodStatusNotice() {
    if (_channel == WalletPurchaseChannel.unsupported) {
      return const WalletNotice(
        message: 'Coin purchases are available in the Pulse Android app, the iPhone/iPad app, and on the web. This device cannot complete a coin purchase.',
        isError: true,
      );
    }
    final method = _activeMethod;
    if (method == null) {
      return WalletNotice(
        message:
            'The server did not return the ${walletChannelLabel(_channel)} payment method. Purchases are disabled until the store catalog is available.',
        isError: true,
      );
    }
    if (method['configured'] != true) {
      final name = (method['name'] as String?)?.trim();
      final summary =
          '${name == null || name.isEmpty ? walletChannelLabel(_channel) : name} is not configured on this server.';
      final reason = (method['reason'] as String?)?.trim() ?? '';
      final hint = (method['setupHint'] as String?)?.trim() ?? '';
      final parts = <String>[
        summary,
        // The server's reason is often the same sentence as the summary;
        // only add it when it carries extra detail (e.g. invalid credentials).
        if (reason.isNotEmpty && reason != summary) reason,
        if (hint.isNotEmpty) hint,
      ];
      return WalletNotice(message: parts.join(' '), isError: true);
    }
    final message = _channel == WalletPurchaseChannel.web
        ? 'Pay with ${method['name'] ?? 'card & wallet checkout'}. Coins are added only after Stripe confirms the payment by webhook.'
        : 'Pay with ${method['name'] ?? walletChannelLabel(_channel)}. Coins are added only after the store purchase is verified by the Pulse server.';
    return WalletNotice(message: message, isSuccess: true);
  }

  Widget _pendingWebCard() {
    final pending = _pendingWebPurchase!;
    final packageName = (pending['packageName'] as String?)?.trim() ?? 'Coin package';
    final reference = (pending['reference'] as String?)?.trim() ?? '';
    final total = (pending['totalCoins'] as num?)?.toInt() ?? 0;
    final price = (pending['priceLabel'] as String?)?.trim() ?? '';
    final url = (pending['checkoutUrl'] as String?)?.trim() ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _primary.withValues(alpha: 0.45), width: 1.3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Complete your payment', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
              ),
              const WalletStatusChip(status: 'PENDING'),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '$packageName \u2022 ${formatCoins(total)} coins${price.isEmpty ? '' : ' \u2022 $price'}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          if (reference.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text('Reference: $reference', style: const TextStyle(color: _muted, fontSize: 12)),
          ],
          const SizedBox(height: 8),
          const Text(
            'Finish paying in Stripe Checkout, then check the payment status. Coins are added only after Stripe confirms the payment.',
            style: TextStyle(color: _muted, fontSize: 12.5, height: 1.35),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: url.isEmpty ? null : () => _openCheckout(url),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
              ),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Open Stripe Checkout'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _checkingStatus ? null : _checkPendingWebPurchase,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
              ),
              icon: _checkingStatus
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh_rounded, size: 18),
              label: Text(_checkingStatus ? 'Checking payment status...' : 'Check payment status'),
            ),
          ),
          if (url.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    url,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _muted, fontSize: 11),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _copyCheckoutLink(url),
                  icon: const Icon(Icons.copy_rounded, size: 15),
                  label: const Text('Copy link'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _successCard() {
    final purchase = _lastCompleted!;
    final packageName = (purchase['packageName'] as String?)?.trim() ?? 'Coin package';
    final reference = (purchase['reference'] as String?)?.trim() ?? '';
    final total = (purchase['totalCoins'] as num?)?.toInt() ?? 0;
    final status = (purchase['status'] as String?)?.trim().toUpperCase() ?? 'PAID';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF7EF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1F8A5B).withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle_rounded, color: Color(0xFF1F8A5B), size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Coins added',
                        style: TextStyle(color: Color(0xFF1F8A5B), fontWeight: FontWeight.w900, fontSize: 14.5),
                      ),
                    ),
                    WalletStatusChip(status: status),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '+${formatCoins(total)} coins \u2022 $packageName',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
                if (reference.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text('Reference: $reference', style: const TextStyle(color: _muted, fontSize: 12)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
