import 'package:flutter/material.dart';

enum ChatComposerPanel { none, emoji, stickers }

const List<String> chatQuickEmojis = [
  '😀', '😁', '😂', '🤣', '😊', '😍', '🥰', '😘', '😎', '🤩', '🥳', '😇',
  '🙂', '🙃', '😉', '😌', '😔', '😢', '😭', '😤', '😡', '🤯', '😱', '🥺',
  '🤔', '🤗', '🤭', '😴', '😷', '🤒', '🥵', '🥶', '🤠', '😈', '👻', '💀',
  '🤖', '😺', '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '💔', '💖',
  '💯', '✨', '🔥', '⭐', '🎉', '🎊', '🎁', '🌹', '🌸', '☀️', '🌙', '⚡',
  '👍', '👎', '👏', '🙏', '🤝', '💪', '👋', '🤞', '✌️', '🫶', '☕', '🍕',
];

/// Message composer for Page 20: text with emoji picker, sticker packs,
/// attachment sheet (photo, video, file, voice message) and a clear recording
/// bar. The parent owns the [TextEditingController] and recording state.
class ChatComposer extends StatefulWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.sending,
    required this.attachmentBusy,
    required this.recording,
    required this.recordSeconds,
    required this.recordingBusy,
    required this.stickerPacks,
    required this.replyPreview,
    required this.onCancelReply,
    required this.onSendText,
    required this.onSendSticker,
    required this.onSendGift,
    required this.onPickImage,
    required this.onPickVideo,
    required this.onPickFile,
    required this.onStartRecording,
    required this.onStopRecording,
    required this.onCancelRecording,
    required this.onTypingChanged,
    this.maxVoiceSeconds = 80,
    this.disabledMessage = 'You can\'t send messages in this conversation right now.',
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final bool sending;
  final bool attachmentBusy;
  final bool recording;
  final int recordSeconds;
  final bool recordingBusy;
  final List<Map<String, dynamic>> stickerPacks;

  /// `{name, preview}` when replying to a message, otherwise null.
  final Map<String, String>? replyPreview;
  final VoidCallback onCancelReply;
  final VoidCallback onSendText;
  final void Function(String stickerId) onSendSticker;
  final VoidCallback onSendGift;
  final VoidCallback onPickImage;
  final VoidCallback onPickVideo;
  final VoidCallback onPickFile;
  final VoidCallback onStartRecording;
  final VoidCallback onStopRecording;
  final VoidCallback onCancelRecording;
  final void Function(bool typing) onTypingChanged;
  final int maxVoiceSeconds;
  final String disabledMessage;

  @override
  State<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<ChatComposer> {
  ChatComposerPanel _panel = ChatComposerPanel.none;
  int _packIndex = 0;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant ChatComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
      _hasText = widget.controller.text.trim().isNotEmpty;
    }
    if (!widget.enabled && _panel != ChatComposerPanel.none) {
      _panel = ChatComposerPanel.none;
    }
    if (widget.recording && _panel != ChatComposerPanel.none) {
      _panel = ChatComposerPanel.none;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onTextChanged() {
    final hasText = widget.controller.text.trim().isNotEmpty;
    if (hasText != _hasText && mounted) setState(() => _hasText = hasText);
  }

  void _togglePanel(ChatComposerPanel panel) {
    if (widget.recording) return;
    if (_panel == panel) {
      setState(() => _panel = ChatComposerPanel.none);
      widget.focusNode.requestFocus();
    } else {
      widget.focusNode.unfocus();
      setState(() => _panel = panel);
    }
  }

  void _insertEmoji(String emoji) {
    final controller = widget.controller;
    final text = controller.text;
    final selection = controller.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final next = text.replaceRange(start, end, emoji);
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
  }

  Future<void> _openAttachmentSheet() async {
    if (widget.attachmentBusy) return;
    widget.focusNode.unfocus();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        Widget tile(IconData icon, String title, String subtitle, VoidCallback action, {Color? color}) {
          return ListTile(
            leading: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: (color ?? const Color(0xFF6C63FF)).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color ?? const Color(0xFF6C63FF)),
            ),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(subtitle, style: const TextStyle(fontSize: 12.3)),
            onTap: () {
              Navigator.of(sheetContext).pop();
              action();
            },
          );
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text('Share something', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                    ),
                    Text(
                      'Up to ${widget.maxVoiceSeconds}s voice',
                      style: const TextStyle(color: Color(0xFF8A9099), fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              tile(Icons.photo_outlined, 'Photo', 'Choose a photo from your device (up to 5 MB)', widget.onPickImage),
              tile(Icons.movie_outlined, 'Video', 'Choose a video (up to 12 MB)', widget.onPickVideo),
              tile(Icons.insert_drive_file_outlined, 'File', 'Share a document or archive (up to 10 MB)', widget.onPickFile),
              tile(
                Icons.mic_none_rounded,
                'Voice message',
                'Tap to start recording, then send or cancel',
                widget.onStartRecording,
                color: const Color(0xFFD64545),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;

    if (!widget.enabled) {
      return SafeArea(
        top: false,
        child: Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(12, 6, 12, 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF2B2F3C) : const Color(0xFFF1F2F7),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Icon(Icons.lock_outline_rounded, size: 18, color: Color(0xFF777C86)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.disabledMessage,
                  style: const TextStyle(color: Color(0xFF6B7180), fontSize: 12.8, height: 1.35),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(
            top: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.replyPreview != null && !widget.recording) _buildReplyPreview(),
            if (widget.recording)
              _buildRecordingBar(theme)
            else
              _buildInputRow(theme),
            if (!widget.recording && _panel == ChatComposerPanel.emoji) _buildEmojiPanel(theme),
            if (!widget.recording && _panel == ChatComposerPanel.stickers) _buildStickerPanel(theme),
          ],
        ),
      ),
    );
  }

  Widget _buildReplyPreview() {
    final reply = widget.replyPreview!;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
      decoration: BoxDecoration(
        color: const Color(0xFF6C63FF).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: const Border(
          left: BorderSide(color: Color(0xFF6C63FF), width: 3),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.reply_rounded, size: 18, color: Color(0xFF5A50C9)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Replying to ${reply['name'] ?? ''}',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF5A50C9)),
                ),
                const SizedBox(height: 1),
                Text(
                  reply['preview'] ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF4A4F5A)),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Cancel reply',
            visualDensity: VisualDensity.compact,
            onPressed: widget.onCancelReply,
            icon: const Icon(Icons.close_rounded, size: 19),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordingBar(ThemeData theme) {
    final seconds = widget.recordSeconds;
    final mm = (seconds ~/ 60).toString().padLeft(2, '0');
    final ss = (seconds % 60).toString().padLeft(2, '0');
    final remaining = widget.maxVoiceSeconds - seconds;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Cancel recording',
            onPressed: widget.recordingBusy ? null : widget.onCancelRecording,
            icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFC0392B)),
          ),
          Container(
            width: 11,
            height: 11,
            decoration: const BoxDecoration(color: Color(0xFFD64545), shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Recording  $mm:$ss',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5),
                ),
                const SizedBox(height: 2),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: widget.maxVoiceSeconds <= 0
                        ? 0
                        : (seconds / widget.maxVoiceSeconds).clamp(0.0, 1.0),
                    minHeight: 4,
                    backgroundColor: const Color(0xFFE4E6EE),
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFD64545)),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  remaining > 0
                      ? 'Tap send to finish or discard to cancel'
                      : 'Maximum length reached, finishing…',
                  style: const TextStyle(color: Color(0xFF777C86), fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: widget.recordingBusy ? null : widget.onStopRecording,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF6C63FF),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            icon: widget.recordingBusy
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.send_rounded, size: 17),
            label: const Text('Send'),
          ),
        ],
      ),
    );
  }

  Widget _buildInputRow(ThemeData theme) {
    final busy = widget.sending || widget.attachmentBusy;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 8, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          IconButton(
            tooltip: 'Emojis',
            onPressed: busy ? null : () => _togglePanel(ChatComposerPanel.emoji),
            icon: Icon(
              _panel == ChatComposerPanel.emoji ? Icons.keyboard_alt_outlined : Icons.emoji_emotions_outlined,
              color: _panel == ChatComposerPanel.emoji ? const Color(0xFF6C63FF) : null,
            ),
          ),
          IconButton(
            tooltip: 'Attach photo, video, file or voice message',
            onPressed: busy || widget.recordingBusy ? null : _openAttachmentSheet,
            icon: widget.attachmentBusy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.add_circle_outline_rounded),
          ),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: widget.focusNode,
              minLines: 1,
              maxLines: 4,
              maxLength: 4000,
              enabled: !widget.sending,
              textCapitalization: TextCapitalization.sentences,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              onChanged: (value) {
                widget.onTypingChanged(value.trim().isNotEmpty);
                if (_panel == ChatComposerPanel.stickers && value.trim().isNotEmpty) {
                  setState(() => _panel = ChatComposerPanel.none);
                }
              },
              onTap: () {
                if (_panel != ChatComposerPanel.none) setState(() => _panel = ChatComposerPanel.none);
              },
              decoration: InputDecoration(
                hintText: 'Write a message…',
                counterText: '',
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                filled: true,
                fillColor: theme.brightness == Brightness.dark
                    ? const Color(0xFF232733)
                    : const Color(0xFFF3F4F8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 2),
          IconButton(
            tooltip: 'Stickers',
            onPressed: busy ? null : () => _togglePanel(ChatComposerPanel.stickers),
            icon: Icon(
              Icons.emoji_emotions_rounded,
              color: _panel == ChatComposerPanel.stickers ? const Color(0xFF6C63FF) : null,
            ),
          ),
           IconButton(
             tooltip: 'Gifts',
             onPressed: busy ? null : widget.onSendGift,
             icon: const Icon(Icons.card_giftcard_rounded, color: Color(0xFFE91E63)),
           ),
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 2),
              child: SizedBox(
                width: 42,
                height: 42,
                child: IconButton.filled(
                  tooltip: 'Send message',
                  onPressed: widget.sending ? null : widget.onSendText,
                  icon: widget.sending
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.send_rounded, size: 19),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 2),
              child: SizedBox(
                width: 42,
                height: 42,
                child: IconButton.filledTonal(
                  tooltip: 'Record voice message',
                  onPressed: busy || widget.recordingBusy ? null : widget.onStartRecording,
                  icon: const Icon(Icons.mic_none_rounded, size: 21),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmojiPanel(ThemeData theme) {
    return Container(
      height: 226,
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark ? const Color(0xFF1D202B) : const Color(0xFFF7F8FC),
        border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5))),
      ),
      child: GridView.builder(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 8,
          mainAxisSpacing: 2,
          crossAxisSpacing: 2,
        ),
        itemCount: chatQuickEmojis.length,
        itemBuilder: (context, index) {
          final emoji = chatQuickEmojis[index];
          return InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _insertEmoji(emoji),
            child: Center(child: Text(emoji, style: const TextStyle(fontSize: 24))),
          );
        },
      ),
    );
  }

  Widget _buildStickerPanel(ThemeData theme) {
    final packs = widget.stickerPacks;
    if (packs.isEmpty) {
      return Container(
        height: 120,
        alignment: Alignment.center,
        child: const Text('Stickers are unavailable right now', style: TextStyle(color: Color(0xFF777C86))),
      );
    }
    final index = _packIndex.clamp(0, packs.length - 1);
    final pack = packs[index];
    final stickers = (pack['stickers'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    return Container(
      height: 264,
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark ? const Color(0xFF1D202B) : const Color(0xFFF7F8FC),
        border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5))),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: packs.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final selected = i == index;
                return ChoiceChip(
                  selected: selected,
                  onSelected: (_) => setState(() => _packIndex = i),
                  label: Text(packs[i]['name'] as String? ?? 'Pack ${i + 1}'),
                  labelStyle: TextStyle(fontSize: 12, fontWeight: selected ? FontWeight.w900 : FontWeight.w600),
                  visualDensity: VisualDensity.compact,
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: stickers.isEmpty
                ? const Center(child: Text('This pack has no stickers yet', style: TextStyle(color: Color(0xFF777C86))))
                : GridView.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                    ),
                    itemCount: stickers.length,
                    itemBuilder: (context, i) {
                      final sticker = stickers[i];
                      final emoji = sticker['emoji'] as String? ?? '🙂';
                      final label = sticker['label'] as String? ?? '';
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          setState(() => _panel = ChatComposerPanel.none);
                          widget.onSendSticker(sticker['id'] as String);
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(emoji, style: const TextStyle(fontSize: 34, height: 1.1)),
                              const SizedBox(height: 2),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                child: Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF6B7180)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
