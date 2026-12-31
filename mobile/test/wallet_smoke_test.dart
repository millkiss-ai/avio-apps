import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pulse/api/pulse_api.dart';
import 'package:pulse/screens/buy_coins_screen.dart';
import 'package:pulse/screens/payment_methods_screen.dart';
import 'package:pulse/screens/wallet_dashboard_screen.dart';
import 'package:pulse/screens/wallet_transactions_screen.dart';
import 'package:pulse/utils/coin_billing.dart';
import 'package:pulse/utils/wallet_helpers.dart';
import 'package:pulse/widgets/wallet_widgets.dart';

// ---------------------------------------------------------------------------
// Fixtures
// ---------------------------------------------------------------------------

Map<String, dynamic> _pkg({
  required String id,
  required String name,
  required int coins,
  required int bonusCoins,
  required int priceCents,
  required String priceLabel,
  required String productId,
  required String description,
  required bool popular,
}) =>
    {
      'id': id,
      'name': name,
      'coins': coins,
      'bonusCoins': bonusCoins,
      'totalCoins': coins + bonusCoins,
      'priceCents': priceCents,
      'currency': 'USD',
      'productId': productId,
      'description': description,
      'popular': popular,
      'priceLabel': priceLabel,
    };

List<Map<String, dynamic>> _packages() => [
      _pkg(
        id: 'starter',
        name: 'Starter package',
        coins: 100,
        bonusCoins: 0,
        priceCents: 99,
        priceLabel: r'$0.99',
        productId: 'pulse_coins_starter',
        description: 'A quick top-up for small gifts.',
        popular: false,
      ),
      _pkg(
        id: 'standard',
        name: 'Standard package',
        coins: 500,
        bonusCoins: 50,
        priceCents: 499,
        priceLabel: r'$4.99',
        productId: 'pulse_coins_standard',
        description: 'Everyday coins with a 10% bonus.',
        popular: true,
      ),
      _pkg(
        id: 'premium',
        name: 'Premium package',
        coins: 1200,
        bonusCoins: 180,
        priceCents: 999,
        priceLabel: r'$9.99',
        productId: 'pulse_coins_premium',
        description: 'More coins for LIVE nights, with a 15% bonus.',
        popular: false,
      ),
      _pkg(
        id: 'vip',
        name: 'VIP package',
        coins: 6500,
        bonusCoins: 1300,
        priceCents: 4999,
        priceLabel: r'$49.99',
        productId: 'pulse_coins_vip',
        description: 'Best value for big gifters, with a 20% bonus.',
        popular: false,
      ),
    ];

Map<String, dynamic> _method(String id, {required bool configured}) {
  const info = {
    'google_play': {
      'provider': 'GOOGLE_PLAY',
      'name': 'Google Play Billing',
      'shortName': 'Google Play',
      'description':
          'Buy coin packages inside the Pulse Android app with the payment method saved to your Google Play account.',
      'platforms': ['android'],
      'badge': 'Android app',
      'reason': 'Google Play Billing is not configured on this server.',
      'setupHint': 'Set GOOGLE_PLAY_PACKAGE_NAME, GOOGLE_PLAY_SERVICE_ACCOUNT_JSON in backend/.env and restart the API.',
    },
    'app_store': {
      'provider': 'APP_STORE',
      'name': 'Apple In-App Purchase',
      'shortName': 'App Store',
      'description': 'Buy coin packages inside the Pulse iPhone and iPad app using your Apple ID payment method.',
      'platforms': ['ios'],
      'badge': 'iPhone & iPad',
      'reason': 'Apple In-App Purchase is not configured on this server.',
      'setupHint': 'Set APPLE_BUNDLE_ID, APPLE_ISSUER_ID, APPLE_KEY_ID, APPLE_PRIVATE_KEY in backend/.env and restart the API.',
    },
    'web_gateway': {
      'provider': 'WEB_GATEWAY',
      'name': 'Card & wallet checkout',
      'shortName': 'Web checkout',
      'description':
          'Secure Stripe Checkout on the web with a card or supported wallet. Coins are credited only after Stripe confirms payment.',
      'platforms': ['web'],
      'badge': 'Web',
      'reason': 'Card & wallet checkout is not configured on this server.',
      'setupHint': 'Set STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET in backend/.env and restart the API.',
    },
  };
  final entry = info[id]!;
  return {
    'id': id,
    'provider': entry['provider'],
    'name': entry['name'],
    'shortName': entry['shortName'],
    'description': entry['description'],
    'platforms': entry['platforms'],
    'badge': entry['badge'],
    'configured': configured,
    'status': configured ? 'ready' : 'not_configured',
    'reason': configured ? null : entry['reason'],
    'setupHint': configured ? null : entry['setupHint'],
  };
}

List<Map<String, dynamic>> _methods({
  bool googlePlay = false,
  bool appStore = false,
  bool web = false,
}) =>
    [
      _method('google_play', configured: googlePlay),
      _method('app_store', configured: appStore),
      _method('web_gateway', configured: web),
    ];

const _sampleCountries = <Map<String, dynamic>>[
  {'code': 'NG', 'name': 'Nigeria', 'continent': 'Africa'},
  {'code': 'JP', 'name': 'Japan', 'continent': 'Asia'},
  {'code': 'GB', 'name': 'United Kingdom', 'continent': 'Europe'},
  {'code': 'US', 'name': 'United States', 'continent': 'North America'},
  {'code': 'BR', 'name': 'Brazil', 'continent': 'South America'},
  {'code': 'AU', 'name': 'Australia', 'continent': 'Oceania'},
];

Map<String, dynamic> _reward({
  required String id,
  required String title,
  required String description,
  required int coins,
  required String cadence,
  required bool claimed,
}) =>
    {
      'id': id,
      'title': title,
      'description': description,
      'coins': coins,
      'cadence': cadence,
      'period': cadence == 'daily' ? '2026-12-28' : '2026-W53',
      'status': claimed ? 'claimed' : 'available',
      'claimed': claimed,
      'claimable': !claimed,
      'claimedAt': claimed ? '2026-12-27T10:00:00.000Z' : null,
      'lastClaimedAt': claimed ? '2026-12-27T10:00:00.000Z' : null,
      'nextAvailableAt': claimed
          ? (cadence == 'daily' ? '2026-12-29T00:00:00.000Z' : '2027-01-04T00:00:00.000Z')
          : null,
    };

