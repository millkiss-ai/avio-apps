import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/social_widgets.dart';
import 'comments_screen.dart';
import 'feed_screen.dart';
import 'user_profile_screen.dart';

const _pageBackground = Color(0xFFF6F7FB);
const _cardBorder = Color(0xFFE6E8EF);
const _mutedText = Color(0xFF777C86);
const _primary = Color(0xFF6C63FF);

/// Page 32 — Post Details.
///
/// Shows one post with fresh counts and lets the viewer like, comment, reply,
/// share, save or report it. Comments are previewed here and managed on the
/// full Comments screen (Page 33).
class PostDetailsScreen extends StatefulWidget {
  const PostDetailsScreen({super.key, required this.postId, this.initialPost});

  final String postId;
  final Map<String, dynamic>? initialPost;

  @override
  State<PostDetailsScreen> createState() => _PostDetailsScreenState();
}

class _PostDetailsScreenState extends State<PostDetailsScreen> {
  Map<String, dynamic>? _post;
  Map<String, dynamic>? _comments;
  bool _loading = true;
  bool _commentsLoading = true;
  Object? _error;
  Object? _commentsError;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialPost;
    if (initial != null) {
      _post = Map<String, dynamic>.from(initial);
      _loading = false;
    }
    _load();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _load({bool forceSpinner = false}) async {
    if (forceSpinner || _post == null) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final api = context.read<PulseApi>();
    try {
      final post = await api.getPost(widget.postId);
      if (!mounted) return;
      setState(() {
        _post = Map<String, dynamic>.from(post);
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      final hidden = error is DioException && error.response?.statusCode == 404;
      if (hidden) {
        setState(() {
          _post = null;
          _comments = null;
          _loading = false;
          _error = error;
        });
        return;
      }
      if (_post == null) {
        setState(() {
          _loading = false;
          _error = error;
        });
        return;
      }
      setState(() => _loading = false);
      _snack(pulseErrorMessage(error, fallback: 'Could not refresh this post. Please try again.'));
    }
    await _loadComments();
  }

  Future<void> _loadComments() async {
    try {
      final data = await context.read<PulseApi>().getComments(widget.postId, take: 3, skip: 0);
      if (!mounted) return;
      setState(() {
        _comments = Map<String, dynamic>.from(data);
        _commentsLoading = false;
        _commentsError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _commentsLoading = false;
        _commentsError = error;
      });
    }
  }

  Future<void> _openComments({bool focusComposer = false}) async {
    // A snackbar from a card action (share/save) would otherwise float over
    // the comments composer and cover the input on the next route.
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CommentsScreen(
          postId: widget.postId,
          focusComposer: focusComposer,
          onChanged: (count) {
            if (!mounted || _post == null) return;
            setState(() => _post = {..._post!, 'commentCount': count});
          },
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openAuthor(String username) async {
    if (username.isEmpty) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => UserProfileScreen(username: username)),
    );
    if (mounted) await _load();
  }

  void _openTag(String tag) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => FeedScreen(tag: tag, asPage: true)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final post = _post;
    return Scaffold(
      backgroundColor: _pageBackground,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        title: const Text('Post'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null || post == null
              ? _buildError()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                    children: [
                      SocialPostCard(
                        post: post,
                        onChanged: (updated) {
                          if (!mounted) return;
                          setState(() => _post = updated);
                        },
                        onComment: () => _openComments(),
                        onAuthorTap: _openAuthor,
                        onTagTap: _openTag,
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          const Text(
                            'Comments',
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF1F2430),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${socialInt(post['commentCount'])}',
                            style: const TextStyle(
                              color: _mutedText,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: _openComments,
                            icon: const Icon(Icons.mode_comment_outlined, size: 17),
                            label: const Text('Open comments'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      _buildCommentsPreview(),
                    ],
                  ),
                ),
    );
  }

  Widget _buildError() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 90, 24, 24),
      children: [
        const Icon(Icons.error_outline_rounded, size: 46, color: _mutedText),
        const SizedBox(height: 10),
        Text(
          pulseErrorMessage(
            _error ?? 'Post not found',
            fallback: 'Could not load this post. It may have been removed or is not visible to you.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFF4A4F5A), fontSize: 13.5, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 16),
        Center(
          child: FilledButton.icon(
            onPressed: () => _load(forceSpinner: true),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ),
      ],
    );
  }

  Widget _buildCommentsPreview() {
    if (_commentsLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 22),
        child: Center(
          child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5)),
        ),
      );
    }
    if (_commentsError != null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _cardBorder),
        ),
        child: Column(
          children: [
            Text(
              pulseErrorMessage(_commentsError!, fallback: 'Could not load comments. Please try again.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF4A4F5A), fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () {
                setState(() => _commentsLoading = true);
                _loadComments();
              },
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Try again'),
            ),
          ],
        ),
      );
    }
    final rawItems = _comments?['items'];
    final items = rawItems is List
        ? rawItems.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
        : <Map<String, dynamic>>[];
    if (items.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _cardBorder),
        ),
        child: Column(
          children: [
            const Icon(Icons.forum_outlined, size: 32, color: _mutedText),
            const SizedBox(height: 8),
            const Text(
              'No comments yet. Start the conversation.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF4A4F5A), fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => _openComments(focusComposer: true),
              style: FilledButton.styleFrom(
                backgroundColor: _primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Write a comment'),
            ),
          ],
        ),
      );
    }
    final total = socialInt(_comments?['commentCount'], fallback: socialInt(_post?['commentCount']));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _cardBorder),
          ),
          child: Column(
            children: [
              for (final comment in items) _previewComment(comment),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _openComments(focusComposer: true),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  backgroundColor: _primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Write a comment'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _openComments,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  side: const BorderSide(color: _cardBorder),
                ),
                icon: const Icon(Icons.forum_outlined, size: 18),
                label: Text('View all $total'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _previewComment(Map<String, dynamic> comment) {
    final author = comment['author'] is Map
        ? Map<String, dynamic>.from(comment['author'] as Map)
        : <String, dynamic>{};
    final username = '${author['username'] ?? ''}';
    final displayName = (author['displayName'] as String?)?.trim().isNotEmpty == true
        ? (author['displayName'] as String).trim()
        : username;
    final deleted = comment['isDeleted'] == true;
    final replies = (comment['replies'] as List? ?? const []).whereType<Map>().length;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SocialAvatar(author: author, radius: 17, showOnlineDot: false),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      displayName,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                    if (author['isVerified'] == true)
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
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.35,
                    fontStyle: deleted ? FontStyle.italic : FontStyle.normal,
                    color: deleted ? _mutedText : const Color(0xFF1F2430),
                  ),
                ),
                if (!deleted && replies > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      '$replies ${replies == 1 ? 'reply' : 'replies'}',
                      style: const TextStyle(color: _primary, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
