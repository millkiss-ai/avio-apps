import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

Uint8List? decodeAvatarBytes(Map<String, dynamic>? profile) {
  final avatar = profile?['avatarUrl'] as String?;
  if (avatar == null || !avatar.startsWith('data:image')) return null;
  try {
    return base64Decode(avatar.split(',').last);
  } catch (_) {
    return null;
  }
}

Color rankColor(String? tier) {
  switch (tier) {
    case 'Diamond':
      return const Color(0xFF2AA4E8);
    case 'Platinum':
      return const Color(0xFF2E9E9E);
    case 'Gold':
      return const Color(0xFFD99700);
    case 'Silver':
      return const Color(0xFF6B7785);
    case 'Bronze':
      return const Color(0xFFA9652F);
    default:
      return const Color(0xFF8A9099);
  }
}

class RankBadge extends StatelessWidget {
  const RankBadge({super.key, required this.tier, this.rank, this.compact = false});

  final String? tier;
  final int? rank;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = rankColor(tier);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: compact ? 4 : 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.verified_user_rounded, size: compact ? 13 : 15, color: color),
          const SizedBox(width: 4),
          Text(
            rank == null ? (tier ?? 'Newcomer') : '${tier ?? 'Newcomer'} · $rank',
            style: TextStyle(
              color: color,
              fontSize: compact ? 11.5 : 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    this.user,
    this.avatarUrl,
    this.displayName,
    this.radius = 28,
    this.showOnlineDot = true,
  });

  final Map<String, dynamic>? user;
  final String? avatarUrl;
  final String? displayName;
  final double radius;
  final bool showOnlineDot;

  @override
  Widget build(BuildContext context) {
    final profile = user?['profile'] as Map<String, dynamic>? ?? const {};
    final name = displayName ?? (profile['displayName'] as String?) ?? (user?['username'] as String?) ?? '?';
    final rawAvatar = avatarUrl ?? profile['avatarUrl'] as String?;
    Uint8List? bytes;
    if (rawAvatar != null && rawAvatar.startsWith('data:image')) {
      try {
        bytes = base64Decode(rawAvatar.split(',').last);
      } catch (_) {
        bytes = null;
      }
    } else {
      bytes = decodeAvatarBytes(profile);
    }
    final isOnline = user?['isOnline'] == true;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        CircleAvatar(
          radius: radius,
          backgroundColor: const Color(0xFFE2F3FC),
          backgroundImage: bytes != null ? MemoryImage(bytes) : null,
          child: bytes == null
              ? Text(
                  name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
                  style: TextStyle(
                    color: const Color(0xFF15618F),
                    fontWeight: FontWeight.w900,
                    fontSize: radius * 0.8,
                  ),
                )
              : null,
        ),
        if (showOnlineDot && isOnline)
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: radius * 0.5,
              height: radius * 0.5,
              decoration: BoxDecoration(
                color: const Color(0xFF34C77B),
                shape: BoxShape.circle,
                border: Border.all(color: Theme.of(context).colorScheme.surface, width: 2.5),
              ),
            ),
          ),
      ],
    );
  }
}

/// Large rounded photo area for result cards; falls back to a gradient tile.
class PersonPhoto extends StatelessWidget {
  const PersonPhoto({super.key, required this.user, this.height});

  final Map<String, dynamic> user;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final profile = user['profile'] as Map<String, dynamic>? ?? const {};
    final bytes = decodeAvatarBytes(profile);
    final photo = Container(
      decoration: BoxDecoration(
        gradient: bytes == null
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF2AA4E8), Color(0xFF7CCBF5), Color(0xFFFFD95A)],
              )
            : null,
      ),
      child: bytes == null
          ? const Center(
              child: Icon(Icons.person_rounded, size: 150, color: Colors.white38),
            )
          : Image.memory(bytes, fit: BoxFit.cover, width: double.infinity, height: double.infinity),
    );
    if (height == null) return photo;
    return SizedBox(height: height, width: double.infinity, child: photo);
  }
}

