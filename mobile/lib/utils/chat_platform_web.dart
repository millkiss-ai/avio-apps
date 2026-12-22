import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// On the web build shared files can be downloaded or opened in a new tab.
bool get supportsFileSave => true;

String _mimeFromHeader(String header) {
  // `data:<mime>;base64` -> `<mime>`
  final withoutPrefix = header.replaceFirst('data:', '');
  final semi = withoutPrefix.indexOf(';');
  return semi > 0 ? withoutPrefix.substring(0, semi) : withoutPrefix;
}

Future<bool> saveOrOpenFile({
  String? dataUrl,
  String? remoteUrl,
  required String fileName,
  String? mime,
}) async {
  try {
    if (dataUrl != null && dataUrl.isNotEmpty) {
      final comma = dataUrl.indexOf(',');
      if (comma < 0) return false;
      final header = dataUrl.substring(0, comma);
      final payload = dataUrl.substring(comma + 1);
      final Uint8List bytes;
      if (header.toLowerCase().contains(';base64')) {
        bytes = base64Decode(payload);
      } else {
        bytes = Uint8List.fromList(utf8.encode(Uri.decodeComponent(payload)));
      }
      final type = mime ?? _mimeFromHeader(header);
      final blob = web.Blob(
        [bytes.toJS].toJS,
        web.BlobPropertyBag(type: type.isEmpty ? 'application/octet-stream' : type),
      );
      final url = web.URL.createObjectURL(blob);
      final anchor = web.document.createElement('a') as web.HTMLAnchorElement
        ..href = url
        ..download = fileName;
      web.document.body?.append(anchor);
      anchor.click();
      anchor.remove();
      Future<void>.delayed(const Duration(seconds: 2), () {
        try {
          web.URL.revokeObjectURL(url);
        } catch (_) {}
      });
      return true;
    }
    if (remoteUrl != null && remoteUrl.isNotEmpty) {
      web.window.open(remoteUrl, '_blank');
      return true;
    }
  } catch (_) {
    return false;
  }
  return false;
}

/// On web, `record` stores recordings as in-memory blob URLs; fetch the bytes
/// before the URL is revoked.
Future<Uint8List?> readRecordedBytes(String pathOrUrl) async {
  try {
    final response = await web.window.fetch(pathOrUrl.toJS).toDart;
    if (!response.ok) return null;
    final buffer = await response.arrayBuffer().toDart;
    return buffer.toDart.asUint8List();
  } catch (_) {
    return null;
  }
}

Future<void> cleanupRecorded(String pathOrUrl) async {
  try {
    if (pathOrUrl.startsWith('blob:')) web.URL.revokeObjectURL(pathOrUrl);
  } catch (_) {
    // Best effort cleanup only.
  }
}
