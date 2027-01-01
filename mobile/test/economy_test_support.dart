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
  Map<String, dynamic>? analytics,
  List<Map<String, dynamic>>? openReports,
  List<Map<String, dynamic>>? openSupportTickets,
  Map<String, dynamic>? moderation,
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
      if (moderation != null) 'moderation': moderation,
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
    if (analytics != null) 'analytics': analytics,
    if (openReports != null) ...{
      'openReports': openReports,
      'openReportsTotal': openReports.length,
      'reportCounts': {'OPEN': openReports.length, 'RESOLVED': 0, 'DISMISSED': 0, 'ALL': openReports.length},
    },
    if (openSupportTickets != null) ...{
      'openSupportTickets': openSupportTickets,
      'openSupportTicketsTotal': openSupportTickets.length,
      'ticketCounts': {'OPEN': openSupportTickets.length, 'IN_PROGRESS': 0, 'RESOLVED': 0, 'CLOSED': 0, 'ALL': openSupportTickets.length},
    },
  };
}

Map<String, dynamic> makeAdminReport({
  String id = 'rep_1',
  String reason = 'SPAM',
  String? details = 'Posting spam links',
  String status = 'OPEN',
  String reporterUsername = 'kai',
  String reportedUsername = 'nova',
  String reportedDisplayName = 'Nova Doe',
  String reportedStatus = 'ACTIVE',
  String? postText,
  String createdAt = '2026-12-29T10:00:00.000Z',
}) {
  return {
    'id': id,
    'reason': reason,
    'details': details,
    'status': status,
    'createdAt': createdAt,
    'conversationId': null,
    'messageId': null,
    'postId': postText == null ? null : 'post_$id',
    'reporter': {
      'id': 'u_$reporterUsername',
      'username': reporterUsername,
      'displayName': reporterUsername == 'kai' ? 'Kai Mensah' : reporterUsername,
      'avatarUrl': null,
    },
    'reportedUser': {
      'id': 'u_$reportedUsername',
      'username': reportedUsername,
      'displayName': reportedDisplayName,
      'avatarUrl': null,
      'status': reportedStatus,
    },
    'post': postText == null
        ? null
        : {
            'id': 'post_$id',
            'text': postText,
            'createdAt': '2026-12-29T09:30:00.000Z',
            'authorId': 'u_$reportedUsername',
          },
  };
}

Map<String, dynamic> makeAdminTicket({
  String id = 'ticket_1',
  String type = 'TECHNICAL_ISSUE',
  String subject = 'App crashes on login',
  String message = 'The app closes right after I enter my password.',
  String status = 'OPEN',
  String username = 'nova',
  String displayName = 'Nova Doe',
  String createdAt = '2026-12-29T10:00:00.000Z',
}) {
  return {
    'id': id,
    'type': type,
    'subject': subject,
    'message': message,
    'status': status,
    'createdAt': createdAt,
    'updatedAt': createdAt,
    'user': {
      'id': 'u_$username',
      'username': username,
      'email': '$username@example.com',
      'displayName': displayName,
      'avatarUrl': null,
    },
  };
}

Map<String, dynamic> makeAdminLedgerEntry({
  String id = 'tx_1',
  String currency = 'COINS',
  String type = 'CHAT_CHARGE',
  int amount = -20,
  int balanceAfter = 230,
  String? description,
  String reference = 'ref_1',
  String username = 'nova',
  String displayName = 'Nova Doe',
  String? actorUsername,
  String createdAt = '2026-12-29T10:00:00.000Z',
}) {
  return {
    'id': id,
    'currency': currency,
    'type': type,
    'direction': amount >= 0 ? 'credit' : 'debit',
    'amount': amount,
    'balanceAfter': balanceAfter,
    'pendingAfter': 0,
    'createdAt': createdAt,
    'reference': reference,
    'description': description,
    'sourceType': currency == 'DIAMONDS' ? 'chat' : null,
    'actor': actorUsername == null
        ? null
        : {'id': 'u_$actorUsername', 'username': actorUsername, 'displayName': actorUsername},
    'user': {
      'id': 'u_$username',
      'username': username,
      'displayName': displayName,
      'avatarUrl': null,
    },
  };
}

