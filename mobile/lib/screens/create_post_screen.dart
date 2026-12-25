import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/profile_widgets.dart';
import '../widgets/social_widgets.dart';

const _pageBackground = Color(0xFFF6F7FB);
const _cardBorder = Color(0xFFE6E8EF);
const _mutedText = Color(0xFF777C86);
const _primary = Color(0xFF6C63FF);

const _fallbackAudiences = <Map<String, String>>[
  {
    'value': 'PUBLIC',
    'label': 'Everyone',
    'description': 'Anyone on Pulse can see this post.',
  },
  {
    'value': 'FOLLOWERS',
    'label': 'Followers',
    'description': 'Only people who follow you and you can see this post.',
  },
  {
    'value': 'PRIVATE',
    'label': 'Only me',
    'description': 'Only you can see this post.',
  },
];

class _DraftException implements Exception {
  _DraftException(this.message);

  final String message;
}

class _MediaDraft {
  _MediaDraft({
    required this.type,
    required this.dataUrl,
    required this.sizeBytes,
  }) : caption = TextEditingController();

  final String type;
  final String dataUrl;
  final int sizeBytes;
  final TextEditingController caption;
}

/// Page 31 — Create Post.
///
/// Write text, attach photos and videos with captions, add hashtags, choose
/// who can see the post and publish it to the community.
class CreatePostScreen extends StatefulWidget {
  const CreatePostScreen({super.key});

  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _text = TextEditingController();
  final TextEditingController _hashtag = TextEditingController();
  final List<_MediaDraft> _drafts = [];
  final List<String> _hashtags = [];

