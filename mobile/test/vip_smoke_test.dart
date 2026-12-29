import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pulse/api/pulse_api.dart';
import 'package:pulse/screens/profile_screen.dart';
import 'package:pulse/screens/vip_benefits_screen.dart';
import 'package:pulse/screens/vip_membership_screen.dart';
import 'package:pulse/screens/vip_subscription_screen.dart';
import 'package:pulse/utils/vip_helpers.dart';
import 'package:pulse/utils/wallet_helpers.dart';

// ---------------------------------------------------------------------------
// Fixtures
// ---------------------------------------------------------------------------

const _benefitDefs = <Map<String, String>>[
  {
    'key': 'vip_badge',
    'title': 'VIP badge',
    'description': 'A visible VIP badge on your profile and across Pulse.',
  },
  {
    'key': 'visibility_boost',
    'title': 'Profile visibility boost',
    'description': 'Your profile gets extra reach in discovery and recommendations.',
  },
  {
    'key': 'advanced_discovery_filters',
    'title': 'Advanced discovery filters',
    'description': 'Use advanced discovery filters to narrow matches.',
  },
  {
    'key': 'profile_customisation',
    'title': 'Additional profile customisation',
    'description': 'Extra profile customisation options to stand out.',
  },
  {
    'key': 'exclusive_gifts',
    'title': 'Exclusive gifts',
    'description': 'Unlock VIP-only gifts and extras.',
  },
  {
    'key': 'daily_matching',
    'title': 'Additional daily matching opportunities',
    'description': 'Get extra daily Quick Match opportunities.',
  },
];

const _silverKeys = ['vip_badge', 'visibility_boost', 'daily_matching'];
const _goldKeys = [
  'vip_badge',
  'visibility_boost',
  'advanced_discovery_filters',
  'exclusive_gifts',
  'daily_matching',
];
const _premiumKeys = [
  'vip_badge',
  'visibility_boost',
  'advanced_discovery_filters',
  'profile_customisation',
  'exclusive_gifts',
  'daily_matching',
];

List<Map<String, dynamic>> _benefitsFor(List<String> keys) => _benefitDefs
    .where((benefit) => keys.contains(benefit['key']))
    .map((benefit) => Map<String, dynamic>.from(benefit))
    .toList();

Map<String, dynamic> _plan({
  required String id,
  required String name,
  required int priceCents,
  required String priceLabel,
  required String priceCaption,
  required String interval,
  required String intervalLabel,
  required int rank,
  required List<String> benefitKeys,
  String? productId,
  bool popular = false,
  String tagline = '',
  String description = '',
}) =>
    {
      'id': id,
      'name': name,
      'priceCents': priceCents,
      'priceLabel': priceLabel,
      'priceCaption': priceCaption,
      'currency': 'USD',
      'interval': interval,
      'intervalLabel': intervalLabel,
      'productId': productId,
      'tagline': tagline.isEmpty ? '$name tagline' : tagline,
      'description': description.isEmpty ? '$name description' : description,
      'popular': popular,
      'rank': rank,
      'isFree': priceCents == 0,
      'benefitKeys': benefitKeys,
      'benefits': _benefitsFor(benefitKeys),
    };

List<Map<String, dynamic>> _plans() => [
      _plan(
        id: 'basic',
        name: 'Basic',
        priceCents: 0,
        priceLabel: r'$0',
        priceCaption: 'Free forever',
        interval: 'forever',
        intervalLabel: 'forever',
        rank: 0,
        benefitKeys: const [],
        tagline: 'Everything you need to get started.',
        description: 'The free Pulse membership. No expiry and no renewal.',
      ),
      _plan(
        id: 'silver',
        name: 'Silver',
        priceCents: 499,
        priceLabel: r'$4.99',
        priceCaption: r'$4.99 / month',
        interval: 'month',
        intervalLabel: 'month',
        rank: 1,
        productId: 'pulse_vip_silver_monthly',
        benefitKeys: _silverKeys,
        tagline: 'Stand out and get seen more.',
      ),
      _plan(
        id: 'gold',
        name: 'Gold',
        priceCents: 999,
        priceLabel: r'$9.99',
        priceCaption: r'$9.99 / month',
        interval: 'month',
        intervalLabel: 'month',
        rank: 2,
        productId: 'pulse_vip_gold_monthly',
        popular: true,
        benefitKeys: _goldKeys,
        tagline: 'More ways to discover great matches.',
      ),
      _plan(
        id: 'premium',
        name: 'Premium',
        priceCents: 1999,
        priceLabel: r'$19.99',
        priceCaption: r'$19.99 / month',
        interval: 'month',
        intervalLabel: 'month',
        rank: 3,
        productId: 'pulse_vip_premium_monthly',
        benefitKeys: _premiumKeys,
        tagline: 'The complete VIP experience.',
      ),
    ];

const _note =
    'VIP plans are billed monthly in USD through Stripe Checkout. Your membership and benefits are activated only after the server verifies payment; Basic is free forever.';
const _notConfiguredReason = 'Card & wallet checkout is not configured on this server.';
const _setupHint = 'Set STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET in backend/.env and restart the API.';
const _expiresAt = '2027-01-28T12:00:00.000Z';
const _startedAt = '2026-12-28T12:00:00.000Z';

Map<String, dynamic> _payment({
  required String id,
  required String planId,
  required String planName,
  required String kind,
  required String amountLabel,
  required String reference,
  String status = 'PAID',
  int? amountCents,
  String? failureReason,
  String? checkoutUrl,
}) =>
    {
      'id': id,
      'planId': planId,
      'planName': planName,
      'kind': kind,
      'amountCents': amountCents ?? (((double.tryParse(amountLabel.replaceAll(r'$', '')) ?? 0) * 100).round()),
      'amountLabel': amountLabel,
      'currency': 'USD',
      'provider': 'WEB_GATEWAY',
      'status': status,
      'reference': reference,
      'failureReason': failureReason,
      if (status == 'PENDING' && checkoutUrl != null) 'checkoutUrl': checkoutUrl,
      'createdAt': '2026-12-28T12:00:00.000Z',
      'updatedAt': '2026-12-28T12:00:00.000Z',
      'paidAt': status == 'PAID' ? '2026-12-28T12:00:00.000Z' : null,
      'periodStart': status == 'PAID' ? '2026-12-28T12:00:00.000Z' : null,
      'periodEnd': status == 'PAID' ? _expiresAt : null,
    };

