import 'package:web/web.dart' as web;

/// Opens the Stripe Checkout session in a new browser tab, falling back to the
/// current tab when pop-ups are blocked. Only http(s) URLs are accepted.
Future<bool> openWalletCheckoutUrl(String url) async {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return false;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) return false;
  try {
    final popup = web.window.open(trimmed, '_blank');
    if (popup == null) {
      web.window.location.href = trimmed;
    }
    return true;
  } catch (_) {
    return false;
  }
}
