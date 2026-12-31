import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/utils/wallet_helpers.dart';

Map<String, dynamic> _purchase({
  String status = 'PAID',
  String provider = 'WEB_GATEWAY',
  String reference = 'PL-TEST-1234',
  String packageName = 'Standard package',
  String priceLabel = r'$4.99',
}) =>
    {
      'id': 'purchase-1',
      'packageId': 'standard',
      'packageName': packageName,
      'coins': 500,
      'bonusCoins': 50,
      'totalCoins': 550,
      'priceCents': 499,
      'priceLabel': priceLabel,
      'currency': 'USD',
      'provider': provider,
      'status': status,
      'reference': reference,
    };

Map<String, dynamic> _tx({
  String type = 'COIN_PURCHASE',
  String source = 'ledger',
  int amount = 550,
  int? balanceAfter = 800,
  String status = 'PAID',
  String createdAt = '2026-12-27T10:30:00.000Z',
  Map<String, dynamic>? purchase,
  Map<String, dynamic>? reward,
  Map<String, dynamic>? gift,
  Map<String, dynamic>? counterparty,
  String? provider,
  String? reference,
}) =>
    {
      'id': 'tx-1',
      'source': source,
      'type': type,
      'direction': amount >= 0 ? 'credit' : 'debit',
      'amount': amount,
      'balanceAfter': balanceAfter,
      'createdAt': createdAt,
      'reference': reference,
      'status': status,
      'counterparty': counterparty,
      'gift': gift,
      'purchase': purchase,
      'reward': reward,
      'provider': provider,
    };