  Map<String, dynamic> _limits = const {};
  List<Map<String, String>> _audienceOptions = _fallbackAudiences;
  String _audience = 'PUBLIC';
  bool _publishing = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(_onTextChanged);
    _loadOptions();
  }

  @override
  void dispose() {
    _text.removeListener(_onTextChanged);
    _text.dispose();
    _hashtag.dispose();
    for (final draft in _drafts) {
      draft.caption.dispose();
    }
    super.dispose();
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  void _onDraftChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadOptions() async {
    try {
      final options = await context.read<PulseApi>().getSocialOptions();
      if (!mounted) return;
      final rawLimits = options['limits'];
      final rawAudiences = options['audiences'];
      final parsed = rawAudiences is List
          ? rawAudiences
              .whereType<Map>()
              .map(
                (item) => {
                  'value': '${item['value']}',
                  'label': '${item['label']}',
                  'description': '${item['description']}',
                },
              )
              .where((item) => item['value']!.isNotEmpty && item['label']!.isNotEmpty)
              .toList()
          : <Map<String, String>>[];
      setState(() {
        if (rawLimits is Map) _limits = Map<String, dynamic>.from(rawLimits);
        if (parsed.length == 3) {
          _audienceOptions = parsed;
          if (!parsed.any((item) => item['value'] == _audience)) {
            _audience = parsed.first['value'] ?? 'PUBLIC';
          }
        }
      });
    } catch (_) {
      // Keep the built-in defaults; the server still validates every limit.
    }
  }

  int get _maxMedia => socialInt(_limits['maxMedia'], fallback: 6);
  int get _photoMaxMb => socialInt(_limits['photoMaxMb'], fallback: 5);
  int get _videoMaxMb => socialInt(_limits['videoMaxMb'], fallback: 12);
  int get _maxTotalMediaMb => socialInt(_limits['maxTotalMediaMb'], fallback: 14);
  int get _maxTextLength => socialInt(_limits['maxTextLength'], fallback: 2000);
  int get _maxCaptionLength => socialInt(_limits['maxCaptionLength'], fallback: 200);
  int get _maxHashtags => socialInt(_limits['maxHashtags'], fallback: 10);

  int get _draftBytes => _drafts.fold<int>(0, (sum, draft) => sum + draft.sizeBytes);

  List<String> _combinedTags() {
    return socialCollectHashtags(_hashtags, [
      _text.text,
      for (final draft in _drafts) draft.caption.text,
    ]);
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  bool _addPendingHashtag() {
    final raw = _hashtag.text.trim();
    if (raw.isEmpty) return true;
    final tag = normalizeSocialHashtag(raw);
    if (tag == null) {
      _snack('Hashtags can use letters, numbers and underscores only (up to 30 characters).');
      return false;
    }
    if (!_hashtags.contains(tag)) {
      if (_hashtags.length >= _maxHashtags) {
        _snack('You can add up to $_maxHashtags hashtags per post.');
        return false;
      }
      setState(() => _hashtags.add(tag));
    }
    _hashtag.clear();
    return true;
  }

  void _removeHashtag(String tag) {
    setState(() => _hashtags.remove(tag));
  }

  Future<void> _pickMedia({required bool video}) async {
    if (_publishing) return;
    if (_drafts.length >= _maxMedia) {
      _snack('You can attach up to $_maxMedia photos or videos to a post.');
      return;
    }
    XFile? file;
    try {
      file = video
          ? await _picker.pickVideo(source: ImageSource.gallery)
          : await _picker.pickImage(
              source: ImageSource.gallery,
              maxWidth: 1600,
              maxHeight: 1600,
              imageQuality: 85,
            );
    } catch (_) {
      _snack('Could not open your photo library on this device.');
      return;
    }
    if (file == null || !mounted) return;
    try {
      final Uint8List bytes = await file.readAsBytes();
      final maxBytes = (video ? _videoMaxMb : _photoMaxMb) * 1024 * 1024;
      if (bytes.isEmpty) {
        throw _DraftException('That file is empty. Please choose another.');
      }
      if (bytes.length > maxBytes) {
        throw _DraftException(
          '${video ? 'Video' : 'Photo'} is ${formatBytes(bytes.length)}. '
          'The limit is ${video ? _videoMaxMb : _photoMaxMb} MB.',
        );
      }
      final total = _draftBytes + bytes.length;
      if (total > _maxTotalMediaMb * 1024 * 1024) {
        throw _DraftException(
          'Attachments would total ${formatBytes(total)}. '
          'The limit is $_maxTotalMediaMb MB per post.',
        );
      }
      final dataUrl = buildMediaDataUrl(
        bytes,
        fileName: file.name,
        mimeType: file.mimeType,
        video: video,
      );
      if (dataUrl == null) {
        throw _DraftException(
          video
              ? 'Unsupported video format. Choose an MP4, WebM, MOV or OGG file.'
              : 'Unsupported photo format. Choose a PNG, JPEG, WebP or GIF image.',
        );
      }
      if (!mounted) return;
      final draft = _MediaDraft(
        type: video ? 'VIDEO' : 'PHOTO',
        dataUrl: dataUrl,
        sizeBytes: bytes.length,
      );
      draft.caption.addListener(_onDraftChanged);
      setState(() => _drafts.add(draft));
    } catch (error) {
      if (!mounted) return;
      _snack(
        error is _DraftException
            ? error.message
            : 'Could not read that file. Please choose another.',
      );
    }
  }

  void _removeDraft(int index) {
    if (_publishing) return;
    final draft = _drafts[index];
    draft.caption.removeListener(_onDraftChanged);
    draft.caption.dispose();
    setState(() => _drafts.removeAt(index));
  }

  Future<void> _publish() async {
    if (_publishing) return;
    if (!_addPendingHashtag()) return;
    final text = _text.text.trim();
    if (text.isEmpty && _drafts.isEmpty) {
      _snack('Write something or add a photo or video to post.');
      return;
    }
    if (text.length > _maxTextLength) {
      _snack('Post text cannot be longer than $_maxTextLength characters.');
      return;
    }
    for (final draft in _drafts) {
      if (draft.caption.text.trim().length > _maxCaptionLength) {
        _snack('Captions cannot be longer than $_maxCaptionLength characters.');
        return;
      }
    }
    final combined = _combinedTags();
    if (combined.length > _maxHashtags) {
      _snack('You can add up to $_maxHashtags hashtags per post.');
      return;
    }
    setState(() => _publishing = true);
    try {
      final media = <Map<String, dynamic>>[
        for (final draft in _drafts)
          {
            'type': draft.type,
            'dataUrl': draft.dataUrl,
            if (draft.caption.text.trim().isNotEmpty) 'caption': draft.caption.text.trim(),
          },
      ];
      await context.read<PulseApi>().createSocialPost(
            text: text,
            media: media,
            hashtags: List<String>.from(_hashtags),
            audience: _audience,
          );
      if (!mounted) return;
      setState(() => _publishing = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Post published')));
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _publishing = false);
      _snack(pulseErrorMessage(error, fallback: 'Could not publish post. Please try again.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final combined = _combinedTags();
    final tooManyTags = combined.length > _maxHashtags;
    final selectedAudience = _audienceOptions.firstWhere(
      (item) => item['value'] == _audience,
      orElse: () => _audienceOptions.first,
    );
    return Scaffold(
      backgroundColor: _pageBackground,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        title: const Text('Create post'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _text,
                    enabled: !_publishing,
                    minLines: 4,
                    maxLines: 9,
                    maxLength: _maxTextLength,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: "What's on your mind?",
                      border: InputBorder.none,
                      counterStyle: TextStyle(color: _mutedText, fontSize: 11.5),
                    ),
                  ),
                  const Divider(height: 18, color: _cardBorder),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _publishing ? null : () => _pickMedia(video: false),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 42),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            side: const BorderSide(color: _cardBorder),
                          ),
                          icon: const Icon(Icons.add_photo_alternate_outlined, size: 19),
                          label: const Text('Photo'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _publishing ? null : () => _pickMedia(video: true),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 42),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            side: const BorderSide(color: _cardBorder),
                          ),
                          icon: const Icon(Icons.video_library_outlined, size: 19),
                          label: const Text('Video'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${_drafts.length}/$_maxMedia',
                        style: const TextStyle(
                          color: _mutedText,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  if (_drafts.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    for (var i = 0; i < _drafts.length; i++) _buildDraftTile(i),
                  ],
                  if (_drafts.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Attachments: ${formatBytes(_draftBytes)} of $_maxTotalMediaMb MB · '
                      'photos up to $_photoMaxMb MB, videos up to $_videoMaxMb MB.',
                      style: const TextStyle(color: _mutedText, fontSize: 11.5, height: 1.3),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            _sectionCard(
              title: 'Hashtags',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _hashtag,
                          enabled: !_publishing,
                          maxLength: 30,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _addPendingHashtag(),
                          decoration: InputDecoration(
                            hintText: 'Add a hashtag',
                            prefixText: '# ',
                            counterText: '',
                            isDense: true,
                            filled: true,
                            fillColor: _pageBackground,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _cardBorder),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _cardBorder),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _primary, width: 1.5),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: _publishing ? null : _addPendingHashtag,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Add'),
                      ),
                    ],
                  ),
                  if (_hashtags.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final tag in _hashtags)
                          InputChip(
                            label: Text('#$tag'),
                            onDeleted: _publishing ? null : () => _removeHashtag(tag),
                            deleteButtonTooltipMessage: 'Remove #$tag',
                            backgroundColor: const Color(0xFFF0EEFF),
                            side: const BorderSide(color: Color(0xFFD9D4FF)),
                            labelStyle: const TextStyle(
                              color: _primary,
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  if (combined.isEmpty)
                    const Text(
                      'Hashtags you type in your post or captions are detected automatically.',
                      style: TextStyle(color: _mutedText, fontSize: 12, height: 1.3),
                    )
                  else
                    Text(
                      tooManyTags
                          ? 'This post has ${combined.length} hashtags; only $_maxHashtags are allowed. Remove some.'
                          : 'Tags on this post: ${combined.map((tag) => '#$tag').join(' ')}',
                      style: TextStyle(
                        color: tooManyTags ? const Color(0xFFB42318) : _primary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _sectionCard(
              title: 'Who can see this?',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final option in _audienceOptions)
                        ChoiceChip(
                          label: Text(option['label'] ?? ''),
                          selected: _audience == option['value'],
                          onSelected: _publishing
                              ? null
                              : (_) => setState(() => _audience = option['value'] ?? 'PUBLIC'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    selectedAudience['description'] ?? '',
                    style: const TextStyle(color: _mutedText, fontSize: 12.5, height: 1.35),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _publishing ? null : _publish,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: _primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: _publishing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                    )
                  : const Icon(Icons.send_rounded),
              label: Text(
                _publishing ? 'Publishing...' : 'Publish post',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Posts you publish are visible to the audience you choose. '
              'You can attach photos and videos with their own captions.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _mutedText, fontSize: 12, height: 1.35),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard({required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: Color(0xFF1F2430)),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _buildDraftTile(int index) {
    final draft = _drafts[index];
    final isVideo = draft.type == 'VIDEO';
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _pageBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _cardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 76,
              height: 76,
              child: GalleryMediaView(item: {'type': draft.type, 'url': draft.dataUrl}),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${isVideo ? 'Video' : 'Photo'} · ${formatBytes(draft.sizeBytes)}',
                  style: const TextStyle(color: _mutedText, fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 5),
                TextField(
                  controller: draft.caption,
                  enabled: !_publishing,
                  maxLength: _maxCaptionLength,
                  maxLines: 2,
                  minLines: 1,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: isVideo ? 'Add a video caption...' : 'Add a photo caption...',
                    counterText: '',
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _cardBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _cardBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _primary, width: 1.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove attachment',
            onPressed: _publishing ? null : () => _removeDraft(index),
            icon: const Icon(Icons.close_rounded, color: _mutedText),
          ),
        ],
      ),
    );
  }
}
