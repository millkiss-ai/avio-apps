import 'dart:async';

// Conditional platform factory: native builds wire in_app_purchase; web uses
// a stub that honestly reports store billing is unavailable.
import 'coin_billing_factory_stub.dart'
    if (dart.library.io) 'coin_billing_factory_native.dart' as platform;

enum StorePurchaseStatus { purchased, pending, cancelled, error, restored }

/// One store purchase event emitted by the platform billing client.
class StorePurchase {
  const StorePurchase({
    required this.status,
    required this.provider,
    required this.productId,
    this.purchaseToken = '',
    this.transactionId = '',
    this.receipt = '',
    this.error,
    this.nativeHandle,
  });

  final StorePurchaseStatus status;

  /// `GOOGLE_PLAY` or `APP_STORE`.
  final String provider;
  final String productId;

  /// Google Play purchase token (server verifies and consumes it).
  final String purchaseToken;

  /// App Store transaction id (server looks it up with the App Store Server API).
  final String transactionId;

  /// Raw `serverVerificationData` (Android purchase token / Apple receipt-JWS).
  final String receipt;

  final String? error;

  /// Underlying `PurchaseDetails` kept so StoreKit can finish after server credit.
  final Object? nativeHandle;

  bool get isPurchased =>
      status == StorePurchaseStatus.purchased || status == StorePurchaseStatus.restored;
}

/// Thin, testable wrapper around native in-app store billing.
abstract class CoinBilling {
  String get provider;
  String get storeLabel;
  bool get supported;
  Stream<StorePurchase> get purchases;

  Future<void> initialize();

  /// Opens the store purchase sheet. Returns an error string, or null when the
  /// sheet was started and results will arrive on [purchases].
  Future<String?> buyConsumable(String productId);

  /// Finishes the store transaction after the server has verified and credited.
  Future<void> finishPurchase(StorePurchase purchase);

  void dispose();
}

CoinBilling createCoinBilling() => platform.createPlatformCoinBilling();
