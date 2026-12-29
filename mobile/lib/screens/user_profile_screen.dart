import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/call_manager.dart';
import '../api/pulse_api.dart';
import '../theme/pulse_theme.dart';
import '../utils/quick_actions.dart';
import '../widgets/person_widgets.dart';
import '../widgets/profile_widgets.dart';
import '../widgets/vip_widgets.dart';
import 'chat_thread_screen.dart';
import 'edit_profile_screen.dart';
import 'follow_list_screen.dart';
import 'profile_gallery_screen.dart';
import 'send_gift_screen.dart';

const _pageBackground = Color(0xFFF2F7FC);
const _cardBorder = Color(0xFFE2ECF6);
const _mutedText = Color(0xFF777C86);
const _primary = Color(0xFF2AA4E8);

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

  Future<void> _sayHi() async {
    final profile = _profile;
    if (profile == null || _actionBusy) return;
    setState(() => _actionBusy = true);
    try {
      await sayHiToUser(context, _userForCall(profile));
    } finally {
      if (mounted) {
        setState(() => _actionBusy = false);
        await _refresh();
      }
    }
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
                        color: Color(0xFFE2F3FC),
                        child: Icon(Icons.broken_image_outlined, color: Color(0xFF7FB9DD), size: 42),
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
    return Scaffold(
      backgroundColor: _pageBackground,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: Material(
            color: const Color(0x66000000),
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: IconButton(
              tooltip: 'Back',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            ),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Material(
              color: const Color(0x66000000),
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: IconButton(
                tooltip: 'Refresh profile',
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded, color: Colors.white),
              ),
            ),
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
              const Icon(Icons.person_off_outlined, size: 48, color: Color(0xFF7FB9DD)),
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

    final showRelationship = status != null || intent != null || isSelf;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 452,
                child: _buildHeader(profile),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 384),
                child: Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
                    boxShadow: [
                      BoxShadow(color: Color(0x1A0D2A4A), blurRadius: 22, offset: Offset(0, -6)),
                    ],
                  ),
                  padding: const EdgeInsets.fromLTRB(18, 24, 18, 36),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildIdentity(profile),
                      const SizedBox(height: 14),
                      _buildStats(profile),
                      const SizedBox(height: 16),
                      _buildActions(profile, isSelf),
                      const SizedBox(height: 16),
                      _buildAbout(profile),
                      const SizedBox(height: 14),
                      _buildInterests(profile),
                      if (showRelationship) ...[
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
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(Map<String, dynamic> profile) {
    final avatarUrl = profile['avatarUrl'] as String?;
    final coverUrl = profile['coverUrl'] as String?;
    final heroUrl = (coverUrl != null && coverUrl.isNotEmpty) ? coverUrl : avatarUrl;
    final displayName = (profile['displayName'] as String?)?.trim() ?? '';
    final initial = displayName.isNotEmpty ? displayName[0].toUpperCase() : '?';
    final tier = profile['rankTier'] as String?;
    final rank = profile['rank'] is num ? (profile['rank'] as num).toInt() : null;
    final gallery = profile['galleryLocked'] == true
        ? const <Map<String, dynamic>>[]
        : (profile['gallery'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .take(3)
            .toList();
    final topInset = MediaQuery.paddingOf(context).top;
    return Stack(
      fit: StackFit.expand,
      children: [
        ProfileImage(
          url: heroUrl,
          fit: BoxFit.cover,
          placeholder: const ProfileCoverFallback(),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0.0, 0.45, 1.0],
              colors: [Color(0x33000000), Color(0x00000000), Color(0x99000000)],
            ),
          ),
        ),
        if (tier != null)
          Positioned(
            top: topInset + 66,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFFE600),
                borderRadius: BorderRadius.circular(999),
                boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 4))],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.emoji_events_rounded, size: 16, color: Color(0xFF142133)),
                  const SizedBox(width: 5),
                  Text(
                    rank == null ? tier : '$tier · $rank',
                    style: const TextStyle(
                      color: Color(0xFF142133),
                      fontWeight: FontWeight.w900,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (gallery.isNotEmpty)
          Positioned(
            left: 16,
            bottom: 86,
            child: Row(
              children: [
                for (final item in gallery)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => _openMedia(item),
                      child: Container(
                        width: 62,
                        height: 78,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white, width: 2.5),
                          boxShadow: const [
                            BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 4)),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: GalleryMediaView(item: item),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Positioned(
          right: 18,
          bottom: 52,
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 6)),
              ],
            ),
            child: ClipOval(
              child: SizedBox(
                width: 92,
                height: 92,
                child: ProfileImage(
                  url: avatarUrl,
                  fit: BoxFit.cover,
                  placeholder: Container(
                    color: const Color(0xFFE2F3FC),
                    alignment: Alignment.center,
                    child: Text(
                      initial,
                      style: const TextStyle(
                        color: Color(0xFF15618F),
                        fontWeight: FontWeight.w900,
                        fontSize: 36,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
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

    final interests = (profile['interests'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .where((interest) => interest.trim().isNotEmpty)
        .take(4)
        .toList();
    const tagStyles = <(Color, Color)>[
      (Color(0xFFFFE1EC), Color(0xFFD6336C)),
      (Color(0xFFFFE8D4), Color(0xFFC2570C)),
      (Color(0xFFDDF8EC), Color(0xFF0F8A5F)),
      (Color(0xFFE9E4FF), Color(0xFF5B45D6)),
    ];
    final vip = profile['vip'] is Map ? Map<String, dynamic>.from(profile['vip'] as Map) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                displayName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  height: 1.1,
                  letterSpacing: -0.6,
                  color: PulseColors.ink,
                ),
              ),
            ),
            if (age != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFE8D4),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (gender != null && gender.isNotEmpty) ...[
                      Icon(
                        gender.toLowerCase().startsWith('w') || gender.toLowerCase() == 'female'
                            ? Icons.female_rounded
                            : Icons.male_rounded,
                        size: 14,
                        color: const Color(0xFFC2570C),
                      ),
                      const SizedBox(width: 2),
                    ],
                    Text(
                      '$age',
                      style: const TextStyle(
                        color: Color(0xFFC2570C),
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (isVerified)
              const Padding(
                padding: EdgeInsets.only(left: 6),
                child: Tooltip(
                  message: 'Verified profile',
                  child: Icon(Icons.verified_rounded, color: Color(0xFF1E8FD5), size: 23),
                ),
              ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          '@$username',
          style: const TextStyle(color: _mutedText, fontWeight: FontWeight.w600),
        ),
        if (interests.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < interests.length; i++)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: tagStyles[i % tagStyles.length].$1,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    interests[i],
                    style: TextStyle(
                      color: tagStyles[i % tagStyles.length].$2,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (tier != null) RankBadge(tier: tier, rank: rank),
            if (vip != null && vip['isVip'] == true)
              VipBadgePill(
                planId: vip['planId'] as String?,
                label: vip['badgeLabel'] as String?,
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

  Widget _circleAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onTap,
    Color? background,
    Color? foreground,
  }) {
    final fg = foreground ?? PulseColors.sky;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: background ?? Colors.white,
        shape: CircleBorder(side: BorderSide(color: foreground ?? PulseColors.sky, width: 1.6)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 46,
            height: 46,
            child: Icon(icon, color: fg, size: 21, semanticLabel: tooltip),
          ),
        ),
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
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit profile', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _openOwnPage(const ProfileGalleryScreen()),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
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
                key: const ValueKey('profile-say-hi'),
                onPressed: _actionBusy ? null : _sayHi,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 50),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  backgroundColor: PulseColors.sky,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                icon: const Icon(Icons.waving_hand_rounded, size: 18),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Say hi',
                    maxLines: 1,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 0.2),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _circleAction(
              icon: Icons.chat_bubble_outline_rounded,
              tooltip: 'Message',
              onTap: _actionBusy ? null : _message,
            ),
            const SizedBox(width: 7),
            _circleAction(
              icon: Icons.call_outlined,
              tooltip: 'Voice call',
              onTap: _actionBusy ? null : _call,
            ),
            const SizedBox(width: 7),
            _circleAction(
              icon: isFollowing ? Icons.person_remove_alt_1_rounded : Icons.person_add_alt_1_rounded,
              tooltip: isFollowing ? 'Unfollow' : 'Follow',
              onTap: _actionBusy ? null : _toggleFollow,
              background: isFollowing ? Colors.white : PulseColors.yellow,
              foreground: isFollowing ? PulseColors.sky : PulseColors.ink,
            ),
          ],
        ),
        if (isFollowing)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 6),
            child: Text(
              'Following @$recipientUsername',
              style: const TextStyle(color: PulseColors.skyDeep, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _actionBusy ? null : _videoCall,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.videocam_outlined, size: 18),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Video call', maxLines: 1, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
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
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: PulseColors.pink,
                  side: const BorderSide(color: PulseColors.pink, width: 1.5),
                ),
                icon: const Icon(Icons.card_giftcard_rounded, size: 18),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Send gift', maxLines: 1, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ],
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
        color: PulseColors.skyMist,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: PulseColors.skySoft,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, size: 18, color: _primary),
                ),
                const SizedBox(width: 9),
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
              children: [
                for (var i = 0; i < interests.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: const [
                        Color(0xFFFFE1EC),
                        Color(0xFFFFE8D4),
                        Color(0xFFDDF8EC),
                        Color(0xFFE9E4FF),
                        Color(0xFFDDF1FF),
                      ][i % 5],
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      interests[i],
                      style: TextStyle(
                        color: const [
                          Color(0xFFD6336C),
                          Color(0xFFC2570C),
                          Color(0xFF0F8A5F),
                          Color(0xFF5B45D6),
                          Color(0xFF126696),
                        ][i % 5],
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
              ],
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
                color: const Color(0xFFF2FAFE),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFC7E6F7)),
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
                const Icon(Icons.photo_library_outlined, size: 20, color: Color(0xFFA5D6F2)),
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
