import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/person_widgets.dart';
import 'chat_thread_screen.dart';
import 'user_profile_screen.dart';

/// Page 14 — Search users by username, country, city, age, gender or interests.
class UserSearchScreen extends StatefulWidget {
  const UserSearchScreen({super.key});

  @override
  State<UserSearchScreen> createState() => _UserSearchScreenState();
}

class _UserSearchScreenState extends State<UserSearchScreen> {
  final _username = TextEditingController();
  final _age = TextEditingController();
  Map<String, dynamic>? _options;
  bool _loadingOptions = true;

  String? _country;
  String? _city;
  String? _gender;
  final Set<String> _interests = {};

  bool _searching = false;
  bool _searched = false;
  String? _error;
  List<Map<String, dynamic>> _results = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_options == null && _loadingOptions) _loadOptions();
  }

  @override
  void dispose() {
    _username.dispose();
    _age.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    try {
      final options = await context.read<PulseApi>().getDiscoveryOptions();
      if (mounted) setState(() => _options = options);
    } catch (_) {
      // Non-fatal: text/age/gender search still works without dropdown data.
    }
    if (mounted) setState(() => _loadingOptions = false);
  }

  Future<void> _search() async {
    if (_searching) return;
    final ageText = _age.text.trim();
    final age = ageText.isEmpty ? null : int.tryParse(ageText);
    if (ageText.isNotEmpty && (age == null || age < 18 || age > 90)) {
      setState(() => _error = 'Age must be between 18 and 90');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final response = await context.read<PulseApi>().searchUsers(
            username: _username.text.trim().isEmpty ? null : _username.text.trim(),
            country: _country,
            city: _city,
            age: age,
            gender: _gender,
            interests: _interests.isEmpty ? null : _interests.toList(),
          );
      if (!mounted) return;
      final items = (response['items'] as List<dynamic>? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      setState(() {
        _results = items;
        _searched = true;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Search failed. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _clear() {
    setState(() {
      _username.clear();
      _age.clear();
      _country = null;
      _city = null;
      _gender = null;
      _interests.clear();
      _results = const [];
      _searched = false;
      _error = null;
    });
  }

  Future<void> _openChat(Map<String, dynamic> user) async {
    try {
      final conversation = await context.read<PulseApi>().startConversation(user['id'] as String);
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => ChatThreadScreen(conversation: conversation)),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open a conversation')),
        );
      }
    }
  }

  void _openProfile(Map<String, dynamic> user) {
    final username = user['username'] as String?;
    if (username == null || username.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => UserProfileScreen(username: username)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final options = _options ?? const <String, dynamic>{};
    final countries = (options['countries'] as List<dynamic>? ?? const []).cast<String>();
    final cities = (options['cities'] as List<dynamic>? ?? const []).cast<String>();
    final genders = (options['genders'] as List<dynamic>? ?? const []).cast<String>();
    final interests = (options['interests'] as List<dynamic>? ?? const []).cast<String>();
    final genderOptions = genders.isNotEmpty ? genders : const ['Woman', 'Man', 'Non-binary'];

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF7F8FC),
        title: const Text('Search users'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          const Text(
            'Find people by username, country, city, age, gender or interests.',
            style: TextStyle(color: Color(0xFF6B7079)),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _username,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: const InputDecoration(
              labelText: 'Username',
              hintText: 'e.g. test001',
              prefixIcon: Icon(Icons.alternate_email_rounded),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _country,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Country',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Any')),
                    ...countries.map((code) => DropdownMenuItem(value: code, child: Text(code))),
                  ],
                  onChanged: (value) => setState(() => _country = value),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _city,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'City',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Any')),
                    ...cities.map((city) => DropdownMenuItem(value: city, child: Text(city))),
                  ],
                  onChanged: (value) => setState(() => _city = value),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 120,
                child: TextField(
                  controller: _age,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Age',
                    hintText: 'Any',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('Any'),
                        selected: _gender == null,
                        onSelected: (_) => setState(() => _gender = null),
                      ),
                      ...genderOptions.map(
                        (gender) => ChoiceChip(
                          label: Text(gender),
                          selected: _gender == gender,
                          onSelected: (_) =>
                              setState(() => _gender = _gender == gender ? null : gender),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text('Interests', style: TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          if (_loadingOptions && interests.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: interests.map((interest) {
                final selected = _interests.contains(interest);
                return FilterChip(
                  label: Text(interest),
                  selected: selected,
                  onSelected: (value) => setState(() {
                    if (value) {
                      _interests.add(interest);
                    } else {
                      _interests.remove(interest);
                    }
                  }),
                );
              }).toList(),
            ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Color(0xFFD93025), fontWeight: FontWeight.w700)),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _searching ? null : _search,
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                  icon: _searching
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.search_rounded),
                  label: const Text('Search'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: _searching ? null : _clear,
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                child: const Text('Clear'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_searched) ...[
            Text(
              _results.isEmpty ? 'No users found' : '${_results.length} ${_results.length == 1 ? 'user' : 'users'} found',
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
            ),
            const SizedBox(height: 10),
            if (_results.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 30),
                child: Center(
                  child: Text(
                    'Try fewer filters or a different spelling.',
                    style: TextStyle(color: Color(0xFF777C86)),
                  ),
                ),
              )
            else
              ..._results.map(
                (user) => PersonResultTile(
                  user: user,
                  onTap: () => showPersonSheet(
                    context,
                    user,
                    onMessage: () => _openChat(user),
                    onViewProfile: () => _openProfile(user),
                  ),
                  onMessage: () => _openChat(user),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