const _tagPalette = <(Color, Color)>[
  (Color(0xFFFFE1EC), Color(0xFFD6336C)),
  (Color(0xFFFFE8D4), Color(0xFFC2570C)),
  (Color(0xFFDDF8EC), Color(0xFF0F8A5F)),
  (Color(0xFFE9E4FF), Color(0xFF5B45D6)),
  (Color(0xFFDDF1FF), Color(0xFF126696)),
];

List<String> _interestsOf(Map<String, dynamic> profile, List<String> shared) {
  final all = (profile['interests'] as List<dynamic>? ?? const []).whereType<String>().toList();
  final ordered = <String>[...shared.where(all.contains), ...all.where((i) => !shared.contains(i))];
  return ordered.take(3).toList();
}

/// SOYO-style discovery card used by Discover and Search Users: a bright
/// blue-outlined rounded card with avatar + online dot, name, real rank badge,
/// location/distance pill, colourful interest tags and a "Hi" quick action.
class PersonResultTile extends StatelessWidget {
  const PersonResultTile({
    super.key,
    required this.user,
    required this.onTap,
    required this.onMessage,
    this.onSayHi,
  });

  final Map<String, dynamic> user;
  final VoidCallback onTap;
  final VoidCallback onMessage;

  /// When provided, the Hi bubble sends a real greeting instead of just opening
  /// the conversation.
  final VoidCallback? onSayHi;

