import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/call_manager.dart';
import '../api/pulse_api.dart';
import '../widgets/person_widgets.dart';
import '../widgets/profile_widgets.dart';
import '../widgets/vip_widgets.dart';
import 'chat_thread_screen.dart';
import 'edit_profile_screen.dart';
import 'follow_list_screen.dart';
import 'profile_gallery_screen.dart';
import 'send_gift_screen.dart';

const _pageBackground = Color(0xFFF6F7FB);
const _cardBorder = Color(0xFFE6E8EF);
const _mutedText = Color(0xFF777C86);
const _primary = Color(0xFF6C63FF);

int _asInt(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? 0;
}

String _memberSince(dynamic raw) {
  final date = raw is String ? DateTime.tryParse(raw) : null;
  if (date == null) return '';
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${months[date.month - 1]} ${date.year}';
}

/// Public profile for another Pulse member. Opened from Discover, Search users
/// and profile sheets; records a profile view on the server.
class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({super.key, required this.username});

  final String username;

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  Map<String, dynamic>? _profile;
  Object? _error;
  bool _loading = true;
  bool _actionBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    await _refresh();
  }

  Future<void> _refresh() async {
    try {
      final data = await context.read<PulseApi>().getUserProfile(widget.username);
      if (!mounted) return;
      setState(() {
        _profile = data;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      if (_profile != null) {
        setState(() => _loading = false);
        _snack(pulseErrorMessage(error));
      } else {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggleFollow() async {
    final profile = _profile;
    if (profile == null || _actionBusy) return;
    final api = context.read<PulseApi>();
    final wasFollowing = profile['isFollowing'] == true;
    final id = profile['id'] as String;
    final username = '${profile['username'] ?? widget.username}';
    setState(() => _actionBusy = true);
    try {
      if (wasFollowing) {
        await api.unfollowUser(id);
      } else {
        await api.follow(id);
      }
      if (!mounted) return;
      setState(() {
        profile['isFollowing'] = !wasFollowing;
        final followers = _asInt(profile['followers']);
        profile['followers'] =
            wasFollowing ? (followers > 0 ? followers - 1 : 0) : followers + 1;
        _actionBusy = false;
      });
      _snack(wasFollowing ? 'Unfollowed @$username' : 'Now following @$username');
    } catch (error) {
      if (!mounted) return;
      setState(() => _actionBusy = false);
      _snack(pulseErrorMessage(error, fallback: 'Could not update follow status.'));
    }
  }

  Future<void> _message() async {
    final profile = _profile;
    if (profile == null || _actionBusy) return;
    final api = context.read<PulseApi>();
    setState(() => _actionBusy = true);
    try {
      final conversation = await api.startConversation(profile['id'] as String);
      if (!mounted) return;
      setState(() => _actionBusy = false);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatThreadScreen(conversation: conversation),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _actionBusy = false);
      _snack(pulseErrorMessage(error, fallback: 'Could not open a conversation'));
    }
  }

  Future<void> _openOwnPage(Widget page) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
    if (mounted) await _refresh();
  }

  Map<String, dynamic> _userForCall(Map<String, dynamic> profile) {
    final username = '${profile['username'] ?? widget.username}';
    final displayName = (profile['displayName'] as String?)?.trim() ?? '';
    final avatarUrl = profile['avatarUrl'];
    return {
      'id': profile['id'],
      'username': username,
      'isOnline': profile['isOnline'] == true,
      'profile': {
        'displayName': displayName.isNotEmpty ? displayName : username,
        if (avatarUrl is String && avatarUrl.isNotEmpty) 'avatarUrl': avatarUrl,
        'isVerified': profile['isVerified'] == true,
        'rank': profile['rank'],
        'age': profile['age'],
      },
    };
  }

  Future<void> _call() async {
    final profile = _profile;
    if (profile == null || _actionBusy) return;
    await startVoiceCallFromUi(context, _userForCall(profile));
  }

  Future<void> _videoCall() async {
    final profile = _profile;
    if (profile == null || _actionBusy) return;
    await startVideoCallFromUi(context, _userForCall(profile));
  }

  void _openMedia(Map<String, dynamic> item) {
    if (item['type'] == 'VIDEO') {
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Video'),
          content: const Text(
            'Video playback is not available in this build yet. The video is saved in this gallery.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      return;
    }
    final url = item['url'] as String?;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (dialogContext) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.pop(dialogContext),
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Center(
                  child: ProfileImage(
                    url: url,
                    fit: BoxFit.contain,
                    placeholder: const SizedBox(
                      width: 240,
                      height: 300,
                      child: ColoredBox(
                        color: Color(0xFFEDEAFD),
                        child: Icon(Icons.broken_image_outlined, color: Color(0xFF9A90CF), size: 42),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Material(
                  color: const Color(0x66000000),
                  shape: const CircleBorder(),
                  child: IconButton(
                    tooltip: 'Close photo',
                    onPressed: () => Navigator.pop(dialogContext),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _profile == null
        ? '@${widget.username}'
        : '@${_profile!['username'] ?? widget.username}';
    return Scaffold(
      backgroundColor: _pageBackground,
      appBar: AppBar(
        title: Text(title),
        backgroundColor: _pageBackground,
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: 'Refresh profile',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    final profile = _profile;
    if (_loading && profile == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (profile == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.person_off_outlined, size: 48, color: Color(0xFF9A90CF)),
              const SizedBox(height: 12),
              const Text(
                'Could not load this profile',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
              ),
              const SizedBox(height: 6),
              Text(
                pulseErrorMessage(_error ?? Object(), fallback: 'This profile may no longer be available.'),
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

    final status = profile['relationshipStatus'] as String?;
    final intent = profile['relationshipIntent'] as String?;
    final isSelf = profile['isSelf'] == true;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 36),
        children: [
          _buildHeader(profile),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 14),
                _buildIdentity(profile),
                const SizedBox(height: 14),
                _buildStats(profile),
                const SizedBox(height: 14),
                _buildActions(profile, isSelf),
                const SizedBox(height: 16),
                _buildAbout(profile),
                const SizedBox(height: 14),
                _buildInterests(profile),
                if (status != null || intent != null || isSelf) ...[
                  const SizedBox(height: 14),
                  _buildRelationship(status, intent, isSelf),
                ],
                const SizedBox(height: 14),
                _buildGallery(profile),
                const SizedBox(height: 14),
                _buildFooter(profile),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(Map<String, dynamic> profile) {
    final avatarUrl = profile['avatarUrl'] as String?;
    final coverUrl = profile['coverUrl'] as String?;
    final displayName = (profile['displayName'] as String?)?.trim() ?? '';
    final initial = displayName.isNotEmpty ? displayName[0].toUpperCase() : '?';
    return SizedBox(
      height: 192,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 138,
            child: ProfileImage(
              url: coverUrl,
              fit: BoxFit.cover,
              placeholder: const ProfileCoverFallback(),
            ),
          ),
          Positioned(
            top: 94,
            left: 16,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: Color(0x22000000), blurRadius: 10, offset: Offset(0, 3)),
                ],
              ),
              child: ClipOval(
                child: SizedBox(
                  width: 88,
                  height: 88,
                  child: ProfileImage(
                    url: avatarUrl,
                    fit: BoxFit.cover,
                    placeholder: Container(
                      color: const Color(0xFFEDEAFD),
                      alignment: Alignment.center,
                      child: Text(
                        initial,
                        style: const TextStyle(
                          color: Color(0xFF594F91),
                          fontWeight: FontWeight.w900,
                          fontSize: 34,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIdentity(Map<String, dynamic> profile) {
    final displayName = ((profile['displayName'] as String?) ?? '').trim().isEmpty
        ? '${profile['username'] ?? widget.username}'
        : (profile['displayName'] as String).trim();
    final age = profile['age'];
    final username = '${profile['username'] ?? widget.username}';
    final isVerified = profile['isVerified'] == true;
    final tier = profile['rankTier'] as String?;
    final rank = profile['rank'] is num ? (profile['rank'] as num).toInt() : null;
    final isOnline = profile['isOnline'] == true;
    final gender = (profile['gender'] as String?)?.trim();
    final countryName = ((profile['countryName'] as String?) ?? (profile['country'] as String?) ?? '').trim();
    final city = (profile['city'] as String?)?.trim();
    final location = [gender, countryName, city]
        .whereType<String>()
        .where((part) => part.isNotEmpty)
        .join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                age != null ? '$displayName, $age' : displayName,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
              ),
            ),
            if (isVerified)
              const Padding(
                padding: EdgeInsets.only(left: 6),
                child: Tooltip(
                  message: 'Verified profile',
                  child: Icon(Icons.verified_rounded, color: Color(0xFF3A78B8), size: 22),
                ),
              ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          '@$username',
          style: const TextStyle(color: _mutedText, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (tier != null) RankBadge(tier: tier, rank: rank),
            if (profile['vip'] is Map && (profile['vip'] as Map)['isVip'] == true)
              VipBadgePill(
                planId: (profile['vip'] as Map)['planId'] as String?,
                label: (profile['vip'] as Map)['badgeLabel'] as String?,
              ),
            _StatusPill(
              online: isOnline,
              label: isOnline ? 'Online now' : 'Offline',
            ),
            if (location.isNotEmpty)
              _InfoPill(icon: Icons.place_outlined, label: location),
          ],
        ),
      ],
    );
  }

  Widget _buildStats(Map<String, dynamic> profile) {
    final isSelf = profile['isSelf'] == true;
    final listUserId = isSelf ? 'me' : '${profile['id']}';
    final listUsername = (profile['username'] as String?)?.trim() ?? '';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: _StatColumn(
              label: 'Followers',
              value: _asInt(profile['followers']),
              onTap: () => _openOwnPage(
                FollowListScreen(userId: listUserId, username: listUsername),
              ),
            ),
          ),
          Container(width: 1, height: 34, color: _cardBorder),
          Expanded(
            child: _StatColumn(
              label: 'Following',
              value: _asInt(profile['following']),
              onTap: () => _openOwnPage(
                FollowListScreen(userId: listUserId, username: listUsername, initialTab: 1),
              ),
            ),
          ),
          Container(width: 1, height: 34, color: _cardBorder),
          Expanded(
            child: _StatColumn(label: 'Profile views', value: _asInt(profile['profileViews'])),
          ),
        ],
      ),
    );
  }

  Widget _buildActions(Map<String, dynamic> profile, bool isSelf) {
    if (isSelf) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            onPressed: () => _openOwnPage(const EditProfileScreen()),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit profile'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _openOwnPage(const ProfileGalleryScreen()),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Gallery'),
          ),
        ],
      );
    }

    final isFollowing = profile['isFollowing'] == true;
    final recipientId = profile['id'] as String?;
    final recipientName = (profile['displayName'] as String?) ?? (profile['username'] as String?) ?? 'User';
    final recipientUsername = profile['username'] as String?;
    final recipientAvatarUrl = profile['avatarUrl'] as String?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _actionBusy ? null : _message,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Icon(Icons.chat_bubble_outline_rounded),
                label: const Text('Message'),
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: 'Voice call',
              child: SizedBox(
                width: 48,
                height: 48,
                child: OutlinedButton(
                  onPressed: _actionBusy ? null : _call,
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Icon(Icons.call_outlined, semanticLabel: 'Voice call'),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: isFollowing
                  ? OutlinedButton.icon(
                      onPressed: _actionBusy ? null : _toggleFollow,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.person_remove_alt_1_outlined),
                      label: const Text('Unfollow'),
                    )
                  : OutlinedButton.icon(
                      onPressed: _actionBusy ? null : _toggleFollow,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.person_add_alt_1_outlined),
                      label: const Text('Follow'),
                    ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: recipientId == null
              ? null
              : () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SendGiftScreen(
                        recipientId: recipientId,
                        recipientName: recipientName,
                        recipientUsername: recipientUsername,
                        recipientAvatarUrl: recipientAvatarUrl,
                      ),
                    ),
                  );
                },
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            foregroundColor: const Color(0xFF6C63FF),
          ),
          icon: const Icon(Icons.card_giftcard_rounded),
          label: const Text('Send gift'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _actionBusy ? null : _videoCall,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: const Icon(Icons.videocam_outlined),
          label: const Text('Video call'),
        ),
      ],
    );
  }

  Widget _sectionCard({
    required String title,
    IconData? icon,
    Widget? trailing,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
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
              if (icon != null) ...[
                Icon(icon, size: 19, color: _primary),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _buildAbout(Map<String, dynamic> profile) {
    final biography = (profile['biography'] as String?)?.trim() ?? '';
    return _sectionCard(
      title: 'About',
      icon: Icons.info_outline_rounded,
      child: biography.isEmpty
          ? const Text('No bio yet.', style: TextStyle(color: _mutedText))
          : Text(biography, style: const TextStyle(height: 1.45, fontSize: 14.5)),
    );
  }

  Widget _buildInterests(Map<String, dynamic> profile) {
    final interests = (profile['interests'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .where((interest) => interest.trim().isNotEmpty)
        .toList();
    return _sectionCard(
      title: 'Interests',
      icon: Icons.interests_outlined,
      child: interests.isEmpty
          ? const Text('No interests listed yet.', style: TextStyle(color: _mutedText))
          : Wrap(
              spacing: 8,
              runSpacing: 8,
              children: interests
                  .map(
                    (interest) => Chip(
                      label: Text(interest),
                      backgroundColor: const Color(0xFFF0EEFF),
                      side: const BorderSide(color: Color(0xFFD8D3FF)),
                      labelStyle: const TextStyle(
                        color: Color(0xFF4B43A8),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                  .toList(),
            ),
    );
  }

  Widget _buildRelationship(String? status, String? intent, bool isSelf) {
    return _sectionCard(
      title: 'Relationship',
      icon: Icons.favorite_border_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (status != null)
            _RelationLine(
              icon: Icons.people_alt_outlined,
              label: 'Relationship status',
              value: status,
            ),
          if (status != null && intent != null) const Divider(height: 18, color: _cardBorder),
          if (intent != null)
            _RelationLine(
              icon: Icons.favorite_outline_rounded,
              label: 'Looking for',
              value: intent,
            ),
          if (status == null && intent == null)
            const Text(
              'No relationship details are shared on this profile.',
              style: TextStyle(color: _mutedText, height: 1.4),
            ),
          if (isSelf && (status != null || intent != null)) ...[
            const SizedBox(height: 8),
            const Text(
              'You can change these and their visibility from your profile.',
              style: TextStyle(color: _mutedText, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGallery(Map<String, dynamic> profile) {
    final isVideoList = (profile['gallery'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final locked = profile['galleryLocked'] == true;
    final total = _asInt(profile['galleryTotal']);
    final username = '${profile['username'] ?? widget.username}';
    final visibility = profile['galleryVisibility'] as String?;
    final avatarUrl = profile['avatarUrl'] as String?;
    final coverUrl = profile['coverUrl'] as String?;

    final String subtitle;
    if (locked) {
      subtitle = visibility == 'FOLLOWERS'
          ? 'Follow @$username to see their gallery. It is visible to followers only.'
          : '@$username keeps their gallery private.';
    } else if (isVideoList.isEmpty) {
      subtitle = 'No photos or videos yet.';
    } else {
      subtitle = '${isVideoList.length} ${isVideoList.length == 1 ? 'item' : 'items'} · Tap a photo to view it';
    }

    return _sectionCard(
      title: 'Gallery',
      icon: Icons.photo_library_outlined,
      trailing: locked && total > 0
          ? Text(
              '$total hidden',
              style: const TextStyle(color: _mutedText, fontSize: 12.5, fontWeight: FontWeight.w700),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (locked)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFF7F6FE),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE0DBFF)),
              ),
              child: Column(
                children: [
                  const Icon(Icons.lock_outline_rounded, size: 36, color: _primary),
                  const SizedBox(height: 8),
                  const Text(
                    'This gallery is locked',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _mutedText, fontSize: 12.5, height: 1.4),
                  ),
                ],
              ),
            )
          else if (isVideoList.isEmpty)
            Row(
              children: [
                const Icon(Icons.photo_library_outlined, size: 20, color: Color(0xFFB4ACEB)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(subtitle, style: const TextStyle(color: _mutedText)),
                ),
              ],
            )
          else ...[
            Text(
              '${isVideoList.length} ${isVideoList.length == 1 ? 'item' : 'items'}',
              style: const TextStyle(color: _mutedText, fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: isVideoList.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: isVideoList.length == 1 ? 2 : 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 0.8,
              ),
              itemBuilder: (context, index) {
                final item = isVideoList[index];
                final isPhoto = item['type'] != 'VIDEO';
                final url = item['url'] as String?;
                final isAvatar = isPhoto && url != null && url == avatarUrl;
                final isCover = isPhoto && url != null && url == coverUrl;
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _openMedia(item),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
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
                              icon: isAvatar
                                  ? Icons.account_circle_rounded
                                  : Icons.panorama_rounded,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFooter(Map<String, dynamic> profile) {
    final since = _memberSince(profile['memberSince']);
    if (since.isEmpty) return const SizedBox.shrink();
    return Row(
      children: [
        const Icon(Icons.calendar_month_outlined, size: 17, color: _mutedText),
        const SizedBox(width: 8),
        Text(
          'Member since $since',
          style: const TextStyle(color: _mutedText, fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.online, required this.label});

  final bool online;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = online ? const Color(0xFF1E8E55) : const Color(0xFF6B7280);
    final background = online ? const Color(0xFFE3F7EC) : const Color(0xFFF0F1F5);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F1F5),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: const Color(0xFF5F6570)),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _StatColumn extends StatelessWidget {
  const _StatColumn({required this.label, required this.value, this.onTap});

  final String label;
  final int value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final column = Column(
      children: [
        Text('$value', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(fontSize: 12.5, color: _mutedText, fontWeight: FontWeight.w600),
        ),
      ],
    );
    if (onTap == null) return column;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: column,
      ),
    );
  }
}

class _RelationLine extends StatelessWidget {
  const _RelationLine({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 20, color: _primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(color: _mutedText, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ],
    );
  }
}
