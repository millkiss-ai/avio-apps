import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pulse/api/pulse_api.dart';

/// Builds a `DioException` carrying a server-style `{message}` body so tests
/// exercise the same error path as the real API client.
DioException dioError(int status, String message) {
  final requestOptions = RequestOptions(path: '/test');
  return DioException(
    requestOptions: requestOptions,
    type: DioExceptionType.badResponse,
    response: Response(requestOptions: requestOptions, statusCode: status, data: {'message': message}),
  );
}

Map<String, dynamic> payoutMethodOption(String id) {
  switch (id) {
    case 'bank_transfer':
      return {
        'id': 'bank_transfer',
        'label': 'Bank transfer (IBAN / account)',
        'accountLabel': 'IBAN or account number',
        'bankLabel': 'Bank name',
      };
    case 'paypal':
      return {
        'id': 'paypal',
        'label': 'PayPal',
        'accountLabel': 'PayPal email',
        'bankLabel': 'PayPal account name',
      };
    case 'gcash':
      return {
        'id': 'gcash',
        'label': 'GCash',
        'accountLabel': 'GCash mobile number',
        'bankLabel': 'GCash account name',
      };
    case 'payoneer':
      return {
        'id': 'payoneer',
        'label': 'Payoneer',
        'accountLabel': 'Payoneer email or account',
        'bankLabel': 'Payoneer account name',
      };
    default:
      return {
        'id': 'usdt',
        'label': 'USDT (crypto)',
        'accountLabel': 'Wallet address',
        'bankLabel': 'Network (e.g. TRC20)',
      };
  }
}

Map<String, dynamic> makeWithdrawal({
  String id = 'wd_1',
  String reference = 'WD-20261229-0001',
  String status = 'PENDING',
  int diamonds = 5000,
  int feeDiamonds = 0,
  int feeBps = 0,
  int payoutUsdCents = 100,
  String method = 'bank_transfer',
  String methodLabel = 'Bank transfer (IBAN / account)',
  String accountName = 'Nova Doe',
  String accountNumber = '******7890',
  String? bankName = 'Access Bank',
  String? adminNote,
  String? payoutReference,
  String submittedAt = '2026-12-29T10:00:00.000Z',
}) {
  final net = diamonds - feeDiamonds;
  return {
    'id': id,
    'reference': reference,
    'status': status,
    'diamonds': diamonds,
    'feeDiamonds': feeDiamonds,
    'netDiamonds': net,
    'diamondsPerUsd': 5000,
    'feeBps': feeBps,
    'payoutUsdCents': payoutUsdCents,
    'payoutUsdLabel': '\$${(payoutUsdCents / 100).toStringAsFixed(2)}',
    'currency': 'USD',
    'method': method,
    'methodLabel': methodLabel,
    'accountName': accountName,
    'accountNumber': accountNumber,
    'bankName': bankName,
    'note': null,
    'adminNote': adminNote,
    'payoutReference': payoutReference,
    'submittedAt': submittedAt,
    'reviewedAt': null,
    'paidAt': null,
    'createdAt': submittedAt,
  };
}

Map<String, dynamic> makeKyc({
  String id = 'kyc_1',
  String legalName = 'Nova Doe',
  String idType = 'PASSPORT',
  String idNumber = 'P******89',
  String status = 'PENDING',
  String? note,
  String? country = 'NG',
  String? phone = '+2348000000000',
}) {
  return {
    'id': id,
    'legalName': legalName,
    'country': country,
    'phone': phone,
    'idType': idType,
    'idNumber': idNumber,
    'status': status,
    'note': note,
    'submittedAt': '2026-12-29T09:00:00.000Z',
    'reviewedAt': status == 'PENDING' ? null : '2026-12-29T11:00:00.000Z',
  };
}

Map<String, dynamic> makeDiamondEntry({
  String id = 'dl_1',
  String type = 'EARNING',
  int amount = 500,
  String? description = 'Chat message earnings',
  String? counterpartyName,
  String createdAt = '2026-12-29T10:30:00.000Z',
}) {
  return {
    'id': id,
    'source': 'diamond_ledger',
    'type': type,
    'direction': amount >= 0 ? 'credit' : 'debit',
    'amount': amount,
    'balanceAfter': 6500,
    'pendingAfter': 0,
    'sourceType': 'chat',
    'sourceId': 'msg_1',
    'description': description,
    'reference': 'msg_1',
    'createdAt': createdAt,
    'counterparty': counterpartyName == null ? null : {'id': 'u_kai', 'username': 'kai', 'displayName': counterpartyName},
  };
}