  @override
  Widget build(BuildContext context) {
    final profile = user['profile'] as Map<String, dynamic>? ?? const {};
    final name = (profile['displayName'] as String?) ?? (user['username'] as String?) ?? 'User';
    final age = profile['age'];
    final country = user['country'] as String?;
    final city = profile['location'] as String?;
    final distance = profile['distanceKm'];
    final tier = profile['rankTier'] as String?;
    final rank = profile['rank'] is num ? (profile['rank'] as num).toInt() : null;
    final shared = (user['sharedInterests'] as List<dynamic>? ?? const []).cast<String>();
    final interests = _interestsOf(profile, shared);
    final score = user['matchScore'] is num ? (user['matchScore'] as num).toInt() : 0;
    final vipBadge = user['vipBadge'] as String?;
    final location = [country, city].whereType<String>().where((part) => part.isNotEmpty).join(' · ');
    final distanceLabel = distance is num
        ? '${distance < 10 ? distance.toStringAsFixed(1) : distance.round()} km'
        : location;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFF2AA4E8), width: 1.6),
        boxShadow: const [
          BoxShadow(color: Color(0x142A6FA8), blurRadius: 14, offset: Offset(0, 6)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PersonAvatar(user: user, radius: 25),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              age != null ? '$name, $age' : name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 15.5,
                                color: Color(0xFF142133),
                              ),
                            ),
                          ),
                          if (profile['isVerified'] == true) ...[
                            const SizedBox(width: 3),
                            const Icon(Icons.verified_rounded, size: 15, color: Color(0xFF1E8FD5)),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (tier != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFDDF8EC),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.military_tech_rounded, size: 12, color: Color(0xFF0F8A5F)),
                                  const SizedBox(width: 2),
                                  Text(
                                    rank == null ? tier : '$tier · $rank',
                                    style: const TextStyle(
                                      color: Color(0xFF0F8A5F),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (vipBadge != null && vipBadge.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(colors: [Color(0xFF6C4CE0), Color(0xFFB06BFF)]),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                vipBadge,
                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900),
                              ),
                            ),
                          if (user['isOnline'] == true)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Icon(Icons.circle, size: 7, color: Color(0xFF22C55E)),
                                SizedBox(width: 3),
                                Text(
                                  'Online',
                                  style: TextStyle(color: Color(0xFF0F8A5F), fontSize: 11, fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                          if (score > 0)
                            Text(
                              '$score% match',
                              style: const TextStyle(color: Color(0xFF1687C9), fontSize: 11, fontWeight: FontWeight.w800),
                            ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (distanceLabel.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFF8A3D),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.near_me_rounded, size: 11, color: Colors.white),
                                  const SizedBox(width: 3),
                                  Text(
                                    distanceLabel,
                                    style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ),
                          for (var i = 0; i < interests.length; i++)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: _tagPalette[i % _tagPalette.length].$1,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                interests[i],
                                style: TextStyle(
                                  color: _tagPalette[i % _tagPalette.length].$2,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (shared.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Shared: ${shared.join(', ')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Color(0xFF1687C9), fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        width: 58,
                        height: 62,
                        child: PersonPhoto(user: user),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Material(
                      color: const Color(0xFF2AA4E8),
                      borderRadius: BorderRadius.circular(99),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: ValueKey('say-hi-${user['id']}'),
                        onTap: onSayHi ?? onMessage,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.waving_hand_rounded, size: 13, color: Colors.white),
                              SizedBox(width: 4),
                              Text(
                                'Hi',
                                style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet with a complete profile and a primary Message action.
Future<void> showPersonSheet(
  BuildContext context,
  Map<String, dynamic> user, {
  required Future<void> Function() onMessage,
  required VoidCallback onViewProfile,
}) {
  final profile = user['profile'] as Map<String, dynamic>? ?? const {};
  final name = (profile['displayName'] as String?) ?? (user['username'] as String?) ?? 'User';
  final age = profile['age'];
  final interests = (profile['interests'] as List<dynamic>? ?? const []).cast<String>();
  final shared = (user['sharedInterests'] as List<dynamic>? ?? const []).cast<String>();
  final isOnline = user['isOnline'] == true;
  final rankTier = profile['rankTier'] as String?;
  final rank = profile['rank'] as int?;

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (sheetContext, scrollController) {
          return ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: PersonPhoto(user: user, height: 260),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      age != null ? '$name, $age' : name,
                      style: Theme.of(sheetContext).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                  ),
                  if (isOnline)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE3F7EC),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Online',
                        style: TextStyle(color: Color(0xFF1E8E55), fontWeight: FontWeight.w800),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '@${user['username'] ?? ''}',
                style: const TextStyle(color: Color(0xFF777C86), fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (rankTier != null) RankBadge(tier: rankTier, rank: rank),
                  if ((user['country'] as String?)?.isNotEmpty == true)
                    _InfoChip(icon: Icons.public_rounded, label: '${user['country']}'),
                  if ((profile['location'] as String?)?.isNotEmpty == true)
                    _InfoChip(icon: Icons.location_on_outlined, label: '${profile['location']}'),
                  if (profile['relationshipIntent'] != null)
                    _InfoChip(
                      icon: Icons.favorite_outline_rounded,
                      label: '${profile['relationshipIntent']}',
                    ),
                  if (profile['relationshipStatus'] != null)
                    _InfoChip(
                      icon: Icons.people_alt_outlined,
                      label: '${profile['relationshipStatus']}',
                    ),
                ],
              ),
              if ((profile['biography'] as String?)?.trim().isNotEmpty == true) ...[
                const SizedBox(height: 16),
                Text(
                  'About',
                  style: Theme.of(sheetContext).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 6),
                Text('${profile['biography']}', style: const TextStyle(height: 1.4)),
              ],
              if (interests.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Interests',
                  style: Theme.of(sheetContext).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: interests.map((interest) {
                    final isShared = shared.contains(interest);
                    return Chip(
                      label: Text(isShared ? '$interest · shared' : interest),
                      backgroundColor: isShared ? const Color(0xFFDFF2FC) : null,
                      side: BorderSide(
                        color: isShared ? const Color(0xFF2AA4E8) : const Color(0xFFDDE0E6),
                      ),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  onViewProfile();
                },
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                icon: const Icon(Icons.person_outline_rounded),
                label: const Text('View profile'),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () async {
                  Navigator.pop(sheetContext);
                  await onMessage();
                },
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                icon: const Icon(Icons.chat_bubble_rounded),
                label: Text('Message $name'),
              ),
            ],
          );
        },
      );
    },
  );
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.label});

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
