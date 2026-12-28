import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pulse/api/pulse_api.dart';
import 'package:pulse/screens/vip_benefits_screen.dart';
import 'package:pulse/screens/vip_management_screen.dart';
import 'package:pulse/screens/vip_membership_screen.dart';

class _FakeVipApi extends PulseApi {
  _FakeVipApi({this.active = false}) : super();

  final bool active;
  bool cancelled = false;

  @override
  Future<Map<String, dynamic>> getVipPlans() async => {
        'currency': 'USD',
        'note': 'VIP plans are priced in USD per 30-day period.',
        'currentPlanId': active ? 'GOLD' : null,
        'currentSubscription': active
            ? {
                'id': 'sub_1',
                'planId': 'GOLD',
                'planName': 'Gold',
                'status': 'ACTIVE',
                'expiresAt': '2027-01-27T00:00:00.000Z',
              }
            : null,
        'plans': [
          {
            'id': 'BASIC',
            'name': 'Basic',
            'priceCents': 499,
            'priceLabel': '\$4.99',
            'popular': false,
            'isCurrent': false,
            'isUpgrade': false,
            'isDowngrade': active,
            'highlights': ['Basic VIP badge'],
          },
          {
            'id': 'SILVER',
            'name': 'Silver',
            'priceCents': 999,
            'priceLabel': '\$9.99',
            'popular': false,
            'isCurrent': false,
            'isUpgrade': false,
            'isDowngrade': active,
            'highlights': ['Advanced discovery filters'],
          },
          {
            'id': 'GOLD',
            'name': 'Gold',
            'priceCents': 1999,
            'priceLabel': '\$19.99',
            'popular': true,
            'isCurrent': active,
            'isUpgrade': false,
            'isDowngrade': false,
            'highlights': ['Exclusive VIP gifts'],
          },
          {
            'id': 'PREMIUM',
            'name': 'Premium',
            'priceCents': 3499,
            'priceLabel': '\$34.99',
            'popular': false,
            'isCurrent': false,
            'isUpgrade': active,
            'isDowngrade': false,
            'highlights': ['Unlimited daily matches'],
          },
        ],
        'methods': [
          {
            'id': 'web_gateway',
            'provider': 'WEB_GATEWAY',
            'configured': false,
            'reason': 'Stripe Checkout is not configured.',
            'setupHint': 'Set STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET in backend/.env.',
          },
        ],
      };

  @override
  Future<Map<String, dynamic>> getVipBenefits() async => {
        'currentPlanId': active ? 'GOLD' : null,
        'currentPlanName': active ? 'Gold' : 'Free',
        'benefits': [
          {
            'id': 'vip_badge',
            'title': 'VIP badge',
            'description': 'VIP badge description',
            'icon': 'workspace_premium',
            'unlocked': active,
            'availability': {'BASIC': true, 'SILVER': true, 'GOLD': true, 'PREMIUM': true},
            'planDetails': {'BASIC': 'Basic VIP', 'SILVER': 'Silver VIP', 'GOLD': 'Gold VIP', 'PREMIUM': 'Premium VIP'},
          },
          {
            'id': 'exclusive_gifts',
            'title': 'Exclusive gifts',
            'description': 'Exclusive gifts description',
            'icon': 'card_giftcard',
            'unlocked': active,
            'availability': {'BASIC': false, 'SILVER': false, 'GOLD': true, 'PREMIUM': true},
            'planDetails': {'GOLD': 'Gold VIP gifts', 'PREMIUM': 'All VIP gifts'},
          },
        ],
        'customisation': {
          'currentTheme': 'default',
          'currentFrame': 'none',
          'themes': [
            {
              'id': 'default',
              'label': 'Classic Pulse',
              'minimumPlanId': null,
              'primaryHex': '#6C63FF',
              'unlocked': true,
            },
          ],
          'frames': [
            {
              'id': 'none',
              'label': 'None',
              'minimumPlanId': null,
              'colorHex': '#E6E8EF',
              'unlocked': true,
            },
          ],
        },
        'exclusiveGifts': [
          {
            'code': 'little_crown',
            'name': 'Little Crown',
            'emoji': '👑',
            'minimumPlanId': 'GOLD',
            'note': 'VIP spotlight gift',
            'unlocked': active,
          },
        ],
      };

  @override
  Future<Map<String, dynamic>> getVipSubscription() async => {
        'isVip': active,
        'currentPlan': {'id': active ? 'GOLD' : 'FREE', 'name': active ? 'Gold' : 'Free'},
        'subscription': active
            ? {
                'id': 'sub_1',
                'status': 'ACTIVE',
                'cancelAtPeriodEnd': cancelled,
              }
            : null,
        'expiryDate': active ? '2027-01-27T00:00:00.000Z' : null,
        'renewalDate': active && !cancelled ? '2027-01-27T00:00:00.000Z' : null,
        'canUpgrade': active,
        'canCancel': active && !cancelled,
        'canResume': active && cancelled,
        'upgradeOptions': active
            ? [
                {
                  'id': 'PREMIUM',
                  'name': 'Premium',
                  'upgradePriceLabel': '\$18.00',
                  'prorated': true,
                },
              ]
            : [],
        'paymentHistory': active
            ? [
                {
                  'id': 'pay_1',
                  'planName': 'Gold',
                  'kind': 'SUBSCRIPTION',
                  'amountLabel': '\$19.99',
                  'provider': 'WEB_GATEWAY',
                  'status': 'PAID',
                  'reference': 'VIPP-TEST-001',
                  'paidAt': '2026-12-28T10:00:00.000Z',
                },
              ]
            : [],
        'paymentHistoryTotal': active ? 1 : 0,
      };

  @override
  Future<Map<String, dynamic>> cancelVipSubscription({bool immediate = false}) async {
    cancelled = true;
    return {'cancelled': true};
  }
}

Widget _wrap(PulseApi api, Widget home) {
  return ChangeNotifierProvider<PulseApi>.value(
    value: api,
    child: MaterialApp(home: home),
  );
}

void main() {
  testWidgets('Page 43 shows Basic, Silver, Gold, Premium plans and honest notice', (tester) async {
    await tester.pumpWidget(_wrap(_FakeVipApi(), const VipMembershipScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Web checkout not configured'), findsOneWidget);
    final scrollable = find.byType(Scrollable).first;
    for (final plan in ['Basic', 'Silver', 'Gold', 'Premium']) {
      await tester.scrollUntilVisible(find.text(plan), 240, scrollable: scrollable);
      expect(find.text(plan), findsOneWidget);
    }
  });

  testWidgets('Page 44 shows VIP benefits and customisation card', (tester) async {
    await tester.pumpWidget(_wrap(_FakeVipApi(active: true), const VipBenefitsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('VIP badge'), findsOneWidget);
    expect(find.text('Exclusive gifts'), findsOneWidget);
    expect(find.text('Profile customisation'), findsOneWidget);
    expect(find.text('Classic Pulse'), findsOneWidget);
  });

  testWidgets('Page 45 shows current plan, expiry, renewal, upgrade, cancel and payment history',
      (tester) async {
    await tester.pumpWidget(_wrap(_FakeVipApi(active: true), const VipManagementScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Gold VIP'), findsOneWidget);
    expect(find.text('Subscription expiry'), findsOneWidget);
    expect(find.text('Renewal date'), findsOneWidget);
    expect(find.text('Upgrade to Premium'), findsOneWidget);
    expect(find.text('Cancel membership'), findsOneWidget);
    expect(find.text('Payment history'), findsOneWidget);
    expect(find.textContaining('VIPP-TEST-001'), findsOneWidget);
  });
}