Map<String, dynamic> makeDiamondDashboard({
  int balance = 6500,
  int pending = 500,
  int lifetimeEarned = 7000,
  int lifetimeWithdrawn = 0,
  bool isWoman = true,
  bool withdrawalsEnabled = true,
  bool requireKyc = true,
  bool billingEnabled = true,
  int diamondsPerUsd = 5000,
  int minWithdrawalDiamonds = 5000,
  int withdrawalFeeBps = 0,
  int chatRateCoins = 30,
  int voiceRateCoinsPerMinute = 250,
  int videoRateCoinsPerMinute = 1000,
  int diamondEarnBps = 5000,
  Map<String, dynamic>? kyc,
  List<Map<String, dynamic>> withdrawals = const [],
  List<Map<String, dynamic>> recentTransactions = const [],
  List<String> payoutMethodIds = const ['bank_transfer', 'paypal'],
}) {
  final feeDiamonds = (balance * withdrawalFeeBps) ~/ 10000;
  final net = balance - feeDiamonds;
  final balanceUsdCents = (net * 100) ~/ diamondsPerUsd;
  final minUsdCents = (minWithdrawalDiamonds * 100) ~/ diamondsPerUsd;
  return {
    'wallet': {
      'balance': balance,
      'pending': pending,
      'available': balance,
      'lifetimeEarned': lifetimeEarned,
      'lifetimeWithdrawn': lifetimeWithdrawn,
    },
    'conversion': {
      'diamondsPerUsd': diamondsPerUsd,
      'minWithdrawalDiamonds': minWithdrawalDiamonds,
      'minWithdrawalUsdCents': minUsdCents,
      'minWithdrawalUsdLabel': '\$${(minUsdCents / 100).toStringAsFixed(2)}',
      'withdrawalFeeBps': withdrawalFeeBps,
      'balanceUsdCents': balanceUsdCents,
      'summary': '$diamondsPerUsd diamonds = \$1.00',
    },
    'eligibility': {
      'isWoman': isWoman,
      'canEarn': isWoman,
      'canWithdraw': isWoman && withdrawalsEnabled,
    },
    'rules': {
      'withdrawalsEnabled': withdrawalsEnabled,
      'requireKyc': requireKyc,
      'payoutMethods': [for (final id in payoutMethodIds) payoutMethodOption(id)],
      'payoutNote': 'Manual payout after admin review. Processing usually takes 1-3 business days.',
      'chatRateCoins': chatRateCoins,
      'voiceRateCoinsPerMinute': voiceRateCoinsPerMinute,
      'videoRateCoinsPerMinute': videoRateCoinsPerMinute,
      'diamondEarnBps': diamondEarnBps,
      'diamondEarnPercent': diamondEarnBps / 100,
      'billingEnabled': billingEnabled,
    },
    'kyc': kyc,
    'withdrawals': withdrawals,
    'recentTransactions': recentTransactions,
  };
}

