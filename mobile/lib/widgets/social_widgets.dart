import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import 'person_widgets.dart';
import 'profile_widgets.dart';

const _cardBorder = Color(0xFFE6E8EF);
const _mutedText = Color(0xFF777C86);
const _primary = Color(0xFF6C63FF);
const _danger = Color(0xFFE5484D);
const _bodyText = Color(0xFF1F2430);

const _fallbackPostReportReasons = <String>[
  'Spam',
  'Harassment or bullying',
  'Hate speech',
  'Nudity or sexual content',
  'Violence or dangerous content',
  'Misinformation',
  'Scam or fraud',
  'Something else',
];

/// Reads an API integer (numbers or numeric strings) with a safe fallback.
int socialInt(dynamic value, {int fallback = 0}) {
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? fallback;
}

/// Short relative timestamp for posts and comments: `just now`, `5m`, `3h`,
/// `2d`, `Dec 12` or `Dec 12, 2025`.
String socialRelativeTime(dynamic raw, {DateTime? now}) {
  final date = raw is DateTime ? raw : (raw is String ? DateTime.tryParse(raw) : null);
  if (date == null) return '';
  final local = date.toLocal();
  final current = (now ?? DateTime.now()).toLocal();
  final diff = current.difference(local);
  if (diff.isNegative || diff.inSeconds < 45) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays < 7) return '${diff.inDays}d';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final label = '${months[local.month - 1]} ${local.day}';
  return local.year == current.year ? label : '$label, ${local.year}';
}

final RegExp _hashtagInText = RegExp(r'#([A-Za-z0-9_]+)');
final RegExp _hashtagToken = RegExp(r'^[A-Za-z0-9_]{1,30}$');

/// Extracts distinct lowercase hashtags from free text, mirroring the server:
/// tokens longer than 30 characters are ignored rather than truncated.
List<String> socialExtractHashtags(String text) {
  final tags = <String>[];
  for (final match in _hashtagInText.allMatches(text)) {
    final tag = match.group(1)!.toLowerCase();
    if (tag.length <= 30 && !tags.contains(tag)) tags.add(tag);
  }
  return tags;
}

/// Merges explicit hashtags with tags written in [texts], in the same order
/// the server uses (explicit list first, then text/caption order).
List<String> socialCollectHashtags(
  Iterable<String> explicit,
  Iterable<String> texts,
) {
  final tags = <String>[];
  void add(String raw) {
    final tag = raw.trim().replaceFirst(RegExp(r'^#+'), '').toLowerCase();
    if (tag.isNotEmpty && !tags.contains(tag)) tags.add(tag);
  }

  for (final raw in explicit) {
    add(raw);
  }
  for (final text in texts) {
    for (final match in _hashtagInText.allMatches(text)) {
      final tag = match.group(1)!.toLowerCase();
      if (tag.length <= 30) add(tag);
    }
  }
  return tags;
}

/// Returns a normalized hashtag (lowercase, no `#`) or null when invalid.
String? normalizeSocialHashtag(String raw) {
  final tag = raw.trim().replaceFirst(RegExp(r'^#+'), '').toLowerCase();
  if (tag.isEmpty || !_hashtagToken.hasMatch(tag)) return null;
  return tag;
}

/// Client-side fallback used before `/social/options` has loaded.
String socialAudienceLabel(String? audience) {
  switch ((audience ?? '').toUpperCase()) {
    case 'FOLLOWERS':
      return 'Followers';
    case 'PRIVATE':
      return 'Only me';
    default:
      return 'Everyone';
  }
}

/// Circular author avatar with an honest initial fallback and online dot.
class SocialAvatar extends StatelessWidget {
  const SocialAvatar({
    super.key,
    required this.author,
    this.radius = 21,
    this.showOnlineDot = true,
  });

  final Map<String, dynamic> author;
  final double radius;
  final bool showOnlineDot;

