import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/social_widgets.dart';
import 'create_post_screen.dart';
import 'post_details_screen.dart';
import 'user_profile_screen.dart';

const _pageBackground = Color(0xFFF2F7FC);
const _mutedText = Color(0xFF777C86);
const _primary = Color(0xFF2AA4E8);

const _scopeChips = <Map<String, String>>[
  {'value': 'recommended', 'label': 'Recommend'},
  {'value': 'following', 'label': 'Follow'},
  {'value': 'new', 'label': 'New'},
  {'value': 'trending', 'label': 'Trending'},
];

/// Page 30 — Social Feed.
///
/// Timeline scopes (Recommended, Following, New, Trending), hashtag-filtered
/// feed, pull-to-refresh, pagination and a compose button for Page 31. Opened
/// in the Feed tab or as its own page when a hashtag is tapped (`asPage`).
class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key, this.tag, this.asPage = false});

  /// When set, only posts carrying this hashtag (without `#`) are shown.
  final String? tag;

  /// True when pushed as a route (adds an app bar with a back button).
  final bool asPage;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  static const _pageSize = 20;

  final ScrollController _scroll = ScrollController();
  final List<Map<String, dynamic>> _items = [];
  String _scope = 'recommended';
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  int _total = 0;
  Object? _error;
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 360) {
      _loadMore();
    }
  }

  Future<void> _load({bool showSpinner = true}) async {
    final seq = ++_requestSeq;
    if (showSpinner) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<PulseApi>().getSocialFeed(
            scope: _scope,
            tag: widget.tag,
            take: _pageSize,
            skip: 0,
          );
      if (!mounted || seq != _requestSeq) return;
      final items = (data['items'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      setState(() {
        _items
          ..clear()
          ..addAll(items);
        _total = socialInt(data['total']);
        _hasMore = data['hasMore'] == true;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || seq != _requestSeq) return;
      if (showSpinner || _items.isEmpty) {
        setState(() {
          _error = error;
          _loading = false;
          _loadingMore = false;
        });
      } else {
        setState(() => _loadingMore = false);
        _snack(pulseErrorMessage(error, fallback: 'Could not refresh the feed. Pull down to try again.'));
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    final seq = _requestSeq;
    setState(() => _loadingMore = true);
    try {
      final data = await context.read<PulseApi>().getSocialFeed(
            scope: _scope,
            tag: widget.tag,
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
        _total = socialInt(data['total'], fallback: _total);
        _hasMore = data['hasMore'] == true && more.isNotEmpty;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || seq != _requestSeq) return;
      setState(() => _loadingMore = false);
      _snack(pulseErrorMessage(error, fallback: 'Could not load more posts. Scroll down to try again.'));
    }
  }

  void _selectScope(String scope) {
    if (scope == _scope) return;
    setState(() {
      _scope = scope;
      _items.clear();
      _total = 0;
      _hasMore = false;
      _error = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _load();
  }

  void _replacePost(Map<String, dynamic> updated) {
    final index = _items.indexWhere((item) => item['id'] == updated['id']);
    if (index < 0) return;
    setState(() => _items[index] = updated);
  }

  Future<void> _openCompose() async {
    final published = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const CreatePostScreen()),
    );
    if (published == true && mounted) {
      await _load(showSpinner: false);
    }
  }

  Future<void> _openDetails(Map<String, dynamic> post) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PostDetailsScreen(
          postId: '${post['id']}',
          initialPost: post,
        ),
      ),
    );
    if (mounted) await _load(showSpinner: false);
  }

  Future<void> _openProfile(String username) async {
    if (username.isEmpty) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => UserProfileScreen(username: username)),
    );
    if (mounted) await _load(showSpinner: false);
  }

  void _openTag(String tag) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => FeedScreen(tag: tag, asPage: true),
      ),
    );
  }

  String _emptyMessage() {
    final tag = widget.tag;
    if (tag != null && tag.isNotEmpty) {
      return 'No posts tagged #$tag yet.';
    }
    switch (_scope) {
      case 'following':
        return 'Nothing here yet. Follow people to see their posts, or share your first post.';
      case 'trending':
        return 'No trending posts yet. Posts get here when people like, comment, share or save them.';
      case 'recommended':
        return 'No posts to recommend yet. Be the first to share something with the community.';
      default:
        return 'No posts yet. Be the first to share something with the community.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tag = widget.tag;
    return Scaffold(
      backgroundColor: _pageBackground,
      appBar: widget.asPage
          ? AppBar(
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.white,
              elevation: 0,
              title: Text(tag != null && tag.isNotEmpty ? '#$tag' : 'Feed'),
            )
          : null,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCompose,
        backgroundColor: _primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.edit_rounded),
        label: const Text('Create post', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(showSpinner: false),
        child: _buildContent(),
      ),
    );
  }

  Widget _buildContent() {
    final tag = widget.tag;
    return ListView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        if (!widget.asPage) ...[
          const Text(
            'Share your moment',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: Color(0xFF142133), letterSpacing: -0.4),
          ),
          const SizedBox(height: 2),
          const Text(
            'See what people you follow and the Pulse community are posting.',
            style: TextStyle(color: _mutedText, fontSize: 12.5),
          ),
          const SizedBox(height: 10),
        ],
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final chip in _scopeChips)
                Padding(
                  padding: const EdgeInsets.only(right: 15),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _selectScope(chip['value'] ?? 'recommended'),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          chip['label'] ?? '',
                          style: TextStyle(
                            fontSize: _scope == chip['value'] ? 16 : 13.5,
                            fontWeight: _scope == chip['value'] ? FontWeight.w900 : FontWeight.w600,
                            color: _scope == chip['value'] ? const Color(0xFF142133) : _mutedText,
                          ),
                        ),
                        const SizedBox(height: 7),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: _scope == chip['value'] ? 30 : 0,
                          height: 4,
                          decoration: BoxDecoration(
                            color: _primary,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (tag != null && tag.isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.tag_rounded, size: 16, color: _primary),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Showing posts tagged #$tag',
                  style: const TextStyle(
                    color: _primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        if (_loading)
          const Padding(
            padding: EdgeInsets.only(top: 90),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null)
          _buildError()
        else if (_items.isEmpty)
          _buildEmpty()
        else ...[
          for (final post in _items)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SocialPostCard(
                key: ValueKey(post['id']),
                post: post,
                onOpen: () => _openDetails(post),
                onComment: () => _openDetails(post),
                onChanged: _replacePost,
                onAuthorTap: _openProfile,
                onTagTap: _openTag,
              ),
            ),
          if (_loadingMore)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              ),
            )
          else if (!_hasMore && _total > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Center(
                child: Text(
                  'You are all caught up · $_total ${_total == 1 ? 'post' : 'posts'}',
                  style: const TextStyle(color: _mutedText, fontSize: 12.5),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildError() {
    return Padding(
      padding: const EdgeInsets.only(top: 70),
      child: Column(
        children: [
          const Icon(Icons.cloud_off_rounded, size: 44, color: _mutedText),
          const SizedBox(height: 10),
          Text(
            pulseErrorMessage(_error!, fallback: 'Could not load the feed. Please try again.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF4A4F5A), fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => _load(),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Padding(
      padding: const EdgeInsets.only(top: 64),
      child: Column(
        children: [
          const Icon(Icons.forum_outlined, size: 46, color: _mutedText),
          const SizedBox(height: 10),
          Text(
            _emptyMessage(),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF4A4F5A), fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.35),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _openCompose,
            icon: const Icon(Icons.edit_rounded),
            label: const Text('Create a post'),
          ),
        ],
      ),
    );
  }
}
