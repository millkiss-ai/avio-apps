import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/pulse_api.dart';
import 'auth_screen.dart';
import 'main_shell.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF65BCE8), Color(0xFF4A99D1)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
            child: Column(
              children: [
                const Spacer(),
                Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF55A),
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: const Center(
                    child: Text(
                      'P',
                      style: TextStyle(
                        color: Color(0xFF202038),
                        fontSize: 58,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -4,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Pulse',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Meet people who feel close.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 19),
                ),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(builder: (_) => const RegistrationScreen()),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF20243A),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Sign Up', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: OutlinedButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(builder: (_) => const AuthScreen()),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white, width: 2),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Login', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton.icon(
                    onPressed: () => _socialLogin(context, 'Google'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF20243A),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.g_mobiledata_rounded, size: 30),
                    label: const Text('Continue with Google', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton.icon(
                    onPressed: () => _socialLogin(context, 'Apple'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.apple_rounded),
                    label: const Text('Continue with Apple', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _socialLogin(BuildContext context, String provider) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$provider sign-in is ready for provider configuration')),
    );
  }
}

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key});

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  DateTime? _dob;
  String _gender = 'Female';
  String _country = 'United States';
  bool _terms = false;
  bool _loading = false;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    if (_name.text.trim().isEmpty ||
        _username.text.trim().isEmpty ||
        (_email.text.trim().isEmpty && _phone.text.trim().isEmpty) ||
        _password.text.isEmpty ||
        _password.text != _confirm.text ||
        _dob == null ||
        !_terms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Complete all fields, passwords and terms')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      await context.read<PulseApi>().register({
        'fullName': _name.text.trim(),
        'username': _username.text.trim(),
        'gender': _gender,
        'email': _email.text.trim().isEmpty ? null : _email.text.trim(),
        'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        'password': _password.text,
        'dateOfBirth': _dob!.toIso8601String(),
        'country': _country,
      });
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => OtpScreen(
            destination: _email.text.trim().isNotEmpty
                ? _email.text.trim()
                : _phone.text.trim(),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not create account')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create account'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _RegistrationField(label: 'Full name', controller: _name),
            const SizedBox(height: 12),
            _RegistrationField(label: 'Username', controller: _username),
            const SizedBox(height: 12),
            _RegistrationField(label: 'Email address', controller: _email, keyboardType: TextInputType.emailAddress),
            const SizedBox(height: 12),
            _RegistrationField(label: 'Phone number', controller: _phone, keyboardType: TextInputType.phone),
            const SizedBox(height: 12),
            _RegistrationField(label: 'Password', controller: _password, obscure: true),
            const SizedBox(height: 12),
            _RegistrationField(label: 'Confirm password', controller: _confirm, obscure: true),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final date = await showDatePicker(
                  context: context,
                  firstDate: DateTime(1920),
                  lastDate: DateTime.now(),
                  initialDate: DateTime.now().subtract(const Duration(days: 365 * 18)),
                );
                if (date != null) setState(() => _dob = date);
              },
              icon: const Icon(Icons.cake_outlined),
              label: Text(_dob == null
                  ? 'Date of birth'
                  : '${_dob!.day}/${_dob!.month}/${_dob!.year}'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _gender,
              decoration: const InputDecoration(
                labelText: 'Gender',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'Female', child: Text('Female')),
                DropdownMenuItem(value: 'Male', child: Text('Male')),
                DropdownMenuItem(value: 'Non-binary', child: Text('Non-binary')),
                DropdownMenuItem(value: 'Prefer not to say', child: Text('Prefer not to say')),
              ],
              onChanged: (value) => setState(() => _gender = value ?? 'Female'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _country,
              decoration: const InputDecoration(
                labelText: 'Country',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'United States', child: Text('United States')),
                DropdownMenuItem(value: 'United Kingdom', child: Text('United Kingdom')),
                DropdownMenuItem(value: 'Nigeria', child: Text('Nigeria')),
                DropdownMenuItem(value: 'Ghana', child: Text('Ghana')),
                DropdownMenuItem(value: 'Canada', child: Text('Canada')),
                DropdownMenuItem(value: 'Australia', child: Text('Australia')),
              ],
              onChanged: (value) => setState(() => _country = value ?? 'United States'),
            ),
            CheckboxListTile(
              value: _terms,
              onChanged: (value) => setState(() => _terms = value ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: const Text('I agree to the Terms and Conditions'),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _loading ? null : _continue,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: _loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RegistrationField extends StatelessWidget {
  const _RegistrationField({
    required this.label,
    required this.controller,
    this.obscure = false,
    this.keyboardType,
  });

  final String label;
  final TextEditingController controller;
  final bool obscure;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    );
  }
}