Map<String, dynamic> makeSettings({
  bool billingEnabled = true,
  bool chatBillingEnabled = true,
  bool callBillingEnabled = true,
  bool giftEarningEnabled = true,
  int chatRateCoins = 30,
  int voiceRateCoinsPerMinute = 250,
  int videoRateCoinsPerMinute = 1000,
  int diamondEarnBps = 5000,
  bool withdrawalsEnabled = true,
  bool requireKyc = true,
  int diamondsPerUsd = 5000,
  int minWithdrawalDiamonds = 5000,
  int withdrawalFeeBps = 0,
  List<String> payoutMethods = const ['bank_transfer', 'paypal', 'gcash', 'payoneer'],
  String payoutNote = 'Manual payout after admin review.',
}) {
  return {
    'settings': {
      'billingEnabled': billingEnabled,
      'chatBillingEnabled': chatBillingEnabled,
      'callBillingEnabled': callBillingEnabled,
      'giftEarningEnabled': giftEarningEnabled,
      'chatRateCoins': chatRateCoins,
      'voiceRateCoinsPerMinute': voiceRateCoinsPerMinute,
      'videoRateCoinsPerMinute': videoRateCoinsPerMinute,
      'diamondEarnBps': diamondEarnBps,
      'withdrawalsEnabled': withdrawalsEnabled,
      'requireKyc': requireKyc,
      'diamondsPerUsd': diamondsPerUsd,
      'minWithdrawalDiamonds': minWithdrawalDiamonds,
      'withdrawalFeeBps': withdrawalFeeBps,
      'payoutMethods': payoutMethods,
      'payoutNote': payoutNote,
    },
    'updatedAt': '2026-12-29T12:00:00.000Z',
    'updatedById': 'u_admin',
    'payoutMethodOptions': [
      for (final id in ['bank_transfer', 'paypal', 'gcash', 'payoneer', 'usdt']) payoutMethodOption(id),
    ],
    'researchNote':
        'Default call and chat rates follow publicly reported SOYO charge settings. SOYO does not publish its diamond earning share.',
  };
}

Map<String, dynamic> makePackage({
  String id = 'coins_20k',
  String name = 'Starter',
  int coins = 20000,
  int bonusCoins = 0,
  int priceCents = 199,
  String? productId,
  String description = '20,000 coins for chats and calls.',
  bool popular = false,
  bool active = true,
  int sortOrder = 1,
}) {
  return {
    'id': id,
    'name': name,
    'coins': coins,
    'bonusCoins': bonusCoins,
    'totalCoins': coins + bonusCoins,
    'priceCents': priceCents,
    'priceLabel': '\$${(priceCents / 100).toStringAsFixed(2)}',
    'currency': 'USD',
    'productId': productId ?? 'pulse_coins_$coins',
    'description': description,
    'popular': popular,
    'active': active,
    'sortOrder': sortOrder,
  };
}

Map<String, dynamic> makeOverview({
  Map<String, dynamic>? settings,
  List<Map<String, dynamic>> pendingWithdrawals = const [],
  List<Map<String, dynamic>> pendingKyc = const [],
  List<Map<String, dynamic>> recentAudit = const [],
}) {
  return {
    'stats': {
      'users': {'total': 502, 'women': 260},
      'coins': {'circulating': 1250000, 'spentOnChatCallsGifts': 42000},
      'diamonds': {
        'circulating': 6500,
        'pending': 500,
        'lifetimeEarned': 7000,
        'lifetimeWithdrawn': 0,
      },
      'revenue': {'paidCoinPurchases': 3, 'paidCoinRevenueCents': 1497, 'paidCoinsSold': 150000},
      'withdrawals': {
        'PENDING': {'count': pendingWithdrawals.length, 'diamonds': 5000, 'payoutUsdCents': 100},
        'APPROVED': {'count': 0, 'diamonds': 0, 'payoutUsdCents': 0},
        'PAID': {'count': 0, 'diamonds': 0, 'payoutUsdCents': 0},
        'REJECTED': {'count': 0, 'diamonds': 0, 'payoutUsdCents': 0},
        'CANCELLED': {'count': 0, 'diamonds': 0, 'payoutUsdCents': 0},
      },
      'kyc': {'pending': pendingKyc.length},
      'generatedAt': '2026-12-29T12:00:00.000Z',
    },
    'settings': settings ?? makeSettings(),
    'pendingWithdrawals': pendingWithdrawals,
    'pendingWithdrawalsTotal': pendingWithdrawals.length,
    'withdrawalCounts': {
      'PENDING': {'count': pendingWithdrawals.length, 'diamonds': 5000, 'payoutUsdCents': 100},
    },
    'pendingKyc': pendingKyc,
    'pendingKycTotal': pendingKyc.length,
    'kycCounts': {'PENDING': pendingKyc.length},
    'recentAudit': recentAudit,
  };
}

