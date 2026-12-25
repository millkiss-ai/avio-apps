import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/social_widgets.dart';
import 'user_profile_screen.dart';

const _pageBackground = Color(0xFFF6F7FB);
const _cardBorder = Color(0xFFE6E8EF);
const _mutedText = Color(0xFF777C86);
const _primary = Color(0xFF6C63FF);
const _danger = Color(0xFFE5484D);
const _bodyText = Color(0xFF1F2430);

/// Page 33 — Comments.
///
/// Shows comment threads for a post, lets the viewer write comments, reply to
/// comments, like comments and delete their own comments. Deleted comments
/// remain as readable tombstone placeholders so replies stay in context.
class CommentsScreen extends StatefulWidget {
  const CommentsScreen({
    super.key,
    required this.postId,
    this.focusComposer = false,
    this.onChanged,
  });

  final String postId;
  final bool focusComposer;
  final ValueChanged<int>? onChanged;

  @override
  State<CommentsScreen> createState() => _CommentsScreenState();
}

class _CommentsScreenState extends State<CommentsScreen> {
  static const _pageSize = 20;

  final TextEditingController _input = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  final ScrollController _scroll = ScrollController();
  final List<Map<String, dynamic>> _items = [];

  Map<String, dynamic>? _replyTarget;
  String _replyUsername = '';
  int _commentCount = 0;
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool _sending = false;
  String? _error;
  String? _actionError;
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    });
    _load();
    if (widget.focusComposer) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _inputFocus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _reportCount(int count) {
    widget.onChanged?.call(count);
  }

  Future<void> _load() async {
    final seq = ++_requestSeq;
    setState(() {
      _loading = true;
      _error = null;
      _actionError = null;
    });
    try {
      final data = await context.read<PulseApi>().getComments(
            widget.postId,
            take: _pageSize,
            skip: 0,
          );
      if (!mounted || seq != _requestSeq) return;
      final items = (data['items'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      final count = socialInt(data['commentCount']);
      setState(() {
        _items
          ..clear()
          ..addAll(items);
        _total = socialInt(data['total'], fallback: items.length);
        _hasMore = data['hasMore'] == true;
        _commentCount = count;
        _loading = false;
      });
      _reportCount(count);
    } catch (error) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _error = pulseErrorMessage(error, fallback: 'Could not load comments. Please try again.');
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    final seq = _requestSeq;
    setState(() => _loadingMore = true);
    try {
      final data = await context.read<PulseApi>().getComments(
            widget.postId,
            take: _pageSize,
            skip: _items.length,
          );
      if (!mounted || seq != _requestSeq) return;
      final known = _items.map((item) => '${item['id']}').toSet();
      final more = (data['items'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .where((item) => known.add('${item['id']}'))
          .toList();
      setState(() {
        _items.addAll(more);
        _total = socialInt(data['total'], fallback: _items.length);
        _hasMore = data['hasMore'] == true && more.isNotEmpty;
        _commentCount = socialInt(data['commentCount'], fallback: _commentCount);
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || seq != _requestSeq) return;
      setState(() => _loadingMore = false);
      _snack(pulseErrorMessage(error, fallback: 'Could not load more comments. Please try again.'));
    }
  }

  void _startReply(Map<String, dynamic> comment) {
    final author = comment['author'] is Map
        ? Map<String, dynamic>.from(comment['author'] as Map)
        : <String, dynamic>{};
    setState(() {
      _replyTarget = comment;
      _replyUsername = '${author['username'] ?? ''}';
      _actionError = null;
    });
    _inputFocus.requestFocus();
  }

  void _cancelReply() {
    setState(() {
      _replyTarget = null;
      _replyUsername = '';
      _actionError = null;
    });
  }

  Future<void> _send() async {
    if (_sending) return;
    final text = _input.text.trim();
    if (text.isEmpty) {
      setState(() => _actionError = 'Write a comment first.');
      return;
    }
    if (text.length > 1000) {
      setState(() => _actionError = 'Comments cannot be longer than 1000 characters.');
      return;
    }
    final target = _replyTarget;
    setState(() {
      _sending = true;
      _actionError = null;
    });
    try {
      final result = await context.read<PulseApi>().addComment(
            widget.postId,
            text,
            parentId: target == null ? null : '${target['id']}',
          );
      if (!mounted) return;
      final created = result['comment'] is Map
          ? Map<String, dynamic>.from(result['comment'] as Map)
          : <String, dynamic>{};
      final count = socialInt(result['commentCount'], fallback: _commentCount + 1);
      // A comment can be posted while the initial page load is still in
      // flight. Invalidate that stale response and show the new comment now.
      _requestSeq += 1;
      setState(() {
        _sending = false;
        _loading = false;
        _loadingMore = false;
        _error = null;
        _commentCount = count;
        _input.clear();
        _replyTarget = null;
        _replyUsername = '';
        if (target == null) {
          _items.add(created);
          _total = _total + 1;
        } else {
          _attachReply(target['id'], created);
        }
      });
      _reportCount(count);
      if (target != null) _snack('Reply posted');
    } on DioException catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _actionError = pulseErrorMessage(error, fallback: 'Could not post your comment. Please try again.');
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _actionError = pulseErrorMessage(error, fallback: 'Could not post your comment. Please try again.');
      });
    }
  }

  void _attachReply(dynamic parentId, Map<String, dynamic> reply) {
    for (final item in _items) {
      if ('${item['id']}' == '$parentId') {
        final replies = (item['replies'] as List? ?? const [])
            .whereType<Map>()
            .map((entry) => Map<String, dynamic>.from(entry))
            .toList()
          ..add(reply);
        item['replies'] = replies;
        return;
      }
      final nested = item['replies'];
      if (nested is List) {
        for (final entry in nested.whereType<Map>()) {
          if ('${entry['id']}' == '$parentId') {
            final target = Map<String, dynamic>.from(entry);
            final replies = (target['replies'] as List? ?? const [])
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
              ..add(reply);
            target['replies'] = replies;
            item['replies'] = [
              for (final raw in nested)
                if ('${(raw as Map)['id']}' == '$parentId') target else raw,
            ];
            return;
          }
        }
      }
    }
  }

  Map<String, dynamic>? _findComment(dynamic commentId) {
    for (final item in _items) {
      if ('${item['id']}' == '$commentId') return item;
      final replies = item['replies'];
      if (replies is List) {
        for (final entry in replies.whereType<Map>()) {
          if ('${entry['id']}' == '$commentId') return Map<String, dynamic>.from(entry);
        }
      }
    }
    return null;
  }

  /// Replaces a comment (top-level or nested reply) with an updated copy.
  void _replaceComment(dynamic commentId, Map<String, dynamic> updated) {
    for (final item in _items) {
      if ('${item['id']}' == '$commentId') {
        item
          ..clear()
          ..addAll(updated);
        return;
      }
      final replies = item['replies'];
      if (replies is List) {
        final next = <dynamic>[];
        for (final raw in replies) {
          if (raw is Map && '${raw['id']}' == '$commentId') {
            next.add(updated);
          } else {
            next.add(raw);
          }
        }
        item['replies'] = next;
      }
    }
  }

  Future<void> _toggleLike(Map<String, dynamic> comment) async {
    final commentId = '${comment['id']}';
    final liked = comment['likedByViewer'] == true;
    try {
      final result = await context.read<PulseApi>().setCommentLiked(commentId, !liked);
      if (!mounted) return;
      final current = _findComment(commentId);
      if (current == null) return;
      _replaceComment(commentId, {
        ...current,
        'likedByViewer': result['liked'] == true,
        'likeCount': socialInt(result['likeCount'], fallback: socialInt(current['likeCount'])),
      });
      setState(() {});
    } catch (error) {
      if (!mounted) return;
      _snack(pulseErrorMessage(error, fallback: 'Could not update the comment like. Please try again.'));
    }
  }

  Future<void> _confirmDelete(Map<String, dynamic> comment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete comment?'),
        content: const Text(
          'Your comment will be removed from this thread. Replies to it stay visible.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final commentId = '${comment['id']}';
    try {
      final result = await context.read<PulseApi>().deleteComment(commentId);
      if (!mounted) return;
      final current = _findComment(commentId);
      final count = socialInt(result['commentCount'], fallback: _commentCount);
      setState(() {
        _commentCount = count;
        if (current != null) {
          _replaceComment(commentId, {
            ...current,
            'text': '',
            'isDeleted': true,
            'isOwn': false,
            'canDelete': false,
            'likedByViewer': false,
            'likeCount': 0,
          });
        }
        if (_replyTarget != null && '${_replyTarget!['id']}' == commentId) {
          _replyTarget = null;
          _replyUsername = '';
        }
      });
      _reportCount(count);
      _snack('Comment deleted');
    } catch (error) {
      if (!mounted) return;
      _snack(pulseErrorMessage(error, fallback: 'Could not delete the comment. Please try again.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _pageBackground,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        title: const Text('Comments'),
      ),
      body: Column(
        children: [
          Expanded(child: _buildList()),
          _buildComposer(),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 90, 24, 24),
        children: [
          const Icon(Icons.error_outline_rounded, size: 46, color: _mutedText),
          const SizedBox(height: 10),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF4A4F5A), fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          Center(
            child: FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ),
        ],
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Text(
            _commentCount > 0
                ? '$_commentCount ${_commentCount == 1 ? 'comment' : 'comments'}'
                : 'No comments yet',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: _bodyText),
          ),
          const SizedBox(height: 4),
          const Text(
            'Join the conversation. Be respectful to other people.',
            style: TextStyle(color: _mutedText, fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          if (_items.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _cardBorder),
              ),
              child: const Column(
                children: [
                  Icon(Icons.forum_outlined, size: 40, color: _mutedText),
                  SizedBox(height: 10),
                  Text(
                    'No comments yet. Be the first to comment on this post.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF4A4F5A), fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            )
          else ...[
            for (final item in _items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _buildThread(item),
              ),
            if (_loadingMore)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5)),
                ),
              )
            else if (_hasMore)
              Center(
                child: OutlinedButton.icon(
                  onPressed: _loadMore,
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    side: const BorderSide(color: _cardBorder),
                  ),
                  icon: const Icon(Icons.expand_more_rounded, size: 18),
                  label: const Text('Load more comments'),
                ),
              )
            else if (_total > _pageSize)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Center(
                  child: Text(
                    'End of comments · $_total ${_total == 1 ? 'thread' : 'threads'}',
                    style: const TextStyle(color: _mutedText, fontSize: 12),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildThread(Map<String, dynamic> comment) {
    final replies = (comment['replies'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CommentTile(
            comment: comment,
            onLike: () => _toggleLike(comment),
            onReply: comment['isDeleted'] == true ? null : () => _startReply(comment),
            onDelete: comment['canDelete'] == true ? () => _confirmDelete(comment) : null,
          ),
          if (replies.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    width: 2,
                    height: 8,
                    color: _cardBorder,
                  ),
                  for (final reply in replies)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _CommentTile(
                        comment: reply,
                        isReply: true,
                        onLike: () => _toggleLike(reply),
                        onReply: reply['isDeleted'] == true
                            ? null
                            : () => _startReply(reply),
                        onDelete: reply['canDelete'] == true
                            ? () => _confirmDelete(reply)
                            : null,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildComposer() {
    final target = _replyTarget;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _cardBorder)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (target != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 7),
                  padding: const EdgeInsets.fromLTRB(10, 5, 4, 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0EEFF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.reply_rounded, size: 16, color: _primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Replying to @$_replyUsername',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _primary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cancel reply',
                        visualDensity: VisualDensity.compact,
                        onPressed: _sending ? null : _cancelReply,
                        icon: const Icon(Icons.close_rounded, size: 18, color: _primary),
                      ),
                    ],
                  ),
                ),
              if (_actionError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Text(
                    _actionError!,
                    style: const TextStyle(color: Color(0xFFB42318), fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      focusNode: _inputFocus,
                      enabled: !_sending,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 1000,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.newline,
                      decoration: InputDecoration(
                        hintText: target == null ? 'Write a comment...' : 'Write a reply...',
                        counterText: '',
                        isDense: true,
                        filled: true,
                        fillColor: _pageBackground,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: const BorderSide(color: _cardBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: const BorderSide(color: _cardBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: const BorderSide(color: _primary, width: 1.5),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: target == null ? 'Post comment' : 'Post reply',
                    onPressed: _sending ? null : _send,
                    style: IconButton.styleFrom(
                      backgroundColor: _primary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(44, 44),
                    ),
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                          )
                        : Icon(target == null ? Icons.send_rounded : Icons.reply_rounded, size: 20),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({
    required this.comment,
    required this.onLike,
    required this.onReply,
    required this.onDelete,
    this.isReply = false,
  });

  final Map<String, dynamic> comment;
  final VoidCallback onLike;
  final VoidCallback? onReply;
  final VoidCallback? onDelete;
  final bool isReply;

  @override
  Widget build(BuildContext context) {
    final author = comment['author'] is Map
        ? Map<String, dynamic>.from(comment['author'] as Map)
        : <String, dynamic>{};
    final username = '${author['username'] ?? ''}';
    final displayName = (author['displayName'] as String?)?.trim().isNotEmpty == true
        ? (author['displayName'] as String).trim()
        : username;
    final deleted = comment['isDeleted'] == true;
    final liked = comment['likedByViewer'] == true;
    final likeCount = socialInt(comment['likeCount']);
    final canReply = onReply != null;
    final radius = isReply ? 14.0 : 19.0;

    return Padding(
      padding: EdgeInsets.only(bottom: isReply ? 2 : 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SocialAvatar(author: author, radius: radius, showOnlineDot: false),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 5,
                  runSpacing: 1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    GestureDetector(
                      onTap: deleted || username.isEmpty
                          ? null
                          : () => Navigator.of(context).push<void>(
                                MaterialPageRoute<void>(
                                  builder: (_) => UserProfileScreen(username: username),
                                ),
                              ),
                      child: Text(
                        displayName,
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: isReply ? 12.5 : 13.5,
                          color: deleted ? _mutedText : _bodyText,
                        ),
                      ),
                    ),
                    if (!deleted && author['isVerified'] == true)
                      const Icon(Icons.verified_rounded, size: 13, color: Color(0xFF3A78B8)),
                    Text(
                      '@$username · ${socialRelativeTime(comment['createdAt'])}',
                      style: const TextStyle(color: _mutedText, fontSize: 11.5),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  deleted ? 'This comment was deleted' : '${comment['text'] ?? ''}',
                  style: TextStyle(
                    fontSize: isReply ? 13.5 : 14,
                    height: 1.35,
                    color: deleted ? _mutedText : _bodyText,
                    fontStyle: deleted ? FontStyle.italic : FontStyle.normal,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    if (!deleted)
                      _CommentAction(
                        icon: liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        label: likeCount > 0 ? '$likeCount' : 'Like',
                        color: liked ? _danger : _mutedText,
                        tooltip: liked ? 'Unlike comment' : 'Like comment',
                        onTap: onLike,
                      ),
                    if (canReply)
                      _CommentAction(
                        icon: Icons.reply_rounded,
                        label: 'Reply',
                        color: _mutedText,
                        tooltip: 'Reply to @$username',
                        onTap: onReply!,
                      ),
                    if (onDelete != null)
                      _CommentAction(
                        icon: Icons.delete_outline_rounded,
                        label: 'Delete',
                        color: _mutedText,
                        tooltip: 'Delete your comment',
                        onTap: onDelete!,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentAction extends StatelessWidget {
  const _CommentAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

