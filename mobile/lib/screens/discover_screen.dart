import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:provider/provider.dart';
import '../api/pulse_api.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _search = TextEditingController();
  Future<List<dynamic>>? _users;
  Uint8List? _savedProfilePhoto;
  String _category = 'Recommended';
  String? _countryFilter;
  int _ageMin = 18;
  int _ageMax = 90;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _users ??= context.read<PulseApi>().getDiscover();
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

  void _searchUsers() {
    setState(() => _users = _loadUsers());
  }

  void _openFilters() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Discovery filters',
                style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _countryFilter,
                decoration: const InputDecoration(
                  labelText: 'Country',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: null, child: Text('Any country')),
                  DropdownMenuItem(value: 'US', child: Text('United States')),
                  DropdownMenuItem(value: 'GB', child: Text('United Kingdom')),
                  DropdownMenuItem(value: 'NG', child: Text('Nigeria')),
                  DropdownMenuItem(value: 'GH', child: Text('Ghana')),
                  DropdownMenuItem(value: 'CA', child: Text('Canada')),
                  DropdownMenuItem(value: 'AU', child: Text('Australia')),
                ],
                onChanged: (value) => setSheetState(() => _countryFilter = value),
              ),
              const SizedBox(height: 16),
              Text('Age range: $_ageMin–$_ageMax'),
              RangeSlider(
                values: RangeValues(_ageMin.toDouble(), _ageMax.toDouble()),
                min: 18,
                max: 90,
                divisions: 72,
                onChanged: (values) => setSheetState(() {
                  _ageMin = values.start.round();
                  _ageMax = values.end.round();
                }),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  setState(() => _users = _loadUsers());
                },
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                child: const Text('Apply filters'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<List<dynamic>> _loadUsers() {
    final sort = _category == 'New' ? 'new' : 'recommended';
    return context.read<PulseApi>().getDiscover(
      _search.text.trim().isEmpty ? null : _search.text.trim(),
      sort,
      _countryFilter,
      _ageMin,
      _ageMax,
      _category == 'Online',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: ['Recommended', 'New', 'Online', 'Nearby', 'Popular'].map((category) {
                final selected = _category == category;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(category),
                    selected: selected,
                    onSelected: (_) {
                      setState(() {
                        _category = category;
                        _users = _loadUsers();
                      });
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _search,
            onSubmitted: (_) => _searchUsers(),
            decoration: InputDecoration(
              hintText: 'Search people',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Discovery filters',
                    onPressed: _openFilters,
                    icon: const Icon(Icons.tune_rounded),
                  ),
                  IconButton(onPressed: _searchUsers, icon: const Icon(Icons.arrow_forward)),
                ],
              ),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: FutureBuilder<List<dynamic>>(
              future: _users,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) return const Center(child: Text('Could not load users'));
                final users = snapshot.data ?? [];
                if (users.isEmpty) return const Center(child: Text('No people found'));
                return ListView.separated(
                  itemCount: users.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final user = users[index] as Map<String, dynamic>;
                    final profile = user['profile'] as Map<String, dynamic>?;
                    final currentUserId = context.read<PulseApi>().currentUser?['id'];
                    final isCurrentUser = currentUserId == user['id'];
                    final serverAvatar = profile?['avatarUrl'] as String?;
                    Uint8List? serverImage;
                    if (serverAvatar != null && serverAvatar.startsWith('data:image')) {
                      serverImage = base64Decode(serverAvatar.split(',').last);
                    }
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundImage: serverImage != null
                            ? MemoryImage(serverImage)
                            : isCurrentUser && _savedProfilePhoto != null
                                ? MemoryImage(_savedProfilePhoto!)
                            : null,
                        child: serverImage != null || (isCurrentUser && _savedProfilePhoto != null)
                            ? null
                            : const Icon(Icons.person),
                      ),
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              '${profile?['displayName'] ?? user['username']}${profile != null && profile['age'] != null ? ', ${profile['age']}' : ''}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w900),
                            ),
                          ),
                          if (profile?['isVerified'] == true) ...[
                            const SizedBox(width: 5),
                            const Icon(Icons.verified_rounded, size: 17, color: Color(0xFF6DCCFF)),
                          ],
                        ],
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('@${user['username']}'),
                          Text(
                            '${user['country'] ?? 'Unknown'}  •  Level ${1 + (index % 12)}',
                            style: const TextStyle(color: Color(0xFF777C86)),
                          ),
                        ],
                      ),
                      trailing: PopupMenuButton<String>(
                        tooltip: 'Profile actions',
                        onSelected: (action) {
                          if (action == 'follow') {
                            context.read<PulseApi>().follow(user['id']);
                          } else if (action == 'message') {
                            context.read<PulseApi>().startConversation(user['id']);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Conversation opened from Chats')),
                            );
                          } else {
                            showDialog<void>(
                              context: context,
                              builder: (dialogContext) => AlertDialog(
                                title: Text(profile?['displayName'] ?? user['username']),
                                content: Text(
                                  '${profile?['biography'] ?? 'No biography'}\n\n'
                                  'Country: ${user['country'] ?? 'Unknown'}\n'
                                  'Age: ${profile?['age'] ?? 'Unknown'}',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(dialogContext),
                                    child: const Text('Close'),
                                  ),
                                  FilledButton(
                                    onPressed: () {
                                      Navigator.pop(dialogContext);
                                      context.read<PulseApi>().startConversation(user['id']);
                                    },
                                    child: const Text('Message'),
                                  ),
                                ],
                              ),
                            );
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'follow', child: Text('Follow')),
                          PopupMenuItem(value: 'message', child: Text('Send message')),
                          PopupMenuItem(value: 'visit', child: Text('View profile')),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
