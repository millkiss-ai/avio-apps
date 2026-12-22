import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../utils/chat_platform.dart';
import '../widgets/chat_widgets.dart';

/// Page 22 (media gallery): shared photos, videos, voice messages and files
/// for one conversation, with per-type counts and an honest download note.
class ConversationMediaScreen extends StatefulWidget {
  const ConversationMediaScreen({
    super.key,
    required this.conversationId,
    this.initialFilter = 'image',
  });

  final String conversationId;
  final String initialFilter;

  @override
  State<ConversationMediaScreen> createState() => _ConversationMediaScreenState();
}

class _ConversationMediaScreenState extends State<ConversationMediaScreen> {
  Map<String, dynamic>? _data;
  Object? _error;
  bool _loading = true;
  late String _filter = widget.initialFilter;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<PulseApi>().getConversationMedia(widget.conversationId);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _items {
    final raw = _data?['items'] as List<dynamic>? ?? const [];
    final type = switch (_filter) {
      'image' => 'IMAGE',
      'video' => 'VIDEO',
      'audio' => 'AUDIO',
      _ => 'FILE',
    };
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .where((item) => (item['type'] as String?) == type)
        .toList();
  }

  Map<String, int> get _counts {
    final raw = _data?['counts'];
    if (raw is Map) {
      return {
        for (final entry in raw.entries) '${entry.key}': (entry.value as num?)?.toInt() ?? 0,
      };
    }
    return const {};
  }

  Future<void> _openItem(Map<String, dynamic> item) async {
    final url = item['mediaUrl'] as String?;
    if (url == null || url.isEmpty) {
      chatSnack(context, 'This attachment is no longer available');
      return;
    }
    final ok = await saveOrOpenFile(
      dataUrl: isRemoteUrl(url) ? null : url,
      remoteUrl: isRemoteUrl(url) ? url : null,
      fileName: item['mediaName'] as String? ?? 'attachment',
      mime: item['mediaMime'] as String?,
    );
    if (!ok && mounted) {
      chatSnack(
        context,
        supportsFileSave
            ? 'Could not open this attachment'
            : 'Saving attachments isn\'t supported on this device yet',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final counts = _counts;
    final items = _items;
    final filters = [
      ('image', 'Photos', Icons.photo_library_outlined, counts['image'] ?? 0),
      ('video', 'Videos', Icons.movie_outlined, counts['video'] ?? 0),
      ('audio', 'Voice', Icons.mic_none_rounded, counts['audio'] ?? 0),
      ('file', 'Files', Icons.folder_outlined, counts['file'] ?? 0),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shared media'),
        actions: [
          IconButton(
            tooltip: 'Reload media',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading && _data == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _data == null
              ? Center(
                  child: ChatErrorState(
                    message: pulseErrorMessage(_error!, fallback: 'Could not load shared media.'),
                    onRetry: _load,
                  ),
                )
              : Column(
                  children: [
                    SizedBox(
                      height: 52,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                        children: filters.map((filter) {
                          final selected = _filter == filter.$1;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              selected: selected,
                              onSelected: (_) => setState(() => _filter = filter.$1),
                              avatar: Icon(
                                filter.$3,
                                size: 17,
                                color: selected ? const Color(0xFF5A50C9) : const Color(0xFF6B7180),
                              ),
                              label: Text('${filter.$2} (${filter.$4})'),
                              labelStyle: TextStyle(
                                fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
                                fontSize: 12.5,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    if (!supportsFileSave)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF6E5),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline_rounded, size: 16, color: Color(0xFF9A6B00)),
                            SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                'Saving or opening video and file attachments isn\'t supported on this device yet. Photos and voice messages still open inside the app.',
                                style: TextStyle(color: Color(0xFF7A5600), fontSize: 12, height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _load,
                        child: _filter == 'image'
                            ? _buildPhotoGrid(items)
                            : _buildList(items),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildPhotoGrid(List<Map<String, dynamic>> items) {
    if (items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          ChatEmptyState(
            icon: Icons.photo_library_outlined,
            title: 'No photos shared yet',
            subtitle: 'Photos sent in this chat will appear here.',
          ),
        ],
      );
    }
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => openChatImageViewer(context, item['mediaUrl'] as String?),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Stack(
              fit: StackFit.expand,
              children: [
                chatImageFromUrl(item['mediaUrl'] as String?),
                if (item['mine'] == true)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'You',
                        style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildList(List<Map<String, dynamic>> items) {
    if (items.isEmpty) {
      final (icon, title, subtitle) = switch (_filter) {
        'video' => (Icons.movie_outlined, 'No videos shared yet', 'Videos sent in this chat will appear here.'),
        'audio' => (Icons.mic_none_rounded, 'No voice messages yet', 'Hold the mic button in the chat to record one.'),
        _ => (Icons.folder_outlined, 'No files shared yet', 'Files sent in this chat will appear here.'),
      };
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [ChatEmptyState(icon: icon, title: title, subtitle: subtitle)],
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = items[index];
        final type = item['type'] as String? ?? 'FILE';
        final name = item['mediaName'] as String? ?? (type == 'AUDIO' ? 'Voice message' : 'Attachment');
        final mine = item['mine'] == true;
        final time = chatFormatFullTime(item['createdAt']);
        if (type == 'AUDIO') {
          return Container(
            padding: const EdgeInsets.fromLTRB(8, 10, 12, 8),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE4E6EE)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                VoiceNotePlayer(
                  mediaUrl: item['mediaUrl'] as String?,
                  mime: item['mediaMime'] as String?,
                  durationMs: (item['durationMs'] as num?)?.toInt(),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 4, 0),
                  child: Text(
                    '${mine ? 'You' : 'Them'} · $time',
                    style: const TextStyle(color: Color(0xFF777C86), fontSize: 11.5),
                  ),
                ),
              ],
            ),
          );
        }
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE4E6EE)),
          ),
          child: ListTile(
            onTap: () => _openItem(item),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: type == 'VIDEO' ? const Color(0xFF22252E) : const Color(0xFFEDEAFD),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                type == 'VIDEO' ? Icons.movie_creation_outlined : chatFileIcon(item['mediaMime'] as String?, name),
                color: type == 'VIDEO' ? Colors.white : const Color(0xFF5A50C9),
              ),
            ),
            title: Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 2),
                Text(
                  [
                    if (item['mediaSize'] != null) chatFormatBytes(item['mediaSize'] as num),
                    if (type == 'VIDEO') 'Video preview isn\'t available in the app yet',
                    '${mine ? 'You' : 'Them'} · $time',
                  ].join(' · '),
                  style: const TextStyle(color: Color(0xFF777C86), fontSize: 11.8, height: 1.3),
                ),
              ],
            ),
            trailing: Icon(
              supportsFileSave ? Icons.download_rounded : Icons.open_in_new_rounded,
              color: const Color(0xFF6B7180),
              size: 20,
            ),
          ),
        );
      },
    );
  }
}