  @override
  Widget build(BuildContext context) {
    final displayName = (author['displayName'] as String?)?.trim() ?? '';
    final username = (author['username'] as String?)?.trim() ?? '';
    final initial = (displayName.isNotEmpty ? displayName : username).isNotEmpty
        ? (displayName.isNotEmpty ? displayName : username).substring(0, 1).toUpperCase()
        : '?';
    final fallback = Container(
      width: radius * 2,
      height: radius * 2,
      color: const Color(0xFFEDEAFD),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: const Color(0xFF594F91),
          fontWeight: FontWeight.w900,
          fontSize: radius * 0.85,
        ),
      ),
    );
    final size = radius * 2;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ClipOval(
          child: SizedBox(
            width: size,
            height: size,
            child: ProfileImage(
              url: author['avatarUrl'] as String?,
              width: size,
              height: size,
              placeholder: fallback,
            ),
          ),
        ),
        if (showOnlineDot && author['isOnline'] == true)
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: radius * 0.5,
              height: radius * 0.5,
              decoration: BoxDecoration(
                color: const Color(0xFF34C77B),
                shape: BoxShape.circle,
                border: Border.all(color: Theme.of(context).colorScheme.surface, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}

/// Photo/video grid for a post. Videos render the honest placeholder from
/// [GalleryMediaView] because in-app video playback is not built yet.
class SocialMediaGrid extends StatelessWidget {
  const SocialMediaGrid({super.key, required this.media});

  final List<dynamic> media;

  @override
  Widget build(BuildContext context) {
    final items = media
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    if (items.isEmpty) return const SizedBox.shrink();
    if (items.length == 1) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: AspectRatio(
          aspectRatio: 16 / 10,
          child: GalleryMediaView(item: items.first),
        ),
      );
    }
    final columns = items.length == 2 || items.length == 4 ? 2 : 3;
    return GridView.count(
      crossAxisCount: columns,
      crossAxisSpacing: 6,
      mainAxisSpacing: 6,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 1,
      children: [
        for (final item in items)
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: GalleryMediaView(item: item),
          ),
      ],
    );
  }
}

/// One community post card used by the feed, tag feed, post details and saved
/// lists. Likes, saves, shares and reports call the real API and surface real
/// errors; nothing is faked locally.
class SocialPostCard extends StatefulWidget {
  const SocialPostCard({
    super.key,
    required this.post,
    this.onOpen,
    this.onComment,
    this.onChanged,
    this.onAuthorTap,
    this.onTagTap,
    this.showAudience = true,
  });

  final Map<String, dynamic> post;
  final VoidCallback? onOpen;
  final VoidCallback? onComment;
  final ValueChanged<Map<String, dynamic>>? onChanged;
  final ValueChanged<String>? onAuthorTap;
  final ValueChanged<String>? onTagTap;
  final bool showAudience;

  @override
  State<SocialPostCard> createState() => _SocialPostCardState();
}