Map<String, dynamic> _pendingPaymentFor(String planId, {String kind = 'NEW', int seq = 1}) {
  final plan = _plans().firstWhere((p) => p['id'] == planId);
  final id = 'vip_pay_$seq';
  return _payment(
    id: id,
    planId: planId,
    planName: plan['name'] as String,
    kind: kind,
    amountLabel: plan['priceLabel'] as String,
    amountCents: plan['priceCents'] as int,
    reference: 'VIP-TEST-${seq.toString().padLeft(4, '0')}',
    status: 'PENDING',
    checkoutUrl: 'https://checkout.stripe.com/c/pay/cs_$id',
  );
}

Map<String, dynamic> _activePaymentFor(String planId, {String kind = 'NEW', String reference = 'VIP-PAID-0001'}) {
  final plan = _plans().firstWhere((p) => p['id'] == planId);
  return _payment(
    id: 'paid_${planId.toLowerCase()}',
    planId: planId,
    planName: plan['name'] as String,
    kind: kind,
    amountLabel: plan['priceLabel'] as String,
    amountCents: plan['priceCents'] as int,
    reference: reference,
  );
}

DioException _apiError(String message, {int status = 503}) {
  final options = RequestOptions(path: '/vip/test');
  return DioException(
    requestOptions: options,
    response: Response(requestOptions: options, statusCode: status, data: {'message': message}),
  );
}

// ---------------------------------------------------------------------------
// Fake API
// ---------------------------------------------------------------------------

class _FakeVipApi extends PulseApi {
  _FakeVipApi({
    this.currentPlanId = 'basic',
    List<Map<String, dynamic>>? payments,
    this.pendingPayment,
    this.lastExpired,
    Map<String, dynamic>? paymentMethod,
  })  : payments = payments ?? [],
        paymentMethod = paymentMethod ??
            const {
              'id': 'web_gateway',
              'provider': 'WEB_GATEWAY',
              'name': 'Card & wallet checkout',
              'configured': true,
              'status': 'ready',
              'reason': null,
              'setupHint': null,
            };

  String currentPlanId;
  String subscriptionStatus = 'ACTIVE';
  bool cancelAtPeriodEnd = false;
  String? renewalDate = _expiresAt;
  List<Map<String, dynamic>> payments;
  Map<String, dynamic>? pendingPayment;
  Map<String, dynamic>? lastExpired;
  Map<String, dynamic> paymentMethod;
  Map<String, dynamic>? profile;
  Map<String, dynamic>? paymentStatusResponse;

  Object? plansError;
  Object? benefitsError;
  Object? subscriptionError;
  Object? subscribeError;
  Object? upgradeError;
  Object? cancelError;
  Object? paymentError;
  Object? paymentsError;

  int plansCalls = 0;
  int benefitsCalls = 0;
  int subscriptionCalls = 0;
  int subscribeCalls = 0;
  int upgradeCalls = 0;
  int cancelCalls = 0;
  int paymentCalls = 0;
  int paymentsCalls = 0;
  String? lastSubscribePlanId;
  String? lastUpgradePlanId;
  String? lastPaymentId;
  int? lastTake;
  int? lastSkip;
  int _seq = 0;

  bool get isVip => currentPlanId != 'basic';

  Map<String, dynamic> _subscriptionPayload() {
    final plan = _plans().firstWhere((p) => p['id'] == currentPlanId);
    final cancelled = cancelAtPeriodEnd || subscriptionStatus == 'CANCELLED';
    final subscription = isVip
        ? {
            'planId': currentPlanId,
            'planName': plan['name'],
            'status': cancelled ? 'CANCELLED' : 'ACTIVE',
            'isVip': true,
            'isFree': false,
            'startedAt': _startedAt,
            'expiresAt': _expiresAt,
            'renewalDate': cancelled ? null : renewalDate,
            'cancelAtPeriodEnd': cancelled,
            'cancelledAt': cancelled ? '2026-12-29T12:00:00.000Z' : null,
            'autoRenew': !cancelled,
            'daysRemaining': 31,
          }
        : {
            'planId': 'basic',
            'planName': 'Basic',
            'status': 'ACTIVE',
            'isVip': false,
            'isFree': true,
            'startedAt': null,
            'expiresAt': null,
            'renewalDate': null,
            'cancelAtPeriodEnd': false,
            'cancelledAt': null,
            'autoRenew': false,
            'daysRemaining': null,
          };
    return {
      'currentPlan': plan,
      'subscription': subscription,
      'isVip': isVip,
      'lastExpired': lastExpired,
      'pendingPayment': pendingPayment,
    };
  }

  List<Map<String, dynamic>> _plansPayload() => _plans()
      .map((plan) => {...plan, 'current': plan['id'] == currentPlanId})
      .toList();

  List<String> _availablePlanIds(String key) =>
      _plans().where((plan) => (plan['benefitKeys'] as List).contains(key)).map((plan) => plan['id'] as String).toList();

  @override
  Future<Map<String, dynamic>> getVipPlans() async {
    plansCalls++;
    if (plansError != null) throw plansError!;
    return {
      'plans': _plansPayload(),
      'benefits': _benefitDefs
          .map((benefit) => {
                ...benefit,
                'availableInPlanIds': _availablePlanIds(benefit['key']!),
              })
          .toList(),
      'currentPlanId': currentPlanId,
      'currency': 'USD',
      'note': _note,
      'paymentMethod': paymentMethod,
      ..._subscriptionPayload(),
    };
  }

  @override
  Future<Map<String, dynamic>> getVipBenefits() async {
    benefitsCalls++;
    if (benefitsError != null) throw benefitsError!;
    final currentKeys = (_plans().firstWhere((p) => p['id'] == currentPlanId)['benefitKeys'] as List);
    return {
      'benefits': _benefitDefs.map((benefit) {
        final ids = _availablePlanIds(benefit['key']!);
        return {
          ...benefit,
          'availableIn': ids
              .map((id) => {'id': id, 'name': vipPlanTitle(id)})
              .toList(),
          'availableInPlanIds': ids,
          'includedInCurrentPlan': currentKeys.contains(benefit['key']),
        };
      }).toList(),
      'plans': _plans()
          .map((plan) => {
                'id': plan['id'],
                'name': plan['name'],
                'priceLabel': plan['priceLabel'],
                'priceCaption': plan['priceCaption'],
                'benefitKeys': plan['benefitKeys'],
                'current': plan['id'] == currentPlanId,
              })
          .toList(),
      'currentPlanId': currentPlanId,
      'note': _note,
      ..._subscriptionPayload(),
    };
  }