class OtpScreen extends StatefulWidget {
  const OtpScreen({required this.destination, super.key});
  final String destination;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final List<TextEditingController> _digits =
      List.generate(6, (_) => TextEditingController());
  int _seconds = 30;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _seconds = 30;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_seconds == 0) {
        timer.cancel();
      } else {
        setState(() => _seconds--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final controller in _digits) {
      controller.dispose();
    }
    super.dispose();
  }

  void _verify() {
    final code = _digits.map((controller) => controller.text).join();
    if (code.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter the six-digit code')),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const ProfileSetupScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verify account')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const SizedBox(height: 18),
              const Icon(Icons.mark_email_read_rounded, size: 62, color: Color(0xFF6C63FF)),
              const SizedBox(height: 16),
              const Text(
                'Enter verification code',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              Text(
                'Sent to ${widget.destination}',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(6, (index) {
                  return SizedBox(
                    width: 44,
                    child: TextField(
                      controller: _digits[index],
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      maxLength: 1,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (value) {
                        if (value.isNotEmpty && index < 5) {
                          FocusScope.of(context).nextFocus();
                        }
                      },
                      decoration: const InputDecoration(
                        counterText: '',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 24),
              Text(
                _seconds == 0 ? 'You can resend now' : 'Resend in 00:${_seconds.toString().padLeft(2, '0')}',
              ),
              TextButton(
                onPressed: _seconds == 0 ? _startTimer : null,
                child: const Text('Resend code'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _verify,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                child: const Text('Verify'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _bio = TextEditingController();
  final _location = TextEditingController();
  Uint8List? _mainPhoto;
  final List<Uint8List?> _photos = List<Uint8List?>.filled(5, null);
  final Set<String> _interests = {};
  String _intent = 'Looking for a Serious Relationship';
  String _language = 'English';
  String _country = 'United States';

  final _interestOptions = const [
    'Music', 'Travel', 'Coffee', 'Fitness', 'Food', 'Movies',
    'Gaming', 'Photography', 'Dancing', 'Reading',
  ];

  @override
  void dispose() {
    _bio.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(int index) async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
      maxWidth: 1200,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      if (index == 0) {
        _mainPhoto = bytes;
      } else {
        _photos[index - 1] = bytes;
      }
    });
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('profile_bio', _bio.text.trim());
    await prefs.setString('profile_location', _location.text.trim());
    await prefs.setString('profile_intent', _intent);
    await prefs.setString('profile_language', _language);
    await prefs.setString('profile_country', _country);
    await prefs.setStringList('profile_hobbies', _interests.toList());
    if (_mainPhoto != null) {
      await prefs.setString('profile_photo_base64', base64Encode(_mainPhoto!));
    }
    if (!mounted) return;

    await context.read<PulseApi>().updateProfileOnServer({
      'biography': _bio.text.trim(),
      'interests': _interests.toList(),
      'relationshipIntent': _intent,
      'preferredLanguage': _language,
      'country': _country,
      'avatarUrl': _mainPhoto == null
          ? null
          : 'data:image/jpeg;base64,${base64Encode(_mainPhoto!)}',
    });

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const PermissionsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile setup')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Add photos',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 140,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: List.generate(6, (index) {
                  final bytes = index == 0 ? _mainPhoto : _photos[index - 1];
                  return Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: InkWell(
                      onTap: () => _pickPhoto(index),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        width: 112,
                        height: 140,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEDEAFD),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: bytes == null
                            ? Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    index == 0 ? Icons.add_a_photo_rounded : Icons.add_rounded,
                                    color: const Color(0xFF594F91),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(index == 0 ? 'Main photo' : 'Photo'),
                                ],
                              )
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: Image.memory(bytes, fit: BoxFit.cover),
                              ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _bio,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Biography',
                hintText: 'Tell people a little about you',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Interests',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _interestOptions.map((interest) {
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
            const SizedBox(height: 18),
            const Text(
              'Relationship intentions',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _intent,
              decoration: const InputDecoration(border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'Looking for Love', child: Text('Looking for Love')),
                DropdownMenuItem(value: 'Looking for Friendship', child: Text('Looking for Friendship')),
                DropdownMenuItem(value: 'Looking for a Serious Relationship', child: Text('Looking for a Serious Relationship')),
                DropdownMenuItem(value: 'Looking for Marriage', child: Text('Looking for Marriage')),
                DropdownMenuItem(value: 'Not Looking for a Relationship', child: Text('Not Looking for a Relationship')),
              ],
              onChanged: (value) => setState(() => _intent = value ?? _intent),
            ),
            const SizedBox(height: 18),
            DropdownButtonFormField<String>(
              initialValue: _language,
              decoration: const InputDecoration(
                labelText: 'Preferred language',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'English', child: Text('English')),
                DropdownMenuItem(value: 'French', child: Text('French')),
                DropdownMenuItem(value: 'Spanish', child: Text('Spanish')),
                DropdownMenuItem(value: 'Arabic', child: Text('Arabic')),
              ],
              onChanged: (value) => setState(() => _language = value ?? 'English'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _country,
              decoration: const InputDecoration(
                labelText: 'Country',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'United States', child: Text('United States')),
                DropdownMenuItem(value: 'United Kingdom', child: Text('United Kingdom')),
                DropdownMenuItem(value: 'Nigeria', child: Text('Nigeria')),
                DropdownMenuItem(value: 'Ghana', child: Text('Ghana')),
                DropdownMenuItem(value: 'Canada', child: Text('Canada')),
              ],
              onChanged: (value) => setState(() => _country = value ?? 'United States'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _location,
              decoration: const InputDecoration(
                labelText: 'City or location',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }
}

class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key});

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> {
  final Map<String, bool> _permissions = {
    'Camera': false,
    'Microphone': false,
    'Notifications': false,
    'Location': false,
    'Contacts': false,
  };

  Future<void> _requestPermission(String name) async {
    setState(() => _permissions[name] = !_permissions[name]!);
  }

  @override
  Widget build(BuildContext context) {
    final entries = [
      ('Camera', Icons.photo_camera_rounded, 'Take photos and videos'),
      ('Microphone', Icons.mic_rounded, 'Make calls and send voice messages'),
      ('Notifications', Icons.notifications_rounded, 'Receive messages and activity alerts'),
      ('Location', Icons.location_on_rounded, 'Discover people nearby'),
      ('Contacts', Icons.contacts_rounded, 'Optional: find people you know'),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Permissions')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const SizedBox(height: 8),
              const Text(
                'Choose what Pulse can access',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              const Text(
                'You can change permissions in device settings at any time.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF777C86)),
              ),
              const SizedBox(height: 18),
              Expanded(
                child: ListView(
                  children: entries.map((entry) {
                    final enabled = _permissions[entry.$1]!;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: SwitchListTile(
                        value: enabled,
                        onChanged: (_) => _requestPermission(entry.$1),
                        secondary: Icon(entry.$2, color: const Color(0xFF6C63FF)),
                        title: Text(entry.$1, style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text(entry.$3),
                      ),
                    );
                  }).toList(),
                ),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute<void>(builder: (_) => const MainShell()),
                    (_) => false,
                  );
                },
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                child: const Text('Finish setup'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