Map<String, dynamic> _purchasePayload({
  required String packageId,
  required String packageName,
  required int coins,
  required int bonusCoins,
  required int priceCents,
  required String priceLabel,
  required String provider,
  required String status,
  required String reference,
  bool includeCheckoutUrl = false,
}) =>
    {
      'id': 'purchase-1',
      'packageId': packageId,
      'packageName': packageName,
      'coins': coins,
      'bonusCoins': bonusCoins,
      'totalCoins': coins + bonusCoins,
      'priceCents': priceCents,
      'priceLabel': priceLabel,
      'currency': 'USD',
      'provider': provider,
      'status': status,
      'reference': reference,
      'failureReason': null,
      'createdAt': '2026-12-27T10:30:00.000Z',
      'updatedAt': '2026-12-27T10:31:00.000Z',
      'paidAt': status == 'PAID' ? '2026-12-27T10:32:00.000Z' : null,
      'refundedAt': null,
      if (includeCheckoutUrl) 'checkoutUrl': 'https://checkout.stripe.com/c/pay/test_session',
    };

Map<String, dynamic> _paidPurchaseTx() => {
      'id': 'tx-paid',
      'source': 'ledger',
      'type': 'COIN_PURCHASE',
      'direction': 'credit',
      'amount': 550,
      'balanceAfter': 800,
      'createdAt': '2026-12-27T10:30:00.000Z',
      'reference': 'PL-PAID-0001',
      'status': 'PAID',
      'counterparty': null,
      'gift': null,
      'reward': null,
      'provider': 'WEB_GATEWAY',
      'purchase': _purchasePayload(
        packageId: 'standard',
        packageName: 'Standard package',
        coins: 500,
        bonusCoins: 50,
        priceCents: 499,
        priceLabel: r'$4.99',
        provider: 'WEB_GATEWAY',
        status: 'PAID',
        reference: 'PL-PAID-0001',
      ),
    };

Map<String, dynamic> _pendingPurchaseTx({String reference = 'PL-PEND-0002'}) => {
      'id': 'purchase:pending-1',
      'source': 'purchase',
      'type': 'COIN_PURCHASE',
      'direction': 'credit',
      'amount': 550,
      'balanceAfter': null,
      'createdAt': '2026-12-27T12:00:00.000Z',
      'reference': reference,
      'status': 'PENDING',
      'counterparty': null,
      'gift': null,
      'reward': null,
      'provider': 'WEB_GATEWAY',
      'purchase': _purchasePayload(
        packageId: 'standard',
        packageName: 'Standard package',
        coins: 500,
        bonusCoins: 50,
        priceCents: 499,
        priceLabel: r'$4.99',
        provider: 'WEB_GATEWAY',
        status: 'PENDING',
        reference: reference,
        includeCheckoutUrl: true,
      ),
    };

Map<String, dynamic> _rewardTx() => {
      'id': 'tx-reward',
      'source': 'ledger',
      'type': 'REWARD',
      'direction': 'credit',
      'amount': 10,
      'balanceAfter': 260,
      'createdAt': '2026-12-28T08:00:00.000Z',
      'reference': 'reward:daily:2026-12-28',
      'status': 'COMPLETED',
      'counterparty': null,
      'gift': null,
      'purchase': null,
      'reward': {
        'id': 'daily',
        'title': 'Daily reward',
        'coins': 10,
        'period': '2026-12-28',
      },
      'provider': null,
    };

Map<String, dynamic> _giftTx({String name = 'Maya Chen', int index = 0}) => {
      'id': 'tx-gift-$index',
      'source': 'ledger',
      'type': 'GIFT_SENT',
      'direction': 'debit',
      'amount': -500,
      'balanceAfter': 300,
      'createdAt': '2026-12-27T09:00:00.000Z',
      'reference': 'send-$index',
      'status': 'COMPLETED',
      'counterparty': {'displayName': name, 'username': 'maya$index'},
      'gift': {
        'code': 'money_gun',
        'name': 'Money Gun',
        'category': 'luxury',
        'emoji': '🔫',
        'priceCoins': 500,
      },
      'purchase': null,
      'reward': null,
      'provider': null,
    };

Map<String, dynamic> _callTx() => {
      'id': 'tx-call',
      'source': 'ledger',
      'type': 'CALL_CHARGE',
      'direction': 'debit',
      'amount': -20,
      'balanceAfter': 230,
      'createdAt': '2026-12-27T11:00:00.000Z',
      'reference': 'call-1',
      'status': 'COMPLETED',
      'counterparty': null,
      'gift': null,
      'purchase': null,
      'reward': null,
      'provider': null,
    };

DioException _dioError(int status, String message) {
  final options = RequestOptions(path: '/wallet');
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response: Response(
      requestOptions: options,
      statusCode: status,
      data: {'message': message},
    ),
  );
}

// ---------------------------------------------------------------------------
// Fake API + fake store billing
// ---------------------------------------------------------------------------

class _TxRequest {
  const _TxRequest(this.type, this.take, this.skip);
  final String type;
  final int take;
  final int skip;
}

class _FakeWalletApi extends PulseApi {
  _FakeWalletApi({
    this.balance = 250,
    List<Map<String, dynamic>>? packages,
    List<Map<String, dynamic>>? methods,
    List<Map<String, dynamic>>? rewards,
    List<Map<String, dynamic>>? dashboardItems,
    List<Map<String, dynamic>>? transactions,
    this.callChargesEnabled = false,
  })  : packages = packages ?? _packages(),
        methods = methods ?? _methods(),
        rewards = rewards ?? const [],
        dashboardItems = dashboardItems ?? const [],
        transactions = transactions ?? const [];

  int balance;
  List<Map<String, dynamic>> packages;
  List<Map<String, dynamic>> methods;
  List<Map<String, dynamic>> rewards;
  List<Map<String, dynamic>> dashboardItems;
  List<Map<String, dynamic>> transactions;
  Map<String, List<Map<String, dynamic>>> transactionsByType = {};
  List<String> transactionFilters = const [
    'ALL',
    'COIN_PURCHASE',
    'GIFT_SENT',
    'GIFT_RECEIVED',
    'REWARD',
    'REFUND',
    'CALL_CHARGE',
  ];
  bool callChargesEnabled;

  int dashboardCalls = 0;
  Object? dashboardError;

  int storeCalls = 0;
  Object? storeError;

  int paymentMethodsCalls = 0;
  Object? paymentMethodsError;

  int claimCalls = 0;
  String? lastClaimId;
  Object? claimError;
  bool claimAlready = false;

  final List<_TxRequest> txRequests = [];
  Object? txError;

  int createCalls = 0;
  String? lastCreatePackageId;
  String? lastCreateProvider;
  Object? createError;
  Map<String, dynamic>? pendingPurchase;

  int purchaseStatusCalls = 0;
  String? lastStatusId;
  Object? purchaseStatusError;
  Map<String, dynamic>? purchaseStatusResponse;

  int googleCompleteCalls = 0;
  String? lastGooglePackageId;
  String? lastGoogleProductId;
  String? lastGoogleToken;
  Object? googleCompleteError;
  bool googleAlreadyProcessed = false;

  int appCompleteCalls = 0;
  String? lastAppPackageId;
  String? lastAppTransactionId;
  String? lastAppReceipt;
  Object? appCompleteError;
  bool appAlreadyProcessed = false;