class _SocialPostCardState extends State<SocialPostCard> {
  late Map<String, dynamic> _post;
  bool _liking = false;
  bool _saving = false;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    _post = Map<String, dynamic>.from(widget.post);
  }

  @override
  void didUpdateWidget(covariant SocialPostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final incoming = widget.post;
    if (incoming['id'] != _post['id']) {
      _post = Map<String, dynamic>.from(incoming);
      return;
    }
    // Adopt fresh server values, but don't clobber an in-flight local action.
    _post = {
      ...incoming,
      if (_liking) ...{
        'likedByViewer': _post['likedByViewer'],
        'likeCount': _post['likeCount'],
      },
      if (_saving) ...{
        'savedByViewer': _post['savedByViewer'],
        'saveCount': _post['saveCount'],
      },
      if (_sharing) 'shareCount': _post['shareCount'],
    };
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _apply(Map<String, dynamic> patch) {
    setState(() => _post = {..._post, ...patch});
    widget.onChanged?.call(Map<String, dynamic>.from(_post));
  }

  Future<void> _toggleLike() async {
    if (_liking) return;
    final postId = '${_post['id']}';
    final liked = _post['likedByViewer'] == true;
    setState(() => _liking = true);
    try {
      final result = await context.read<PulseApi>().setPostLiked(postId, !liked);
      if (!mounted) return;
      setState(() => _liking = false);
      _apply({
        'likedByViewer': result['liked'] == true,
        'likeCount': socialInt(result['likeCount'], fallback: socialInt(_post['likeCount'])),
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _liking = false);
      _snack(pulseErrorMessage(error, fallback: 'Could not update the like. Please try again.'));
    }
  }

  Future<void> _toggleSave() async {
    if (_saving) return;
    final postId = '${_post['id']}';
    final saved = _post['savedByViewer'] == true;
    setState(() => _saving = true);
    try {
      final result = await context.read<PulseApi>().setPostSaved(postId, !saved);
      if (!mounted) return;
      setState(() => _saving = false);
      _apply({
        'savedByViewer': result['saved'] == true,
        'saveCount': socialInt(result['saveCount'], fallback: socialInt(_post['saveCount'])),
      });
      _snack(result['saved'] == true ? 'Saved to your posts' : 'Removed from saved posts');
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack(pulseErrorMessage(error, fallback: 'Could not update saved posts. Please try again.'));
    }
  }

  Future<void> _share() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final result = await context.read<PulseApi>().sharePost('${_post['id']}');
      final text = '${result['shareText'] ?? ''}';
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      setState(() => _sharing = false);
      _apply({
        'shareCount': socialInt(
          result['shareCount'],
          fallback: socialInt(_post['shareCount']) + 1,
        ),
      });
      _snack('Share text copied to clipboard. Paste it anywhere to share this post.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _sharing = false);
      _snack(pulseErrorMessage(error, fallback: 'Could not share this post. Please try again.'));
    }
  }

  Future<void> _openReport() async {
    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ReportPostSheet(postId: '${_post['id']}'),
    );
    if (submitted == true && mounted) {
      _snack('Report submitted. Our moderation team will review this post.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = _post;
    final authorMap = (post['author'] is Map)
        ? Map<String, dynamic>.from(post['author'] as Map)
        : <String, dynamic>{};
    final username = '${authorMap['username'] ?? ''}';
    final displayName = (authorMap['displayName'] as String?)?.trim().isNotEmpty == true
        ? (authorMap['displayName'] as String).trim()
        : username;
    final verified = authorMap['isVerified'] == true;
    final tier = authorMap['rankTier'] as String?;
    final rank = authorMap['rank'] is num ? (authorMap['rank'] as num).toInt() : null;
    final text = (post['text'] as String? ?? '').trim();
    final media = (post['media'] as List? ?? const []).whereType<Map>().toList();
    final hashtags = (post['hashtags'] as List? ?? const []).whereType<String>().toList();
    final audience = '${post['audience'] ?? 'PUBLIC'}';
    final audienceText = (post['audienceLabel'] as String?) ?? socialAudienceLabel(audience);
    final isOwn = post['isOwnPost'] == true;
    final liked = post['likedByViewer'] == true;
    final saved = post['savedByViewer'] == true;
    final likeCount = socialInt(post['likeCount']);
    final commentCount = socialInt(post['commentCount']);
    final shareCount = socialInt(post['shareCount']);
    final saveCount = socialInt(post['saveCount']);
    final captionLines = media
        .map((item) => (
              type: '${item['type'] ?? 'PHOTO'}',
              caption: (item['caption'] as String?)?.trim() ?? '',
            ))
        .where((item) => item.caption.isNotEmpty)
        .toList();

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: _cardBorder),
      ),
      child: InkWell(
        onTap: widget.onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: username.isEmpty ? null : () => widget.onAuthorTap?.call(username),
                    child: SocialAvatar(author: authorMap, radius: 21),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: username.isEmpty ? null : () => widget.onAuthorTap?.call(username),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14.5,
                                    color: _bodyText,
                                  ),
                                ),
                              ),
                              if (verified) ...[
                                const SizedBox(width: 3),
                                const Icon(Icons.verified_rounded, size: 15, color: Color(0xFF3A78B8)),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '@$username',
                                style: const TextStyle(color: _mutedText, fontSize: 12.5),
                              ),
                              Text(
                                '· ${socialRelativeTime(post['createdAt'])}',
                                style: const TextStyle(color: _mutedText, fontSize: 12.5),
                              ),
                              if (widget.showAudience && audience != 'PUBLIC')
                                _AudiencePill(
                                  label: audienceText,
                                  icon: audience == 'PRIVATE'
                                      ? Icons.lock_outline_rounded
                                      : Icons.group_outlined,
                                ),
                              if (tier != null) RankBadge(tier: tier, rank: rank, compact: true),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Post options',
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.more_horiz_rounded, color: _mutedText),
                    onSelected: (value) {
                      if (value == 'report') _openReport();
                      if (value == 'share') _share();
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'share', child: Text('Share post')),
                      if (!isOwn) const PopupMenuItem(value: 'report', child: Text('Report post')),
                    ],
                  ),
                ],
              ),
              if (text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 10, 6, 0),
                  child: Text(
                    text,
                    style: const TextStyle(fontSize: 14.5, height: 1.38, color: _bodyText),
                  ),
                ),
              if (media.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 10, 6, 0),
                  child: SocialMediaGrid(media: media),
                ),
              if (captionLines.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 8, 6, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final line in captionLines)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                line.type == 'VIDEO'
                                    ? Icons.videocam_outlined
                                    : Icons.photo_outlined,
                                size: 14,
                                color: _mutedText,
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  line.caption,
                                  style: const TextStyle(
                                    color: Color(0xFF4A4F5A),
                                    fontSize: 12.5,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              if (hashtags.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 10, 6, 0),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tag in hashtags)
                        _HashtagPill(
                          tag: tag,
                          onTap: widget.onTagTap == null ? null : () => widget.onTagTap!(tag),
                        ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 4),
                child: Row(
                  children: [
                    _PostAction(
                      icon: liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                      color: liked ? _danger : _mutedText,
                      label: '$likeCount',
                      tooltip: liked ? 'Unlike' : 'Like',
                      busy: _liking,
                      onTap: _toggleLike,
                    ),
                    _PostAction(
                      icon: Icons.mode_comment_outlined,
                      color: _mutedText,
                      label: '$commentCount',
                      tooltip: 'Comments',
                      onTap: widget.onComment ?? widget.onOpen,
                    ),
                    _PostAction(
                      icon: Icons.ios_share_rounded,
                      color: _mutedText,
                      label: '$shareCount',
                      tooltip: 'Share post',
                      busy: _sharing,
                      onTap: _share,
                    ),
                    const Spacer(),
                    _PostAction(
                      icon: saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                      color: saved ? _primary : _mutedText,
                      label: saveCount > 0 ? '$saveCount' : '',
                      tooltip: saved ? 'Remove from saved posts' : 'Save post',
                      busy: _saving,
                      onTap: _toggleSave,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PostAction extends StatelessWidget {
  const _PostAction({
    required this.icon,
    required this.color,
    required this.label,
    required this.tooltip,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String tooltip;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: busy ? null : onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: color),
              if (label.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HashtagPill extends StatelessWidget {
  const _HashtagPill({required this.tag, this.onTap});

  final String tag;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF0EEFF),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Text(
            '#$tag',
            style: const TextStyle(
              color: _primary,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

class _AudiencePill extends StatelessWidget {
  const _AudiencePill({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F1F5),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: const Color(0xFF5F6570)),
          const SizedBox(width: 3),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF5F6570),
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet that reports a post with a reason and optional details. It
/// keeps the sheet open and shows the real API error when submission fails.
class ReportPostSheet extends StatefulWidget {
  const ReportPostSheet({super.key, required this.postId});

  final String postId;

  @override
  State<ReportPostSheet> createState() => _ReportPostSheetState();
}

class _ReportPostSheetState extends State<ReportPostSheet> {
  final TextEditingController _details = TextEditingController();
  List<String> _reasons = _fallbackPostReportReasons;
  String? _selected;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    try {
      final options = await context.read<PulseApi>().getSocialOptions();
      final raw = options['reportReasons'];
      final reasons = raw is List
          ? raw.whereType<String>().where((item) => item.trim().isNotEmpty).toList()
          : <String>[];
      if (!mounted || reasons.isEmpty) return;
      setState(() {
        _reasons = reasons;
        if (_selected != null && !reasons.contains(_selected)) _selected = null;
      });
    } catch (_) {
      // The built-in reason list matches the server; errors surface on submit.
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final reason = _selected;
    if (reason == null) {
      setState(() => _error = 'Choose a reason for the report.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await context.read<PulseApi>().reportPost(
            widget.postId,
            reason: reason,
            details: _details.text,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = pulseErrorMessage(error, fallback: 'Could not submit the report. Please try again.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Report post',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            const Text(
              'Tell us what is wrong with this post. Reports are confidential.',
              style: TextStyle(color: _mutedText, fontSize: 13),
            ),
            const SizedBox(height: 12),
            for (final reason in _reasons)
              RadioListTile<String>(
                value: reason,
                groupValue: _selected,
                onChanged: _submitting ? null : (value) => setState(() => _selected = value),
                title: Text(reason, style: const TextStyle(fontSize: 14)),
                dense: true,
                contentPadding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
              ),
            const SizedBox(height: 8),
            TextField(
              controller: _details,
              enabled: !_submitting,
              maxLength: 500,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'More details (optional)',
                alignLabelWithHint: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFECEC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFF3B5B5)),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Color(0xFF9B1C1C), fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _submitting ? null : _submit,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                backgroundColor: _danger,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                    )
                  : const Icon(Icons.flag_outlined),
              label: Text(_submitting ? 'Submitting...' : 'Submit report'),
            ),
          ],
        ),
      ),
    );
  }
}
