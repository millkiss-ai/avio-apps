import 'coin_billing.dart';

/// Used on web/desktop (and unsupported native targets): store billing does not exist.
class UnsupportedCoinBilling implements CoinBilling {
  const UnsupportedCoinBilling();

  @override
  String get provider => '';

  @override
  String get storeLabel => 'App store';

  @override
  bool get supported => false;

  @override
  Stream<StorePurchase> get purchases => const Stream<StorePurchase>.empty();

  @override
  Future<void> initialize() async {}

  @override
  Future<String?> buyConsumable(String productId) async {
    return 'In-app purchases are only available in the Android and iOS apps.';
  }

  @override
  Future<void> finishPurchase(StorePurchase purchase) async {}

  @override
  void dispose() {}
}

CoinBilling createPlatformCoinBilling() => const UnsupportedCoinBilling();
