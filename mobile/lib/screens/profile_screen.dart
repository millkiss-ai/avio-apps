import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/person_widgets.dart';
import '../widgets/profile_widgets.dart';
import 'edit_profile_screen.dart';
import 'follow_list_screen.dart';
import 'profile_gallery_screen.dart';
import 'relationship_status_screen.dart';

import 'admin/admin_dashboard_screen.dart';
import 'coin_balance_screen.dart';
import 'diamond_wallet_screen.dart';
import 'gift_store_screen.dart';
import 'gift_history_screen.dart';
import 'received_gifts_screen.dart';
import 'vip_membership_screen.dart';
import 'wallet_dashboard_screen.dart';
import 'ranking_dashboard_screen.dart';
import 'live_rooms_screen.dart';
import '../widgets/vip_widgets.dart';

const _pageBackground = Color(0xFFF2F7FC);
const _cardBorder = Color(0xFFE2ECF6);
const _mutedText = Color(0xFF777C86);
const _primary = Color(0xFF2AA4E8);

int _asInt(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? 0;
}

String _visibilityLabel(dynamic raw) {
  switch (raw) {
    case 'PUBLIC':
      return 'Everyone';
    case 'FOLLOWERS':
      return 'My followers';
    case 'PRIVATE':
      return 'Only me';
    default:
      return 'Everyone';
  }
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

bool _isManProfile(Map<String, dynamic>? profile) {
  final raw = (profile?['gender'] as String?)?.trim().toLowerCase();
  return raw == 'man' || raw == 'male' || raw == 'm';
}

List<Map<String, dynamic>> _galleryItems(Map<String, dynamic> profile) {
  final raw = profile['gallery'];
  if (raw is! List) return const [];
  return raw
      .whereType<Map>()
      .map((item) => Map<String, dynamic>.from(item))
      .toList();
}

/// Page 15 — Personal Profile.
///
/// A dedicated profile for the signed-in user showing their picture, cover,
/// username, age, gender, location, bio, interests, relationship details,
/// online status, verification, rank, social stats and gallery preview.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Map<String, dynamic>? _profile;
  Object? _error;
  bool _loading = true;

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
      final data = await context.read<PulseApi>().getMyProfile();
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(pulseErrorMessage(error))),
        );
      } else {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
    if (mounted) await _refresh();
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('You will need to log in again to use Pulse.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await context.read<PulseApi>().logout();
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    if (_loading && profile == null) {
      return const Scaffold(
        backgroundColor: _pageBackground,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (profile == null) return _buildError();

    return Scaffold(
      backgroundColor: _pageBackground,
      body: RefreshIndicator(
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
                  _buildActions(),
                  const SizedBox(height: 16),
                  _buildAbout(profile),
                  const SizedBox(height: 14),
                  _buildInterests(profile),
                  const SizedBox(height: 14),
                  _buildRelationship(profile),
                  const SizedBox(height: 14),
                  _buildGallery(profile),
                  const SizedBox(height: 14),
                  _buildAccount(profile),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return Scaffold(
      backgroundColor: _pageBackground,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_rounded, size: 48, color: Color(0xFF7FB9DD)),
                const SizedBox(height: 12),
                const Text(
                  'Could not load your profile',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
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
        ),
      ),
    );
  }

  Widget _buildHeader(Map<String, dynamic> profile) {
    final avatarUrl = profile['avatarUrl'] as String?;
    final coverUrl = profile['coverUrl'] as String?;
    final displayName = (profile['displayName'] as String?)?.trim() ?? '';
    final initial = displayName.isNotEmpty ? displayName[0].toUpperCase() : '?';
    final hasCover = (coverUrl ?? '').trim().isNotEmpty;
    final hasAvatar = (avatarUrl ?? '').trim().isNotEmpty;

    return SizedBox(
      height: 216,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 150,
            child: ProfileImage(
              url: coverUrl,
              fit: BoxFit.cover,
              placeholder: ProfileCoverFallback(showHint: !hasCover),
            ),
          ),
          Positioned(
            top: 106,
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
                  width: 96,
                  height: 96,
                  child: ProfileImage(
                    url: avatarUrl,
                    fit: BoxFit.cover,
                    placeholder: Container(
                      color: const Color(0xFFE2F3FC),
                      alignment: Alignment.center,
                      child: hasAvatar
                          ? const Icon(Icons.person_rounded, color: Color(0xFF7FB9DD), size: 46)
                          : Text(
                              initial,
                              style: const TextStyle(
                                color: Color(0xFF15618F),
                                fontWeight: FontWeight.w900,
                                fontSize: 38,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 10,
            right: 10,
            child: Material(
              color: const Color(0x66000000),
              shape: const CircleBorder(),
              child: IconButton(
                tooltip: 'Refresh profile',
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded, color: Colors.white, size: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIdentity(Map<String, dynamic> profile) {
    final displayName = ((profile['displayName'] as String?) ?? '').trim().isEmpty
        ? (profile['username'] as String? ?? 'User')
        : (profile['displayName'] as String).trim();
    final age = profile['age'];
    final username = profile['username'] as String? ?? '';
    final isVerified = profile['isVerified'] == true;
    final tier = profile['rankTier'] as String?;
    final rank = profile['rank'] is num ? (profile['rank'] as num).toInt() : null;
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
            _OnlinePill(isOnline: profile['isOnline'] == true),
            if (location.isNotEmpty) _InfoPill(icon: Icons.place_outlined, label: location),
          ],
        ),
      ],
    );
  }

  Widget _buildStats(Map<String, dynamic> profile) {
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
              onTap: () => _open(const FollowListScreen(userId: 'me')),
            ),
          ),
          _statDivider(),
          Expanded(
            child: _StatColumn(
              label: 'Following',
              value: _asInt(profile['following']),
              onTap: () => _open(const FollowListScreen(userId: 'me', initialTab: 1)),
            ),
          ),
          _statDivider(),
          Expanded(
            child: _StatColumn(label: 'Profile views', value: _asInt(profile['profileViews'])),
          ),
        ],
      ),
    );
  }

  Widget _statDivider() {
    return Container(width: 1, height: 34, color: _cardBorder);
  }

  Widget _buildActions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _open(const EditProfileScreen()),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Edit profile', maxLines: 1, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _open(const ProfileGalleryScreen()),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Gallery', maxLines: 1, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => _open(const RelationshipStatusScreen()),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: const Icon(Icons.favorite_border_rounded),
          label: const Text('Relationship status'),
        ),
        const SizedBox(height: 10),
        if (_isManProfile(_profile))
          FilledButton.tonalIcon(
            key: const ValueKey('profile-coins'),
            onPressed: () => _open(const CoinBalanceScreen()),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.account_balance_wallet_outlined),
            label: const Text('Coins'),
          )
        else ...[
          FilledButton.tonalIcon(
            onPressed: () => _open(const WalletDashboardScreen()),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.account_balance_wallet_outlined),
            label: const Text('Coins & wallet'),
          ),
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            key: const ValueKey('profile-diamond-wallet'),
            onPressed: () => _open(const DiamondWalletScreen()),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: const Color(0xFFFFF8E1),
              foregroundColor: const Color(0xFF6B4A00),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.diamond_outlined),
            label: const Text('Diamonds & earnings', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
        if (context.read<PulseApi>().currentUser?['role'] == 'ADMIN') ...[
          const SizedBox(height: 10),
          FilledButton.icon(
            key: const ValueKey('profile-admin-dashboard'),
            onPressed: () => _open(const AdminDashboardScreen()),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: const Color(0xFFFFE600),
              foregroundColor: const Color(0xFF142133),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.admin_panel_settings_outlined),
            label: const Text('Economy admin dashboard', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
        const SizedBox(height: 10),
        FilledButton.tonalIcon(
          key: const ValueKey('profile-vip-membership'),
          onPressed: () => _open(const VipMembershipScreen()),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            backgroundColor: const Color(0xFFFFF4DC),
            foregroundColor: const Color(0xFF7A4E00),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: const Icon(Icons.workspace_premium_rounded),
          label: const Text('VIP Membership', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => _open(const RankingDashboardScreen()),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: const Icon(Icons.leaderboard_outlined),
          label: const Text('Rankings & leaderboards'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _open(const GiftStoreScreen()),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                icon: const Icon(Icons.card_giftcard_outlined, size: 18),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Gift store', maxLines: 1, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _open(const GiftHistoryScreen()),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                icon: const Icon(Icons.history_rounded, size: 18),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Gift history', maxLines: 1, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => _open(const ReceivedGiftsScreen()),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: const Icon(Icons.redeem_outlined),
          label: const Text('Received gifts'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => _open(const LiveRoomsScreen()),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            foregroundColor: const Color(0xFFE0245E),
            side: const BorderSide(color: Color(0xFFFFB3C8)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: const Icon(Icons.sensors_rounded),
          label: const Text('LIVE rooms & go live'),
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
          ? const Text(
              'No bio yet. Tap Edit profile to tell people a little about yourself.',
              style: TextStyle(color: _mutedText, height: 1.4),
            )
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
          ? const Text('No interests added yet.', style: TextStyle(color: _mutedText))
          : Wrap(
              spacing: 8,
              runSpacing: 8,
              children: interests
                  .map(
                    (interest) => Chip(
                      label: Text(interest),
                      backgroundColor: const Color(0xFFE9F6FE),
                      side: const BorderSide(color: Color(0xFFC2E3F6)),
                      labelStyle: const TextStyle(
                        color: Color(0xFF126696),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                  .toList(),
            ),
    );
  }

  Widget _buildRelationship(Map<String, dynamic> profile) {
    final status = profile['relationshipStatus'] as String?;
    final intent = profile['relationshipIntent'] as String?;
    final statusVisible = profile['relationshipStatusVisible'] != false;
    final intentVisible = profile['relationshipIntentVisible'] != false;

    return _sectionCard(
      title: 'Relationship',
      icon: Icons.favorite_border_rounded,
      trailing: TextButton(
        onPressed: () => _open(const RelationshipStatusScreen()),
        child: const Text('Manage'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _RelationshipRow(
            icon: Icons.people_alt_outlined,
            label: 'Relationship status',
            value: status ?? 'Not set',
            isVisible: statusVisible,
          ),
          const Divider(height: 16, color: _cardBorder),
          _RelationshipRow(
            icon: Icons.favorite_outline_rounded,
            label: 'Relationship intentions',
            value: intent ?? 'Not set',
            isVisible: intentVisible,
          ),
          if (!statusVisible || !intentVisible) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F5F9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.visibility_off_outlined, size: 16, color: Color(0xFF6B7280)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Fields marked Hidden are only visible to you. Other people will not see them on your profile.',
                      style: TextStyle(color: Color(0xFF5E6470), fontSize: 12.5, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGallery(Map<String, dynamic> profile) {
    final items = _galleryItems(profile);
    final avatarUrl = profile['avatarUrl'] as String?;
    final coverUrl = profile['coverUrl'] as String?;
    final visibility = _visibilityLabel(profile['galleryVisibility']);
    final preview = items.take(6).toList();
    final extra = items.length - preview.length;

    return _sectionCard(
      title: 'Gallery',
      icon: Icons.photo_library_outlined,
      trailing: TextButton(
        onPressed: () => _open(const ProfileGalleryScreen()),
        child: const Text('Manage'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            items.isEmpty
                ? 'Gallery privacy: $visibility'
                : '${items.length} ${items.length == 1 ? 'item' : 'items'} · Gallery privacy: $visibility',
            style: const TextStyle(color: _mutedText, fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFFF2FAFE),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFC7E6F7)),
              ),
              child: Column(
                children: [
                  const Icon(Icons.add_photo_alternate_outlined, color: _primary, size: 32),
                  const SizedBox(height: 8),
                  const Text(
                    'Your gallery is empty',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Upload photos and videos to bring your profile to life.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _mutedText, fontSize: 12.5, height: 1.35),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: () => _open(const ProfileGalleryScreen()),
                    icon: const Icon(Icons.upload_rounded),
                    label: const Text('Open gallery'),
                  ),
                ],
              ),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: preview.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 0.8,
              ),
              itemBuilder: (context, index) {
                final item = preview[index];
                final isPhoto = item['type'] != 'VIDEO';
                final url = item['url'] as String?;
                final isAvatar = isPhoto && url != null && url == avatarUrl;
                final isCover = isPhoto && url != null && url == coverUrl;
                final showMore = extra > 0 && index == preview.length - 1;

                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _open(const ProfileGalleryScreen()),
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
                              icon: isAvatar ? Icons.account_circle_rounded : Icons.panorama_rounded,
                            ),
                          ),
                        if (showMore)
                          Container(
                            color: const Color(0x99000000),
                            alignment: Alignment.center,
                            child: Text(
                              '+$extra',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildAccount(Map<String, dynamic> profile) {
    final since = _memberSince(profile['memberSince']);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (since.isNotEmpty) ...[
            Row(
              children: [
                const Icon(Icons.calendar_month_outlined, size: 18, color: _mutedText),
                const SizedBox(width: 8),
                Text(
                  'Member since $since',
                  style: const TextStyle(color: _mutedText, fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          OutlinedButton.icon(
            onPressed: _confirmSignOut,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              foregroundColor: const Color(0xFFD14343),
              side: const BorderSide(color: Color(0xFFF0C9C9)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }
}

class _OnlinePill extends StatelessWidget {
  const _OnlinePill({required this.isOnline});

  final bool isOnline;

  @override
  Widget build(BuildContext context) {
    final color = isOnline ? const Color(0xFF1E8E55) : const Color(0xFF6B7280);
    final background = isOnline ? const Color(0xFFE3F7EC) : const Color(0xFFF0F1F5);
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
            isOnline ? 'Online now' : 'Offline',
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
        Text(
          '$value',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
        ),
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

class _RelationshipRow extends StatelessWidget {
  const _RelationshipRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.isVisible,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool isVisible;

  @override
  Widget build(BuildContext context) {
    final badgeColor = isVisible ? const Color(0xFF1E8E55) : const Color(0xFF6B7280);
    final badgeBackground = isVisible ? const Color(0xFFEAF7EF) : const Color(0xFFF1F1F5);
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
              Text(
                value,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: isVisible ? const Color(0xFF1B1D25) : const Color(0xFF5E6470),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: badgeBackground,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isVisible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                size: 13,
                color: badgeColor,
              ),
              const SizedBox(width: 4),
              Text(
                isVisible ? 'Public' : 'Hidden',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: badgeColor),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
