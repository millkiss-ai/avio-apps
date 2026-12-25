import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/person_widgets.dart';
import '../widgets/social_widgets.dart';
import 'user_profile_screen.dart';

const _pageBackground = Color(0xFFF6F7FB);
const _cardBorder = Color(0xFFE6E8EF);
const _mutedText = Color(0xFF777C86);
const _primary = Color(0xFF6C63FF);
const _danger = Color(0xFFE5484D);
const _bodyText = Color(0xFF1F2430);

/// Page 34 — Followers & Following.
///
/// Lists the followers and following accounts of a user (`userId` = `'me'` for
/// the signed-in account). On your own followers list you can remove followers;
/// every row opens that person's profile. Follow/unfollow and removal call the
/// real API and surface real errors.
class FollowListScreen extends StatelessWidget {
  const FollowListScreen({
    super.key,
    this.userId = 'me',
    this.username,
    this.initialTab = 0,
  });

  /// A user id or `'me'` for the signed-in account.
  final String userId;

  /// Optional display name shown in the app bar title.
  final String? username;

  /// 0 = Followers, 1 = Following.
  final int initialTab;

  @override
  Widget build(BuildContext context) {
    final isOwn = userId == 'me';
    final owner = (username ?? '').trim();
    final title = isOwn
        ? 'Followers & Following'
        : owner.isEmpty
            ? 'Followers & Following'
            : '@$owner';
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab == 1 ? 1 : 0,
      child: Scaffold(
        backgroundColor: _pageBackground,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 0,
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          bottom: const TabBar(
            labelColor: _primary,
            unselectedLabelColor: _mutedText,
            indicatorColor: _primary,
            labelStyle: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            tabs: [
              Tab(text: 'Followers'),
              Tab(text: 'Following'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _FollowListTab(
              key: ValueKey('followers-$userId'),
              userId: userId,
              list: 'followers',
              canRemoveFollowers: isOwn,
            ),
            _FollowListTab(
              key: ValueKey('following-$userId'),
              userId: userId,
              list: 'following',
              canRemoveFollowers: false,
            ),
          ],
        ),
      ),
    );
  }
}

class _FollowListTab extends StatefulWidget {
  const _FollowListTab({
    super.key,
    required this.userId,
    required this.list,
    required this.canRemoveFollowers,
  });

  final String userId;
  final String list;
  final bool canRemoveFollowers;

  @override
  State<_FollowListTab> createState() => _FollowListTabState();
}