  @override
  Future<Map<String, dynamic>> getWalletDashboard() async {
    dashboardCalls++;
    if (dashboardError != null) throw dashboardError!;
    final available = rewards.where((r) => r['claimable'] == true).toList();
    return {
      'balance': balance,
      'walletUpdatedAt': '2026-12-28T10:00:00.000Z',
      'rewards': {
        'items': rewards,
        'availableCount': available.length,
        'availableCoins': available.fold<int>(
          0,
          (sum, r) => sum + ((r['coins'] as num?)?.toInt() ?? 0),
        ),
      },
      'recentTransactions': dashboardItems,
      'recentTotal': dashboardItems.length,
      'features': {'callChargesEnabled': callChargesEnabled},
    };
  }

  @override
  Future<Map<String, dynamic>> getDiamondDashboard() async {
    return {
      'wallet': {'balance': 0, 'pending': 0, 'lifetimeEarned': 0, 'lifetimeWithdrawn': 0},
      'conversion': {
        'diamondsPerUsd': 5000,
        'minWithdrawalDiamonds': 5000,
        'minWithdrawalUsdCents': 100,
        'withdrawalFeeBps': 0,
        'balanceUsdCents': 0,
      },
      'eligibility': {'isWoman': false, 'canEarn': false, 'canWithdraw': false},
      'rules': {
        'withdrawalsEnabled': true,
        'requireKyc': true,
        'payoutMethods': <Map<String, dynamic>>[],
        'payoutNote': '',
        'chatRateCoins': 30,
        'voiceRateCoinsPerMinute': 250,
        'videoRateCoinsPerMinute': 1000,
        'diamondEarnBps': 5000,
        'diamondEarnPercent': 50,
        'billingEnabled': true,
      },
      'kyc': null,
      'withdrawals': <Map<String, dynamic>>[],
      'recentTransactions': <Map<String, dynamic>>[],
    };
  }

  @override
  Future<Map<String, dynamic>> getWalletStore() async {
    storeCalls++;
    if (storeError != null) throw storeError!;
    return {
      'balance': balance,
      'packages': packages,
      'currency': 'USD',
      'note':
          'Coin packages are priced in USD. Google Play and the App Store charge in your local currency using their store price tiers; web card payments are processed by Stripe Checkout.',
      'paymentMethodsNote':
          'Google Play Billing is used inside the Android app, Apple In-App Purchase inside the iOS app, and Stripe Checkout for web purchases.',
      'methods': methods,
      'launchCountries': _sampleCountries,
      'features': {'callChargesEnabled': callChargesEnabled},
    };
  }

  @override
  Future<Map<String, dynamic>> getPaymentMethods() async {
    paymentMethodsCalls++;
    if (paymentMethodsError != null) throw paymentMethodsError!;
    return {
      'methods': methods,
      'launchCountries': _sampleCountries,
      'note':
          'Google Play Billing is used inside the Android app, Apple In-App Purchase inside the iOS app, and Stripe Checkout for web purchases. App-store prices follow the local store tier; the USD package list price is shown for reference.',
      'features': {'callChargesEnabled': callChargesEnabled},
    };
  }

  @override
  Future<Map<String, dynamic>> claimWalletReward(String rewardId) async {
    claimCalls++;
    lastClaimId = rewardId;
    if (claimError != null) throw claimError!;
    if (claimAlready) {
      return {
        'rewardId': rewardId,
        'claimed': false,
        'alreadyClaimed': true,
        'coins': 0,
        'balance': balance,
      };
    }
    final index = rewards.indexWhere((r) => r['id'] == rewardId);
    final coins = index >= 0 ? (rewards[index]['coins'] as num).toInt() : 0;
    balance += coins;
    if (index >= 0) {
      final updated = [...rewards];
      updated[index] = {
        ...rewards[index],
        'status': 'claimed',
        'claimed': true,
        'claimable': false,
        'claimedAt': '2026-12-28T10:00:00.000Z',
        'nextAvailableAt': '2026-12-29T00:00:00.000Z',
      };
      rewards = updated;
    }
    return {
      'rewardId': rewardId,
      'claimed': true,
      'alreadyClaimed': false,
      'coins': coins,
      'balance': balance,
    };
  }

  @override
  Future<Map<String, dynamic>> getWalletTransactions({
    String type = 'ALL',
    int take = 30,
    int skip = 0,
  }) async {
    txRequests.add(_TxRequest(type, take, skip));
    if (txError != null) throw txError!;
    final source = transactionsByType[type] ??
        transactions
            .where((item) => type == 'ALL' || item['type'] == type)
            .toList();
    final slice = source.skip(skip).take(take).toList();
    return {
      'balance': balance,
      'type': type,
      'take': take,
      'skip': skip,
      'total': source.length,
      'hasMore': skip + slice.length < source.length,
      'filters': transactionFilters,
      'features': {'callChargesEnabled': callChargesEnabled},
      'items': slice,
    };
  }

  @override
  Future<Map<String, dynamic>> createCoinPurchase({
    required String packageId,
    String provider = 'WEB_GATEWAY',
  }) async {
    createCalls++;
    lastCreatePackageId = packageId;
    lastCreateProvider = provider;
    if (createError != null) throw createError!;
    final pkg = packages.firstWhere((p) => p['id'] == packageId);
    final purchase = _purchasePayload(
      packageId: packageId,
      packageName: pkg['name'] as String,
      coins: (pkg['coins'] as num).toInt(),
      bonusCoins: (pkg['bonusCoins'] as num).toInt(),
      priceCents: (pkg['priceCents'] as num).toInt(),
      priceLabel: pkg['priceLabel'] as String,
      provider: provider,
      status: 'PENDING',
      reference: 'PL-TEST-0001',
      includeCheckoutUrl: true,
    );
    pendingPurchase = purchase;
    return {
      'purchase': purchase,
      'checkoutUrl': purchase['checkoutUrl'],
      'balance': balance,
    };
  }

  @override
  Future<Map<String, dynamic>> getCoinPurchase(String idOrReference) async {
    purchaseStatusCalls++;
    lastStatusId = idOrReference;
    if (purchaseStatusError != null) throw purchaseStatusError!;
    final configured = purchaseStatusResponse;
    if (configured != null) {
      final purchase = Map<String, dynamic>.from(configured['purchase'] as Map);
      final wasPending = (pendingPurchase?['status'] as String?)?.toUpperCase() == 'PENDING';
      final isPaid = (purchase['status'] as String?)?.toUpperCase() == 'PAID';
      if (wasPending && isPaid) {
        balance += (purchase['totalCoins'] as num).toInt();
      }
      pendingPurchase = purchase;
      return {'purchase': purchase, 'balance': balance};
    }
    final existing = pendingPurchase;
    if (existing == null) throw StateError('No purchase was created in the fake API.');
    return {'purchase': existing, 'balance': balance};
  }