  @override
  Future<Map<String, dynamic>> getVipSubscription() async {
    subscriptionCalls++;
    if (subscriptionError != null) throw subscriptionError!;
    final current = _plans().firstWhere((p) => p['id'] == currentPlanId);
    final currentRank = current['rank'] as int;
    final upgradeOptions = _plans()
        .where((plan) => (plan['rank'] as int) > currentRank)
        .map((plan) => {
              ...plan,
              'action': currentPlanId == 'basic' ? 'subscribe' : 'upgrade',
            })
        .toList();
    final history = payments.take(20).toList();
    return {
      ..._subscriptionPayload(),
      'canUpgrade': upgradeOptions.isNotEmpty,
      'upgradeAction': currentPlanId == 'basic' ? 'subscribe' : 'upgrade',
      'upgradeOptions': upgradeOptions,
      'canCancel': isVip && subscriptionStatus == 'ACTIVE' && !cancelAtPeriodEnd,
      'paymentMethod': paymentMethod,
      'paymentHistory': history,
      'paymentHistoryTotal': payments.length,
      'note': _note,
    };
  }

  @override
  Future<Map<String, dynamic>> getVipPayments({int take = 20, int skip = 0}) async {
    paymentsCalls++;
    lastTake = take;
    lastSkip = skip;
    if (paymentsError != null) throw paymentsError!;
    final slice = payments.skip(skip).take(take).toList();
    return {
      'items': slice,
      'total': payments.length,
      'take': take,
      'skip': skip,
      'hasMore': skip + slice.length < payments.length,
    };
  }

  @override
  Future<Map<String, dynamic>> subscribeVip(String planId) async {
    subscribeCalls++;
    lastSubscribePlanId = planId;
    if (subscribeError != null) throw subscribeError!;
    _seq++;
    final payment = _pendingPaymentFor(planId, kind: 'NEW', seq: _seq);
    pendingPayment = payment;
    return {
      'payment': payment,
      'checkoutUrl': payment['checkoutUrl'],
      'planId': planId,
      'kind': 'NEW',
    };
  }

  @override
  Future<Map<String, dynamic>> upgradeVip(String planId) async {
    upgradeCalls++;
    lastUpgradePlanId = planId;
    if (upgradeError != null) throw upgradeError!;
    _seq++;
    final payment = _pendingPaymentFor(planId, kind: 'UPGRADE', seq: _seq);
    pendingPayment = payment;
    return {
      'payment': payment,
      'checkoutUrl': payment['checkoutUrl'],
      'planId': planId,
      'kind': 'UPGRADE',
    };
  }

  @override
  Future<Map<String, dynamic>> cancelVip() async {
    cancelCalls++;
    if (cancelError != null) throw cancelError!;
    if (!isVip) {
      throw _apiError('You are on the Basic plan. There is no paid membership to cancel.', status: 400);
    }
    if (cancelAtPeriodEnd || subscriptionStatus == 'CANCELLED') {
      return {'cancelled': true, 'alreadyCancelled': true, ..._subscriptionPayload()};
    }
    cancelAtPeriodEnd = true;
    subscriptionStatus = 'CANCELLED';
    renewalDate = null;
    return {'cancelled': true, 'alreadyCancelled': false, ..._subscriptionPayload()};
  }