Map<String, dynamic> makeAdminWithdrawal({
  String id = 'wd_1',
  String status = 'PENDING',
  String username = 'nova',
  String displayName = 'Nova Doe',
  Map<String, dynamic>? kyc,
  String? payoutReference,
  String? adminNote,
}) {
  return {
    ...makeWithdrawal(
      id: id,
      status: status,
      accountNumber: '0123456789',
      payoutReference: payoutReference,
      adminNote: adminNote,
    ),
    'user': {
      'id': 'u_nova',
      'username': username,
      'email': 'nova@example.com',
      'fullName': 'Nova Doe',
      'country': 'NG',
      'displayName': displayName,
    },
    'kyc': kyc ??
        {
          ...makeKyc(status: 'VERIFIED', idNumber: 'A12345678'),
        },
  };
}

Map<String, dynamic> makeAdminKyc({
  String id = 'kyc_1',
  String status = 'PENDING',
  String username = 'nova',
  String legalName = 'Nova Doe',
}) {
  return {
    ...makeKyc(
      id: id,
      status: status,
      legalName: legalName,
      idNumber: 'A12345678',
      note: status == 'REJECTED' ? 'Document photo was blurry' : null,
    ),
    'user': {
      'id': 'u_nova',
      'username': username,
      'email': 'nova@example.com',
      'fullName': legalName,
      'country': 'NG',
      'displayName': legalName,
    },
  };
}

Map<String, dynamic> makeAdminUser({
  String username = 'nova',
  String displayName = 'Nova Doe',
  String role = 'USER',
  String gender = 'woman',
  String status = 'ACTIVE',
  int coinBalance = 250,
  int diamondBalance = 6500,
  int diamondPending = 500,
  int lifetimeEarned = 7000,
  int lifetimeWithdrawn = 0,
  String? kycStatus = 'VERIFIED',
  int withdrawals = 1,
}) {
  return {
    'id': 'u_$username',
    'username': username,
    'email': '$username@example.com',
    'fullName': displayName,
    'displayName': displayName,
    'avatarUrl': null,
    'role': role,
    'status': status,
    'gender': gender,
    'country': 'NG',
    'createdAt': '2026-12-01T10:00:00.000Z',
    'lastActiveAt': '2026-12-29T10:00:00.000Z',
    'coinBalance': coinBalance,
    'diamondBalance': diamondBalance,
    'diamondPending': diamondPending,
    'lifetimeEarned': lifetimeEarned,
    'lifetimeWithdrawn': lifetimeWithdrawn,
    'kycStatus': kycStatus,
    'withdrawals': withdrawals,
  };
}

/// Stateful fake of every economy/admin endpoint used by the new mobile UI.
/// Nothing hits the network, and every mutating call is recorded for asserts.
class FakeEconomyApi extends PulseApi {
  Map<String, dynamic> dashboard = makeDiamondDashboard();
  Object? dashboardError;
  int dashboardCalls = 0;

  final List<String> cancelledWithdrawals = [];
  Object? cancelError;

  // Diamond ledger
  List<Map<String, dynamic>> diamondTransactions = [];
  Map<String, dynamic> diamondWallet = {
    'balance': 6500,
    'pending': 0,
    'lifetimeEarned': 7000,
    'lifetimeWithdrawn': 0,
  };
  int diamondTotal = 0;
  bool diamondHasMore = false;
  int? diamondPageSize;
  Object? diamondTransactionsError;
  final List<Map<String, dynamic>> diamondTransactionRequests = [];

  // KYC
  Map<String, dynamic>? kyc;
  Object? kycError;
  Object? submitKycError;
  int kycLoadCalls = 0;
  int submitKycCalls = 0;
  Map<String, dynamic>? lastKycPayload;

  // Withdrawals (user)
  Object? submitWithdrawalError;
  final List<Map<String, dynamic>> withdrawalSubmissions = [];
  Map<String, dynamic>? submitWithdrawalResponse;

  // Wallet dashboard (for the coin wallet screen diamond card)
  int walletBalance = 100;
  bool callChargesEnabled = false;
  int walletDashboardCalls = 0;

  // Profile
  Map<String, dynamic>? profile;

  // Admin: settings
  Map<String, dynamic> settingsData = makeSettings();
  Object? updateSettingsError;
  final List<Map<String, dynamic>> settingsUpdates = [];

  // Admin: packages
  List<Map<String, dynamic>> packages = [
    makePackage(),
    makePackage(id: 'coins_1m', name: 'Mega', coins: 1000000, priceCents: 9999, popular: true, sortOrder: 7),
  ];
  final List<Map<String, dynamic>> createdPackages = [];
  final List<Map<String, dynamic>> updatedPackages = [];
  final List<String> deactivatedPackages = [];
  Object? packageError;