  @override
  Future<Map<String, dynamic>> completeGooglePlayPurchase({
    required String packageId,
    required String purchaseToken,
    String? productId,
  }) async {
    googleCompleteCalls++;
    lastGooglePackageId = packageId;
    lastGoogleProductId = productId;
    lastGoogleToken = purchaseToken;
    if (googleCompleteError != null) throw googleCompleteError!;
    final pkg = packages.firstWhere((p) => p['id'] == packageId);
    final purchase = _purchasePayload(
      packageId: packageId,
      packageName: pkg['name'] as String,
      coins: (pkg['coins'] as num).toInt(),
      bonusCoins: (pkg['bonusCoins'] as num).toInt(),
      priceCents: (pkg['priceCents'] as num).toInt(),
      priceLabel: pkg['priceLabel'] as String,
      provider: 'GOOGLE_PLAY',
      status: 'PAID',
      reference: 'PL-GP-0001',
    );
    if (!googleAlreadyProcessed) {
      balance += (purchase['totalCoins'] as num).toInt();
    }
    return {
      'purchase': purchase,
      'balance': balance,
      'alreadyProcessed': googleAlreadyProcessed,
    };
  }

  @override
  Future<Map<String, dynamic>> completeAppStorePurchase({
    required String packageId,
    String transactionId = '',
    String receipt = '',
  }) async {
    appCompleteCalls++;
    lastAppPackageId = packageId;
    lastAppTransactionId = transactionId;
    lastAppReceipt = receipt;
    if (appCompleteError != null) throw appCompleteError!;
    final pkg = packages.firstWhere((p) => p['id'] == packageId);
    final purchase = _purchasePayload(
      packageId: packageId,
      packageName: pkg['name'] as String,
      coins: (pkg['coins'] as num).toInt(),
      bonusCoins: (pkg['bonusCoins'] as num).toInt(),
      priceCents: (pkg['priceCents'] as num).toInt(),
      priceLabel: pkg['priceLabel'] as String,
      provider: 'APP_STORE',
      status: 'PAID',
      reference: 'PL-AS-0001',
    );
    if (!appAlreadyProcessed) {
      balance += (purchase['totalCoins'] as num).toInt();
    }
    return {
      'purchase': purchase,
      'balance': balance,
      'alreadyProcessed': appAlreadyProcessed,
    };
  }
}

class _FakeBilling implements CoinBilling {
  _FakeBilling({this.provider = 'GOOGLE_PLAY', this.storeLabel = 'Google Play'});

  @override
  final String provider;

  @override
  final String storeLabel;

  @override
  bool supported = true;

  final StreamController<StorePurchase> _controller = StreamController<StorePurchase>.broadcast();

  int initializeCalls = 0;
  final List<String> boughtProductIds = [];
  final List<StorePurchase> finished = [];
  String? buyError;

  @override
  Stream<StorePurchase> get purchases => _controller.stream;

  @override
  Future<void> initialize() async {
    initializeCalls++;
  }

  @override
  Future<String?> buyConsumable(String productId) async {
    boughtProductIds.add(productId);
    return buyError;
  }

  @override
  Future<void> finishPurchase(StorePurchase purchase) async {
    finished.add(purchase);
  }

  void emit(StorePurchase event) {
    _controller.add(event);
  }

  @override
  void dispose() {
    unawaited(_controller.close());
  }
}

// ---------------------------------------------------------------------------
// Test helpers
// ---------------------------------------------------------------------------

Widget _wrap(PulseApi api, Widget screen) {
  return ChangeNotifierProvider<PulseApi>.value(
    value: api,
    child: MaterialApp(home: screen),
  );
}

void _useLargeSurface(WidgetTester tester, {Size size = const Size(900, 2400)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpLoad(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 20));
  await tester.pump(const Duration(milliseconds: 20));
}

Finder _packageBuyButton(String packageId, String label) => find.descendant(
      of: find.byKey(ValueKey('coin-package-$packageId')),
      matching: find.text(label),
    );

Finder _packageButton(String packageId) => find.descendant(
      of: find.byKey(ValueKey('coin-package-$packageId')),
      matching: find.byType(FilledButton),
    );