class _FollowListTabState extends State<_FollowListTab>
    with AutomaticKeepAliveClientMixin {
  static const _pageSize = 30;

  final TextEditingController _search = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final List<Map<String, dynamic>> _items = [];
  final Set<String> _busyIds = {};

  Timer? _debounce;
  String _lastSearchText = '';
  String _query = '';
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  Object? _error;
  int _requestSeq = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _search.addListener(_onSearchChanged);
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.removeListener(_onSearchChanged);
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final next = _search.text.trim();
    if (next == _lastSearchText) return;
    _lastSearchText = next;
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted || next == _query) return;
      _query = next;
      _load();
    });
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 280) {
      _loadMore();
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<Map<String, dynamic>> _fetch(int skip) {
    final api = context.read<PulseApi>();
    return widget.list == 'followers'
        ? api.getFollowers(widget.userId, q: _query, take: _pageSize, skip: skip)
        : api.getFollowing(widget.userId, q: _query, take: _pageSize, skip: skip);
  }

  Future<void> _load() async {
    final seq = ++_requestSeq;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _error = null;
    });
    try {
      final data = await _fetch(0);
      if (!mounted || seq != _requestSeq) return;
      final items = (data['items'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      setState(() {
        _items
          ..clear()
          ..addAll(items);
        _total = socialInt(data['total'], fallback: items.length);
        _hasMore = data['hasMore'] == true;
        _loading = false;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } catch (error) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    final seq = _requestSeq;
    setState(() => _loadingMore = true);
    try {
      final data = await _fetch(_items.length);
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
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || seq != _requestSeq) return;
      setState(() => _loadingMore = false);
      _snack(pulseErrorMessage(error, fallback: 'Could not load more people. Scroll down to try again.'));
    }
  }

  int _indexOf(dynamic id) => _items.indexWhere((item) => '${item['id']}' == '$id');

  Future<void> _toggleFollow(Map<String, dynamic> person) async {
    final id = '${person['id']}';
    if (_busyIds.contains(id)) return;
    final wasFollowing = person['isFollowing'] == true;
    setState(() => _busyIds.add(id));
    try {
      final result = await context.read<PulseApi>().setFollowing(id, !wasFollowing);
      if (!mounted) return;
      final following = result['following'] == true;
      setState(() {
        _busyIds.remove(id);
        final index = _indexOf(id);
        if (index >= 0) {
          if (widget.list == 'following' && !following) {
            // They no longer belong in the "Following" list.
            _items.removeAt(index);
            if (_total > 0) _total -= 1;
          } else {
            _items[index] = {..._items[index], 'isFollowing': following};
          }
        }
      });
      _snack(following ? 'Following @${person['username']}' : 'Unfollowed @${person['username']}');
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyIds.remove(id));
      _snack(pulseErrorMessage(error, fallback: 'Could not update follow. Please try again.'));
    }
  }

  Future<void> _confirmRemoveFollower(Map<String, dynamic> person) async {
    final id = '${person['id']}';
    if (_busyIds.contains(id)) return;
    final username = '${person['username'] ?? ''}';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove follower?'),
        content: Text(
          '@$username will be removed from your followers. They can follow you again later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyIds.add(id));
    try {
      await context.read<PulseApi>().removeFollower(id);
      if (!mounted) return;
      setState(() {
        _busyIds.remove(id);
        final index = _indexOf(id);
        if (index >= 0) _items.removeAt(index);
        if (_total > 0) _total -= 1;
      });
      _snack('Removed @$username from your followers');
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyIds.remove(id));
      _snack(pulseErrorMessage(error, fallback: 'Could not remove that follower. Please try again.'));
    }
  }

  Future<void> _openProfile(Map<String, dynamic> person) async {
    final username = '${person['username'] ?? ''}';
    if (username.isEmpty) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => UserProfileScreen(username: username)),
    );
    if (mounted) await _load();
  }

  String _emptyMessage() {
    final query = _query;
    if (query.isNotEmpty) {
      return 'No ${widget.list} match "$query".';
    }
    if (widget.list == 'followers') {
      return widget.canRemoveFollowers
          ? 'No followers yet. Share your posts so people can find you.'
          : 'No followers yet.';
    }
    return widget.userId == 'me'
        ? 'You are not following anyone yet. Find people to follow from their profiles or posts.'
        : 'Not following anyone yet.';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: (value) {
              _debounce?.cancel();
              _query = value.trim();
              _lastSearchText = _query;
              _load();
            },
            decoration: InputDecoration(
              hintText: 'Search ${widget.list}',
              prefixIcon: const Icon(Icons.search_rounded, size: 20, color: _mutedText),
              suffixIcon: _search.text.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close_rounded, size: 18, color: _mutedText),
                      onPressed: () {
                        _debounce?.cancel();
                        _search.clear();
                        _lastSearchText = '';
                        _query = '';
                        _load();
                      },
                    )
                  : null,
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _cardBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _cardBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _primary, width: 1.5),
              ),
            ),
          ),
        ),
        Expanded(child: _buildBody()),
      ],
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 70, 24, 24),
        children: [
          const Icon(Icons.error_outline_rounded, size: 44, color: _mutedText),
          const SizedBox(height: 10),
          Text(
            pulseErrorMessage(
              _error!,
              fallback: 'Could not load ${widget.list}. Please try again.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF4A4F5A), fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 14),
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
      child: _items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(24, 70, 24, 24),
              children: [
                const Icon(Icons.people_outline_rounded, size: 46, color: _mutedText),
                const SizedBox(height: 10),
                Text(
                  _emptyMessage(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF4A4F5A),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ],
            )
          : ListView.builder(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              itemCount: _items.length + 1 + (_loadingMore ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == _items.length) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 6),
                    child: Center(
                      child: Text(
                        _total > 0
                            ? '$_total ${_total == 1 ? 'person' : 'people'}'
                            : '',
                        style: const TextStyle(color: _mutedText, fontSize: 12),
                      ),
                    ),
                  );
                }
                if (index == _items.length + 1) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                    ),
                  );
                }
                final person = _items[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _FollowTile(
                    person: person,
                    busy: _busyIds.contains('${person['id']}'),
                    canRemoveFollower: widget.canRemoveFollowers,
                    onOpen: () => _openProfile(person),
                    onToggleFollow: () => _toggleFollow(person),
                    onRemoveFollower: () => _confirmRemoveFollower(person),
                  ),
                );
              },
            ),
    );
  }
}

