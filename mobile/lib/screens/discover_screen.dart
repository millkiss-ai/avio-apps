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
    setState(() => _users = context.read<PulseApi>().getDiscover(_search.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          TextField(
            controller: _search,
            onSubmitted: (_) => _searchUsers(),
            decoration: InputDecoration(
              hintText: 'Search people',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(onPressed: _searchUsers, icon: const Icon(Icons.arrow_forward)),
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
                      title: Text(profile?['displayName'] ?? user['username']),
                      subtitle: Text('@${user['username']}'),
                      trailing: FilledButton.tonal(
                        onPressed: () => context.read<PulseApi>().follow(user['id']),
                        child: const Text('Follow'),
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