void main() {
  group('WalletDashboardScreen (Page 39)', () {
    testWidgets('shows real balance, rewards and recent transactions, and claims a reward', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(
        balance: 250,
        rewards: [
          _reward(
            id: 'daily',
            title: 'Daily reward',
            description: 'Claim 10 free coins once each day (UTC).',
            coins: 10,
            cadence: 'daily',
            claimed: false,
          ),
          _reward(
            id: 'weekly',
            title: 'Weekly reward',
            description: 'Claim 50 free coins once each week (UTC).',
            coins: 50,
            cadence: 'weekly',
            claimed: true,
          ),
        ],
        dashboardItems: [_paidPurchaseTx()],
      );

      await tester.pumpWidget(_wrap(api, const WalletDashboardScreen()));
      await _pumpLoad(tester);

      expect(find.text('Coins & wallet'), findsOneWidget);
      expect(find.text('250 coins'), findsOneWidget);
      expect(find.textContaining('1 reward ready'), findsOneWidget);
      expect(find.text('Daily reward'), findsOneWidget);
      expect(find.text('Claim +10'), findsOneWidget);
      expect(find.text('Weekly reward'), findsOneWidget);
      expect(find.text('Claim +50'), findsNothing);
      expect(find.textContaining('Coin purchase'), findsOneWidget);
      expect(find.text('+550'), findsOneWidget);
      expect(find.text('Paid'), findsOneWidget);
      expect(find.textContaining('Call charging is not enabled yet'), findsOneWidget);

      await tester.tap(find.text('Claim +10'));
      await _pumpLoad(tester);

      expect(api.claimCalls, 1);
      expect(api.lastClaimId, 'daily');
      expect(api.dashboardCalls, 2);
      expect(find.text('260 coins'), findsOneWidget);
      expect(find.text('Claim +10'), findsNothing);
      expect(find.text('Claimed 10 coins.'), findsOneWidget);
    });

    testWidgets('does not credit coins when claiming fails and shows the API error', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(
        balance: 250,
        rewards: [
          _reward(
            id: 'daily',
            title: 'Daily reward',
            description: 'Claim 10 free coins once each day (UTC).',
            coins: 10,
            cadence: 'daily',
            claimed: false,
          ),
        ],
      )..claimError = _dioError(409, 'Reward already claimed for this period');

      await tester.pumpWidget(_wrap(api, const WalletDashboardScreen()));
      await _pumpLoad(tester);

      await tester.tap(find.text('Claim +10'));
      await _pumpLoad(tester);

      expect(find.text('Reward already claimed for this period'), findsOneWidget);
      expect(find.text('250 coins'), findsOneWidget);
      expect(find.text('260 coins'), findsNothing);
      expect(find.text('Claim +10'), findsOneWidget);
    });

    testWidgets('shows a real error state and retries the dashboard load', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(balance: 250)
        ..dashboardError = _dioError(503, 'Wallet service is temporarily unavailable');

      await tester.pumpWidget(_wrap(api, const WalletDashboardScreen()));
      await _pumpLoad(tester);

      expect(find.text('Wallet service is temporarily unavailable'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('250 coins'), findsNothing);

      api.dashboardError = null;
      await tester.tap(find.text('Try again'));
      await _pumpLoad(tester);

      expect(api.dashboardCalls, 2);
      expect(find.text('250 coins'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
    });
  });

  group('BuyCoinsScreen (Page 40)', () {
    testWidgets('lists all server coin packages with prices and quantities', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(balance: 250, methods: _methods(web: true));

      await tester.pumpWidget(_wrap(api, const BuyCoinsScreen(channelOverride: WalletPurchaseChannel.web)));
      await _pumpLoad(tester);

      expect(find.text('Starter package'), findsOneWidget);
      expect(find.text('Standard package'), findsOneWidget);
      expect(find.text('Premium package'), findsOneWidget);
      expect(find.text('VIP package'), findsOneWidget);
      expect(find.text(r'$0.99'), findsOneWidget);
      expect(find.text(r'$4.99'), findsOneWidget);
      expect(find.text(r'$9.99'), findsOneWidget);
      expect(find.text(r'$49.99'), findsOneWidget);
      expect(find.text('100 coins'), findsOneWidget);
      expect(find.text('550 coins'), findsOneWidget);
      expect(find.text('1,380 coins'), findsOneWidget);
      expect(find.text('7,800 coins'), findsOneWidget);
      expect(find.text('Most popular'), findsOneWidget);
      expect(find.text('+50 bonus'), findsOneWidget);
      expect(find.text('Buy with card'), findsNWidgets(4));
      expect(find.textContaining('Web card checkout is used for purchases'), findsOneWidget);
    });

    testWidgets('web checkout stays pending until the server reports PAID, then credits coins', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(balance: 500, methods: _methods(web: true));

      await tester.pumpWidget(_wrap(api, const BuyCoinsScreen(channelOverride: WalletPurchaseChannel.web)));
      await _pumpLoad(tester);

      await tester.tap(_packageBuyButton('standard', 'Buy with card'));
      await _pumpLoad(tester);

      expect(api.createCalls, 1);
      expect(api.lastCreatePackageId, 'standard');
      expect(api.lastCreateProvider, 'WEB_GATEWAY');
      expect(find.text('Complete your payment'), findsOneWidget);
      expect(find.text('Reference: PL-TEST-0001'), findsOneWidget);
      expect(find.text('Open Stripe Checkout'), findsOneWidget);
      // A pending checkout does not block starting another order; it stays
      // visible at the top with its own status check until paid or failed.
      expect(find.text('Buy with card'), findsNWidgets(4));
      expect(tester.widget<FilledButton>(_packageButton('starter')).onPressed, isNotNull);
      expect(find.text('Coins added'), findsNothing);
      // Coins are NOT credited just because the order was created.
      expect(find.text('500 coins'), findsOneWidget);

      final paid = {...api.pendingPurchase!, 'status': 'PAID'};
      paid.remove('checkoutUrl');
      api.purchaseStatusResponse = {'purchase': paid};
      await tester.tap(find.text('Check payment status'));
      await _pumpLoad(tester);

      expect(api.purchaseStatusCalls, 1);
      expect(api.lastStatusId, 'purchase-1');
      expect(find.text('Complete your payment'), findsNothing);
      expect(find.text('Coins added'), findsOneWidget);
      expect(find.textContaining('+550 coins'), findsOneWidget);
      expect(find.text('1,050 coins'), findsOneWidget);
      expect(find.text('Payment confirmed. 550 coins added to your wallet.'), findsOneWidget);
    });

    testWidgets('web purchase keeps showing pending when the server still reports PENDING', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(balance: 500, methods: _methods(web: true));

      await tester.pumpWidget(_wrap(api, const BuyCoinsScreen(channelOverride: WalletPurchaseChannel.web)));
      await _pumpLoad(tester);

      await tester.tap(_packageBuyButton('starter', 'Buy with card'));
      await _pumpLoad(tester);
      api.purchaseStatusResponse = {'purchase': api.pendingPurchase!};
      await tester.tap(find.text('Check payment status'));
      await _pumpLoad(tester);

      expect(find.text('Complete your payment'), findsOneWidget);
      expect(find.text('Coins added'), findsNothing);
      expect(find.text('500 coins'), findsOneWidget);
      expect(
        find.text('Payment is still pending. Finish paying in Stripe Checkout, then check again.'),
        findsOneWidget,
      );
    });

    testWidgets('web purchase reports a failed payment and never credits coins', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(balance: 500, methods: _methods(web: true));

      await tester.pumpWidget(_wrap(api, const BuyCoinsScreen(channelOverride: WalletPurchaseChannel.web)));
      await _pumpLoad(tester);

      await tester.tap(_packageBuyButton('standard', 'Buy with card'));
      await _pumpLoad(tester);
      api.purchaseStatusResponse = {
        'purchase': {
          ...api.pendingPurchase!,
          'status': 'FAILED',
          'failureReason': 'Card was declined',
        }..remove('checkoutUrl'),
      };
      await tester.tap(find.text('Check payment status'));
      await _pumpLoad(tester);

      expect(find.text('Complete your payment'), findsNothing);
      expect(find.text('Coins added'), findsNothing);
      expect(find.text('500 coins'), findsOneWidget);
      expect(find.textContaining('Payment failed: Card was declined'), findsOneWidget);
    });

    testWidgets('web purchase disables buying when the server payment method is not configured', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(balance: 250, methods: _methods());

      await tester.pumpWidget(_wrap(api, const BuyCoinsScreen(channelOverride: WalletPurchaseChannel.web)));
      await _pumpLoad(tester);

      expect(
        find.text(
          'Card & wallet checkout is not configured on this server. '
          'Set STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET in backend/.env and restart the API.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Set STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET'), findsOneWidget);
      expect(find.text('Not configured'), findsNWidgets(4));
      expect(find.text('Buy with card'), findsNothing);
      for (final id in ['starter', 'standard', 'premium', 'vip']) {
        final button = tester.widget<FilledButton>(_packageButton(id));
        expect(button.onPressed, isNull, reason: id);
      }
      expect(api.createCalls, 0);
    });

    testWidgets('web purchase surfaces the real 503 error and does not fake success', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(balance: 500, methods: _methods(web: true))
        ..createError = _dioError(
          503,
          'Card & wallet checkout is not configured. Set STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET in backend/.env and restart the API.',
        );

      await tester.pumpWidget(_wrap(api, const BuyCoinsScreen(channelOverride: WalletPurchaseChannel.web)));
      await _pumpLoad(tester);

      await tester.tap(_packageBuyButton('standard', 'Buy with card'));
      await _pumpLoad(tester);

      expect(api.createCalls, 1);
      expect(find.textContaining('Card & wallet checkout is not configured. Set STRIPE_SECRET_KEY'), findsOneWidget);
      expect(find.text('Complete your payment'), findsNothing);
      expect(find.text('Coins added'), findsNothing);
      expect(find.text('500 coins'), findsOneWidget);
      expect(find.text('Buy with card'), findsNWidgets(4));
    });

    testWidgets('Google Play purchase is verified server-side before coins are credited and duplicate events are ignored',
        (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(balance: 500, methods: _methods(googlePlay: true));
      final billing = _FakeBilling();
      addTearDown(billing.dispose);

      await tester.pumpWidget(
        _wrap(
          api,
          BuyCoinsScreen(channelOverride: WalletPurchaseChannel.googlePlay, billing: billing),
        ),
      );
      await _pumpLoad(tester);

      expect(billing.initializeCalls, 1);
      expect(find.text('Buy with Google Play'), findsNWidgets(4));

      await tester.tap(_packageBuyButton('standard', 'Buy with Google Play'));
      await _pumpLoad(tester);

      expect(billing.boughtProductIds, ['pulse_coins_standard']);
      expect(find.textContaining('Waiting for Google Play to confirm your purchase'), findsOneWidget);
      expect(api.googleCompleteCalls, 0);
      expect(find.text('Coins added'), findsNothing);
      expect(find.text('500 coins'), findsOneWidget);

      const event = StorePurchase(
        status: StorePurchaseStatus.purchased,
        provider: 'GOOGLE_PLAY',
        productId: 'pulse_coins_standard',
        purchaseToken: 'gp-token-123',
        receipt: 'gp-token-123',
      );
      billing.emit(event);
      await _pumpLoad(tester);

      expect(api.googleCompleteCalls, 1);
      expect(api.lastGooglePackageId, 'standard');
      expect(api.lastGoogleProductId, 'pulse_coins_standard');
      expect(api.lastGoogleToken, 'gp-token-123');
      expect(api.appCompleteCalls, 0);
      expect(billing.finished.length, 1);
      expect(find.text('Coins added'), findsOneWidget);
      expect(find.textContaining('+550 coins'), findsOneWidget);
      expect(find.text('1,050 coins'), findsOneWidget);
      expect(find.text('Added 550 coins to your wallet.'), findsOneWidget);

      // Re-delivering the same store event must not call the server again.
      billing.emit(event);
      await _pumpLoad(tester);
      expect(api.googleCompleteCalls, 1);
      expect(find.text('1,050 coins'), findsOneWidget);
    });

    testWidgets('failed Google Play verification keeps the purchase for retry and credits nothing until it succeeds',
        (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(balance: 500, methods: _methods(googlePlay: true))
        ..googleCompleteError = _dioError(
          503,
          'Google Play Billing is not configured. Set GOOGLE_PLAY_PACKAGE_NAME, GOOGLE_PLAY_SERVICE_ACCOUNT_JSON in backend/.env and restart the API.',
        );
      final billing = _FakeBilling();
      addTearDown(billing.dispose);

      await tester.pumpWidget(
        _wrap(
          api,
          BuyCoinsScreen(channelOverride: WalletPurchaseChannel.googlePlay, billing: billing),
        ),
      );
      await _pumpLoad(tester);

      await tester.tap(_packageBuyButton('standard', 'Buy with Google Play'));
      await _pumpLoad(tester);
      billing.emit(
        const StorePurchase(
          status: StorePurchaseStatus.purchased,
          provider: 'GOOGLE_PLAY',
          productId: 'pulse_coins_standard',
          purchaseToken: 'gp-token-retry',
          receipt: 'gp-token-retry',
        ),
      );
      await _pumpLoad(tester);

      expect(api.googleCompleteCalls, 1);
      expect(billing.finished, isEmpty);
      expect(find.textContaining('Google Play Billing is not configured.'), findsOneWidget);
      expect(find.text('Retry verification'), findsOneWidget);
      expect(find.text('Coins added'), findsNothing);
      expect(find.text('500 coins'), findsOneWidget);

      api.googleCompleteError = null;
      await tester.tap(find.text('Retry verification'));
      await _pumpLoad(tester);

      expect(api.googleCompleteCalls, 2);
      expect(api.lastGoogleToken, 'gp-token-retry');
      expect(billing.finished.length, 1);
      expect(find.text('Coins added'), findsOneWidget);
      expect(find.text('1,050 coins'), findsOneWidget);
      expect(find.text('Retry verification'), findsNothing);
    });

    testWidgets('cancelled store purchase credits nothing and restores the buy buttons', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(balance: 500, methods: _methods(googlePlay: true));
      final billing = _FakeBilling();
      addTearDown(billing.dispose);

      await tester.pumpWidget(
        _wrap(
          api,
          BuyCoinsScreen(channelOverride: WalletPurchaseChannel.googlePlay, billing: billing),
        ),
      );
      await _pumpLoad(tester);

      await tester.tap(_packageBuyButton('starter', 'Buy with Google Play'));
      await _pumpLoad(tester);
      expect(billing.boughtProductIds, ['pulse_coins_starter']);

      billing.emit(
        const StorePurchase(
          status: StorePurchaseStatus.cancelled,
          provider: 'GOOGLE_PLAY',
          productId: 'pulse_coins_starter',
        ),
      );
      await _pumpLoad(tester);

      expect(api.googleCompleteCalls, 0);
      expect(find.text('Purchase cancelled. No coins were added.'), findsOneWidget);
      expect(find.text('Coins added'), findsNothing);
      expect(find.text('500 coins'), findsOneWidget);
      expect(find.text('Buy with Google Play'), findsNWidgets(4));
    });

    testWidgets('unknown store product is rejected honestly without calling the server', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(balance: 500, methods: _methods(googlePlay: true));
      final billing = _FakeBilling();
      addTearDown(billing.dispose);

      await tester.pumpWidget(
        _wrap(
          api,
          BuyCoinsScreen(channelOverride: WalletPurchaseChannel.googlePlay, billing: billing),
        ),
      );
      await _pumpLoad(tester);

      await tester.tap(_packageBuyButton('starter', 'Buy with Google Play'));
      await _pumpLoad(tester);
      billing.emit(
        const StorePurchase(
          status: StorePurchaseStatus.purchased,
          provider: 'GOOGLE_PLAY',
          productId: 'pulse_coins_mystery',
          purchaseToken: 'gp-token-mystery',
          receipt: 'gp-token-mystery',
        ),
      );
      await _pumpLoad(tester);

      expect(api.googleCompleteCalls, 0);
      expect(billing.finished, isEmpty);
      expect(find.textContaining('not part of the Pulse coin store'), findsOneWidget);
      expect(find.text('Coins added'), findsNothing);
      expect(find.text('500 coins'), findsOneWidget);
    });

    testWidgets('Apple In-App Purchase sends transaction id and receipt, credits after verification and finishes the purchase',
        (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(balance: 500, methods: _methods(appStore: true));
      final billing = _FakeBilling(provider: 'APP_STORE', storeLabel: 'App Store');
      addTearDown(billing.dispose);

      await tester.pumpWidget(
        _wrap(
          api,
          BuyCoinsScreen(channelOverride: WalletPurchaseChannel.appStore, billing: billing),
        ),
      );
      await _pumpLoad(tester);

      expect(find.text('Buy with App Store'), findsNWidgets(4));
      await tester.tap(_packageBuyButton('standard', 'Buy with App Store'));
      await _pumpLoad(tester);
      expect(billing.boughtProductIds, ['pulse_coins_standard']);

      billing.emit(
        const StorePurchase(
          status: StorePurchaseStatus.purchased,
          provider: 'APP_STORE',
          productId: 'pulse_coins_standard',
          transactionId: '2000000123',
          receipt: 'jws.receipt.value',
        ),
      );
      await _pumpLoad(tester);

      expect(api.appCompleteCalls, 1);
      expect(api.lastAppPackageId, 'standard');
      expect(api.lastAppTransactionId, '2000000123');
      expect(api.lastAppReceipt, 'jws.receipt.value');
      expect(api.googleCompleteCalls, 0);
      expect(billing.finished.length, 1);
      expect(billing.finished.single.transactionId, '2000000123');
      expect(find.text('Coins added'), findsOneWidget);
      expect(find.text('1,050 coins'), findsOneWidget);
      expect(find.text('Added 550 coins to your wallet.'), findsOneWidget);
    });

    testWidgets('unsupported device shows an honest notice instead of a buy button', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(balance: 250, methods: _methods(web: true));

      await tester.pumpWidget(_wrap(api, const BuyCoinsScreen(channelOverride: WalletPurchaseChannel.unsupported)));
      await _pumpLoad(tester);

      expect(find.textContaining('Coin purchases are available in the Pulse Android app'), findsOneWidget);
      expect(find.text('Unavailable'), findsNWidgets(4));
      for (final id in ['starter', 'standard', 'premium', 'vip']) {
        expect(tester.widget<FilledButton>(_packageButton(id)).onPressed, isNull, reason: id);
      }
    });
  });

  group('WalletTransactionsScreen (Page 41)', () {
    testWidgets('shows purchases, rewards and gifts with status/reference and hides call charges when disabled',
        (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(
        balance: 800,
        transactions: [_paidPurchaseTx(), _pendingPurchaseTx(), _rewardTx(), _giftTx()],
      );

      await tester.pumpWidget(_wrap(api, const WalletTransactionsScreen()));
      await _pumpLoad(tester);

      expect(find.text('4 transactions'), findsOneWidget);
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Purchases'), findsOneWidget);
      expect(find.text('Gifts sent'), findsOneWidget);
      expect(find.text('Gifts received'), findsOneWidget);
      expect(find.text('Rewards'), findsOneWidget);
      expect(find.text('Refunds'), findsOneWidget);
      expect(find.text('Call charges'), findsNothing);
      expect(find.textContaining('Call charging is not enabled yet'), findsOneWidget);

      expect(find.text('Coin purchase \u2022 Standard package'), findsNWidgets(2));
      expect(find.text('+550'), findsOneWidget);
      expect(find.text('Not credited'), findsOneWidget);
      expect(find.text('Daily reward'), findsOneWidget);
      expect(find.text('+10'), findsOneWidget);
      expect(find.text('Gift sent to Maya Chen'), findsOneWidget);
      expect(find.text('-500'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Paid'), findsOneWidget);
      expect(find.text('Completed'), findsNWidgets(2));
      expect(find.textContaining('550 coins not credited'), findsOneWidget);
      expect(find.textContaining('Ref PL-PAID-0001'), findsOneWidget);
      expect(find.textContaining('Ref PL-PEND-0002'), findsOneWidget);
      expect(find.textContaining('Period 2026-12-28'), findsOneWidget);
      expect(find.textContaining('Money Gun'), findsOneWidget);

      // Filtering calls the API with the selected type.
      await tester.tap(find.text('Rewards'));
      await _pumpLoad(tester);
      expect(api.txRequests.last.type, 'REWARD');
      expect(find.text('Daily reward'), findsOneWidget);
      expect(find.text('Gift sent to Maya Chen'), findsNothing);
      expect(find.text('Coin purchase \u2022 Standard package'), findsNothing);
      expect(find.textContaining('1 transaction \u2022 Rewards'), findsOneWidget);
    });

    testWidgets('transaction details sheet shows package, provider and reference; pending order offers checkout link',
        (tester) async {
      _useLargeSurface(tester);
      final platformCalls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          platformCalls.add(call);
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });
      final api = _FakeWalletApi(
        balance: 800,
        transactions: [_paidPurchaseTx(), _pendingPurchaseTx()],
      );

      await tester.pumpWidget(_wrap(api, const WalletTransactionsScreen()));
      await _pumpLoad(tester);

      await tester.tap(find.text('+550'));
      await tester.pumpAndSettle();

      expect(find.text('Copy reference'), findsOneWidget);
      expect(find.text('Refresh status'), findsOneWidget);
      expect(find.text('Package'), findsOneWidget);
      expect(find.textContaining('500 + 50 bonus = 550 coins'), findsOneWidget);
      expect(find.textContaining(r'$4.99'), findsWidgets);
      expect(find.text('Provider'), findsOneWidget);
      expect(find.text('Transaction reference copied.'), findsNothing);

      await tester.tap(find.text('Copy reference'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        platformCalls.any(
          (call) =>
              call.method == 'Clipboard.setData' &&
              call.arguments is Map &&
              (call.arguments as Map)['text'] == 'PL-PAID-0001',
        ),
        isTrue,
      );
      expect(find.text('Transaction reference copied.'), findsOneWidget);

      Navigator.of(tester.element(find.text('Copy reference'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Not credited'));
      await tester.pumpAndSettle();

      expect(find.text('Open Stripe Checkout'), findsOneWidget);
      expect(find.textContaining('https://checkout.stripe.com/c/pay/test_session'), findsNothing);
      expect(find.text('Pending'), findsWidgets);
    });

    testWidgets('shows the call-charge filter and rows only when the server enables call charging', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(
        balance: 230,
        callChargesEnabled: true,
        transactions: [_rewardTx()],
      )..transactionsByType = {
          'CALL_CHARGE': [_callTx()],
        };

      await tester.pumpWidget(_wrap(api, const WalletTransactionsScreen()));
      await _pumpLoad(tester);

      expect(find.textContaining('Call charges are enabled.'), findsOneWidget);

      // The horizontal filter strip is lazy; scroll it to reveal the last chip.
      await tester.drag(find.byType(ListView).first, const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(find.text('Call charges'), findsOneWidget);
      await tester.tap(find.text('Call charges'));
      await _pumpLoad(tester);

      expect(api.txRequests.last.type, 'CALL_CHARGE');
      expect(find.text('Call charge'), findsOneWidget);
      expect(find.text('-20'), findsOneWidget);
      expect(find.textContaining('call-1'), findsOneWidget);
    });

    testWidgets('loads additional pages with skip/hasMore and then reports the full total', (tester) async {
      _useLargeSurface(tester);
      final many = [for (var i = 0; i < 25; i++) _giftTx(name: 'User $i', index: i)];
      final api = _FakeWalletApi(balance: 300, transactions: many);

      await tester.pumpWidget(_wrap(api, const WalletTransactionsScreen()));
      await _pumpLoad(tester);

      expect(api.txRequests.length, 1);
      expect(api.txRequests.first.skip, 0);
      expect(api.txRequests.first.take, 20);
      expect(find.textContaining('25 transactions'), findsOneWidget);

      final list = find.descendant(
        of: find.byType(RefreshIndicator),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(find.text('Load more'), 400, scrollable: list.first);
      await tester.tap(find.text('Load more'));
      await _pumpLoad(tester);

      expect(api.txRequests.length, 2);
      expect(api.txRequests.last.skip, 20);
      await tester.scrollUntilVisible(find.text('Showing all 25 transactions'), 400, scrollable: list.first);
      expect(find.text('Showing all 25 transactions'), findsOneWidget);
      expect(find.text('Gift sent to User 24'), findsOneWidget);
    });

    testWidgets('shows an honest error and retries', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(balance: 250, transactions: [_rewardTx()])
        ..txError = _dioError(500, 'Could not read wallet ledger');

      await tester.pumpWidget(_wrap(api, const WalletTransactionsScreen()));
      await _pumpLoad(tester);

      expect(find.text('Could not read wallet ledger'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      api.txError = null;
      await tester.tap(find.text('Try again'));
      await _pumpLoad(tester);

      expect(find.text('Daily reward'), findsOneWidget);
      expect(api.txRequests.length, 2);
    });
  });

  group('PaymentMethodsScreen (Page 42)', () {
    testWidgets('shows Google Play, App Store and web checkout with real configured status and worldwide coverage',
        (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(
        balance: 250,
        methods: _methods(googlePlay: true),
        callChargesEnabled: false,
      );

      await tester.pumpWidget(_wrap(api, const PaymentMethodsScreen()));
      await _pumpLoad(tester);

      expect(find.textContaining('1 of 3 payment methods are connected on this server.'), findsOneWidget);
      expect(find.text('Google Play Billing'), findsOneWidget);
      expect(find.text('Apple In-App Purchase'), findsOneWidget);
      expect(find.text('Card & wallet checkout'), findsOneWidget);
      expect(find.text('Ready'), findsOneWidget);
      expect(find.text('Not configured'), findsNWidgets(2));
      expect(find.textContaining('Connected on the server.'), findsOneWidget);
      expect(find.text('Apple In-App Purchase is not configured on this server.'), findsOneWidget);
      expect(find.textContaining('Set APPLE_BUNDLE_ID'), findsOneWidget);
      expect(find.text('Card & wallet checkout is not configured on this server.'), findsOneWidget);
      expect(find.textContaining('Set STRIPE_SECRET_KEY'), findsOneWidget);

      // Worldwide coverage: all continents are listed and countries expand on tap.
      expect(find.text('Available worldwide'), findsOneWidget);
      expect(
        find.textContaining('available in all 6 countries across 6 continents'),
        findsOneWidget,
      );
      for (final continent in ['Africa', 'Asia', 'Europe', 'North America', 'South America', 'Oceania']) {
        expect(find.text(continent), findsOneWidget, reason: continent);
      }
      expect(find.text('United States (US)'), findsNothing);
      await tester.tap(find.text('North America'));
      await tester.pumpAndSettle();
      expect(find.text('United States (US)'), findsOneWidget);
      await tester.tap(find.text('Europe'));
      await tester.pumpAndSettle();
      expect(find.text('United Kingdom (GB)'), findsOneWidget);
      await tester.tap(find.text('Asia'));
      await tester.pumpAndSettle();
      expect(find.text('Japan (JP)'), findsOneWidget);
      await tester.tap(find.text('South America'));
      await tester.pumpAndSettle();
      expect(find.text('Brazil (BR)'), findsOneWidget);
      await tester.tap(find.text('Oceania'));
      await tester.pumpAndSettle();
      expect(find.text('Australia (AU)'), findsOneWidget);
      await tester.tap(find.text('Africa'));
      await tester.pumpAndSettle();
      expect(find.text('Nigeria (NG)'), findsOneWidget);

      expect(find.textContaining('Stripe Checkout for web purchases'), findsOneWidget);
      expect(find.text('Call charging'), findsOneWidget);
      expect(find.text('Disabled'), findsOneWidget);
      expect(find.textContaining('Not enabled yet'), findsOneWidget);
      expect(find.text('Buy coins'), findsOneWidget);
      expect(find.text('View transactions'), findsOneWidget);
    });

    testWidgets('marks call charging enabled when the server feature flag is true', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(
        balance: 250,
        methods: _methods(web: true),
        callChargesEnabled: true,
      );

      await tester.pumpWidget(_wrap(api, const PaymentMethodsScreen()));
      await _pumpLoad(tester);

      expect(find.text('Enabled'), findsNWidgets(2));
      expect(find.textContaining('call charges appear in your transaction history'), findsOneWidget);
      expect(find.text('Disabled'), findsNothing);
    });

    testWidgets('shows an honest error and reloads payment methods', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeWalletApi(balance: 250)
        ..paymentMethodsError = _dioError(503, 'Payment methods unavailable');

      await tester.pumpWidget(_wrap(api, const PaymentMethodsScreen()));
      await _pumpLoad(tester);

      expect(find.text('Payment methods unavailable'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      api.paymentMethodsError = null;
      await tester.tap(find.text('Try again'));
      await _pumpLoad(tester);

      expect(find.text('Google Play Billing'), findsOneWidget);
      expect(api.paymentMethodsCalls, 2);
    });
  });

  group('Wallet widgets', () {
    testWidgets('WalletPaymentMethodCard does not show configured copy without server confirmation', (tester) async {
      _useLargeSurface(tester);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: WalletPaymentMethodCard(
                method: {
                  'id': 'web_gateway',
                  'provider': 'WEB_GATEWAY',
                  'name': 'Card & wallet checkout',
                  'description': 'Secure Stripe Checkout on the web.',
                  'badge': 'Web',
                  'configured': false,
                  'reason': 'Card & wallet checkout is not configured on this server.',
                  'setupHint': 'Set STRIPE_SECRET_KEY in backend/.env and restart the API.',
                },
              ),
            ),
          ),
        ),
      );
      expect(find.text('Not configured'), findsOneWidget);
      expect(find.textContaining('Connected on the server.'), findsNothing);
      expect(find.textContaining('Set STRIPE_SECRET_KEY'), findsOneWidget);
    });
  });
}