  // Admin: withdrawals
  List<Map<String, dynamic>> adminWithdrawals = [];
  Map<String, dynamic> adminWithdrawalCounts = const {};
  final List<Map<String, dynamic>> adminWithdrawalRequests = [];
  final List<Map<String, dynamic>> adminWithdrawalActions = [];
  Object? adminWithdrawalError;

  // Admin: KYC
  List<Map<String, dynamic>> adminKycItems = [];
  Map<String, dynamic> adminKycCounts = const {};
  final List<Map<String, dynamic>> adminKycRequests = [];
  final List<Map<String, dynamic>> adminKycActions = [];

  // Admin: users
  List<Map<String, dynamic>> adminUserItems = [];
  final List<String> adminUserQueries = [];

  // Admin: overview
  Map<String, dynamic> overview = makeOverview();
  Object? overviewError;
  int overviewCalls = 0;

  @override
  Future<Map<String, dynamic>> getMyProfile() async {
    return profile ??
        {
          'id': 'u_nova',
          'username': 'nova',
          'displayName': 'Nova',
          'email': 'nova@example.com',
          'isVerified': false,
          'rankTier': 'Bronze',
          'rank': 1,
          'followers': 0,
          'following': 0,
          'profileViews': 0,
          'gallery': <dynamic>[],
          'interests': <dynamic>[],
          'relationshipStatusVisible': true,
          'relationshipIntentVisible': true,
          'galleryVisibility': 'public',
        };
  }

  @override
  Future<Map<String, dynamic>> getWalletDashboard() async {
    walletDashboardCalls++;
    return {
      'balance': walletBalance,
      'walletUpdatedAt': '2026-12-29T10:00:00.000Z',
      'rewards': {'items': <dynamic>[], 'availableCount': 0, 'availableCoins': 0},
      'recentTransactions': <dynamic>[],
      'recentTotal': 0,
      'features': {'callChargesEnabled': callChargesEnabled},
    };
  }

  @override
  Future<Map<String, dynamic>> getDiamondDashboard() async {
    dashboardCalls++;
    if (dashboardError != null) throw dashboardError!;
    return dashboard;
  }

  @override
  Future<Map<String, dynamic>> getDiamondTransactions({String type = 'ALL', int take = 30, int skip = 0}) async {
    diamondTransactionRequests.add({'type': type, 'take': take, 'skip': skip});
    if (diamondTransactionsError != null) throw diamondTransactionsError!;
    final filtered = type == 'ALL'
        ? diamondTransactions
        : diamondTransactions.where((item) => item['type'] == type).toList();
    final pageSize = diamondPageSize ?? take;
    final start = skip.clamp(0, filtered.length);
    final end = (start + pageSize).clamp(0, filtered.length);
    return {
      'items': filtered.sublist(start, end),
      'wallet': diamondWallet,
      'total': diamondTotal == 0 ? filtered.length : diamondTotal,
      'take': take,
      'skip': skip,
      'hasMore': diamondHasMore || end < filtered.length,
      'type': type,
    };
  }

  @override
  Future<Map<String, dynamic>> getKyc() async {
    kycLoadCalls++;
    if (kycError != null) throw kycError!;
    return {'kyc': kyc};
  }

  @override
  Future<Map<String, dynamic>> submitKyc({
    required String legalName,
    required String idType,
    required String idNumber,
    String? country,
    String? phone,
  }) async {
    submitKycCalls++;
    lastKycPayload = {
      'legalName': legalName,
      'idType': idType,
      'idNumber': idNumber,
      'country': country,
      'phone': phone,
    };
    if (submitKycError != null) throw submitKycError!;
    final masked = '${idNumber.substring(0, 1)}${'*' * 6}${idNumber.substring(idNumber.length - 2)}';
    kyc = {
      ...makeKyc(status: 'PENDING', idNumber: masked, country: country, phone: phone),
      'legalName': legalName,
      'idType': idType,
    };
    return {'kyc': kyc};
  }