  @override
  Future<Map<String, dynamic>> getVipPayment(String idOrReference) async {
    paymentCalls++;
    lastPaymentId = idOrReference;
    if (paymentError != null) throw paymentError!;
    final pending = pendingPayment;
    if (pending == null) {
      throw _apiError('VIP payment not found', status: 404);
    }
    final requested = paymentStatusResponse;
    final status = ((requested?['status'] as String?) ?? 'PENDING').trim().toUpperCase();
    if (status == 'PAID') {
      final paid = <String, dynamic>{
        ...pending,
        'status': 'PAID',
        'failureReason': null,
        'paidAt': '2026-12-28T12:00:00.000Z',
        'periodStart': '2026-12-28T12:00:00.000Z',
        'periodEnd': _expiresAt,
      }..remove('checkoutUrl');
      currentPlanId = pending['planId'] as String;
      subscriptionStatus = 'ACTIVE';
      cancelAtPeriodEnd = false;
      renewalDate = _expiresAt;
      pendingPayment = null;
      payments.insert(0, paid);
      return {'payment': paid, ..._subscriptionPayload()};
    }
    if (status == 'PENDING') {
      return {'payment': pending, ..._subscriptionPayload()};
    }
    final failed = <String, dynamic>{
      ...pending,
      'status': status,
      'failureReason': (requested?['failureReason'] as String?) ?? 'Stripe reported that the payment failed.',
    }..remove('checkoutUrl');
    pendingPayment = null;
    return {'payment': failed, ..._subscriptionPayload()};
  }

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

void _useLargeSurface(WidgetTester tester, {Size size = const Size(900, 4200)}) {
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

void main() {
  group('VIP helpers', () {
    test('maps plans, benefits, statuses and dates to readable labels', () {
      expect(vipPlanTitle('BASIC'), 'Basic');
      expect(vipPlanTitle('silver'), 'Silver');
      expect(vipPlanTitle('gold'), 'Gold');
      expect(vipPlanTitle('premium'), 'Premium');
      expect(vipPlanName({'id': 'gold', 'name': 'Gold'}), 'Gold');
      expect(vipPlanRank('premium'), 3);
      expect(vipPlanRank('basic'), 0);
      expect(vipPlanIsBasic({'id': 'basic', 'isFree': true}), isTrue);
      expect(vipPlanIsBasic({'id': 'silver', 'isFree': false}), isFalse);

      expect(vipPlanColor('basic'), vipBasicColor);
      expect(vipPlanColor('gold'), vipGoldColor);
      expect(vipPlanColor('premium'), vipPremiumColor);
      expect(vipBenefitIcon('vip_badge'), Icons.verified_rounded);
      expect(vipBenefitIcon('daily_matching'), Icons.favorite_rounded);
      expect(vipBenefitIcon('unknown'), Icons.auto_awesome_rounded);

      expect(vipSubscriptionStatusLabel('ACTIVE'), 'Active');
      expect(vipSubscriptionStatusLabel('ACTIVE', cancelAtPeriodEnd: true), 'Cancels at period end');
      expect(vipSubscriptionStatusLabel('CANCELLED'), 'Cancelled');
      expect(vipSubscriptionStatusLabel('EXPIRED'), 'Expired');
      expect(vipPaymentKindLabel('NEW'), 'New subscription');
      expect(vipPaymentKindLabel('UPGRADE'), 'Plan upgrade');
      expect(vipPaymentKindLabel('RENEWAL'), 'Monthly renewal');
      expect(vipPaymentStatusLabel('PAID'), 'Paid');
      expect(vipPaymentStatusLabel('PENDING'), 'Pending');
      expect(vipPaymentStatusLabel('FAILED'), 'Failed');
      expect(vipPaymentStatusLabel('CANCELLED'), 'Cancelled');
    });

    test('formats plan prices, expiry and renewal from subscription payloads', () {
      final plans = _plans();
      expect(vipPlanPriceCaption(plans[0]), 'Free forever');
      expect(vipPlanPriceCaption(plans[1]), r'$4.99 / month');
      expect(vipPlanBenefitCountLabel(plans[1]), '3 benefits');
      expect(vipPlanBenefitCountLabel(plans[0]), 'No VIP benefits');
      expect(vipPlanBenefitCountLabel({'benefitKeys': _premiumKeys}), '6 benefits');

      final active = {
        'isVip': true,
        'status': 'ACTIVE',
        'cancelAtPeriodEnd': false,
        'expiresAt': _expiresAt,
        'renewalDate': _expiresAt,
        'daysRemaining': 31,
      };
      expect(vipExpiryLabel(active), formatWalletDate(_expiresAt));
      expect(vipRenewalLabel(active), formatWalletDate(_expiresAt));
      expect(vipDaysRemainingLabel(active), '31 days remaining');
      expect(vipExpiryLabel(null), 'No expiry');
      expect(vipRenewalLabel(null), 'No renewal');

      final cancelled = {
        ...active,
        'status': 'CANCELLED',
        'cancelAtPeriodEnd': true,
        'renewalDate': null,
      };
      expect(vipRenewalLabel(cancelled), 'Will not renew');
      final basic = {
        'isVip': false,
        'expiresAt': null,
        'renewalDate': null,
      };
      expect(vipRenewalLabel(basic), 'No renewal');
      expect(vipExpiryLabel(basic), 'No expiry');
    });

    test('reads pending checkout URLs only while a payment is pending', () {
      final pending = _pendingPaymentFor('silver');
      expect(vipPaymentIsPending(pending), isTrue);
      expect(vipPendingCheckoutUrl(pending), 'https://checkout.stripe.com/c/pay/cs_vip_pay_1');
      final paid = _activePaymentFor('silver');
      expect(vipPaymentIsPending(paid), isFalse);
      expect(vipPendingCheckoutUrl(paid), '');
      expect(vipPendingCheckoutUrl({...pending, 'status': 'FAILED'}), '');
      expect(vipPendingCheckoutUrl(null), '');
    });
  });

  group('Page 43 - VIP Membership', () {
    testWidgets('shows Basic as current plus Silver, Gold and Premium plans', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi();
      await tester.pumpWidget(_wrap(api, const VipMembershipScreen()));
      await _pumpLoad(tester);

      expect(find.text('VIP Membership'), findsOneWidget);
      expect(find.text('Basic plan'), findsOneWidget);
      expect(find.text('Choose your plan'), findsOneWidget);
      for (final id in ['basic', 'silver', 'gold', 'premium']) {
        expect(find.byKey(ValueKey('vip-plan-$id')), findsOneWidget);
      }
      expect(find.text(r'$4.99'), findsOneWidget);
      expect(find.text(r'$9.99'), findsOneWidget);
      expect(find.text(r'$19.99'), findsOneWidget);
      expect(find.text('per month'), findsNWidgets(3));
      expect(find.text('Free forever'), findsOneWidget);
      expect(find.text('MOST POPULAR'), findsOneWidget);
      // Header detail row + disabled button on the Basic card.
      expect(find.text('Current plan'), findsNWidgets(2));
      expect(find.text('Subscribe'), findsNWidgets(3));

      final basicAction = tester.widget<OutlinedButton>(find.byKey(const ValueKey('vip-plan-action-basic')));
      expect(basicAction.onPressed, isNull);
      final silverAction = tester.widget<FilledButton>(find.byKey(const ValueKey('vip-plan-action-silver')));
      expect(silverAction.onPressed, isNotNull);

      // Pending state returned by the server resumes the checkout card.
      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsNothing);
      expect(api.plansCalls, 1);
    });

    testWidgets('starts real Stripe checkout for Silver without faking activation', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi();
      await tester.pumpWidget(_wrap(api, const VipMembershipScreen()));
      await _pumpLoad(tester);

      await tester.tap(find.byKey(const ValueKey('vip-plan-action-silver')));
      await _pumpLoad(tester);

      expect(api.subscribeCalls, 1);
      expect(api.subscribeCalls + api.upgradeCalls, 1);
      expect(api.lastSubscribePlanId, 'silver');
      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsOneWidget);
      expect(find.textContaining('Checkout pending — Silver \u2022 \$4.99'), findsOneWidget);
      expect(find.byKey(const ValueKey('vip-open-checkout')), findsOneWidget);
      expect(find.byKey(const ValueKey('vip-check-payment')), findsOneWidget);
      // Still Basic until the server confirms payment.
      expect(find.text('Basic plan'), findsOneWidget);
      expect(find.text('Silver plan'), findsNothing);
      expect(find.textContaining('Silver membership is active'), findsNothing);
    });

    testWidgets('fails honestly when Stripe is not configured and shows the setup hint', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi(
        paymentMethod: const {
          'id': 'web_gateway',
          'provider': 'WEB_GATEWAY',
          'name': 'Card & wallet checkout',
          'configured': false,
          'status': 'not_configured',
          'reason': _notConfiguredReason,
          'setupHint': _setupHint,
        },
      )..subscribeError = _apiError('Card & wallet checkout is not configured. $_setupHint', status: 503);
      await tester.pumpWidget(_wrap(api, const VipMembershipScreen()));
      await _pumpLoad(tester);

      expect(find.textContaining(_notConfiguredReason), findsWidgets);
      expect(find.textContaining(_setupHint), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('vip-plan-action-silver')));
      await _pumpLoad(tester);

