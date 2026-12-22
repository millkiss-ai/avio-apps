import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/profile_widgets.dart';

const _pageBackground = Color(0xFFF6F7FB);
const _cardBorder = Color(0xFFE6E8EF);
const _mutedText = Color(0xFF777C86);
const _primary = Color(0xFF6C63FF);

const _fallbackVisibilityOptions = <Map<String, String>>[
  {
    'value': 'PUBLIC',
    'label': 'Everyone',
    'description': 'Anyone who views your profile can see your gallery.',
  },
  {
    'value': 'FOLLOWERS',
    'label': 'My followers',
    'description': 'Only people who follow you can see your gallery.',
  },
  {
    'value': 'PRIVATE',
    'label': 'Only me',
    'description': 'Your gallery is hidden from everyone else.',
  },
];

class _GalleryException implements Exception {
  _GalleryException(this.message);

  final String message;
}

int _intValue(dynamic value, {int fallback = 0}) {
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? fallback;
}

/// Page 16 — Profile Gallery.
///
/// Upload photos and videos, delete or arrange items, pick the profile and
/// cover pictures from the gallery and control who can see it.
class ProfileGalleryScreen extends StatefulWidget {
  const ProfileGalleryScreen({super.key});

  @override
  State<ProfileGalleryScreen> createState() => _ProfileGalleryScreenState();
}

class _ProfileGalleryScreenState extends State<ProfileGalleryScreen> {
  final ImagePicker _picker = ImagePicker();

  bool _loading = true;
  Object? _error;
  Map<String, dynamic>? _options;
  List<Map<String, dynamic>> _items = [];
  String _visibility = 'PUBLIC';
  String? _avatarUrl;
  String? _coverUrl;
  Map<String, dynamic> _limits = {};
  String? _uploading; // 'PHOTO' | 'VIDEO' while an upload is in flight
  bool _privacySaving = false;
  bool _savingOrder = false;
  bool _arranging = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  int get _maxItems => _intValue(_limits['maxItems'], fallback: 12);
  int get _photoMaxMb => _intValue(_limits['photoMaxMb'], fallback: 5);
  int get _videoMaxMb => _intValue(_limits['videoMaxMb'], fallback: 12);
  bool get _isFull => _maxItems > 0 && _items.length >= _maxItems;
  bool get _busy => _uploading != null;

  List<Map<String, String>> get _visibilityOptions {
    final raw = _options?['galleryVisibilities'];
    if (raw is List) {
      final parsed = raw
          .whereType<Map>()
          .map(
            (option) => {
              'value': '${option['value']}',
              'label': '${option['label']}',
              'description': '${option['description']}',
            },
          )
          .toList();
      if (parsed.isNotEmpty) return parsed;
    }
    return _fallbackVisibilityOptions;
  }