Map<String, dynamic> makeAdminPurchase({
  String id = 'purchase_1',
  String reference = 'PL-20261229-0001',
  String packageName = 'Starter',
  int totalCoins = 1000,
  int priceCents = 199,
  String provider = 'WEB_GATEWAY',
  String status = 'PAID',
  String username = 'kai',
  String displayName = 'Kai Mensah',
  String createdAt = '2026-12-29T10:00:00.000Z',
  String? paidAt = '2026-12-29T10:01:00.000Z',
  String? failureReason,
}) {
  return {
    'id': id,
    'reference': reference,
    'packageId': 'coins_1k',
    'packageName': packageName,
    'coins': totalCoins,
    'bonusCoins': 0,
    'totalCoins': totalCoins,
    'priceCents': priceCents,
    'priceLabel': '\$${(priceCents / 100).toStringAsFixed(2)}',
    'currency': 'USD',
    'provider': provider,
    'status': status,
    'createdAt': createdAt,
    'paidAt': paidAt,
    'failureReason': failureReason,
    'user': {
      'id': 'u_$username',
      'username': username,
      'displayName': displayName,
      'avatarUrl': null,
    },
  };
}

Map<String, dynamic> makeAnalytics({List<Map<String, dynamic>>? buckets}) {
  final list = buckets ??
      [
        {'date': '2026-12-27', 'revenueCents': 199, 'purchases': 1, 'coinsSpent': 20, 'diamondsEarned': 10, 'newUsers': 1, 'newWomen': 1, 'payoutsCents': 0, 'payoutsDiamonds': 0, 'reports': 0},
        {'date': '2026-12-28', 'revenueCents': 0, 'purchases': 0, 'coinsSpent': 0, 'diamondsEarned': 0, 'newUsers': 0, 'newWomen': 0, 'payoutsCents': 0, 'payoutsDiamonds': 0, 'reports': 0},
        {'date': '2026-12-29', 'revenueCents': 1497, 'purchases': 2, 'coinsSpent': 480, 'diamondsEarned': 240, 'newUsers': 4, 'newWomen': 2, 'payoutsCents': 100, 'payoutsDiamonds': 5000, 'reports': 1},
      ];
  int sum(String key) => list.fold<int>(0, (total, bucket) => total + ((bucket[key] as num?)?.toInt() ?? 0));
  return {
    'days': list.length,
    'since': '2026-12-27T00:00:00.000Z',
    'generatedAt': '2026-12-29T12:00:00.000Z',
    'buckets': list,
    'totals': {
      'revenueCents': sum('revenueCents'),
      'purchases': sum('purchases'),
      'coinsSpent': sum('coinsSpent'),
      'diamondsEarned': sum('diamondsEarned'),
      'newUsers': sum('newUsers'),
      'newWomen': sum('newWomen'),
      'payoutsCents': sum('payoutsCents'),
      'payoutsDiamonds': sum('payoutsDiamonds'),
      'reports': sum('reports'),
    },
  };
}