      expect(api.subscribeCalls, 1);
      expect(find.textContaining('Card & wallet checkout is not configured'), findsWidgets);
      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsNothing);
      expect(find.text('Basic plan'), findsOneWidget);
    });

    testWidgets('upgrades from an active paid plan to a higher plan only', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi(
        currentPlanId: 'silver',
        payments: [_activePaymentFor('silver')],
      );
      await tester.pumpWidget(_wrap(api, const VipMembershipScreen()));
      await _pumpLoad(tester);

      expect(find.text('Silver plan'), findsOneWidget);
      expect(find.text('Current plan'), findsNWidgets(2));
      expect(find.text('Default plan'), findsOneWidget);
      expect(find.text('Upgrade'), findsNWidgets(2));
      final basicAction = tester.widget<FilledButton>(find.byKey(const ValueKey('vip-plan-action-basic')));
      expect(basicAction.onPressed, isNull);
      final silverAction = tester.widget<OutlinedButton>(find.byKey(const ValueKey('vip-plan-action-silver')));
      expect(silverAction.onPressed, isNull);
      final goldAction = tester.widget<FilledButton>(find.byKey(const ValueKey('vip-plan-action-gold')));
      expect(goldAction.onPressed, isNotNull);
      final premiumAction = tester.widget<FilledButton>(find.byKey(const ValueKey('vip-plan-action-premium')));
      expect(premiumAction.onPressed, isNotNull);

      await tester.tap(find.byKey(const ValueKey('vip-plan-action-gold')));
      await _pumpLoad(tester);

      expect(api.upgradeCalls, 1);
      expect(api.subscribeCalls, 0);
      expect(api.lastUpgradePlanId, 'gold');
      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsOneWidget);
      expect(find.textContaining('Checkout pending — Gold \u2022 \$9.99'), findsOneWidget);
      expect(find.text('Silver plan'), findsOneWidget);
      expect(find.text('Gold plan'), findsNothing);
    });

    testWidgets('checks a pending payment and activates VIP only when the server reports PAID', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi();
      await tester.pumpWidget(_wrap(api, const VipMembershipScreen()));
      await _pumpLoad(tester);

      await tester.tap(find.byKey(const ValueKey('vip-plan-action-silver')));
      await _pumpLoad(tester);
      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsOneWidget);

      // Still pending: keep the pending card and tell the member honestly.
      await tester.tap(find.byKey(const ValueKey('vip-check-payment')));
      await _pumpLoad(tester);
      expect(api.paymentCalls, 1);
      expect(api.lastPaymentId, 'vip_pay_1');
      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsOneWidget);
      expect(find.textContaining('Payment is still pending'), findsOneWidget);
      expect(find.text('Basic plan'), findsOneWidget);

      // Server confirms paid: reload plans and show active membership.
      api.paymentStatusResponse = {'status': 'PAID'};
      await tester.tap(find.byKey(const ValueKey('vip-check-payment')));
      await _pumpLoad(tester);
      await _pumpLoad(tester);

      expect(api.paymentCalls, 2);
      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsNothing);
      expect(find.text('Silver plan'), findsOneWidget);
      expect(find.text('Active member'), findsOneWidget);
      expect(find.textContaining('Silver membership is active. Renews on'), findsOneWidget);
      expect(find.text('Basic plan'), findsNothing);
    });

    testWidgets('shows failed checkout honestly when the server reports FAILED', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi();
      await tester.pumpWidget(_wrap(api, const VipMembershipScreen()));
      await _pumpLoad(tester);

      await tester.tap(find.byKey(const ValueKey('vip-plan-action-gold')));
      await _pumpLoad(tester);
      api.paymentStatusResponse = {'status': 'FAILED', 'failureReason': 'Your card was declined.'};
      await tester.tap(find.byKey(const ValueKey('vip-check-payment')));
      await _pumpLoad(tester);
      await _pumpLoad(tester);

      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsNothing);
      expect(find.textContaining('Payment failed: Your card was declined.'), findsOneWidget);
      expect(find.text('Basic plan'), findsOneWidget);
      expect(find.text('Gold plan'), findsNothing);
    });

    testWidgets('shows an honest error state and retries plan loading', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi()..plansError = _apiError('Could not load VIP plans', status: 500);
      await tester.pumpWidget(_wrap(api, const VipMembershipScreen()));
      await _pumpLoad(tester);

      expect(find.text('Could not load VIP plans'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      api.plansError = null;
      await tester.tap(find.text('Try again'));
      await _pumpLoad(tester);
      expect(api.plansCalls, 2);
      expect(find.text('Choose your plan'), findsOneWidget);
      expect(find.text('Basic plan'), findsOneWidget);
    });

    testWidgets('resumes pending checkout and expired notice returned by the server', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi(
        pendingPayment: _pendingPaymentFor('gold', seq: 4),
        lastExpired: {
          'planId': 'silver',
          'planName': 'Silver',
          'expiredAt': _expiresAt,
        },
      );
      await tester.pumpWidget(_wrap(api, const VipMembershipScreen()));
      await _pumpLoad(tester);

      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsOneWidget);
      expect(find.textContaining('Checkout pending — Gold \u2022 \$9.99'), findsOneWidget);
      expect(find.textContaining('Your Silver membership expired on ${formatWalletDate(_expiresAt)}'), findsOneWidget);
      expect(find.text('Basic plan'), findsOneWidget);
    });
  });

  group('Page 44 - VIP Benefits', () {
    testWidgets('lists all six benefits with availability and locked state for Basic', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi();
      await tester.pumpWidget(_wrap(api, const VipBenefitsScreen()));
      await _pumpLoad(tester);

      expect(find.text('VIP Benefits'), findsWidgets);
      expect(find.text('0 of 6 benefits included'), findsOneWidget);
      expect(find.textContaining('You are on the free Basic plan'), findsOneWidget);
      for (final benefit in _benefitDefs) {
        expect(find.byKey(ValueKey('vip-benefit-${benefit['key']}')), findsOneWidget);
        expect(find.text(benefit['title']!), findsWidgets);
      }
      expect(find.text('Locked'), findsNWidgets(6));
      expect(find.text('Included'), findsNothing);
      // Each benefit lists the plans that include it, plus the plan rows.
      expect(find.text('Silver'), findsNWidgets(4));
      expect(find.text('Gold'), findsNWidgets(6));
      expect(find.text('Premium'), findsNWidgets(7));
      // Plans at a glance uses server plan data.
      expect(find.text('Plans at a glance'), findsOneWidget);
      expect(find.text('3 benefits'), findsOneWidget);
      expect(find.text('5 benefits'), findsOneWidget);
      expect(find.text('6 benefits'), findsOneWidget);
      expect(find.text('Upgrade membership'), findsOneWidget);
      expect(api.benefitsCalls, 1);
    });

    testWidgets('shows included and locked benefits for an active Gold member', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi(
        currentPlanId: 'gold',
        payments: [_activePaymentFor('gold')],
      );
      await tester.pumpWidget(_wrap(api, const VipBenefitsScreen()));
      await _pumpLoad(tester);

      expect(find.text('5 of 6 benefits included'), findsOneWidget);
      expect(find.text('Gold plan'), findsOneWidget);
      expect(find.textContaining('Your Gold plan includes 5 of 6 VIP benefits'), findsOneWidget);
      expect(find.text('Included'), findsNWidgets(5));
      expect(find.text('Locked'), findsOneWidget);
      final customisation = find.byKey(const ValueKey('vip-benefit-profile_customisation'));
      expect(find.descendant(of: customisation, matching: find.text('Locked')), findsOneWidget);
      expect(find.text('Upgrade membership'), findsOneWidget);
    });

    testWidgets('shows all benefits included for Premium and no upgrade needed', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi(
        currentPlanId: 'premium',
        payments: [_activePaymentFor('premium')],
      );
      await tester.pumpWidget(_wrap(api, const VipBenefitsScreen()));
      await _pumpLoad(tester);

      expect(find.text('6 of 6 benefits included'), findsOneWidget);
      expect(find.text('Premium plan'), findsOneWidget);
      expect(find.textContaining('All 6 VIP benefits are included in your Premium plan'), findsOneWidget);
      expect(find.text('Included'), findsNWidgets(6));
      expect(find.text('Locked'), findsNothing);
      expect(find.text('View membership plans'), findsOneWidget);
    });

    testWidgets('navigates to membership plans and subscription management', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi(currentPlanId: 'silver', payments: [_activePaymentFor('silver')]);
      await tester.pumpWidget(_wrap(api, const VipBenefitsScreen()));
      await _pumpLoad(tester);

      await tester.tap(find.byKey(const ValueKey('vip-benefits-upgrade')));
      await tester.pumpAndSettle();
      await _pumpLoad(tester);
      expect(find.text('VIP Membership'), findsOneWidget);
      expect(find.text('Silver plan'), findsOneWidget);
      expect(api.plansCalls, 1);

      Navigator.of(tester.element(find.byType(VipMembershipScreen))).pop();
      await tester.pumpAndSettle();
      await _pumpLoad(tester);

      await tester.tap(find.byKey(const ValueKey('vip-benefits-manage')));
      await tester.pumpAndSettle();
      await _pumpLoad(tester);
      expect(find.text('Subscription Management'), findsOneWidget);
      expect(find.text('Current membership'), findsOneWidget);
      expect(api.subscriptionCalls, 1);
    });

    testWidgets('shows pending checkout notice and load errors honestly', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi(pendingPayment: _pendingPaymentFor('silver', seq: 2));
      await tester.pumpWidget(_wrap(api, const VipBenefitsScreen()));
      await _pumpLoad(tester);

      expect(find.textContaining('You have a pending Silver checkout'), findsOneWidget);
      expect(find.text('Open membership'), findsOneWidget);
      await tester.tap(find.text('Open membership'));
      await tester.pumpAndSettle();
      await _pumpLoad(tester);
      expect(find.text('VIP Membership'), findsOneWidget);
      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsOneWidget);
      expect(api.plansCalls, 1);

      Navigator.of(tester.element(find.byType(VipMembershipScreen))).pop();
      await tester.pumpAndSettle();
      await _pumpLoad(tester);

      api.benefitsError = _apiError('Could not load VIP benefits', status: 500);
      await tester.tap(find.byTooltip('Refresh'));
      await _pumpLoad(tester);
      expect(api.benefitsCalls, 3);
      expect(find.text('Could not load VIP benefits'), findsOneWidget);
      expect(find.text('0 of 6 benefits included'), findsOneWidget);

      api.benefitsError = null;
      await tester.tap(find.byTooltip('Refresh'));
      await _pumpLoad(tester);
      expect(api.benefitsCalls, 4);
      expect(find.text('Could not load VIP benefits'), findsNothing);
      expect(find.text('0 of 6 benefits included'), findsOneWidget);
    });

    testWidgets('shows an honest initial load error and retries', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi()..benefitsError = _apiError('Could not load VIP benefits', status: 500);
      await tester.pumpWidget(_wrap(api, const VipBenefitsScreen()));
      await _pumpLoad(tester);

      expect(find.text('Could not load VIP benefits'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      api.benefitsError = null;
      await tester.tap(find.text('Try again'));
      await _pumpLoad(tester);
      expect(api.benefitsCalls, 2);
      expect(find.text('0 of 6 benefits included'), findsOneWidget);
      expect(find.byKey(const ValueKey('vip-benefit-vip_badge')), findsOneWidget);
    });
  });

  group('Page 45 - Subscription Management', () {
    testWidgets('shows Basic plan details, upgrade options, disabled cancel and empty history', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi();
      await tester.pumpWidget(_wrap(api, const VipSubscriptionScreen()));
      await _pumpLoad(tester);

      expect(find.text('Subscription Management'), findsOneWidget);
      expect(find.text('Current membership'), findsOneWidget);
      expect(find.text('Basic plan'), findsOneWidget);
      expect(find.text('Basic \u2022 Free forever'), findsWidgets);
      expect(find.text('No expiry — Basic is free forever'), findsOneWidget);
      expect(find.text('No renewal — Basic is free forever'), findsOneWidget);
      expect(find.text('Upgrade membership'), findsOneWidget);
      for (final id in ['silver', 'gold', 'premium']) {
        expect(find.byKey(ValueKey('vip-plan-$id')), findsOneWidget);
        expect(find.byKey(ValueKey('vip-upgrade-action-$id')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('vip-plan-basic')), findsNothing);
      expect(find.text('Subscribe to Silver'), findsOneWidget);
      expect(find.text('Subscribe to Gold'), findsOneWidget);
      expect(find.text('Subscribe to Premium'), findsOneWidget);

      final cancelButton = tester.widget<OutlinedButton>(find.byKey(const ValueKey('vip-cancel-button')));
      expect(cancelButton.onPressed, isNull);
      expect(find.text('Cancel membership (Basic is free)'), findsOneWidget);
      expect(find.textContaining('There is no paid membership to cancel'), findsOneWidget);
      expect(find.text('Payment history'), findsOneWidget);
      expect(find.text('No VIP payments yet'), findsOneWidget);
      expect(api.subscriptionCalls, 1);

      // Subscribing starts checkout and keeps the plan pending until verified.
      await tester.tap(find.byKey(const ValueKey('vip-upgrade-action-silver')));
      await _pumpLoad(tester);
      expect(api.subscribeCalls, 1);
      expect(api.upgradeCalls, 0);
      expect(api.lastSubscribePlanId, 'silver');
      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsOneWidget);
      expect(find.text('Basic plan'), findsOneWidget);
    });

    testWidgets('shows active Silver membership, expiry, renewal date and paid history', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi(
        currentPlanId: 'silver',
        payments: [_activePaymentFor('silver', reference: 'VIP-PAID-SILVER')],
      );
      await tester.pumpWidget(_wrap(api, const VipSubscriptionScreen()));
      await _pumpLoad(tester);

      expect(find.text('Silver plan'), findsOneWidget);
      expect(find.text('Active member'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Subscription expiry'), findsOneWidget);
      expect(find.text('Renewal date'), findsOneWidget);
      final expiry = formatWalletDate(_expiresAt);
      expect(find.text(expiry), findsNWidgets(2));
      expect(find.text('31 days remaining'), findsOneWidget);
      expect(find.text('Member since'), findsOneWidget);
      expect(find.text(formatWalletDate(_startedAt)), findsOneWidget);
      expect(find.text('Monthly \u2022 USD via Stripe Checkout'), findsOneWidget);

      // Only higher plans are offered as upgrades.
      expect(find.byKey(const ValueKey('vip-plan-silver')), findsNothing);
      expect(find.byKey(const ValueKey('vip-upgrade-action-gold')), findsOneWidget);
      expect(find.byKey(const ValueKey('vip-upgrade-action-premium')), findsOneWidget);
      expect(find.text('Upgrade to Gold'), findsOneWidget);
      expect(find.text('Upgrade to Premium'), findsOneWidget);

      final cancelButton = tester.widget<OutlinedButton>(find.byKey(const ValueKey('vip-cancel-button')));
      expect(cancelButton.onPressed, isNotNull);
      expect(find.text('Cancel membership'), findsWidgets);

      // Payment history shows the confirmed charge with reference and status.
      expect(find.text('Silver VIP \u2022 New subscription'), findsOneWidget);
      expect(find.text(r'$4.99'), findsWidgets);
      expect(find.text('Paid'), findsOneWidget);
      expect(find.text('Ref VIP-PAID-SILVER'), findsOneWidget);
      expect(find.textContaining('1 payment \u2022 pending and failed attempts are shown honestly'), findsOneWidget);
    });

    testWidgets('cancels a paid membership at period end after confirmation', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi(
        currentPlanId: 'silver',
        payments: [_activePaymentFor('silver')],
      );
      await tester.pumpWidget(_wrap(api, const VipSubscriptionScreen()));
      await _pumpLoad(tester);

      await tester.tap(find.byKey(const ValueKey('vip-cancel-button')));
      await tester.pumpAndSettle();
      expect(find.text('Cancel VIP membership?'), findsOneWidget);
      expect(find.textContaining('Your Silver benefits stay active until ${formatWalletDate(_expiresAt)}'), findsOneWidget);

      // Keeping the membership never calls the cancel API.
      await tester.tap(find.byKey(const ValueKey('vip-keep-membership')));
      await tester.pumpAndSettle();
      expect(api.cancelCalls, 0);
      expect(find.text('Active member'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('vip-cancel-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('vip-confirm-cancel')));
      await _pumpLoad(tester);
      await _pumpLoad(tester);
      await tester.pump(const Duration(milliseconds: 300));

      expect(api.cancelCalls, 1);
      expect(find.text('Cancels at period end'), findsOneWidget);
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.text('No renewal — cancelled'), findsOneWidget);
      expect(find.textContaining('Membership cancelled'), findsOneWidget);
      expect(find.textContaining('Renewal date'), findsOneWidget);
      expect(find.text(formatWalletDate(_expiresAt)), findsOneWidget);
      final cancelButton = tester.widget<OutlinedButton>(find.byKey(const ValueKey('vip-cancel-button')));
      expect(cancelButton.onPressed, isNull);
      expect(find.text('Cancellation scheduled'), findsOneWidget);
      expect(find.textContaining('will not renew'), findsWidgets);
    });

    testWidgets('keeps membership active and shows error when cancel fails', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi(
        currentPlanId: 'gold',
        payments: [_activePaymentFor('gold')],
      )..cancelError = _apiError('Card & wallet checkout is not configured.', status: 503);
      await tester.pumpWidget(_wrap(api, const VipSubscriptionScreen()));
      await _pumpLoad(tester);

      await tester.tap(find.byKey(const ValueKey('vip-cancel-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('vip-confirm-cancel')));
      await _pumpLoad(tester);
      await tester.pump(const Duration(milliseconds: 300));

      expect(api.cancelCalls, 1);
      expect(find.text('Card & wallet checkout is not configured.'), findsOneWidget);
      expect(find.text('Active member'), findsOneWidget);
      expect(find.text('Gold plan'), findsOneWidget);
      final cancelButton = tester.widget<OutlinedButton>(find.byKey(const ValueKey('vip-cancel-button')));
      expect(cancelButton.onPressed, isNotNull);
      expect(find.text('Cancellation scheduled'), findsNothing);
    });

    testWidgets('upgrade starts Stripe checkout and activates the higher plan after PAID', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi(
        currentPlanId: 'silver',
        payments: [_activePaymentFor('silver', reference: 'VIP-PAID-SILVER')],
      );
      await tester.pumpWidget(_wrap(api, const VipSubscriptionScreen()));
      await _pumpLoad(tester);

      await tester.tap(find.byKey(const ValueKey('vip-upgrade-action-gold')));
      await _pumpLoad(tester);

      expect(api.upgradeCalls, 1);
      expect(api.lastUpgradePlanId, 'gold');
      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsOneWidget);
      expect(find.textContaining('Checkout pending — Gold \u2022 \$9.99'), findsOneWidget);
      // Still Silver until the payment is confirmed.
      expect(find.text('Silver plan'), findsOneWidget);
      expect(find.text('Gold plan'), findsNothing);

      api.paymentStatusResponse = {'status': 'PAID'};
      await tester.tap(find.byKey(const ValueKey('vip-check-payment')));
      await _pumpLoad(tester);
      await _pumpLoad(tester);

      expect(api.paymentCalls, 1);
      expect(api.lastPaymentId, 'vip_pay_1');
      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsNothing);
      expect(find.text('Gold plan'), findsOneWidget);
      expect(find.textContaining('Gold membership is active. Renews on'), findsOneWidget);
      expect(find.byKey(const ValueKey('vip-upgrade-action-gold')), findsNothing);
      expect(find.byKey(const ValueKey('vip-upgrade-action-premium')), findsOneWidget);
      expect(find.text('Gold VIP \u2022 Plan upgrade'), findsOneWidget);
      expect(find.text('Silver VIP \u2022 New subscription'), findsOneWidget);
      expect(find.textContaining('2 payments'), findsOneWidget);
    });

    testWidgets('shows Premium as the highest plan with no upgrade options', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi(
        currentPlanId: 'premium',
        payments: [_activePaymentFor('premium')],
      );
      await tester.pumpWidget(_wrap(api, const VipSubscriptionScreen()));
      await _pumpLoad(tester);

      expect(find.text('Premium plan'), findsOneWidget);
      expect(find.byKey(const ValueKey('vip-plan-silver')), findsNothing);
      expect(find.byKey(const ValueKey('vip-plan-gold')), findsNothing);
      expect(find.byKey(const ValueKey('vip-plan-premium')), findsNothing);
      expect(find.textContaining("You're on Premium — the highest VIP plan"), findsOneWidget);
      expect(find.text('Cancel membership'), findsNWidgets(2));
    });

    testWidgets('shows pending checkout on entry and verifies it when the member returns from Stripe', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi(pendingPayment: _pendingPaymentFor('silver', seq: 3));
      await tester.pumpWidget(_wrap(api, const VipSubscriptionScreen()));
      await _pumpLoad(tester);

      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsOneWidget);
      expect(find.textContaining('Checkout pending — Silver \u2022 \$4.99'), findsOneWidget);
      expect(find.byKey(const ValueKey('vip-open-checkout')), findsOneWidget);
      expect(find.text('Basic plan'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('vip-check-payment')));
      await _pumpLoad(tester);
      expect(api.paymentCalls, 1);
      expect(api.lastPaymentId, 'vip_pay_3');
      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsOneWidget);
      expect(find.textContaining('Payment is still pending'), findsOneWidget);

      api.paymentStatusResponse = {'status': 'PAID'};
      await tester.tap(find.byKey(const ValueKey('vip-check-payment')));
      await _pumpLoad(tester);
      await _pumpLoad(tester);
      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsNothing);
      expect(find.text('Silver plan'), findsOneWidget);
      expect(find.textContaining('Silver membership is active. Renews on'), findsOneWidget);
    });

    testWidgets('paginates payment history with load more', (tester) async {
      _useLargeSurface(tester, size: const Size(900, 9000));
      final payments = List.generate(
        25,
        (index) => _activePaymentFor(
          index.isEven ? 'silver' : 'gold',
          kind: index == 0 ? 'NEW' : 'RENEWAL',
          reference: 'VIP-HIST-${index.toString().padLeft(2, '0')}',
        )..['id'] = 'vip_pay_hist_$index',
      );
      final api = _FakeVipApi(currentPlanId: 'silver', payments: payments);
      await tester.pumpWidget(_wrap(api, const VipSubscriptionScreen()));
      await _pumpLoad(tester);

      expect(find.textContaining('25 payments'), findsOneWidget);
      expect(find.byKey(const ValueKey('vip-payment-vip_pay_hist_0')), findsOneWidget);
      expect(find.byKey(const ValueKey('vip-payment-vip_pay_hist_20')), findsNothing);
      expect(find.byKey(const ValueKey('vip-load-more-payments')), findsOneWidget);
      expect(find.text('Load more payments (20 of 25)'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('vip-load-more-payments')));
      await _pumpLoad(tester);

      expect(api.paymentsCalls, 1);
      expect(api.lastTake, 20);
      expect(api.lastSkip, 20);
      expect(find.byKey(const ValueKey('vip-payment-vip_pay_hist_20')), findsOneWidget);
      expect(find.byKey(const ValueKey('vip-payment-vip_pay_hist_24')), findsOneWidget);
      expect(find.byKey(const ValueKey('vip-load-more-payments')), findsNothing);
    });

    testWidgets('shows failed and pending history rows honestly with not-configured notice', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi(
        currentPlanId: 'silver',
        payments: [
          _activePaymentFor('silver'),
          _payment(
            id: 'failed_try',
            planId: 'gold',
            planName: 'Gold',
            kind: 'UPGRADE',
            amountLabel: r'$9.99',
            reference: 'VIP-FAIL-0002',
            status: 'FAILED',
            failureReason: 'Stripe Checkout could not be started: network error',
          ),
          _payment(
            id: 'pending_try',
            planId: 'premium',
            planName: 'Premium',
            kind: 'UPGRADE',
            amountLabel: r'$19.99',
            reference: 'VIP-PEND-0003',
            status: 'PENDING',
            checkoutUrl: 'https://checkout.stripe.com/c/pay/cs_pending_try',
          ),
        ],
        paymentMethod: const {
          'id': 'web_gateway',
          'provider': 'WEB_GATEWAY',
          'name': 'Card & wallet checkout',
          'configured': false,
          'status': 'not_configured',
          'reason': _notConfiguredReason,
          'setupHint': _setupHint,
        },
      );
      await tester.pumpWidget(_wrap(api, const VipSubscriptionScreen()));
      await _pumpLoad(tester);

      expect(find.textContaining(_notConfiguredReason), findsWidgets);
      expect(find.textContaining(_setupHint), findsWidgets);
      expect(find.text('Gold VIP \u2022 Plan upgrade'), findsOneWidget);
      expect(find.text('Failed'), findsOneWidget);
      expect(find.textContaining('Stripe Checkout could not be started: network error'), findsOneWidget);
      expect(find.text('Premium VIP \u2022 Plan upgrade'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.textContaining('Waiting for Stripe payment confirmation'), findsOneWidget);
      // Pending history rows never create a fake active plan.
      expect(find.text('Silver plan'), findsOneWidget);
      expect(find.textContaining('3 payments'), findsOneWidget);
    });

    testWidgets('loads subscription error and retries; surfaces upgrade errors honestly', (tester) async {
      _useLargeSurface(tester);
      final api = _FakeVipApi()..subscriptionError = _apiError('Subscription service unavailable', status: 503);
      await tester.pumpWidget(_wrap(api, const VipSubscriptionScreen()));
      await _pumpLoad(tester);

      expect(find.text('Subscription service unavailable'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      api.subscriptionError = null;
      await tester.tap(find.text('Try again'));
      await _pumpLoad(tester);
      expect(api.subscriptionCalls, 2);
      expect(find.text('Current membership'), findsOneWidget);

      api.subscribeError = _apiError('Card & wallet checkout is not configured. $_setupHint', status: 503);
      await tester.tap(find.byKey(const ValueKey('vip-upgrade-action-gold')));
      await _pumpLoad(tester);
      expect(api.subscribeCalls, 1);
      expect(api.upgradeCalls, 0);
      expect(find.textContaining('Card & wallet checkout is not configured'), findsWidgets);
      expect(find.byKey(const ValueKey('vip-pending-checkout')), findsNothing);
      expect(find.text('Basic plan'), findsOneWidget);
    });
  });

  group('Profile entry', () {
    testWidgets('Profile exposes VIP Membership and opens Page 43', (tester) async {
      _useLargeSurface(tester, size: const Size(900, 3000));
      final api = _FakeVipApi();
      await tester.pumpWidget(_wrap(api, const ProfileScreen()));
      await _pumpLoad(tester);
      await _pumpLoad(tester);

      final entry = find.byKey(const ValueKey('profile-vip-membership'));
      expect(entry, findsOneWidget);
      expect(find.text('VIP Membership'), findsOneWidget);

      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      await _pumpLoad(tester);

      expect(find.text('VIP Membership'), findsOneWidget);
      expect(find.text('Choose your plan'), findsOneWidget);
      expect(find.text('Basic plan'), findsOneWidget);
      expect(api.plansCalls, 1);
    });
  });
}
