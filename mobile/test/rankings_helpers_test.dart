import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/utils/rankings_helpers.dart';

void main() {
  group('rankings_helpers', () {
    test('formats numbers, positions, periods and categories', () {
      expect(rankFormatNumber(12540), '12,540');
      expect(rankFormatNumber(42), '42');
      expect(rankPositionLabel(1), '#1');
      expect(rankPositionLabel(null), 'Unranked');
      expect(rankPeriodLabel('daily'), 'Daily');
      expect(rankPeriodLabel('weekly'), 'Weekly');
      expect(rankPeriodLabel('monthly'), 'Monthly');
      expect(rankPeriodLabel('global'), 'Global');
      expect(rankPeriodLabel('country'), 'Country');
      expect(rankCategoryLabel('gifters'), 'Gift receivers');
      expect(rankCategoryLabel('vip'), 'VIP');
      expect(rankFormatDate('2026-12-28T10:00:00.000Z'), 'Dec 28, 2026');
    });
  });
}
