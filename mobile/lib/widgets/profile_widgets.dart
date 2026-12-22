import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Decodes a `data:image/...;base64,...` URL into bytes for [Image.memory].
Uint8List? decodeImageDataUrl(String? url) {
  if (url == null || !url.startsWith('data:image')) return null;
  final comma = url.indexOf(',');
  if (comma < 0) return null;
  try {
    return base64Decode(url.substring(comma + 1));
  } catch (_) {
    return null;
  }
}

/// Human readable byte size such as `3.4 MB` or `420 KB`.
String formatBytes(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
  return '$bytes B';
}

String _extensionOf(String fileName) {
  final clean = fileName.split('?').first.split('#').first;
  final dot = clean.lastIndexOf('.');
  if (dot < 0 || dot == clean.length - 1) return '';
  return clean.substring(dot + 1).toLowerCase();
}

String? _imageMime(Uint8List bytes, String fileName, String? hint) {
  // Prefer magic bytes so mislabelled files are sent with their real type.
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return 'image/png';
  }
  if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
    return 'image/jpeg';
  }
  if (bytes.length >= 6 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46) {
    return 'image/gif';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'image/webp';
  }
  final hinted = (hint ?? '').trim().toLowerCase();
  if (hinted == 'image/png' ||
      hinted == 'image/jpeg' ||
      hinted == 'image/jpg' ||
      hinted == 'image/pjpeg') {
    return hinted == 'image/png' ? 'image/png' : 'image/jpeg';
  }
  if (hinted == 'image/webp' || hinted == 'image/gif') return hinted;
  switch (_extensionOf(fileName)) {
    case 'png':
      return 'image/png';
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'webp':
      return 'image/webp';
    case 'gif':
      return 'image/gif';
  }
  return null;
}

String? _videoMime(Uint8List bytes, String fileName, String? hint) {
  // ISO Base Media files (MP4 / MOV) carry an `ftyp` box at offset 4.
  if (bytes.length >= 12 &&
      bytes[4] == 0x66 &&
      bytes[5] == 0x74 &&
      bytes[6] == 0x79 &&
      bytes[7] == 0x70) {
    final brand = String.fromCharCodes(bytes.sublist(8, 12));
    if (brand == 'qt  ') return 'video/quicktime';
    return 'video/mp4';
  }
  if (bytes.length >= 4 &&
      bytes[0] == 0x1A &&
      bytes[1] == 0x45 &&
      bytes[2] == 0xDF &&
      bytes[3] == 0xA3) {
    return 'video/webm';
  }
  if (bytes.length >= 4 &&
      bytes[0] == 0x4F &&
      bytes[1] == 0x67 &&
      bytes[2] == 0x67 &&
      bytes[3] == 0x53) {
    return 'video/ogg';
  }
  final hinted = (hint ?? '').trim().toLowerCase();
  if (hinted == 'video/mp4' ||
      hinted == 'video/webm' ||
      hinted == 'video/quicktime' ||
      hinted == 'video/ogg') {
    return hinted;
  }
  switch (_extensionOf(fileName)) {
    case 'mp4':
    case 'm4v':
      return 'video/mp4';
    case 'webm':
      return 'video/webm';
    case 'mov':
    case 'qt':
      return 'video/quicktime';
    case 'ogv':
    case 'ogg':
      return 'video/ogg';
  }
  return null;
}

/// Builds a `data:` URL for a gallery upload, or returns null when the file
/// format is not supported by the gallery API.
String? buildMediaDataUrl(
  Uint8List bytes, {
  required String fileName,
  String? mimeType,
  required bool video,
}) {
  final mime = video
      ? _videoMime(bytes, fileName, mimeType)
      : _imageMime(bytes, fileName, mimeType);
  if (mime == null || bytes.isEmpty) return null;
  return 'data:$mime;base64,${base64Encode(bytes)}';
}

/// Shows a cover/profile picture from a data URL or network URL, falling back
/// to a [placeholder] when there is no image (or it fails to decode).
class ProfileImage extends StatelessWidget {
  const ProfileImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.placeholder,
  });

  final String? url;
  final BoxFit fit;
  final double? width;
  final double? height;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    final bytes = decodeImageDataUrl(url);
    if (bytes != null) {
      return Image.memory(
        bytes,
        fit: fit,
        width: width,
        height: height,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => _fallback(),
      );
    }
    final raw = url?.trim() ?? '';
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return Image.network(
        raw,
        fit: fit,
        width: width,
        height: height,
        errorBuilder: (_, __, ___) => _fallback(),
      );
    }
    return _fallback();
  }

  Widget _fallback() {
    return placeholder ??
        Container(
          width: width,
          height: height,
          color: const Color(0xFFEDEAFD),
          alignment: Alignment.center,
          child: const Icon(Icons.person_rounded, color: Color(0xFF9A90CF)),
        );
  }
}

/// The cover photo fallback: a soft brand gradient.
class ProfileCoverFallback extends StatelessWidget {
  const ProfileCoverFallback({super.key, this.showHint = false});

  final bool showHint;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4A3B78), Color(0xFF7B68B8), Color(0xFFE0A6A8)],
        ),
      ),
      alignment: Alignment.center,
      child: showHint
          ? const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.photo_camera_back_outlined, color: Colors.white70, size: 30),
                SizedBox(height: 6),
                Text(
                  'Add a cover picture in your gallery',
                  style: TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ],
            )
          : null,
    );
  }
}

/// Displays a gallery item: photos are decoded and shown, videos render an
/// honest placeholder tile because in-app video playback is not built yet.
class GalleryMediaView extends StatelessWidget {
  const GalleryMediaView({
    super.key,
    required this.item,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
  });

  final Map<String, dynamic> item;
  final BoxFit fit;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final isVideo = item['type'] == 'VIDEO';
    if (isVideo) {
      return Container(
        width: width,
        height: height,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2C2A4A), Color(0xFF52508A)],
          ),
        ),
        alignment: Alignment.center,
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.play_circle_outline_rounded, color: Colors.white70, size: 36),
            SizedBox(height: 4),
            Text(
              'Video',
              style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );
    }
    return ProfileImage(
      url: item['url'] as String?,
      fit: fit,
      width: width,
      height: height,
      placeholder: Container(
        width: width,
        height: height,
        color: const Color(0xFFEDEAFD),
        alignment: Alignment.center,
        child: const Icon(Icons.photo_outlined, color: Color(0xFF9A90CF)),
      ),
    );
  }
}

/// Small pill used for badges such as "Profile", "Cover" or "Hidden".
class ProfileBadge extends StatelessWidget {
  const ProfileBadge({
    super.key,
    required this.label,
    this.icon,
    this.background = const Color(0xCC1F1B3A),
    this.foreground = Colors.white,
  });

  final String label;
  final IconData? icon;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: foreground),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(color: foreground, fontSize: 11, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}
