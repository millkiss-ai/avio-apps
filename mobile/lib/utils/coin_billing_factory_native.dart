import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'coin_billing.dart';
import 'coin_billing_factory_stub.dart' show UnsupportedCoinBilling;

CoinBilling createPlatformCoinBilling() {
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      return _NativeCoinBilling(provider: 'GOOGLE_PLAY', storeLabel: 'Google Play');
    case TargetPlatform.iOS:
      return _NativeCoinBilling(provider: 'APP_STORE', storeLabel: 'App Store');
    default:
      return const UnsupportedCoinBilling();
  }
}

/// Real store billing via `in_app_purchase`.
///
/// - Android: starts a consumable with `autoConsume: false`; the Pulse server
///   verifies and consumes the purchase token with the Android Publisher API
///   before crediting coins, so the package can be bought again.
/// - iOS: sends the StoreKit transaction id to the server for App Store Server
///   API verification, then finishes the StoreKit transaction after crediting.
class _NativeCoinBilling implements CoinBilling {
  _NativeCoinBilling({required this.provider, required this.storeLabel});

  @override
  final String provider;

  @override
  final String storeLabel;

  final InAppPurchase _iap = InAppPurchase.instance;
  final StreamController<StorePurchase> _events = StreamController<StorePurchase>.broadcast();
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  bool _initialized = false;

  @override
  bool get supported => true;

  @override
  Stream<StorePurchase> get purchases => _events.stream;

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    _subscription = _iap.purchaseStream.listen(
      _handlePurchases,
      onError: (Object error) {
        _emit(
          StorePurchase(
            status: StorePurchaseStatus.error,
            provider: provider,
            productId: '',
            error: '$storeLabel purchase stream error: $error',
          ),
        );
      },
    );
  }

  void _emit(StorePurchase event) {
    if (!_events.isClosed) _events.add(event);
  }

  void _handlePurchases(List<PurchaseDetails> purchases) {
    for (final purchase in purchases) {
      final receipt = purchase.verificationData.serverVerificationData;
      final purchaseToken = provider == 'GOOGLE_PLAY' ? receipt : '';
      final transactionId = provider == 'APP_STORE' ? (purchase.purchaseID?.trim() ?? '') : '';
      switch (purchase.status) {
        case PurchaseStatus.pending:
          _emit(
            StorePurchase(
              status: StorePurchaseStatus.pending,
              provider: provider,
              productId: purchase.productID,
              purchaseToken: purchaseToken,
              transactionId: transactionId,
              receipt: receipt,
              nativeHandle: purchase,
            ),
          );
        case PurchaseStatus.purchased:
          _emit(
            StorePurchase(
              status: StorePurchaseStatus.purchased,
              provider: provider,
              productId: purchase.productID,
              purchaseToken: purchaseToken,
              transactionId: transactionId,
              receipt: receipt,
              nativeHandle: purchase,
            ),
          );
        case PurchaseStatus.restored:
          _emit(
            StorePurchase(
              status: StorePurchaseStatus.restored,
              provider: provider,
              productId: purchase.productID,
              purchaseToken: purchaseToken,
              transactionId: transactionId,
              receipt: receipt,
              nativeHandle: purchase,
            ),
          );
        case PurchaseStatus.canceled:
          _emit(
            StorePurchase(
              status: StorePurchaseStatus.cancelled,
              provider: provider,
              productId: purchase.productID,
              purchaseToken: purchaseToken,
              transactionId: transactionId,
              receipt: receipt,
              nativeHandle: purchase,
            ),
          );
        case PurchaseStatus.error:
          _emit(
            StorePurchase(
              status: StorePurchaseStatus.error,
              provider: provider,
              productId: purchase.productID,
              error: purchase.error?.message ?? '$storeLabel purchase failed.',
              nativeHandle: purchase,
            ),
          );
      }
    }
  }

  @override
  Future<String?> buyConsumable(String productId) async {
    await initialize();
    bool available;
    try {
      available = await _iap.isAvailable();
    } catch (error) {
      return 'Could not reach $storeLabel: $error';
    }
    if (!available) {
      return '$storeLabel is not available on this device. Check that you are signed in to the store.';
    }

    final ProductDetailsResponse response;
    try {
      response = await _iap.queryProductDetails({productId});
    } catch (error) {
      return 'Could not load $productId from $storeLabel: $error';
    }
    if (response.error != null) {
      return '$storeLabel could not load $productId: ${response.error!.message}';
    }
    if (response.productDetails.isEmpty) {
      return '$storeLabel did not return the product "$productId". Create this consumable product in the store console first.';
    }
    final details = response.productDetails.firstWhere(
      (product) => product.id == productId,
      orElse: () => response.productDetails.first,
    );

    try {
      final started = await _iap.buyConsumable(
        purchaseParam: PurchaseParam(productDetails: details),
        autoConsume: false,
      );
      if (!started) return '$storeLabel could not open the purchase sheet.';
      return null;
    } catch (error) {
      return '$storeLabel could not start the purchase: $error';
    }
  }

  @override
  Future<void> finishPurchase(StorePurchase purchase) async {
    final handle = purchase.nativeHandle;
    if (handle is! PurchaseDetails) return;
    // Google Play purchases are consumed server-side by the Android Publisher API.
    if (provider != 'APP_STORE') return;
    if (!handle.pendingCompletePurchase) return;
    await _iap.completePurchase(handle);
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    _subscription = null;
    unawaited(_events.close());
  }
}
