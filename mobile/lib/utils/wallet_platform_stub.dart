/// Non-web builds cannot open the Stripe Checkout page directly.
Future<bool> openWalletCheckoutUrl(String url) async => false;