  void _applyGallery(Map<String, dynamic> data) {
    _items = (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final visibility = data['visibility'];
    if (visibility is String && visibility.isNotEmpty) _visibility = visibility;
    _avatarUrl = data['avatarUrl'] as String?;
    _coverUrl = data['coverUrl'] as String?;
    final limits = data['limits'];
    if (limits is Map) _limits = Map<String, dynamic>.from(limits);
    if (_items.length < 2) _arranging = false;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = context.read<PulseApi>();
    try {
      final gallery = await api.getGallery();
      Map<String, dynamic>? options;
      try {
        options = await api.getProfileOptions();
      } catch (_) {
        // Privacy options fall back to the built-in descriptions.
      }
      if (!mounted) return;
      setState(() {
        _options = options;
        _applyGallery(gallery);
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

  Future<void> _refresh() async {
    try {
      final gallery = await context.read<PulseApi>().getGallery();
      if (!mounted) return;
      setState(() => _applyGallery(gallery));
    } catch (error) {
      if (!mounted) return;
      _snack(pulseErrorMessage(error));
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ---------------------------------------------------------------------------
  // Uploads
  // ---------------------------------------------------------------------------

  Future<void> _pickAndUpload({required bool video}) async {
    if (_uploading != null) return;
    if (_isFull) {
      _snack('Gallery is full. Delete a photo or video to add another.');
      return;
    }
    final api = context.read<PulseApi>();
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
    if (file == null) return;
    if (!mounted) return;
    setState(() => _uploading = video ? 'VIDEO' : 'PHOTO');
    try {
      final Uint8List bytes = await file.readAsBytes();
      final maxBytes = (video ? _videoMaxMb : _photoMaxMb) * 1024 * 1024;
      if (bytes.length > maxBytes) {
        throw _GalleryException(
          '${video ? 'Video' : 'Photo'} is ${formatBytes(bytes.length)}. '
          'The limit is ${video ? _videoMaxMb : _photoMaxMb} MB.',
        );
      }
      final dataUrl = buildMediaDataUrl(
        bytes,
        fileName: file.name,
        mimeType: file.mimeType,
        video: video,
      );
      if (dataUrl == null) {
        throw _GalleryException(
          video
              ? 'Unsupported video format. Choose an MP4, WebM, MOV or OGG file.'
              : 'Unsupported photo format. Choose a PNG, JPEG, WebP or GIF image.',
        );
      }
      final result = await api.addGalleryItem(
        type: video ? 'VIDEO' : 'PHOTO',
        dataUrl: dataUrl,
      );
      if (!mounted) return;
      setState(() {
        _applyGallery(result);
        _uploading = null;
      });
      _snack(video ? 'Video added to your gallery' : 'Photo added to your gallery');
    } catch (error) {
      if (!mounted) return;
      setState(() => _uploading = null);
      _snack(
        error is _GalleryException
            ? error.message
            : pulseErrorMessage(error, fallback: 'Upload failed. Please try again.'),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Item actions
  // ---------------------------------------------------------------------------

  Future<void> _runItemAction(
    Future<Map<String, dynamic>> Function() action,
    String successMessage,
  ) async {
    try {
      final data = await action();
      if (!mounted) return;
      setState(() => _applyGallery(data));
      _snack(successMessage);
    } catch (error) {
      _snack(pulseErrorMessage(error));
    }
  }

  void _setProfilePicture(Map<String, dynamic> item) {
    final id = '${item['id']}';
    _runItemAction(
      () => context.read<PulseApi>().setGalleryAvatar(id),
      'Profile picture updated',
    );
  }

  void _setCoverPicture(Map<String, dynamic> item) {
    final id = '${item['id']}';
    _runItemAction(
      () => context.read<PulseApi>().setGalleryCover(id),
      'Cover picture updated',
    );
  }

  Future<void> _deleteItem(Map<String, dynamic> item) async {
    final isVideo = item['type'] == 'VIDEO';
    final id = '${item['id']}';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isVideo ? 'Delete video?' : 'Delete photo?'),
        content: Text(
          isVideo
              ? 'This video will be removed from your gallery.'
              : 'This photo will be removed from your gallery.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD14343)),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runItemAction(
      () => context.read<PulseApi>().deleteGalleryItem(id),
      isVideo ? 'Video deleted' : 'Photo deleted',
    );
  }

  // ---------------------------------------------------------------------------
  // Arrangement
  // ---------------------------------------------------------------------------

  Future<void> _moveItem(int from, int to) async {
    // onReorderItem already adjusts `to` for the removed item.
    if (_savingOrder) return;
    if (from < 0 || from >= _items.length || to < 0 || to >= _items.length || from == to) {
      return;
    }
    final api = context.read<PulseApi>();
    final previous = List<Map<String, dynamic>>.from(_items);
    final updated = List<Map<String, dynamic>>.from(_items);
    final moved = updated.removeAt(from);
    updated.insert(to, moved);
    setState(() {
      _items = updated;
      _savingOrder = true;
    });
    try {
      final data = await api.reorderGallery(
        updated.map((item) => '${item['id']}').toList(),
      );
      if (!mounted) return;
      setState(() {
        _applyGallery(data);
        _savingOrder = false;
      });
      _snack('Gallery order updated');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _items = previous;
        _savingOrder = false;
      });
      _snack(pulseErrorMessage(error, fallback: 'Could not save the new order.'));
    }
  }

  // ---------------------------------------------------------------------------
  // Privacy
  // ---------------------------------------------------------------------------

  Future<void> _changePrivacy(String value) async {
    if (value == _visibility || _privacySaving) return;
    final api = context.read<PulseApi>();
    final previous = _visibility;
    final label = _visibilityOptions
        .firstWhere(
          (option) => option['value'] == value,
          orElse: () => {'label': value},
        )['label'];
    setState(() {
      _visibility = value;
      _privacySaving = true;
    });
    try {
      final data = await api.setGalleryPrivacy(value);
      if (!mounted) return;
      setState(() {
        _applyGallery(data);
        _privacySaving = false;
      });
      _snack('Gallery privacy set to: $label');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _visibility = previous;
        _privacySaving = false;
      });
      _snack(pulseErrorMessage(error, fallback: 'Could not update gallery privacy.'));
    }
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _pageBackground,
      appBar: AppBar(
        title: const Text('Profile gallery'),
        backgroundColor: _pageBackground,
        surfaceTintColor: Colors.transparent,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _items.isEmpty && _avatarUrl == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 46, color: Color(0xFF9A90CF)),
              const SizedBox(height: 12),
              const Text(
                'Could not load your gallery',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
              ),
              const SizedBox(height: 6),
              Text(
                pulseErrorMessage(_error ?? Object()),
                textAlign: TextAlign.center,
                style: const TextStyle(color: _mutedText),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _buildSummary(),
          const SizedBox(height: 12),
          _buildUploadButtons(),
          const SizedBox(height: 8),
          Text(
            'Photos up to $_photoMaxMb MB · Videos up to $_videoMaxMb MB. '
            'The first photo you add becomes your profile picture until you choose another.',
            style: const TextStyle(color: _mutedText, fontSize: 12, height: 1.35),
          ),
          const SizedBox(height: 16),
          if (_items.isEmpty)
            _buildEmpty()
          else if (_arranging)
            _buildArrangeList()
          else
            _buildGrid(),
          const SizedBox(height: 24),
          _buildPrivacyCard(),
        ],
      ),
    );
  }

  Widget _buildSummary() {
    return Row(
      children: [
        Expanded(
          child: Text(
            '${_items.length} of $_maxItems photos & videos',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
          ),
        ),
        if (_items.length > 1)
          TextButton.icon(
            onPressed: _savingOrder
                ? null
                : () => setState(() => _arranging = !_arranging),
            icon: Icon(_arranging ? Icons.check_rounded : Icons.swap_vert_rounded),
            label: Text(_arranging ? 'Done' : 'Arrange'),
          ),
      ],
    );
  }

  Widget _buildUploadButtons() {
    final disabled = _busy || _isFull;
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: disabled ? null : () => _pickAndUpload(video: false),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: _uploading == 'PHOTO'
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.add_photo_alternate_outlined),
            label: Text(_uploading == 'PHOTO' ? 'Uploading…' : 'Add photo'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: disabled ? null : () => _pickAndUpload(video: true),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: _uploading == 'VIDEO'
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.video_library_outlined),
            label: Text(_uploading == 'VIDEO' ? 'Uploading…' : 'Add video'),
          ),
        ),
      ],
    );
  }

  Widget _buildEmpty() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardBorder),
      ),
      child: const Column(
        children: [
          Icon(Icons.photo_library_outlined, size: 44, color: Color(0xFFB4ACEB)),
          SizedBox(height: 10),
          Text(
            'Your gallery is empty',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
          SizedBox(height: 6),
          Text(
            'Tap Add photo or Add video above to upload from this device.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _mutedText, fontSize: 13, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid() {
    final columns = _items.length == 1 ? 2 : 3;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _items.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.78,
      ),
      itemBuilder: (context, index) => _buildTile(_items[index]),
    );
  }

  Widget _buildTile(Map<String, dynamic> item) {
    final isVideo = item['type'] == 'VIDEO';
    final url = item['url'] as String?;
    final isAvatar = !isVideo && url != null && url == _avatarUrl;
    final isCover = !isVideo && url != null && url == _coverUrl;

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        fit: StackFit.expand,
        children: [
          GalleryMediaView(item: item),
          if (isAvatar || isCover)
            Positioned(
              top: 6,
              left: 6,
              child: ProfileBadge(
                label: isAvatar ? 'Profile' : 'Cover',
                icon: isAvatar ? Icons.account_circle_rounded : Icons.panorama_rounded,
              ),
            ),
          Positioned(
            top: 2,
            right: 2,
            child: PopupMenuButton<String>(
              tooltip: isVideo ? 'Video options' : 'Photo options',
              padding: EdgeInsets.zero,
              icon: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: Color(0x99000000),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.more_horiz_rounded, color: Colors.white, size: 18),
              ),
              onSelected: (action) {
                if (action == 'avatar') _setProfilePicture(item);
                if (action == 'cover') _setCoverPicture(item);
                if (action == 'delete') _deleteItem(item);
              },
              itemBuilder: (menuContext) => [
                if (!isVideo && url != _avatarUrl)
                  const PopupMenuItem<String>(
                    value: 'avatar',
                    child: Row(
                      children: [
                        Icon(Icons.account_circle_outlined, size: 18),
                        SizedBox(width: 8),
                        Text('Set as profile picture'),
                      ],
                    ),
                  ),
                if (!isVideo && url != _coverUrl)
                  const PopupMenuItem<String>(
                    value: 'cover',
                    child: Row(
                      children: [
                        Icon(Icons.panorama_outlined, size: 18),
                        SizedBox(width: 8),
                        Text('Set as cover picture'),
                      ],
                    ),
                  ),
                const PopupMenuItem<String>(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFD14343)),
                      SizedBox(width: 8),
                      Text('Delete', style: TextStyle(color: Color(0xFFD14343))),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildArrangeList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Drag the handles or use the arrows to reorder your gallery. Changes save automatically.',
          style: TextStyle(color: _mutedText, fontSize: 12.5, height: 1.35),
        ),
        const SizedBox(height: 10),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: _items.length,
          onReorderItem: _moveItem,
          proxyDecorator: (child, index, animation) => Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(14),
            color: Colors.transparent,
            child: child,
          ),
          itemBuilder: (context, index) {
            final item = _items[index];
            final isVideo = item['type'] == 'VIDEO';
            final isAvatar = !isVideo && item['url'] == _avatarUrl;
            final isCover = !isVideo && item['url'] == _coverUrl;
            final tag = isAvatar ? 'Profile picture' : (isCover ? 'Cover picture' : '');
            return Padding(
              key: ValueKey('gallery-arrange-${item['id']}'),
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _cardBorder),
                ),
                child: Row(
                  children: [
                    ReorderableDragStartListener(
                      index: index,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 16),
                        child: Icon(Icons.drag_handle_rounded, color: Color(0xFF9AA0AA)),
                      ),
                    ),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 46,
                        height: 58,
                        child: GalleryMediaView(item: item),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${index + 1}. ${isVideo ? 'Video' : 'Photo'}',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                          ),
                          if (tag.isNotEmpty)
                            Text(
                              tag,
                              style: const TextStyle(color: _primary, fontSize: 11.5, fontWeight: FontWeight.w700),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Move up',
                      onPressed: index == 0 || _savingOrder
                          ? null
                          : () => _moveItem(index, index - 1),
                      icon: const Icon(Icons.arrow_upward_rounded),
                    ),
                    IconButton(
                      tooltip: 'Move down',
                      onPressed: index == _items.length - 1 || _savingOrder
                          ? null
                          : () => _moveItem(index, index + 1),
                      icon: const Icon(Icons.arrow_downward_rounded),
                    ),
                    const SizedBox(width: 2),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildPrivacyCard() {
    final options = _visibilityOptions;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.lock_outline_rounded, size: 19, color: _primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Who can see your gallery?',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
              ),
              if (_privacySaving)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'This setting only controls your gallery photos and videos.',
            style: TextStyle(color: _mutedText, fontSize: 12.5),
          ),
          const SizedBox(height: 4),
          RadioGroup<String>(
            groupValue: _visibility,
            onChanged: (value) {
              if (value != null) _changePrivacy(value);
            },
            child: Column(
              children: [
                for (final option in options)
                  RadioListTile<String>(
                    value: option['value']!,
                    enabled: !_privacySaving,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      option['label']!,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      option['description']!,
                      style: const TextStyle(fontSize: 12.5, height: 1.3),
                    ),
                    secondary: option['value'] == 'PUBLIC'
                        ? const Icon(Icons.public_rounded, color: _mutedText)
                        : option['value'] == 'FOLLOWERS'
                            ? const Icon(Icons.group_outlined, color: _mutedText)
                            : const Icon(Icons.lock_outline_rounded, color: _mutedText),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
