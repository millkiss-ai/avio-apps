import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/utils/vip_helpers.dart';

void main() {
  group('vip_helpers', () {
    test('orders VIP tiers correctly and checks upgrades', () {
      expect(vipPlanTier('FREE'), 0);
      expect(vipPlanTier('BASIC'), 1);
      expect(vipPlanTier('SILVER'), 2);
      expect(vipPlanTier('GOLD'), 3);
      expect(vipPlanTier('PREMIUM'), 4);
      expect(vipCanUpgradeTo(null, 'BASIC'), isTrue);
      expect(vipCanUpgradeTo('BASIC', 'GOLD'), isTrue);
      expect(vipCanUpgradeTo('GOLD', 'SILVER'), isFalse);
      expect(vipCanUpgradeTo('GOLD', 'GOLD'), isFalse);
    });

    test('formats subscription and payment statuses honestly', () {
      expect(vipSubscriptionStatusLabel('ACTIVE'), 'Active');
      expect(
        vipSubscriptionStatusLabel('ACTIVE', cancelAtPeriodEnd: true),
        'Cancels at period end',
      );
      expect(vipSubscriptionStatusLabel('EXPIRED'), 'Expired');
      expect(vipSubscriptionStatusLabel(null), 'Free plan');
      expect(vipPaymentStatusLabel('PAID'), 'Paid');
      expect(vipPaymentStatusLabel('REFUNDED'), 'Refunded');
      expect(vipPaymentKindLabel('UPGRADE'), 'Upgrade');
      expect(vipFormatUsd(1999), '\$19.99');
    });

    test('formats dates and parses hex colors', () {
      expect(vipFormatDate('2026-12-28T12:00:00.000Z'), 'Dec 28, 2026');
      expect(vipFormatDate(null), '—');
      expect(vipParseHexColor('#6C63FF').toARGB32(), 0xFF6C63FF);
    });
  });
}
