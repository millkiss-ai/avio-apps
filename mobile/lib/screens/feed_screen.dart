import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import 'dart:convert';
import '../api/pulse_api.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  Future<List<dynamic>>? _profiles;
  Uint8List? _savedProfilePhoto;
  int _profileIndex = 0;
  String _intent = 'All';
  bool _liked = false;
  bool _passed = false;
  double _distance = 25;
  RangeValues _ageRange = const RangeValues(18, 35);
  final _search = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _profiles ??= context.read<PulseApi>().getDiscover();
    _restoreSavedPhoto();
  }

  Future<void> _restoreSavedPhoto() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getString('profile_photo_base64');
    if (encoded == null || !mounted) return;
    final photo = base64Decode(encoded);
    if (!mounted) return;
    setState(() => _savedProfilePhoto = photo);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final profiles = context.read<PulseApi>().getDiscover(
      _search.text.trim().isEmpty ? null : _search.text.trim(),
    );
    setState(() {
      _profileIndex = 0;
      _profiles = profiles;
    });
  }

  void _nextProfile(List<dynamic> profiles) {
    if (profiles.isEmpty) return;
    setState(() {
      _profileIndex = (_profileIndex + 1) % profiles.length;
      _liked = false;
      _passed = false;
    });
  }

  Future<void> _like(List<dynamic> profiles) async {
    if (profiles.isEmpty) return;
    setState(() => _liked = true);
    final user = profiles[_profileIndex] as Map<String, dynamic>;
    await context.read<PulseApi>().follow(user['id'] as String);
    await Future<void>.delayed(const Duration(milliseconds: 220));
    _nextProfile(profiles);
  }

  void _pass(List<dynamic> profiles) {
    setState(() => _passed = true);
    Future<void>.delayed(const Duration(milliseconds: 220), () => _nextProfile(profiles));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLowest,
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Discover',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFF5F9FF), Color(0xFFE7F1FF)],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFBED3EC), width: 1),
                  boxShadow: const [
                    BoxShadow(color: Color(0x1A315D86), blurRadius: 8, offset: Offset(0, 3)),
                  ],
                ),
                child: IconButton(
                  tooltip: 'Safety center',
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Safety center: verify, report, or block from a profile')),
                    );
                  },
                  icon: const Icon(
                    Icons.health_and_safety_rounded,
                    color: Color(0xFF3A78B8),
                    size: 25,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFF8F7FC), Color(0xFFEAE7F3)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFD7D2E6), width: 1),
                  boxShadow: const [
                    BoxShadow(color: Color(0x14191636), blurRadius: 8, offset: Offset(0, 3)),
                  ],
                ),
                child: IconButton(
                  tooltip: 'Discovery filters',
                  onPressed: _showFilters,
                  icon: const Icon(
                    Icons.tune_rounded,
                    color: Color(0xFF5B4C74),
                    size: 25,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: ['All', 'For you', 'Nearby', 'New'].map((label) {
                final selected = _intent == label;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(label),
                    selected: selected,
                    onSelected: (_) => setState(() => _intent = label),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),
          FutureBuilder<List<dynamic>>(
            future: _profiles,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(padding: EdgeInsets.only(top: 80), child: Center(child: CircularProgressIndicator()));
              }
              if (snapshot.hasError) {
                return const Padding(padding: EdgeInsets.only(top: 80), child: Center(child: Text('Could not load profiles')));
              }
              final profiles = snapshot.data ?? [];
              if (profiles.isEmpty) {
                return const Padding(padding: EdgeInsets.only(top: 80), child: Center(child: Text('No matches nearby')));
              }
              final user = profiles[_profileIndex % profiles.length] as Map<String, dynamic>;
              final profile = user['profile'] as Map<String, dynamic>? ?? {};
              final name = profile['displayName'] as String? ?? user['username'] as String;
              final age = profile['age'];
              final distance = profile['distanceKm'];
              final relationshipStatus =
                  profile['relationshipStatus'] as String? ?? 'Single';
              final currentUserId = context.read<PulseApi>().currentUser?['id'];
              final showSavedProfilePhoto =
                  currentUserId == user['id'] && _savedProfilePhoto != null;
              final serverAvatar = profile['avatarUrl'] as String?;
              Uint8List? serverPhoto;
              if (serverAvatar != null && serverAvatar.startsWith('data:image')) {
                serverPhoto = base64Decode(serverAvatar.split(',').last);
              }
              final showServerProfilePhoto =
                  currentUserId == user['id'] && serverPhoto != null;
              final profilePhoto = showServerProfilePhoto
                  ? serverPhoto
                  : showSavedProfilePhoto
                      ? _savedProfilePhoto
                      : null;
              return Column(
                children: [
                  AnimatedScale(
                    scale: _liked || _passed ? 0.96 : 1,
                    duration: const Duration(milliseconds: 180),
                    child: Card(
                      clipBehavior: Clip.antiAlias,
                      elevation: 4,
                      shadowColor: Colors.black26,
                      child: AspectRatio(
                        aspectRatio: 0.78,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Container(
                              decoration: profilePhoto == null
                                  ? const BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [Color(0xFF4A3B78), Color(0xFF7B68B8), Color(0xFFE0A6A8)],
                                      ),
                                    )
                                  : null,
                              child: profilePhoto == null
                                  ? const Center(
                                      child: Icon(Icons.person_rounded, size: 190, color: Colors.white38),
                                    )
                                  : Image.memory(
                                      profilePhoto,
                                      fit: BoxFit.cover,
                                      width: double.infinity,
                                      height: double.infinity,
                                    ),
                            ),
                            Container(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  stops: [0.45, 1],
                                  colors: [Colors.transparent, Colors.black87],
                                ),
                              ),
                            ),
                            Positioned(
                              top: 14,
                              right: 14,
                              child: FilledButton.icon(
                                onPressed: () {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Say Hi sent to $name')),
                                  );
                                },
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFFFFB900),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                  elevation: 4,
                                ),
                                icon: const Icon(Icons.chat_bubble_rounded, size: 19),
                                label: const Text(
                                  'Hi',
                                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 16,
                              right: 16,
                              bottom: 14,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${name.toLowerCase()}, ${age ?? 27}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w900,
                                          height: 1,
                                        ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFECCCF7),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              relationshipStatus,
                                              style: const TextStyle(
                                                color: Colors.black,
                                                fontSize: 18,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFB6F29A),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          '> ${distance ?? 500} km',
                                          style: const TextStyle(
                                            color: Colors.black,
                                            fontSize: 17,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF5A768),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: const Text(
                                          'Active',
                                          style: TextStyle(
                                            color: Colors.black,
                                            fontSize: 17,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _ActionButton(
                        icon: Icons.undo,
                        color: Colors.amber,
                        onTap: () {
                          setState(() => _profileIndex = (_profileIndex - 1) < 0 ? profiles.length - 1 : _profileIndex - 1);
                        },
                      ),
                      _ActionButton(
                        icon: Icons.close,
                        color: Colors.red,
                        onTap: () => _pass(profiles),
                      ),
                      _ActionButton(
                        icon: Icons.star,
                        color: const Color(0xFF5EA7FF),
                        onTap: () => _like(profiles),
                      ),
                      _ActionButton(
                        icon: Icons.favorite,
                        color: const Color(0xFF4CC38A),
                        onTap: () => _like(profiles),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
        ),
      ),
    );
  }

  void _showFilters() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Discovery preferences', style: Theme.of(sheetContext).textTheme.titleLarge),
            const SizedBox(height: 16),
            const Text('Maximum distance'),
            Slider(
              value: _distance,
              min: 5,
              max: 100,
              divisions: 19,
              label: '${_distance.round()} km',
              onChanged: (value) => setSheetState(() => _distance = value),
            ),
            const Text('Age range'),
            RangeSlider(
              values: _ageRange,
              min: 18,
              max: 60,
              onChanged: (values) => setSheetState(() => _ageRange = values),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => Navigator.pop(sheetContext),
              child: const SizedBox(width: double.infinity, child: Center(child: Text('Apply filters'))),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.icon, required this.color, required this.onTap});

  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(34),
      child: Container(
        width: 58,
        height: 58,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          shape: BoxShape.circle,
          border: Border.all(color: color.withValues(alpha: 0.45), width: 2),
          boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 3))],
        ),
        child: Icon(icon, color: color, size: 28),
      ),
    );
  }
}