void main() {
  group('resolveWalletPurchaseChannel', () {
    test('web always uses the web gateway', () {
      for (final platform in TargetPlatform.values) {
        expect(
          resolveWalletPurchaseChannel(isWeb: true, platform: platform),
          WalletPurchaseChannel.web,
        );
      }
    });

    test('native routes Android to Google Play and iOS to the App Store', () {
      expect(
        resolveWalletPurchaseChannel(isWeb: false, platform: TargetPlatform.android),
        WalletPurchaseChannel.googlePlay,
      );
      expect(
        resolveWalletPurchaseChannel(isWeb: false, platform: TargetPlatform.iOS),
        WalletPurchaseChannel.appStore,
      );
      expect(
        resolveWalletPurchaseChannel(isWeb: false, platform: TargetPlatform.windows),
        WalletPurchaseChannel.unsupported,
      );
      expect(
        resolveWalletPurchaseChannel(isWeb: false, platform: TargetPlatform.macOS),
        WalletPurchaseChannel.unsupported,
      );
      expect(
        resolveWalletPurchaseChannel(isWeb: false, platform: TargetPlatform.linux),
        WalletPurchaseChannel.unsupported,
      );
    });

    test('channel metadata matches the server payment-method ids and providers', () {
      expect(walletChannelMethodId(WalletPurchaseChannel.web), 'web_gateway');
      expect(walletChannelMethodId(WalletPurchaseChannel.googlePlay), 'google_play');
      expect(walletChannelMethodId(WalletPurchaseChannel.appStore), 'app_store');
      expect(walletChannelMethodId(WalletPurchaseChannel.unsupported), isNull);

      expect(walletChannelProvider(WalletPurchaseChannel.web), 'WEB_GATEWAY');
      expect(walletChannelProvider(WalletPurchaseChannel.googlePlay), 'GOOGLE_PLAY');
      expect(walletChannelProvider(WalletPurchaseChannel.appStore), 'APP_STORE');
      expect(walletChannelProvider(WalletPurchaseChannel.unsupported), isNull);

      expect(walletChannelLabel(WalletPurchaseChannel.web), 'Web card checkout');
      expect(walletChannelLabel(WalletPurchaseChannel.googlePlay), 'Google Play Billing');
      expect(walletChannelLabel(WalletPurchaseChannel.appStore), 'Apple In-App Purchase');
      expect(walletChannelLabel(WalletPurchaseChannel.unsupported), 'Not available on this device');
    });
  });

  group('map helpers', () {
    test('walletAsMap converts maps and rejects other values', () {
      expect(walletAsMap({'a': 1}), {'a': 1});
      expect(walletAsMap(null), isNull);
      expect(walletAsMap('nope'), isNull);
    });

    test('walletAsMapList converts list entries and skips non-maps', () {
      final list = [
        {'id': 'a'},
        'skip',
        null,
        {'id': 'b'},
      ];
      expect(walletAsMapList(list).map((e) => e['id']), ['a', 'b']);
      expect(walletAsMapList('nope'), isEmpty);
    });

    test('findPaymentMethod matches by id', () {
      final methods = [
        {'id': 'google_play', 'provider': 'GOOGLE_PLAY'},
        {'id': 'web_gateway', 'provider': 'WEB_GATEWAY'},
      ];
      expect(findPaymentMethod(methods, 'web_gateway')?['provider'], 'WEB_GATEWAY');
      expect(findPaymentMethod(methods, 'app_store'), isNull);
      expect(findPaymentMethod(methods, null), isNull);
      expect(findPaymentMethod(methods, ''), isNull);
    });
  });

  group('status, provider and filter labels', () {
    test('payment status labels and colors are distinct where required', () {
      expect(walletStatusLabel('PAID'), 'Paid');
      expect(walletStatusLabel('pending'), 'Pending');
      expect(walletStatusLabel('FAILED'), 'Failed');
      expect(walletStatusLabel('CANCELLED'), 'Cancelled');
      expect(walletStatusLabel('REFUNDED'), 'Refunded');
      expect(walletStatusLabel('COMPLETED'), 'Completed');
      expect(walletStatusLabel('NOT_CONFIGURED'), 'Not configured');
      expect(walletStatusLabel(''), 'Unknown');
      expect(walletStatusColor('PAID'), walletStatusColor('COMPLETED'));
      expect(walletStatusColor('FAILED'), isNot(walletStatusColor('PAID')));
      expect(walletStatusColor('PENDING'), isNot(walletStatusColor('REFUNDED')));
    });

    test('provider labels never present a card checkout as a store payment', () {
      expect(walletProviderLabel('GOOGLE_PLAY'), 'Google Play Billing');
      expect(walletProviderLabel('APP_STORE'), 'Apple In-App Purchase');
      expect(walletProviderLabel('WEB_GATEWAY'), 'Card & wallet checkout');
      expect(walletProviderLabel(null), 'Pulse wallet');
    });

    test('reward cadence and filter labels', () {
      expect(walletRewardCadenceLabel('daily'), 'Daily');
      expect(walletRewardCadenceLabel('weekly'), 'Weekly');
      expect(walletFilterLabel('ALL'), 'All');
      expect(walletFilterLabel('COIN_PURCHASE'), 'Purchases');
      expect(walletFilterLabel('GIFT_SENT'), 'Gifts sent');
      expect(walletFilterLabel('GIFT_RECEIVED'), 'Gifts received');
      expect(walletFilterLabel('REWARD'), 'Rewards');
      expect(walletFilterLabel('REFUND'), 'Refunds');
      expect(walletFilterLabel('CALL_CHARGE'), 'Call charges');
    });

    test('visibleWalletFilters hides CALL_CHARGE unless call charging is enabled', () {
      const server = ['ALL', 'COIN_PURCHASE', 'GIFT_SENT', 'GIFT_RECEIVED', 'REWARD', 'REFUND', 'CALL_CHARGE'];
      final hidden = visibleWalletFilters(server, callChargesEnabled: false);
      expect(hidden, ['ALL', 'COIN_PURCHASE', 'GIFT_SENT', 'GIFT_RECEIVED', 'REWARD', 'REFUND']);
      expect(hidden.contains('CALL_CHARGE'), isFalse);

      final shown = visibleWalletFilters(server, callChargesEnabled: true);
      expect(shown, server);
    });

    test('CHAT_CHARGE has honest labels and is only shown when chat billing is enabled', () {
      expect(walletFilterLabel('CHAT_CHARGE'), 'Chat charges');
      expect(walletTransactionTitle({'type': 'CHAT_CHARGE'}), 'Chat message charge');
      const server = ['ALL', 'COIN_PURCHASE', 'CALL_CHARGE', 'CHAT_CHARGE'];
      expect(
        visibleWalletFilters(server, callChargesEnabled: false),
        ['ALL', 'COIN_PURCHASE'],
      );
      expect(
        visibleWalletFilters(server, callChargesEnabled: false, chatChargesEnabled: true),
        ['ALL', 'COIN_PURCHASE', 'CHAT_CHARGE'],
      );
      expect(
        visibleWalletFilters(server, callChargesEnabled: true, chatChargesEnabled: true),
        server,
      );
    });

    test('visibleWalletFilters normalizes, de-duplicates, adds ALL and tolerates junk', () {
      expect(visibleWalletFilters(const [], callChargesEnabled: false), ['ALL']);
      expect(
        visibleWalletFilters(['coin_purchase', 'COIN_PURCHASE', 42, '  ', 'gift_sent'], callChargesEnabled: false),
        ['ALL', 'COIN_PURCHASE', 'GIFT_SENT'],
      );
      expect(
        visibleWalletFilters(['CALL_CHARGE'], callChargesEnabled: false),
        ['ALL'],
      );
      expect(
        visibleWalletFilters(['CALL_CHARGE'], callChargesEnabled: true),
        ['ALL', 'CALL_CHARGE'],
      );
    });
  });

  group('coin package labels', () {
    test('shows base and bonus breakdown honestly', () {
      final standard = {
        'name': 'Standard package',
        'coins': 500,
        'bonusCoins': 50,
        'totalCoins': 550,
        'priceLabel': r'$4.99',
      };
      expect(coinPackageTotalLabel(standard), '550 coins');
      expect(coinPackageBreakdown(standard), '500 coins + 50 bonus coins');

      final starter = {
        'name': 'Starter package',
        'coins': 100,
        'bonusCoins': 0,
        'totalCoins': 100,
        'priceLabel': r'$0.99',
      };
      expect(coinPackageTotalLabel(starter), '100 coins');
      expect(coinPackageBreakdown(starter), '100 base coins');

      final vip = {
        'coins': 6500,
        'bonusCoins': 1300,
        'totalCoins': 7800,
      };
      expect(coinPackageTotalLabel(vip), '7,800 coins');
      expect(coinPackageBreakdown(vip), '6,500 coins + 1,300 bonus coins');
    });
  });

  group('transactions', () {
    test('unpaid purchases are listed for tracking but never counted as credited', () {
      for (final status in ['PENDING', 'FAILED', 'CANCELLED']) {
        final item = _tx(
          source: 'purchase',
          amount: 550,
          balanceAfter: null,
          status: status,
          purchase: _purchase(status: status),
        );
        expect(walletTransactionIsCredited(item), isFalse, reason: status);
        expect(walletTransactionAmountLabel(item), 'Not credited');
        expect(walletTransactionDetails(item), contains('550 coins not credited'));
        expect(walletTransactionDetails(item), contains('Card & wallet checkout'));
        expect(walletTransactionDetails(item), contains('Ref PL-TEST-1234'));
        expect(walletTransactionDetails(item), contains(r'$4.99'));
      }
    });

    test('a paid purchase ledger entry is credited with package title, reference and provider', () {
      final item = _tx(
        purchase: _purchase(),
        provider: 'WEB_GATEWAY',
        reference: 'PL-TEST-1234',
      );
      expect(walletTransactionIsCredited(item), isTrue);
      expect(walletTransactionTitle(item), 'Coin purchase • Standard package');
      expect(walletTransactionStatus(item), 'PAID');
      expect(walletTransactionReference(item), 'PL-TEST-1234');
      expect(walletTransactionAmountLabel(item), '+550');
      final details = walletTransactionDetails(item);
      expect(details, contains('Card & wallet checkout'));
      expect(details, contains(r'$4.99'));
      expect(details, contains('Ref PL-TEST-1234'));
      expect(details, isNot(contains('not credited')));
    });

    test('pending purchase rows fall back to package amount for the tracking label', () {
      final item = _tx(
        source: 'purchase',
        amount: 550,
        balanceAfter: null,
        status: 'PENDING',
        purchase: _purchase(status: 'PENDING'),
        reference: 'PL-TEST-1234',
      );
      expect(walletTransactionReference(item), 'PL-TEST-1234');
      expect(walletTransactionDetails(item), contains('Ref PL-TEST-1234'));
    });

    test('gift sent/received use the counterparty and gift name', () {
      final sent = _tx(
        type: 'GIFT_SENT',
        amount: -500,
        balanceAfter: 300,
        status: 'COMPLETED',
        gift: {'code': 'money_gun', 'name': 'Money Gun', 'category': 'luxury'},
        counterparty: {'displayName': 'Maya Chen', 'username': 'maya'},
      );
      expect(walletTransactionTitle(sent), 'Gift sent to Maya Chen');
      expect(walletTransactionDetails(sent), 'Money Gun');
      expect(walletTransactionAmountLabel(sent), '-500');
      expect(walletTransactionStatus(sent), 'COMPLETED');

      final received = _tx(
        type: 'GIFT_RECEIVED',
        amount: 500,
        balanceAfter: 800,
        status: 'COMPLETED',
        gift: {'name': 'Money Gun'},
        counterparty: {'displayName': '', 'username': 'kai'},
      );
      expect(walletTransactionTitle(received), 'Gift received from kai');
      expect(walletTransactionAmountLabel(received), '+500');

      final anonymous = _tx(type: 'GIFT_SENT', amount: -1, status: 'COMPLETED');
      expect(walletTransactionTitle(anonymous), 'Gift sent');
    });

    test('rewards show reward title and period', () {
      final daily = _tx(
        type: 'REWARD',
        amount: 10,
        balanceAfter: 260,
        status: 'COMPLETED',
        reward: {'id': 'daily', 'title': 'Daily reward', 'coins': 10, 'period': '2026-12-27'},
      );
      expect(walletTransactionTitle(daily), 'Daily reward');
      expect(walletTransactionDetails(daily), 'Period 2026-12-27');
      expect(walletTransactionAmountLabel(daily), '+10');
    });

    test('refund and call charge rows have honest titles and amounts', () {
      final refund = _tx(
        type: 'REFUND',
        amount: -550,
        balanceAfter: 250,
        status: 'REFUNDED',
        purchase: _purchase(status: 'REFUNDED'),
        reference: 'PL-TEST-1234',
      );
      expect(walletTransactionTitle(refund), 'Coin purchase refund');
      expect(walletTransactionAmountLabel(refund), '-550');
      expect(walletTransactionStatus(refund), 'REFUNDED');
      expect(walletTransactionDetails(refund), contains('Ref PL-TEST-1234'));

      final call = _tx(
        type: 'CALL_CHARGE',
        amount: -20,
        balanceAfter: 230,
        status: 'COMPLETED',
        reference: 'call-1',
      );
      expect(walletTransactionTitle(call), 'Call charge');
      expect(walletTransactionAmountLabel(call), '-20');
    });

    test('status defaults to COMPLETED when the API omits it', () {
      expect(walletTransactionStatus({'type': 'REWARD'}), 'COMPLETED');
      expect(walletTransactionStatus({'type': 'REWARD', 'status': ''}), 'COMPLETED');
    });
  });

  group('date formatting', () {
    test('formats date-time and date labels', () {
      final iso = DateTime(2026, 12, 27, 15, 5).toIso8601String();
      expect(formatWalletDateTime(iso), 'Dec 27, 2026 at 3:05 PM');
      expect(formatWalletDate(iso), 'Dec 27, 2026');

      final morning = DateTime(2026, 1, 3, 0, 7).toIso8601String();
      expect(formatWalletDateTime(morning), 'Jan 3, 2026 at 12:07 AM');
    });

    test('invalid dates return an empty label instead of a fake date', () {
      expect(formatWalletDateTime(null), '');
      expect(formatWalletDateTime('not-a-date'), '');
      expect(formatWalletDate(null), '');
    });
  });
}
