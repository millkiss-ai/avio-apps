import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';

const _muted = Color(0xFF777C86);
const _primary = Color(0xFF2AA4E8);

/// Page 52 — Blocked Users: list, unblock.
class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  final List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  bool _hasMore = false;
  int _skip = 0;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) setState(() { _loading = true; _error = null; });
    try {
      final data = await context.read<PulseApi>().getBlockedUsers(take: 20, skip: _skip);
      if (!mounted) return;
      final items = (data['items'] as List? ?? const []).whereType<Map<String, dynamic>>().toList();
      setState(() {
        _items.clear();
        _items.addAll(items);
        _skip = items.length;
        _hasMore = data['hasMore'] == true;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = e; });
    }
  }

  Future<void> _unblock(String userId) async {
    try {
      await context.read<PulseApi>().unblockUser(userId);
      if (!mounted) return;
      setState(() => _items.removeWhere((i) => i['blockedId'] == userId));
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('User unblocked')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(pulseErrorMessage(e, fallback: 'Could not unblock user.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Blocked users')),
      body: _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _items.isEmpty
          ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.error_outline_rounded, color: _muted, size: 48),
              const SizedBox(height: 12),
              Text(pulseErrorMessage(_error!, fallback: 'Could not load blocked users.')),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _load, child: const Text('Try again')),
            ]))
          : _items.isEmpty
          ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.block_rounded, color: _muted, size: 48),
              const SizedBox(height: 12),
              const Text('No blocked users', style: TextStyle(color: _muted)),
            ]))
          : ListView.separated(
              itemCount: _items.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final item = _items[index];
                final name = item['displayName'] as String? ?? item['username'] as String? ?? 'User';
                final avatar = item['avatarUrl'] as String?;
                return ListTile(
                  leading: CircleAvatar(
                    backgroundImage: avatar != null ? NetworkImage(avatar) : null,
                    child: avatar == null ? const Icon(Icons.person_rounded) : null,
                  ),
                  title: Text(name),
                  subtitle: Text('@${item['username']}', style: TextStyle(color: _muted, fontSize: 12)),
                  trailing: TextButton(
                    onPressed: () => _unblock(item['blockedId'] as String),
                    child: const Text('Unblock'),
                  ),
                );
              },
            ),
    );
  }
}