  @override
  Future<Map<String, dynamic>> submitWithdrawal({
    required String idempotencyKey,
    required String method,
    required String accountName,
    required String accountNumber,
    int? diamonds,
    String? bankName,
    String? note,
  }) async {
    withdrawalSubmissions.add({
      'idempotencyKey': idempotencyKey,
      'method': method,
      'accountName': accountName,
      'accountNumber': accountNumber,
      'diamonds': diamonds,
      'bankName': bankName,
      'note': note,
    });
    if (submitWithdrawalError != null) throw submitWithdrawalError!;
    return submitWithdrawalResponse ??
        {
          'alreadyProcessed': false,
          'request': makeWithdrawal(
            diamonds: diamonds ?? 0,
            accountName: accountName,
            accountNumber: accountNumber,
            bankName: bankName,
          ),
        };
  }

  @override
  Future<Map<String, dynamic>> cancelWithdrawal(String withdrawalId) async {
    if (cancelError != null) throw cancelError!;
    cancelledWithdrawals.add(withdrawalId);
    return {
      'alreadyProcessed': false,
      'request': makeWithdrawal(id: withdrawalId, status: 'CANCELLED'),
    };
  }

  @override
  Future<Map<String, dynamic>> adminOverview() async {
    overviewCalls++;
    if (overviewError != null) throw overviewError!;
    return overview;
  }

  @override
  Future<Map<String, dynamic>> adminGetSettings() async => settingsData;

  @override
  Future<Map<String, dynamic>> adminUpdateSettings(Map<String, dynamic> changes) async {
    settingsUpdates.add(Map<String, dynamic>.from(changes));
    if (updateSettingsError != null) throw updateSettingsError!;
    final merged = {...(settingsData['settings'] as Map).cast<String, dynamic>(), ...changes};
    settingsData = {...settingsData, 'settings': merged, 'updatedAt': '2026-12-29T13:00:00.000Z'};
    return settingsData;
  }

  @override
  Future<Map<String, dynamic>> adminListPackages() async {
    if (packageError != null) throw packageError!;
    return {'packages': packages};
  }

  @override
  Future<Map<String, dynamic>> adminCreatePackage(Map<String, dynamic> package) async {
    createdPackages.add(Map<String, dynamic>.from(package));
    if (packageError != null) throw packageError!;
    final created = {
      ...package,
      'totalCoins': (package['coins'] as int) + ((package['bonusCoins'] as int?) ?? 0),
      'priceLabel': '\$${((package['priceCents'] as int) / 100).toStringAsFixed(2)}',
      'currency': 'USD',
    };
    packages = [...packages, created];
    return {'package': created};
  }

  @override
  Future<Map<String, dynamic>> adminUpdatePackage(String id, Map<String, dynamic> changes) async {
    updatedPackages.add({'id': id, 'changes': Map<String, dynamic>.from(changes)});
    if (packageError != null) throw packageError!;
    final updated = <Map<String, dynamic>>[];
    for (final pkg in packages) {
      if (pkg['id'] == id) {
        final merged = {...pkg, ...changes};
        final coins = (merged['coins'] as num).toInt();
        final bonus = (merged['bonusCoins'] as num?)?.toInt() ?? 0;
        final cents = (merged['priceCents'] as num).toInt();
        merged['totalCoins'] = coins + bonus;
        merged['priceLabel'] = '\$${(cents / 100).toStringAsFixed(2)}';
        updated.add(merged);
      } else {
        updated.add(pkg);
      }
    }
    packages = updated;
    return {'package': packages.firstWhere((pkg) => pkg['id'] == id)};
  }

  @override
  Future<Map<String, dynamic>> adminDeactivatePackage(String id) async {
    deactivatedPackages.add(id);
    if (packageError != null) throw packageError!;
    packages = [
      for (final pkg in packages)
        if (pkg['id'] == id) {...pkg, 'active': false} else pkg,
    ];
    return {'package': packages.firstWhere((pkg) => pkg['id'] == id)};
  }

  @override
  Future<Map<String, dynamic>> adminListWithdrawals({
    String status = 'ALL',
    String search = '',
    int take = 30,
    int skip = 0,
  }) async {
    adminWithdrawalRequests.add({'status': status, 'search': search, 'take': take, 'skip': skip});
    if (adminWithdrawalError != null) throw adminWithdrawalError!;
    return {
      'status': status,
      'statuses': ['ALL', 'PENDING', 'APPROVED', 'PAID', 'REJECTED', 'CANCELLED'],
      'search': search,
      'take': take,
      'skip': skip,
      'total': adminWithdrawals.length,
      'hasMore': false,
      'counts': adminWithdrawalCounts,
      'items': adminWithdrawals,
    };
  }

