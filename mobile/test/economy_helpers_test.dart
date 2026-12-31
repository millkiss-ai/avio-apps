import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/utils/economy_helpers.dart';

void main() {
  group('formatDiamonds', () {
    test('adds thousands separators and keeps negatives', () {
      expect(formatDiamonds(0), '0');
      expect(formatDiamonds(999), '999');
      expect(formatDiamonds(1000), '1,000');
      expect(formatDiamonds(6500), '6,500');
      expect(formatDiamonds(1234567), '1,234,567');
      expect(formatDiamonds(-2500), '-2,500');
      expect(formatDiamonds(4999.6), '5,000');
    });
  });

  group('formatUsdCents', () {
    test('formats cents as USD with two decimals', () {
      expect(formatUsdCents(0), '\$0.00');
      expect(formatUsdCents(97), '\$0.97');
      expect(formatUsdCents(100), '\$1.00');
      expect(formatUsdCents(130), '\$1.30');
      expect(formatUsdCents(123456), '\$1,234.56');
      expect(formatUsdCents(-50), '\$0.00');
      expect(formatUsdCents(double.nan), '\$0.00');
    });
  });

  group('estimateWithdrawal', () {
    test('mirrors server floor maths with zero fee', () {
      final estimate = estimateWithdrawal(diamonds: 5000, diamondsPerUsd: 5000, feeBps: 0);
      expect(estimate, {'feeDiamonds': 0, 'netDiamonds': 5000, 'payoutUsdCents': 100});
    });

    test('deducts fee and floors the payout in cents', () {
      final estimate = estimateWithdrawal(diamonds: 5000, diamondsPerUsd: 5000, feeBps: 250);
      expect(estimate, {'feeDiamonds': 125, 'netDiamonds': 4875, 'payoutUsdCents': 97});
    });

    test('never overstates payout and clamps invalid inputs', () {
      // 5,100 diamonds at 5,000/USD is exactly $1.02.
      expect(
        estimateWithdrawal(diamonds: 5100, diamondsPerUsd: 5000, feeBps: 0),
        {'feeDiamonds': 0, 'netDiamonds': 5100, 'payoutUsdCents': 102},
      );
      // 5,099 diamonds rounds down to $1.01, not $1.02.
      expect(
        estimateWithdrawal(diamonds: 5099, diamondsPerUsd: 5000, feeBps: 0)['payoutUsdCents'],
        101,
      );
      expect(
        estimateWithdrawal(diamonds: 5000, diamondsPerUsd: 0, feeBps: 0)['payoutUsdCents'],
        500000,
      );
      expect(
        estimateWithdrawal(diamonds: 5000, diamondsPerUsd: 5000, feeBps: 20000),
        {'feeDiamonds': 5000, 'netDiamonds': 0, 'payoutUsdCents': 0},
      );
      expect(
        estimateWithdrawal(diamonds: -100, diamondsPerUsd: 5000, feeBps: 0),
        {'feeDiamonds': 0, 'netDiamonds': 0, 'payoutUsdCents': 0},
      );
    });
  });

  group('formatEconomyDate', () {
    test('returns empty for missing or invalid values', () {
      expect(formatEconomyDate(null), '');
      expect(formatEconomyDate(''), '');
      expect(formatEconomyDate('not-a-date'), '');
      expect(formatEconomyDate(12345), '');
    });

    test('formats local dates in a compact readable style', () {
      expect(formatEconomyDate(DateTime(2026, 12, 29, 14, 5).toIso8601String()), 'Dec 29, 2026 \u2022 2:05 PM');
      expect(formatEconomyDate(DateTime(2026, 1, 2, 0, 7).toIso8601String()), 'Jan 2, 2026 \u2022 12:07 AM');
      expect(formatEconomyDate(DateTime(2026, 7, 4, 12, 30).toIso8601String()), 'Jul 4, 2026 \u2022 12:30 PM');
    });
  });

  group('labels', () {
    test('diamond types are mapped and unknown falls back', () {
      expect(diamondTypeLabel('EARNING'), 'Chat & call earnings');
      expect(diamondTypeLabel('GIFT_EARNING'), 'Gift earnings');
      expect(diamondTypeLabel('WITHDRAWAL'), 'Withdrawal reserved');
      expect(diamondTypeLabel('WITHDRAWAL_REFUND'), 'Withdrawal returned');
      expect(diamondTypeLabel('ADJUSTMENT'), 'Admin adjustment');
      expect(diamondTypeLabel('SOMETHING_NEW'), 'Diamond activity');
      expect(diamondTypeLabel(null), 'Diamond activity');
      expect(diamondTypeIcon('EARNING'), Icons.forum_rounded);
      expect(diamondTypeIcon('GIFT_EARNING'), Icons.card_giftcard_rounded);
      expect(diamondTypeIcon('WITHDRAWAL'), Icons.account_balance_outlined);
      expect(diamondTypeIcon('WITHDRAWAL_REFUND'), Icons.undo_rounded);
      expect(diamondTypeIcon('ADJUSTMENT'), Icons.tune_rounded);
      expect(diamondTypeIcon(null), Icons.diamond_outlined);
    });

    test('KYC and withdrawal states have honest labels', () {
      expect(kycStatusLabel('PENDING'), 'Under review');
      expect(kycStatusLabel('VERIFIED'), 'Verified');
      expect(kycStatusLabel('REJECTED'), 'Rejected');
      expect(kycStatusLabel(null), 'Not submitted');
      expect(kycIdTypeLabel('PASSPORT'), 'Passport');
      expect(kycIdTypeLabel('NATIONAL_ID'), 'National ID');
      expect(kycIdTypeLabel('DRIVERS_LICENSE'), "Driver's licence");
      expect(kycIdTypeLabel('OTHER'), 'ID document');
      expect(withdrawalStatusLabel('PENDING'), 'Pending review');
      expect(withdrawalStatusLabel('APPROVED'), 'Approved \u2022 awaiting payout');
      expect(withdrawalStatusLabel('PAID'), 'Paid');
      expect(withdrawalStatusLabel('REJECTED'), 'Rejected');
      expect(withdrawalStatusLabel('CANCELLED'), 'Cancelled');
      expect(withdrawalStatusLabel(null), 'Unknown');
      expect(kycStatusColor('VERIFIED'), const Color(0xFF1F8A5B));
      expect(kycStatusColor('PENDING'), const Color(0xFFB26A00));
      expect(kycStatusColor('REJECTED'), const Color(0xFFD93025));
      expect(kycStatusColor(null), const Color(0xFF777C86));
      expect(withdrawalStatusColor('PAID'), const Color(0xFF1F8A5B));
      expect(withdrawalStatusColor('APPROVED'), const Color(0xFF2563EB));
      expect(withdrawalStatusColor('PENDING'), const Color(0xFFB26A00));
      expect(withdrawalStatusColor('REJECTED'), const Color(0xFFD93025));
      expect(withdrawalStatusColor('CANCELLED'), const Color(0xFF777C86));
    });
  });

  group('parsers', () {
    test('stringOrNull trims and treats blanks as null', () {
      expect(stringOrNull(null), isNull);
      expect(stringOrNull('  '), isNull);
      expect(stringOrNull('  hi '), 'hi');
      expect(stringOrNull(12), '12');
    });

    test('intOf handles numbers, strings and fallbacks', () {
      expect(intOf(12), 12);
      expect(intOf(12.9), 12);
      expect(intOf('2500'), 2500);
      expect(intOf('nope', fallback: 7), 7);
      expect(intOf(null, fallback: -1), -1);
    });

    test('boolOf handles bools, numbers, strings and fallbacks', () {
      expect(boolOf(true), isTrue);
      expect(boolOf(false, fallback: true), isFalse);
      expect(boolOf(1), isTrue);
      expect(boolOf(0, fallback: true), isFalse);
      expect(boolOf('TRUE'), isTrue);
      expect(boolOf('false', fallback: true), isFalse);
      expect(boolOf('maybe', fallback: true), isTrue);
      expect(boolOf(null), isFalse);
    });

    test('mapOf and mapListOf copy defensively', () {
      final source = <dynamic, dynamic>{'a': 1, 'b': 'two'};
      final map = mapOf(source);
      expect(map, {'a': 1, 'b': 'two'});
      map['a'] = 9;
      expect(source['a'], 1);
      expect(mapOf('not a map'), isEmpty);

      final listSource = [
        {'id': 'a'},
        'skip',
        {'id': 'b', 'amount': 10},
      ];
      final list = mapListOf(listSource);
      expect(list.map((e) => e['id']).toList(), ['a', 'b']);
      expect(mapListOf(null), isEmpty);
      expect(mapListOf('nope'), isEmpty);
    });
  });
}
