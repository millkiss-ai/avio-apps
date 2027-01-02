import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/pulse_api.dart';
import '../widgets/country_picker_sheet.dart';
import '../widgets/password_field.dart';
import 'auth_screen.dart';
import 'email_verification_screen.dart';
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
            colors: [Color(0xFF2AA4E8), Color(0xFF1577B5)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
                child: Column(
                  children: [
                    const SizedBox(height: 18),
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFE600),
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 20, offset: Offset(0, 10))],
                      ),
                      child: const Center(
                        child: Text(
                          'P',
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            color: Color(0xFF142133),
                            fontSize: 62,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.auto_awesome_rounded, color: Color(0xFF16233A), size: 20),
                            SizedBox(width: 6),
                            Text(
                              'Meet New Friends',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 32,
                                fontWeight: FontWeight.w900,
                                fontStyle: FontStyle.italic,
                                letterSpacing: -1.0,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Pulse',
                      style: TextStyle(
                        color: Color(0xFFFFE600),
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Meet people who feel close.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 28),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(28),
                        boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 24, offset: Offset(0, 12))],
                      ),
                      child: Column(
                        children: [
                          SizedBox(
                            width: double.infinity,
                            height: 56,
                            child: FilledButton(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(builder: (_) => const RegistrationScreen()),
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFFFE600),
                                foregroundColor: const Color(0xFF142133),
                              ),
                              child: const Text('Sign Up', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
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
                                foregroundColor: const Color(0xFF142133),
                                side: const BorderSide(color: Color(0xFF2AA4E8), width: 1.8),
                              ),
                              child: const Text('Login', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: FilledButton.icon(
                              onPressed: () => _socialLogin(context, 'Google'),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFF2F7FC),
                                foregroundColor: const Color(0xFF16233A),
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                              ),
                              icon: const Icon(Icons.g_mobiledata_rounded, size: 30),
                              label: const Text('Continue with Google', style: TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: FilledButton.icon(
                              onPressed: () => _socialLogin(context, 'Apple'),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF142133),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                              ),
                              icon: const Icon(Icons.apple_rounded),
                              label: const Text('Continue with Apple', style: TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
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
  String? _error;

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
    final email = _email.text.trim();
    String? error;
    if (_name.text.trim().isEmpty ||
        _username.text.trim().isEmpty ||
        !isEmailAddress(email)) {
      error = 'Complete all required fields with a valid email address.';
    } else if (_password.text.isEmpty) {
      error = 'Password is required.';
    } else if (_password.text != _confirm.text) {
      error = 'Passwords do not match.';
    } else if (_dob == null) {
      error = 'Select your date of birth.';
    } else if (!_terms) {
      error = 'Accept the Terms and Conditions to continue.';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await context.read<PulseApi>().register({
        'fullName': _name.text.trim(),
        'username': _username.text.trim(),
        'gender': _gender,
        'email': email,
        'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        'password': _password.text,
        'dateOfBirth': _dob!.toIso8601String(),
        'country': _country,
      });
      if (!mounted) return;
      final cooldown = (result['resendAfterSeconds'] as num?)?.toInt() ?? 60;
      final expires = (result['expiresInSeconds'] as num?)?.toInt() ?? 600;
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => OtpScreen(
            destination: email,
            resendAfterSeconds: cooldown,
            expiresInSeconds: expires,
            next: (_) => const ProfileSetupScreen(),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = pulseErrorMessage(error, fallback: 'Could not create account');
      });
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
            _RegistrationField(label: 'Phone number (optional)', controller: _phone, keyboardType: TextInputType.phone),
            const SizedBox(height: 12),
            PulsePasswordField(
              key: const ValueKey('signup-password-field'),
              fieldKey: const ValueKey('signup-password'),
              visibilityKey: const ValueKey('signup-password-visibility'),
              controller: _password,
              enabled: !_loading,
              label: 'Password',
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
            ),
            const SizedBox(height: 12),
            PulsePasswordField(
              key: const ValueKey('signup-confirm-field'),
              fieldKey: const ValueKey('signup-confirm-password'),
              visibilityKey: const ValueKey('signup-confirm-visibility'),
              controller: _confirm,
              enabled: !_loading,
              label: 'Confirm password',
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
            ),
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
            CountryPickerField(
              key: const ValueKey('signup-country'),
              value: _country,
              enabled: !_loading,
              onSelected: (country) => setState(() => _country = country.name),
            ),
            CheckboxListTile(
              value: _terms,
              onChanged: (value) => setState(() => _terms = value ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: const Text('I agree to the Terms and Conditions'),
            ),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFE1EC),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFC2185B),
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ] else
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
    this.keyboardType,
  });

  final String label;
  final TextEditingController controller;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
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
                          color: const Color(0xFFE2F3FC),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: bytes == null
                            ? Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    index == 0 ? Icons.add_a_photo_rounded : Icons.add_rounded,
                                    color: const Color(0xFF15618F),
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
            CountryPickerField(
              key: const ValueKey('profile-country'),
              value: _country,
              onSelected: (country) => setState(() => _country = country.name),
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
                        secondary: Icon(entry.$2, color: const Color(0xFF2AA4E8)),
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
