import 'dart:io';
import 'dart:typed_data';

/// Saving/opening shared files isn't implemented for native builds yet.
bool get supportsFileSave => false;

/// Returns false on native platforms so callers can show an honest message.
Future<bool> saveOrOpenFile({
  String? dataUrl,
  String? remoteUrl,
  required String fileName,
  String? mime,
}) async {
  return false;
}

/// Reads a recorded voice note from the temporary file path on disk.
Future<Uint8List?> readRecordedBytes(String pathOrUrl) async {
  try {
    final file = File(pathOrUrl);
    if (!await file.exists()) return null;
    return await file.readAsBytes();
  } catch (_) {
    return null;
  }
}

/// Deletes the temporary recording file.
Future<void> cleanupRecorded(String pathOrUrl) async {
  try {
    final file = File(pathOrUrl);
    if (await file.exists()) await file.delete();
  } catch (_) {
    // Best effort cleanup only.
  }
}