class _FollowTile extends StatelessWidget {
  const _FollowTile({
    required this.person,
    required this.busy,
    required this.canRemoveFollower,
    required this.onOpen,
    required this.onToggleFollow,
    required this.onRemoveFollower,
  });

  final Map<String, dynamic> person;
  final bool busy;
  final bool canRemoveFollower;
  final VoidCallback onOpen;
  final VoidCallback onToggleFollow;
  final VoidCallback onRemoveFollower;

  @override
  Widget build(BuildContext context) {
    final username = '${person['username'] ?? ''}';
    final displayName = (person['displayName'] as String?)?.trim().isNotEmpty == true
        ? (person['displayName'] as String).trim()
        : username;
    final isSelf = person['isSelf'] == true;
    final isFollowing = person['isFollowing'] == true;
    final followsViewer = person['followsViewer'] == true;
    final tier = person['rankTier'] as String?;
    final rank = person['rank'] is num ? (person['rank'] as num).toInt() : null;
    final city = (person['city'] as String?)?.trim() ?? '';
    final country = (person['country'] as String?)?.trim() ?? '';
    final location = [city, country].where((part) => part.isNotEmpty).join(', ');
    final age = person['age'] is num ? (person['age'] as num).toInt() : null;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _cardBorder),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SocialAvatar(author: person, radius: 23),
              const SizedBox(width: 11),
              Expanded(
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
                              fontSize: 14,
                              color: _bodyText,
                            ),
                          ),
                        ),
                        if (person['isVerified'] == true) ...[
                          const SizedBox(width: 3),
                          const Icon(Icons.verified_rounded, size: 14, color: Color(0xFF3A78B8)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        '@$username',
                        if (age != null) '$age',
                        if (location.isNotEmpty) location,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _mutedText, fontSize: 12),
                    ),
                    if (tier != null || followsViewer) ...[
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (tier != null) RankBadge(tier: tier, rank: rank, compact: true),
                          if (followsViewer && !isSelf)
                            const Text(
                              'Follows you',
                              style: TextStyle(
                                color: _mutedText,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isSelf)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F1F5),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'You',
                    style: TextStyle(
                      color: Color(0xFF5F6570),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                )
              else
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _followButton(isFollowing),
                    if (canRemoveFollower) ...[
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: busy ? null : onRemoveFollower,
                        style: TextButton.styleFrom(
                          foregroundColor: _danger,
                          minimumSize: const Size(0, 28),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                        ),
                        child: const Text('Remove'),
                      ),
                    ],
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _followButton(bool isFollowing) {
    if (busy) {
      return const SizedBox(
        width: 86,
        height: 36,
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
        ),
      );
    }
    if (isFollowing) {
      return OutlinedButton(
        onPressed: onToggleFollow,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(86, 36),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          foregroundColor: _bodyText,
          side: const BorderSide(color: _cardBorder),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
        ),
        child: const Text('Following'),
      );
    }
    return FilledButton(
      onPressed: onToggleFollow,
      style: FilledButton.styleFrom(
        minimumSize: const Size(86, 36),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        backgroundColor: _primary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
      ),
      child: const Text('Follow'),
    );
  }
}