Map<String, dynamic> makeAdminUserDetail({
  Map<String, dynamic>? user,
  Map<String, dynamic>? kyc,
  List<Map<String, dynamic>> recentCoinTransactions = const [],
  List<Map<String, dynamic>> recentDiamondTransactions = const [],
  List<Map<String, dynamic>> withdrawals = const [],
}) {
  final base = user ?? makeAdminUser();
  return {
    'user': {
      'phone': '+2348000000000',
      'language': 'en',
      'dateOfBirth': '1996-04-12T00:00:00.000Z',
      'emailVerified': true,
      'phoneVerified': false,
      'twoFactorEnabled': false,
      'avatarUrl': null,
      'biography': 'Hello from Pulse',
      'location': 'Lagos',
      'profileVerified': true,
      'purchases': 1,
      'posts': 2,
      'reportsReceived': 0,
      'reportsSent': 0,
      ...base,
    },
    'kyc': kyc ??
        {
          ...makeKyc(status: 'VERIFIED'),
          'idNumber': 'A12345678',
        },
    'recentCoinTransactions': recentCoinTransactions,
    'recentDiamondTransactions': recentDiamondTransactions,
    'withdrawals': withdrawals,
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
  Object? walletDashboardError;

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
  final List<Map<String, dynamic>> adminUserFilters = [];
  final Map<String, Map<String, dynamic>> adminUserDetails = {};
  final List<String> adminUserDetailRequests = [];
  final List<Map<String, dynamic>> adminAdjustments = [];
  final List<Map<String, dynamic>> adminStatusUpdates = [];
  final List<Map<String, dynamic>> adminRoleUpdates = [];
  Object? adminUserActionError;
  Object? adminUserDetailError;

  // Admin: moderation (reports)
  List<Map<String, dynamic>> adminReportItems = [];
  Map<String, dynamic> adminReportCounts = const {};
  final List<Map<String, dynamic>> adminReportRequests = [];
  final List<Map<String, dynamic>> adminReportActions = [];
  Object? adminReportError;

  // Admin: support tickets
  List<Map<String, dynamic>> adminSupportItems = [];
  Map<String, dynamic> adminSupportCounts = const {};
  final List<Map<String, dynamic>> adminSupportRequests = [];
  final List<Map<String, dynamic>> adminSupportActions = [];
  Object? adminSupportError;

  // Admin: transactions / purchases
  Map<String, List<Map<String, dynamic>>> adminLedger = {'COINS': [], 'DIAMONDS': []};
  List<Map<String, dynamic>> adminPurchases = [];
  final List<Map<String, dynamic>> adminTransactionRequests = [];
  final List<Map<String, dynamic>> adminPurchaseRequests = [];
  Object? adminTransactionError;

  // Admin: analytics / broadcast / audit
  Map<String, dynamic> adminAnalyticsData = makeAnalytics();
  Object? adminAnalyticsError;
  int adminAnalyticsCalls = 0;
  final List<Map<String, dynamic>> adminBroadcasts = [];
  Object? adminBroadcastError;
  Map<String, dynamic>? adminBroadcastResponse;
  List<Map<String, dynamic>> adminAuditItems = [];
  final List<Map<String, dynamic>> adminAuditRequests = [];
  Object? adminAuditError;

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
    if (walletDashboardError != null) throw walletDashboardError!;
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

  Map<String, dynamic>? _findAdminUser(String userId) {
    for (final user in adminUserItems) {
      if (user['id'] == userId || user['username'] == userId) return user;
    }
    return null;
  }

  @override
  Future<Map<String, dynamic>> adminUsers({
    String q = '',
    String role = '',
    String status = '',
    int take = 25,
  }) async {
    adminUserQueries.add(q);
    adminUserFilters.add({'q': q, 'role': role, 'status': status, 'take': take});
    return {
      'q': q,
      'role': role.isEmpty ? null : role,
      'status': status.isEmpty ? null : status,
      'take': take,
      'count': adminUserItems.length,
      'items': adminUserItems,
    };
  }

  @override
  Future<Map<String, dynamic>> adminUserDetail(String userId) async {
    adminUserDetailRequests.add(userId);
    if (adminUserDetailError != null) throw adminUserDetailError!;
    final override = adminUserDetails[userId];
    if (override != null) {
      final current = _findAdminUser(userId);
      if (current == null) return override;
      // Keep the fixture in sync with balances/status/role mutated through the
      // fake admin actions so reloading the sheet mirrors the real backend.
      final userMap = Map<String, dynamic>.from(override['user'] as Map? ?? {});
      for (final key in const ['coinBalance', 'diamondBalance', 'diamondPending', 'status', 'role']) {
        if (current.containsKey(key)) userMap[key] = current[key];
      }
      return {...override, 'user': userMap};
    }
    var summary = _findAdminUser(userId);
    if (summary == null) {
      summary = makeAdminUser();
      summary['id'] = userId;
      summary['username'] = userId;
    }
    return makeAdminUserDetail(user: summary);
  }

  @override
  Future<Map<String, dynamic>> adminAdjustUserBalance(
    String userId, {
    required String currency,
    required int amount,
    required String reason,
  }) async {
    adminAdjustments.add({'userId': userId, 'currency': currency, 'amount': amount, 'reason': reason});
    if (adminUserActionError != null) throw adminUserActionError!;
    final user = _findAdminUser(userId);
    final username = (user?['username'] as String?) ?? 'user';
    final coinBefore = (user?['coinBalance'] as num?)?.toInt() ?? 0;
    final diamondBefore = (user?['diamondBalance'] as num?)?.toInt() ?? 0;
    final before = currency == 'COINS' ? coinBefore : diamondBefore;
    final after = before + amount;
    if (currency == 'COINS') {
      user?['coinBalance'] = after;
    } else {
      user?['diamondBalance'] = after;
    }
    return {
      'adjustment': {
        'id': 'adj_${adminAdjustments.length}',
        'currency': currency,
        'amount': amount,
        'reason': reason,
        'balanceBefore': before,
        'balanceAfter': after,
      },
      'user': {
        'id': userId,
        'username': username,
        'coinBalance': currency == 'COINS' ? after : coinBefore,
        'diamondBalance': currency == 'DIAMONDS' ? after : diamondBefore,
        'diamondPending': (user?['diamondPending'] as num?)?.toInt() ?? 0,
      },
    };
  }

  @override
  Future<Map<String, dynamic>> adminUpdateUserStatus(
    String userId, {
    required String status,
    String? reason,
  }) async {
    adminStatusUpdates.add({'userId': userId, 'status': status, 'reason': reason});
    if (adminUserActionError != null) throw adminUserActionError!;
    final user = _findAdminUser(userId);
    final previous = (user?['status'] as String?) ?? 'ACTIVE';
    final already = previous == status;
    if (!already) user?['status'] = status;
    return {
      'alreadyProcessed': already,
      'previousStatus': previous,
      'user': {
        'id': userId,
        'username': (user?['username'] as String?) ?? 'user',
        'status': status,
      },
    };
  }

  @override
  Future<Map<String, dynamic>> adminUpdateUserRole(String userId, {required String role}) async {
    adminRoleUpdates.add({'userId': userId, 'role': role});
    if (adminUserActionError != null) throw adminUserActionError!;
    final user = _findAdminUser(userId);
    final previous = (user?['role'] as String?) ?? 'USER';
    final already = previous == role;
    if (!already) user?['role'] = role;
    return {
      'alreadyProcessed': already,
      'previousRole': previous,
      'user': {
        'id': userId,
        'username': (user?['username'] as String?) ?? 'user',
        'role': role,
      },
    };
  }

  Map<String, int> _countByStatus(List<Map<String, dynamic>> items, List<String> statuses, [String? allKey]) {
    final counts = {for (final status in statuses) status: 0};
    for (final item in items) {
      final status = (item['status'] as String?) ?? '';
      if (counts.containsKey(status)) counts[status] = counts[status]! + 1;
    }
    if (allKey != null) counts[allKey] = items.length;
    return counts;
  }

  @override
  Future<Map<String, dynamic>> adminListReports({String status = 'OPEN', int take = 30, int skip = 0}) async {
    adminReportRequests.add({'status': status, 'take': take, 'skip': skip});
    if (adminReportError != null) throw adminReportError!;
    final filtered = status == 'ALL'
        ? adminReportItems
        : adminReportItems.where((item) => item['status'] == status).toList();
    final start = skip.clamp(0, filtered.length);
    final end = (start + take).clamp(0, filtered.length);
    final counts = adminReportCounts.isNotEmpty
        ? adminReportCounts
        : _countByStatus(adminReportItems, const ['OPEN', 'RESOLVED', 'DISMISSED'], 'ALL');
    return {
      'status': status,
      'statuses': const ['ALL', 'OPEN', 'RESOLVED', 'DISMISSED'],
      'take': take,
      'skip': skip,
      'total': filtered.length,
      'hasMore': end < filtered.length,
      'counts': counts,
      'items': filtered.sublist(start, end),
    };
  }

  @override
  Future<Map<String, dynamic>> adminResolveReport(String reportId, {required String action, String? note}) async {
    adminReportActions.add({'reportId': reportId, 'action': action, 'note': note});
    if (adminReportError != null) throw adminReportError!;
    final matches = adminReportItems.where((item) => item['id'] == reportId);
    final item = matches.isEmpty ? null : matches.first;
    final finalStatus = action == 'DISMISS' ? 'DISMISSED' : 'RESOLVED';
    item?['status'] = finalStatus;
    if (action == 'SUSPEND_USER' || action == 'BAN_USER') {
      final reported = (item?['reportedUser'] as Map?)?.cast<String, dynamic>();
      reported?['status'] = action == 'BAN_USER' ? 'BANNED' : 'SUSPENDED';
    }
    return {
      'alreadyProcessed': false,
      'action': action,
      'report': {'id': reportId, 'status': finalStatus},
    };
  }

  @override
  Future<Map<String, dynamic>> adminListSupportTickets({String status = 'ALL', int take = 30, int skip = 0}) async {
    adminSupportRequests.add({'status': status, 'take': take, 'skip': skip});
    if (adminSupportError != null) throw adminSupportError!;
    final filtered = status == 'ALL'
        ? adminSupportItems
        : adminSupportItems.where((item) => item['status'] == status).toList();
    final start = skip.clamp(0, filtered.length);
    final end = (start + take).clamp(0, filtered.length);
    final counts = adminSupportCounts.isNotEmpty
        ? adminSupportCounts
        : _countByStatus(adminSupportItems, const ['OPEN', 'IN_PROGRESS', 'RESOLVED', 'CLOSED'], 'ALL');
    return {
      'status': status,
      'statuses': const ['ALL', 'OPEN', 'IN_PROGRESS', 'RESOLVED', 'CLOSED'],
      'take': take,
      'skip': skip,
      'total': filtered.length,
      'hasMore': end < filtered.length,
      'counts': counts,
      'items': filtered.sublist(start, end),
    };
  }

  @override
  Future<Map<String, dynamic>> adminUpdateSupportTicket(String ticketId, {required String status}) async {
    adminSupportActions.add({'ticketId': ticketId, 'status': status});
    if (adminSupportError != null) throw adminSupportError!;
    final matches = adminSupportItems.where((item) => item['id'] == ticketId);
    final item = matches.isEmpty ? null : matches.first;
    final previous = item?['status'];
    item?['status'] = status;
    return {
      'alreadyProcessed': previous == status,
      'previousStatus': previous,
      'ticket': {'id': ticketId, 'status': status, 'updatedAt': '2026-12-29T12:05:00.000Z'},
    };
  }

  @override
  Future<Map<String, dynamic>> adminListTransactions({
    String currency = 'COINS',
    String type = 'ALL',
    String q = '',
    int take = 30,
    int skip = 0,
  }) async {
    adminTransactionRequests.add({'currency': currency, 'type': type, 'q': q, 'take': take, 'skip': skip});
    if (adminTransactionError != null) throw adminTransactionError!;
    final needle = q.trim().toLowerCase();
    final all = adminLedger[currency] ?? const <Map<String, dynamic>>[];
    final filtered = all.where((item) {
      if (type != 'ALL' && item['type'] != type) return false;
      if (needle.isNotEmpty) {
        final username = ((item['user'] as Map?)?['username'] as String? ?? '').toLowerCase();
        if (!username.contains(needle)) return false;
      }
      return true;
    }).toList();
    final start = skip.clamp(0, filtered.length);
    final end = (start + take).clamp(0, filtered.length);
    final types = currency == 'DIAMONDS'
        ? const ['ALL', 'EARNING', 'GIFT_EARNING', 'WITHDRAWAL', 'WITHDRAWAL_REFUND', 'ADJUSTMENT']
        : const [
            'ALL',
            'COIN_PURCHASE',
            'GIFT_SENT',
            'GIFT_RECEIVED',
            'CALL_CHARGE',
            'CHAT_CHARGE',
            'REWARD',
            'REFUND',
            'WITHDRAWAL',
            'SUBSCRIPTION',
            'ADJUSTMENT',
          ];
    return {
      'currency': currency,
      'type': type,
      'types': types,
      'q': q,
      'take': take,
      'skip': skip,
      'total': filtered.length,
      'hasMore': end < filtered.length,
      'items': filtered.sublist(start, end),
    };
  }

  @override
  Future<Map<String, dynamic>> adminListPurchases({String status = 'ALL', int take = 30, int skip = 0}) async {
    adminPurchaseRequests.add({'status': status, 'take': take, 'skip': skip});
    if (adminTransactionError != null) throw adminTransactionError!;
    final filtered = status == 'ALL'
        ? adminPurchases
        : adminPurchases.where((item) => item['status'] == status).toList();
    final start = skip.clamp(0, filtered.length);
    final end = (start + take).clamp(0, filtered.length);
    return {
      'status': status,
      'take': take,
      'skip': skip,
      'total': filtered.length,
      'hasMore': end < filtered.length,
      'items': filtered.sublist(start, end),
    };
  }

  @override
  Future<Map<String, dynamic>> adminAnalytics({int days = 14}) async {
    adminAnalyticsCalls++;
    if (adminAnalyticsError != null) throw adminAnalyticsError!;
    return adminAnalyticsData;
  }

  @override
  Future<Map<String, dynamic>> adminBroadcastNotification({
    required String title,
    String body = '',
    String audience = 'ALL',
  }) async {
    adminBroadcasts.add({'title': title, 'body': body, 'audience': audience});
    if (adminBroadcastError != null) throw adminBroadcastError!;
    return adminBroadcastResponse ?? {'sent': 2, 'audience': audience, 'title': title};
  }

  @override
  Future<Map<String, dynamic>> adminAuditLogs({int take = 40}) async {
    adminAuditRequests.add({'take': take});
    if (adminAuditError != null) throw adminAuditError!;
    return {'take': take, 'items': adminAuditItems.take(take).toList()};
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
