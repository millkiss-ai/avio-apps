import 'package:flutter/material.dart';

import '../utils/chat_platform.dart';
import 'chat_widgets.dart';

/// One message in a private chat (Page 20): text with optional automatic
/// translation ("Show original"), stickers, photos, honest video cards, voice
/// messages, files, reply quotes, reactions, read receipts and long-press menu.
class ChatMessageBubble extends StatelessWidget {
  const ChatMessageBubble({
    super.key,
    required this.message,
    required this.mine,
    required this.otherName,
    required this.showOriginal,
    required this.onToggleOriginal,
    required this.onLongPress,
    this.onReactionTap,
    this.onReplyTap,
    this.highlighted = false,
    this.translating = false,
    this.otherLastReadAt,
  });

  final Map<String, dynamic> message;
  final bool mine;
  final String otherName;
  final bool showOriginal;
  final VoidCallback onToggleOriginal;
  final VoidCallback onLongPress;
  final void Function(String emoji)? onReactionTap;
  final VoidCallback? onReplyTap;
  final bool highlighted;
  final bool translating;
  final dynamic otherLastReadAt;

  Map<String, dynamic> get _translation {
    final value = message['translation'];
    if (value is Map) return Map<String, dynamic>.from(value);
    return const <String, dynamic>{};
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final type = (message['type'] as String? ?? 'TEXT').toUpperCase();
    final deleted = message['deleted'] == true;
    final translation = _translation;
    final hasTranslation = translation['text'] is String && (translation['text'] as String).isNotEmpty;
    final showTranslated = hasTranslation && !showOriginal;
    final originalText = message['text'] as String? ?? '';
    final translatedText = translation['text'] as String? ?? '';
    final bodyText = showTranslated ? translatedText : originalText;

    final Color bubbleColor;
    final Color textColor;
    final Color mutedColor;
    if (mine) {
      bubbleColor = const Color(0xFF6C63FF);
      textColor = Colors.white;
      mutedColor = Colors.white.withValues(alpha: 0.78);
    } else {
      bubbleColor = dark ? const Color(0xFF2B2F3C) : const Color(0xFFF1F2F7);
      textColor = dark ? const Color(0xFFF2F3F7) : const Color(0xFF1F2430);
      mutedColor = dark ? const Color(0xFFA9AFBD) : const Color(0xFF777C86);
    }

    final meta = _metaRow(context, textColor, mutedColor);
    final bubbleRadius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(mine ? 18 : 5),
      bottomRight: Radius.circular(mine ? 5 : 18),
    );