  @override
  Future<Map<String, dynamic>> adminApproveWithdrawal(String id, {String? adminNote}) async {
    adminWithdrawalActions.add({'action': 'approve', 'id': id, 'adminNote': adminNote});
    return {'alreadyProcessed': false, 'request': makeWithdrawal(id: id, status: 'APPROVED', adminNote: adminNote)};
  }

  @override
  Future<Map<String, dynamic>> adminMarkWithdrawalPaid(
    String id, {
    required String payoutReference,
    String? adminNote,
  }) async {
    adminWithdrawalActions.add({
      'action': 'paid',
      'id': id,
      'payoutReference': payoutReference,
      'adminNote': adminNote,
    });
    return {
      'alreadyProcessed': false,
      'request': makeWithdrawal(id: id, status: 'PAID', payoutReference: payoutReference, adminNote: adminNote),
    };
  }

  @override
  Future<Map<String, dynamic>> adminRejectWithdrawal(String id, {required String adminNote}) async {
    adminWithdrawalActions.add({'action': 'reject', 'id': id, 'adminNote': adminNote});
    return {'alreadyProcessed': false, 'request': makeWithdrawal(id: id, status: 'REJECTED', adminNote: adminNote)};
  }

  @override
  Future<Map<String, dynamic>> adminListKyc({String status = 'ALL', int take = 30, int skip = 0}) async {
    adminKycRequests.add({'status': status, 'take': take, 'skip': skip});
    return {
      'status': status,
      'take': take,
      'skip': skip,
      'total': adminKycItems.length,
      'hasMore': false,
      'counts': adminKycCounts,
      'items': adminKycItems,
    };
  }

  @override
  Future<Map<String, dynamic>> adminReviewKyc(String kycId, {required String status, String? note}) async {
    adminKycActions.add({'id': kycId, 'status': status, 'note': note});
    return {
      'alreadyProcessed': false,
      'kyc': makeKyc(id: kycId, status: status, note: note),
    };
  }

  @override
  Future<Map<String, dynamic>> adminUsers({String q = '', int take = 25}) async {
    adminUserQueries.add(q);
    return {'q': q, 'take': take, 'count': adminUserItems.length, 'items': adminUserItems};
  }
}

Widget wrapEconomy(PulseApi api, Widget screen) {
  return ChangeNotifierProvider<PulseApi>.value(
    value: api,
    child: MaterialApp(home: screen),
  );
}

void useLargeSurface(WidgetTester tester, {Size size = const Size(900, 4200)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Pumps frames and advances timers without waiting on infinite spinners.
Future<void> settle(WidgetTester tester, {int frames = 5}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

/// Hosts a screen behind a real Navigator route so tests can capture `pop`
/// results and verify data sent back to the previous page.
class TestLauncher extends StatefulWidget {
  const TestLauncher({super.key, required this.builder, required this.results});

  final WidgetBuilder builder;
  final List<dynamic> results;

  @override
  State<TestLauncher> createState() => _TestLauncherState();
}

class _TestLauncherState extends State<TestLauncher> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          key: const ValueKey('open-screen'),
          onPressed: () async {
            final result = await Navigator.of(context).push<dynamic>(
              MaterialPageRoute<dynamic>(builder: widget.builder),
            );
            widget.results.add(result);
          },
          child: const Text('Open'),
        ),
      ),
    );
  }
}

Future<void> openTestScreen(
  WidgetTester tester,
  PulseApi api,
  List<dynamic> results,
  Widget Function() builder, {
  Size surface = const Size(900, 4200),
}) async {
  useLargeSurface(tester, size: surface);
  await tester.pumpWidget(
    ChangeNotifierProvider<PulseApi>.value(
      value: api,
      child: MaterialApp(
        home: TestLauncher(builder: (_) => builder(), results: results),
      ),
    ),
  );
  await tester.tap(find.byKey(const ValueKey('open-screen')));
  await settle(tester);
}
