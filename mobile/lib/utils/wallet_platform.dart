// Opens the Stripe Checkout page for web coin purchases. The web build opens
// a browser tab; other builds report that no browser checkout is available.
export 'wallet_platform_stub.dart'
    if (dart.library.js_interop) 'wallet_platform_web.dart';