    final reply = message['replyTo'];
    final reactions = (message['reactions'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();

    Widget content;
    if (deleted) {
      content = Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(color: bubbleColor, borderRadius: bubbleRadius),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.block_rounded, size: 16, color: mutedColor),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                mine ? 'You deleted this message' : 'This message was deleted',
                style: TextStyle(color: mutedColor, fontStyle: FontStyle.italic, fontSize: 13.5),
              ),
            ),
          ],
        ),
      );
    } else if (type == 'STICKER') {
      final sticker = message['sticker'] is Map
          ? Map<String, dynamic>.from(message['sticker'] as Map)
          : const <String, dynamic>{};
      final emoji = sticker['emoji'] as String? ?? '🙂';
      final label = sticker['label'] as String? ?? 'Sticker';
      content = Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              decoration: BoxDecoration(color: bubbleColor, borderRadius: bubbleRadius),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(emoji, style: const TextStyle(fontSize: 62, height: 1.1)),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: TextStyle(color: textColor, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            meta,
          ],
        ),
      );
    } else if (type == 'IMAGE') {
      final mediaUrl = message['mediaUrl'] as String?;
      content = _mediaFrame(
        bubbleRadius: bubbleRadius,
        textColor: textColor,
        mutedColor: mutedColor,
        mine: mine,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: () => openChatImageViewer(context, mediaUrl),
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                child: chatImageFromUrl(mediaUrl, width: 236, height: 236, fit: BoxFit.cover),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 7, 11, 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (originalText.trim().isNotEmpty) ...[
                    Text(
                      showTranslated ? translatedText : originalText,
                      style: TextStyle(color: textColor, fontSize: 14.5, height: 1.3),
                    ),
                    const SizedBox(height: 4),
                  ],
                  if (hasTranslation) _translationToggle(textColor, mutedColor),
                  meta,
                ],
              ),
            ),
          ],
        ),
      );
    } else if (type == 'VIDEO') {
      final mediaUrl = message['mediaUrl'] as String?;
      final name = message['mediaName'] as String? ?? 'Video';
      final size = message['mediaSize'];
      content = _mediaFrame(
        bubbleRadius: bubbleRadius,
        textColor: textColor,
        mutedColor: mutedColor,
        mine: mine,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(11, 10, 11, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 236,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: mine ? Colors.black.withValues(alpha: 0.16) : const Color(0xFF22252E),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.movie_creation_outlined, color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [if (size != null) chatFormatBytes(size as num), 'Video'].join(' · '),
                            style: const TextStyle(color: Color(0xFFB8BDC9), fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 7),
              Text(
                'Video preview isn\'t available in the app yet.',
                style: TextStyle(color: mutedColor, fontSize: 11.5, height: 1.3),
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: () => _openAttachment(context, mediaUrl: mediaUrl, fileName: name, mime: message['mediaMime'] as String?),
                style: OutlinedButton.styleFrom(
                  foregroundColor: mine ? Colors.white : const Color(0xFF5A50C9),
                  side: BorderSide(color: mine ? Colors.white54 : const Color(0xFFB9B2F5)),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                ),
                icon: Icon(supportsFileSave ? Icons.download_rounded : Icons.info_outline_rounded, size: 16),
                label: Text(supportsFileSave ? 'Download video' : 'Saving not supported yet', style: const TextStyle(fontSize: 12)),
              ),
              if (originalText.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(originalText, style: TextStyle(color: textColor, fontSize: 14, height: 1.3)),
              ],
              const SizedBox(height: 4),
              meta,
            ],
          ),
        ),
      );
    } else if (type == 'AUDIO') {
      content = Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
        decoration: BoxDecoration(color: bubbleColor, borderRadius: bubbleRadius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            VoiceNotePlayer(
              mediaUrl: message['mediaUrl'] as String?,
              mime: message['mediaMime'] as String?,
              durationMs: (message['durationMs'] as num?)?.toInt(),
              foreground: textColor,
              accent: mine ? Colors.white : const Color(0xFF6C63FF),
              trackColor: mine ? Colors.white.withValues(alpha: 0.3) : const Color(0xFFD9DCE6),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 6, top: 2),
              child: meta,
            ),
          ],
        ),
      );
    } else if (type == 'FILE') {
      final name = message['mediaName'] as String? ?? 'File';
      final size = message['mediaSize'];
      content = Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
        decoration: BoxDecoration(color: bubbleColor, borderRadius: bubbleRadius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _openAttachment(
                context,
                mediaUrl: message['mediaUrl'] as String?,
                fileName: name,
                mime: message['mediaMime'] as String?,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: mine ? Colors.white.withValues(alpha: 0.18) : const Color(0xFFE4E1FB),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        chatFileIcon(message['mediaMime'] as String?, name),
                        color: mine ? Colors.white : const Color(0xFF5A50C9),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 9),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 170),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: textColor, fontWeight: FontWeight.w800, fontSize: 13.5),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            [
                              if (size != null) chatFormatBytes(size as num),
                              supportsFileSave ? 'Tap to download' : 'Sharing saved on Pulse',
                            ].join(' · '),
                            style: TextStyle(color: mutedColor, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      supportsFileSave ? Icons.download_rounded : Icons.insert_drive_file_outlined,
                      color: mine ? Colors.white : const Color(0xFF5A50C9),
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 4),
              child: meta,
            ),
          ],
        ),
      );
    } else {
      // TEXT (and any future text-like type).
      content = Container(
        padding: const EdgeInsets.fromLTRB(13, 8, 13, 6),
        decoration: BoxDecoration(color: bubbleColor, borderRadius: bubbleRadius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (bodyText.isEmpty)
              Text('…', style: TextStyle(color: textColor, fontSize: 15))
            else
              Text(
                bodyText,
                style: TextStyle(color: textColor, fontSize: 15, height: 1.32),
              ),
            if (hasTranslation) ...[
              const SizedBox(height: 4),
              _translationToggle(textColor, mutedColor),
            ] else if (message['translationUnavailable'] == true) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.translate_rounded, size: 13, color: mutedColor),
                  const SizedBox(width: 4),
                  Text('Translation unavailable', style: TextStyle(color: mutedColor, fontSize: 11.5)),
                ],
              ),
            ],
            const SizedBox(height: 3),
            Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (translating)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: SizedBox(
                      width: 11,
                      height: 11,
                      child: CircularProgressIndicator(strokeWidth: 1.8, color: mutedColor),
                    ),
                  ),
                Flexible(child: meta),
              ],
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(top: 3, bottom: 3, left: mine ? 46 : 0, right: mine ? 0 : 46),
      child: Column(
        crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (reply is Map) ...[
            _ReplyQuote(
              reply: Map<String, dynamic>.from(reply),
              otherName: otherName,
              mine: mine,
              onTap: onReplyTap,
            ),
            const SizedBox(height: 3),
          ],
          GestureDetector(
            onLongPress: onLongPress,
            onSecondaryTap: onLongPress,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                boxShadow: highlighted
                    ? [
                        BoxShadow(
                          color: const Color(0xFF6C63FF).withValues(alpha: 0.45),
                          blurRadius: 14,
                          spreadRadius: 2,
                        ),
                      ]
                    : null,
              ),
              child: content,
            ),
          ),
          if (reactions.isNotEmpty) ...[
            const SizedBox(height: 3),
            Wrap(
              spacing: 4,
              runSpacing: 3,
              children: reactions.map((reaction) {
                final emoji = reaction['emoji'] as String? ?? '';
                final count = (reaction['count'] as num?)?.toInt() ?? 0;
                final byMe = reaction['reactedByMe'] == true;
                return InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: onReactionTap == null ? null : () => onReactionTap!(emoji),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: byMe
                          ? const Color(0xFF6C63FF).withValues(alpha: 0.16)
                          : (dark ? const Color(0xFF2B2F3C) : const Color(0xFFF1F2F7)),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: byMe ? const Color(0xFF6C63FF).withValues(alpha: 0.5) : Colors.transparent,
                        width: 1,
                      ),
                    ),
                    child: Text(
                      '$emoji $count',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _mediaFrame({
    required BorderRadius bubbleRadius,
    required Color textColor,
    required Color mutedColor,
    required bool mine,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: mine ? const Color(0xFF6C63FF) : null,
        borderRadius: bubbleRadius,
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  Widget _translationToggle(Color textColor, Color mutedColor) {
    final translation = _translation;
    final target = chatLanguageLabel(translation['language'] as String?);
    final source = chatLanguageLabel(message['detectedLanguage'] as String?);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.translate_rounded, size: 13, color: mutedColor),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            showOriginal ? 'Original $source' : 'Translated from $source to $target',
            style: TextStyle(color: mutedColor, fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 6),
        InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onToggleOriginal,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Text(
              showOriginal ? 'Show translation' : 'Show original',
              style: TextStyle(
                color: mine ? Colors.white : const Color(0xFF5A50C9),
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                decoration: TextDecoration.underline,
                decorationColor: mine ? Colors.white : const Color(0xFF5A50C9),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _metaRow(BuildContext context, Color textColor, Color mutedColor) {
    final deleted = message['deleted'] == true;
    final createdAt = message['createdAt'];
    final time = chatFormatClock(createdAt);
    final edited = message['editedAt'] != null;
    final myColor = mine ? Colors.white.withValues(alpha: 0.82) : mutedColor;
    Widget? status;
    if (mine && !deleted) {
      final sentAt = DateTime.tryParse('$createdAt')?.toUtc();
      final readAt = DateTime.tryParse('${otherLastReadAt ?? ''}')?.toUtc();
      final read = sentAt != null && readAt != null && !readAt.isBefore(sentAt);
      status = Semantics(
        label: read ? 'Read' : 'Sent',
        child: Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Icon(
            read ? Icons.done_all_rounded : Icons.done_rounded,
            size: 15,
            color: read ? (mine ? const Color(0xFFB9F6CA) : const Color(0xFF34C77B)) : myColor,
          ),
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          edited ? '$time · edited' : time,
          style: TextStyle(color: myColor, fontSize: 10.5, fontWeight: FontWeight.w600),
        ),
        if (status != null) status,
      ],
    );
  }

  Future<void> _openAttachment(
    BuildContext context, {
    String? mediaUrl,
    String? fileName,
    String? mime,
  }) async {
    final ok = await saveOrOpenFile(
      dataUrl: mediaUrl != null && !isRemoteUrl(mediaUrl) ? mediaUrl : null,
      remoteUrl: isRemoteUrl(mediaUrl) ? mediaUrl : null,
      fileName: fileName ?? 'attachment',
      mime: mime,
    );
    if (!ok && context.mounted) {
      chatSnack(
        context,
        supportsFileSave
            ? 'Could not open this attachment'
            : 'Saving attachments isn\'t supported on this device yet',
      );
    }
  }
}

class _ReplyQuote extends StatelessWidget {
  const _ReplyQuote({
    required this.reply,
    required this.otherName,
    required this.mine,
    this.onTap,
  });

  final Map<String, dynamic> reply;
  final String otherName;
  final bool mine;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final deleted = reply['deleted'] == true;
    final text = deleted ? 'Deleted message' : (reply['text'] as String? ?? 'Message');
    final label = mine ? 'You' : otherName;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 250),
        padding: const EdgeInsets.fromLTRB(9, 5, 10, 5),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF232733) : const Color(0xFFEDEAFD),
          borderRadius: BorderRadius.circular(12),
          border: Border(
            left: BorderSide(color: mine ? const Color(0xFF6C63FF) : const Color(0xFF8B83FF), width: 3),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF5A50C9)),
            ),
            const SizedBox(height: 1),
            Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                color: dark ? const Color(0xFFC9CEDB) : const Color(0xFF4A4F5A),
                fontStyle: deleted ? FontStyle.italic : FontStyle.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
