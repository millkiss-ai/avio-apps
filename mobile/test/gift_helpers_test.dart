import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/widgets/gift_visuals.dart';

void main() {
  Map<String, dynamic> gift({
    String code = 'rose',
    String name = 'Rose',
    String category = 'popular',
    String categoryLabel = 'Popular',
    int? price = 1,
    bool verified = true,
    String description = 'The classic single rose.',
    String? icon = 'assets/gifts/rose.webp',
    String emoji = '🌹',
  }) =>
      {
        'code': code,
        'name': name,
        'category': category,
        'categoryLabel': categoryLabel,
        'priceCoins': price,
        'verified': verified,
        'description': description,
        'icon': icon,
        'emoji': emoji,
        'priceNote': null,
      };

  group('formatCoins', () {
    test('adds thousands separators', () {
      expect(formatCoins(1), '1');
      expect(formatCoins(999), '999');
      expect(formatCoins(1000), '1,000');
      expect(formatCoins(29999), '29,999');
      expect(formatCoins(44999), '44,999');
      expect(formatCoins(1234567), '1,234,567');
    });
  });

  group('giftPriceLabel', () {
    test('shows exact coin price for verified gifts', () {
      expect(giftPriceLabel(gift(price: 1)), '1 coin');
      expect(giftPriceLabel(gift(price: 500, name: 'Money Gun')), '500 coins');
      expect(giftPriceLabel(gift(price: 29999, name: 'Lion')), '29,999 coins');
    });

    test('marks unverified prices honestly instead of showing them as confirmed', () {
      expect(giftPriceLabel(gift(price: 5, verified: false, name: 'Rocket')), '5 coins · unconfirmed');
      expect(giftPriceLabel(gift(price: 5000, verified: false, name: 'Drama Queen')), '5,000 coins · unconfirmed');
      expect(giftPriceLabel(gift(price: null, verified: false, name: 'Baby Lion')), 'Price unverified');
    });
  });

  group('filterGiftCatalog', () {
    final items = [
      gift(),
      gift(code: 'lion', name: 'Lion', price: 29999, category: 'animals', categoryLabel: 'Animals', description: 'A full-screen lion roar.'),
      gift(code: 'golden_lion', name: 'Leon and Lion', price: 34000, category: 'animals', categoryLabel: 'Animals', description: 'Leon the cub and the adult lion.'),
      gift(code: 'baby_lion', name: 'Baby Lion', price: null, verified: false, category: 'animals', categoryLabel: 'Animals', description: 'Unverified lion gift.'),
      gift(code: 'money_gun', name: 'Money Gun', price: 500, category: 'luxury', categoryLabel: 'Luxury', description: 'Showers the stream.'),
    ];

    test('returns everything with no filters', () {
      expect(filterGiftCatalog(items).length, 5);
    });

    test('filters by category', () {
      final animals = filterGiftCatalog(items, category: 'animals');
      expect(animals.map((g) => g['name']), ['Lion', 'Leon and Lion', 'Baby Lion']);
    });

    test('requires every search word to match', () {
      expect(filterGiftCatalog(items, query: 'lion').map((g) => g['name']), ['Lion', 'Leon and Lion', 'Baby Lion']);
      expect(filterGiftCatalog(items, query: ' lion  ADULT ').map((g) => g['name']), ['Leon and Lion']);
      expect(filterGiftCatalog(items, query: '500').map((g) => g['name']), ['Money Gun']);
      expect(filterGiftCatalog(items, query: 'rose').map((g) => g['name']), ['Rose']);
      expect(filterGiftCatalog(items, query: 'zzz'), isEmpty);
    });

    test('combines category and search', () {
      expect(filterGiftCatalog(items, category: 'luxury', query: 'gun').map((g) => g['name']), ['Money Gun']);
      expect(filterGiftCatalog(items, category: 'animals', query: 'rose'), isEmpty);
    });
  });

  test('giftCategoryIcon maps every catalogue category to a distinct Material icon', () {
    final ids = ['popular', 'love', 'animals', 'fantasy', 'luxury', 'fanclub'];
    final icons = ids.map(giftCategoryIcon).toSet();
    expect(icons.length, ids.length);
    expect(giftCategoryIcon('unknown'), isNotNull);
  });
}
