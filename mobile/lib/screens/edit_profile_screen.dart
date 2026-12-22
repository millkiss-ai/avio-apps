import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/profile_widgets.dart';
import 'profile_gallery_screen.dart';
import 'relationship_status_screen.dart';

const _pageBackground = Color(0xFFF6F7FB);
const _cardBorder = Color(0xFFE6E8EF);
const _mutedText = Color(0xFF777C86);
const _primary = Color(0xFF6C63FF);

const _fallbackGenders = <String>['Woman', 'Man', 'Non-binary'];
const _fallbackStatuses = <String>[
  'Single',
  'Dating',
  'In a Relationship',
  'Engaged',
  'Married',
  'Prefer Not to Say',
];
const _fallbackIntents = <String>[
  'Looking for Love',
  'Looking for Friendship',
  'Looking for a Serious Relationship',
  'Looking for Marriage',
  'Not Looking for a Relationship',
];
const _monthNames = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String? _canonicalGender(String? raw) {
  switch ((raw ?? '').trim().toLowerCase()) {
    case 'woman':
    case 'female':
      return 'Woman';
    case 'man':
    case 'male':
      return 'Man';
    case 'non-binary':
    case 'nonbinary':
    case 'non binary':
      return 'Non-binary';
  }
  return null;
}

/// Page 17 — Edit Profile.
///
/// Updates name, username, biography, gender, birthday, country, city,
/// interests, relationship status and relationship intentions. Profile photos
/// are managed from the gallery screen reachable from here.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _bio = TextEditingController();

  Map<String, dynamic>? _options;
  Map<String, dynamic>? _profile;
  bool _loading = true;
  Object? _error;
  bool _saving = false;

  String? _gender;
  String? _country;
  String? _city;
  int? _day;
  int? _month;
  int? _year;
  String _status = 'Single';
  String _intent = '';
  final Set<String> _interests = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _bio.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Options & limits
  // ---------------------------------------------------------------------------

  Map<String, dynamic> get _limits {
    final raw = _options?['limits'];
    return raw is Map ? Map<String, dynamic>.from(raw) : const {};
  }

  int _limit(String key, int fallback) {
    final value = _limits[key];
    return value is num ? value.toInt() : fallback;
  }

  int get _maxDisplayName => _limit('maxDisplayName', 60);
  int get _maxBiography => _limit('maxBiography', 500);
  int get _maxInterests => _limit('maxInterests', 10);
  int get _minUsername => _limit('minUsername', 3);
  int get _maxUsername => _limit('maxUsername', 24);
  int get _minAge => _limit('minAge', 18);
  int get _maxAge => _limit('maxAge', 100);

  List<String> get _genders {
    final raw = _options?['genders'];
    if (raw is List) {
      final values = raw.whereType<String>().where((v) => v.isNotEmpty).toList();
      if (values.isNotEmpty) return values;
    }
    return List<String>.from(_fallbackGenders);
  }

  List<Map<String, String>> get _countries {
    final raw = _options?['countries'];
    if (raw is List) {
      final values = raw
          .whereType<Map>()
          .map((c) => {'code': '${c['code']}', 'name': '${c['name']}'})
          .where((c) => c['code']!.isNotEmpty && c['name']!.isNotEmpty)
          .toList();
      if (values.isNotEmpty) return values;
    }
    return const [
      {'code': 'US', 'name': 'United States'},
      {'code': 'GB', 'name': 'United Kingdom'},
      {'code': 'CA', 'name': 'Canada'},
      {'code': 'AU', 'name': 'Australia'},
      {'code': 'NG', 'name': 'Nigeria'},
      {'code': 'GH', 'name': 'Ghana'},
      {'code': 'ZA', 'name': 'South Africa'},
      {'code': 'KE', 'name': 'Kenya'},
      {'code': 'FR', 'name': 'France'},
      {'code': 'DE', 'name': 'Germany'},
    ];
  }

  List<String> get _statuses {
    final raw = _options?['relationshipStatuses'];
    if (raw is List) {
      final values = raw.whereType<String>().where((v) => v.isNotEmpty).toList();
      if (values.isNotEmpty) {
        if (!values.contains(_status)) values.insert(0, _status);
        return values;
      }
    }
    return List<String>.from(_fallbackStatuses);
  }

  List<String> get _intents {
    final raw = _options?['relationshipIntentions'];
    if (raw is List) {
      final values = raw.whereType<String>().where((v) => v.isNotEmpty).toList();
      if (values.isNotEmpty) return values;
    }
    return List<String>.from(_fallbackIntents);
  }

  List<String> _citiesFor(String? country) {
    if (country == null) return const [];
    final byCountry = _options?['citiesByCountry'];
    final known = byCountry is Map && byCountry[country] is List
        ? (byCountry[country] as List).whereType<String>().toList()
        : <String>[];
    final extras = (_options?['extraCities'] as List?)?.whereType<String>() ?? const <String>[];
    final seen = <String>{};
    return [...known, ...extras].where((city) => city.isNotEmpty && seen.add(city)).toList();
  }

  List<String> get _cityOptions {
    final seen = <String>{};
    return [
      if (_city != null && _city!.isNotEmpty) _city!,
      ..._citiesFor(_country),
    ].where(seen.add).toList();
  }

  List<String> get _interestOptions {
    final raw = _options?['interests'];
    final seen = <String>{};
    return [
      ...(raw is List ? raw.whereType<String>() : const <String>[]),
      ..._interests,
    ].where((interest) => interest.isNotEmpty && seen.add(interest)).toList();
  }

  // ---------------------------------------------------------------------------
  // Loading
  // ---------------------------------------------------------------------------

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = context.read<PulseApi>();
    try {
      final results = await Future.wait<Map<String, dynamic>>([
        api.getProfileOptions(),
        api.getMyProfile(),
      ]);
      if (!mounted) return;
      setState(() {
        _options = results[0];
        _profile = results[1];
        _populate(results[1], results[0]);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _populate(Map<String, dynamic> profile, Map<String, dynamic> options) {
    _name.text = (profile['displayName'] as String?) ?? '';
    _username.text = (profile['username'] as String?) ?? '';
    _bio.text = (profile['biography'] as String?) ?? '';
    _gender = _canonicalGender(profile['gender'] as String?);

    final countryRaw = (profile['country'] as String?)?.trim().toUpperCase();
    final countryCodes = (options['countries'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((c) => '${c['code']}')
        .toSet();
    _country = countryRaw != null && countryRaw.isNotEmpty && (countryCodes.isEmpty || countryCodes.contains(countryRaw))
        ? countryRaw
        : null;
    final cityRaw = (profile['city'] as String?)?.trim();
    _city = (cityRaw != null && cityRaw.isNotEmpty) ? cityRaw : null;

    _day = null;
    _month = null;
    _year = null;
    final birthday = profile['birthday'] as String?;
    if (birthday != null) {
      final parts = birthday.split('-');
      if (parts.length == 3) {
        final year = int.tryParse(parts[0]);
        final month = int.tryParse(parts[1]);
        final day = int.tryParse(parts[2]);
        if (year != null && month != null && day != null) {
          _year = year;
          _month = month;
          _day = day;
        }
      }
    }

    final status = profile['relationshipStatus'] as String?;
    _status = (status != null && status.isNotEmpty) ? status : 'Single';
    _intent = (profile['relationshipIntent'] as String?) ?? '';
    _interests
      ..clear()
      ..addAll(
        (profile['interests'] as List<dynamic>? ?? const [])
            .whereType<String>()
            .map((interest) => interest.trim())
            .where((interest) => interest.isNotEmpty),
      );
  }

  Future<void> _openGallery() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ProfileGalleryScreen()),
    );
    if (!mounted) return;
    try {
      final profile = await context.read<PulseApi>().getMyProfile();
      if (mounted) setState(() => _profile = profile);
    } catch (_) {
      // Keep showing the previously loaded pictures if refresh fails.
    }
  }

  Future<void> _openRelationshipStatus() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const RelationshipStatusScreen()),
    );
    if (!mounted) return;
    try {
      final profile = await context.read<PulseApi>().getMyProfile();
      if (!mounted) return;
      setState(() {
        _profile = profile;
        final status = profile['relationshipStatus'] as String?;
        if (status != null && status.isNotEmpty) _status = status;
        _intent = (profile['relationshipIntent'] as String?) ?? '';
      });
    } catch (_) {
      // Saved values are already reflected on the profile screen.
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ---------------------------------------------------------------------------
  // Save
  // ---------------------------------------------------------------------------

  int _ageOn(DateTime birthday, DateTime today) {
    var age = today.year - birthday.year;
    if (today.month < birthday.month ||
        (today.month == birthday.month && today.day < birthday.day)) {
      age -= 1;
    }
    return age;
  }

  Future<void> _save() async {
    if (_saving) return;
    final form = _formKey.currentState;
    if (form == null || !form.validate()) {
      _snack('Please fix the highlighted fields.');
      return;
    }

    final payload = <String, dynamic>{
      'displayName': _name.text.trim(),
      'username': _username.text.trim().toLowerCase(),
      'biography': _bio.text.trim(),
      'city': _city,
      'interests': _interests.toList(),
      'relationshipStatus': _status,
      'relationshipIntent': _intent.isEmpty ? null : _intent,
    };
    if (_gender != null) payload['gender'] = _gender;
    if (_country != null) payload['country'] = _country;

    final hasAnyBirthday = _day != null || _month != null || _year != null;
    if (hasAnyBirthday) {
      if (_day == null || _month == null || _year == null) {
        _snack('Select your full birthday (day, month and year) or leave it empty.');
        return;
      }
      final birthday = DateTime.utc(_year!, _month!, _day!);
      if (birthday.year != _year || birthday.month != _month || birthday.day != _day) {
        _snack('That birthday is not a valid date.');
        return;
      }
      final today = DateTime.now().toUtc();
      final age = _ageOn(birthday, today);
      if (bdayIsFuture(birthday, today)) {
        _snack('Birthday cannot be in the future.');
        return;
      }
      if (age < _minAge) {
        _snack('You must be at least $_minAge years old.');
        return;
      }
      if (age > _maxAge) {
        _snack('Birthday is out of range.');
        return;
      }
      payload['birthday'] =
          '${_year.toString().padLeft(4, '0')}-${_month.toString().padLeft(2, '0')}-${_day.toString().padLeft(2, '0')}';
    }

    final api = context.read<PulseApi>();
    setState(() => _saving = true);
    try {
      await api.updateMyProfile(payload);
      try {
        await api.refreshSession();
      } catch (_) {
        // The profile itself is saved; the session refresh is best effort.
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated')),
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack(pulseErrorMessage(error, fallback: 'Could not save your profile. Please try again.'));
    }
  }

  bool bdayIsFuture(DateTime birthday, DateTime today) {
    return birthday.isAfter(DateTime.utc(today.year, today.month, today.day));
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _pageBackground,
      appBar: AppBar(
        title: const Text('Edit profile'),
        backgroundColor: _pageBackground,
        surfaceTintColor: Colors.transparent,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _profile == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 46, color: Color(0xFF9A90CF)),
              const SizedBox(height: 12),
              const Text(
                'Could not load your profile',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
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
      );
    }

    final yearNow = DateTime.now().year;
    final years = [for (int y = yearNow - _minAge; y >= yearNow - _maxAge; y--) y];

    return Form(
      key: _formKey,
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.of(context).viewInsets.bottom),
        children: [
          _buildPhotoCard(),
          const SizedBox(height: 14),
          _buildCard(
            title: 'Basics',
            icon: Icons.person_outline_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  maxLength: _maxDisplayName,
                  decoration: const InputDecoration(
                    labelText: 'Name',
                    hintText: 'The name people see on your profile',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final name = (value ?? '').trim();
                    if (name.isEmpty) return 'Enter your name';
                    if (name.length > _maxDisplayName) {
                      return 'Name must be $_maxDisplayName characters or fewer';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _username,
                  maxLength: _maxUsername,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    labelText: 'Username',
                    prefixText: '@',
                    helperText: 'Letters, numbers, dots and underscores',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final handle = (value ?? '').trim().toLowerCase();
                    final pattern =
                        RegExp('^[a-z0-9_.]{$_minUsername,$_maxUsername}\$');
                    if (!pattern.hasMatch(handle)) {
                      return 'Use $_minUsername–$_maxUsername letters, numbers, dots or underscores';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _bio,
                  maxLines: 4,
                  maxLength: _maxBiography,
                  decoration: const InputDecoration(
                    labelText: 'Biography',
                    hintText: 'Tell people a little about yourself',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if ((value ?? '').trim().length > _maxBiography) {
                      return 'Bio cannot be longer than $_maxBiography characters';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  key: const ValueKey('edit-gender'),
                  initialValue: _gender,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Gender',
                    border: OutlineInputBorder(),
                  ),
                  hint: const Text('Select gender'),
                  items: _genders
                      .map((gender) => DropdownMenuItem<String>(value: gender, child: Text(gender)))
                      .toList(),
                  onChanged: _saving ? null : (value) => setState(() => _gender = value),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _buildBirthdayCard(years),
          const SizedBox(height: 14),
          _buildLocationCard(),
          const SizedBox(height: 14),
          _buildInterestsCard(),
          const SizedBox(height: 14),
          _buildRelationshipCard(),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(_saving ? 'Saving…' : 'Save changes'),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoCard() {
    final profile = _profile ?? const <String, dynamic>{};
    final avatarUrl = profile['avatarUrl'] as String?;
    final coverUrl = profile['coverUrl'] as String?;
    final initial = _name.text.trim().isNotEmpty ? _name.text.trim()[0].toUpperCase() : '?';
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
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: _cardBorder),
                ),
                child: ClipOval(
                  child: SizedBox(
                    width: 62,
                    height: 62,
                    child: ProfileImage(
                      url: avatarUrl,
                      placeholder: Container(
                        color: const Color(0xFFEDEAFD),
                        alignment: Alignment.center,
                        child: Text(
                          initial,
                          style: const TextStyle(
                            color: Color(0xFF594F91),
                            fontWeight: FontWeight.w900,
                            fontSize: 26,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    height: 68,
                    child: ProfileImage(
                      url: coverUrl,
                      fit: BoxFit.cover,
                      placeholder: const ProfileCoverFallback(),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Profile picture & cover picture',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
          ),
          const SizedBox(height: 3),
          const Text(
            'Add photos to your gallery, then choose any photo as your profile picture or cover picture.',
            style: TextStyle(color: _mutedText, fontSize: 12.5, height: 1.35),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _openGallery,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Manage photos in Gallery'),
          ),
        ],
      ),
    );
  }

  Widget _buildBirthdayCard(List<int> years) {
    final inputDecoration = const InputDecoration(
      border: OutlineInputBorder(),
      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      isDense: true,
    );
    return _buildCard(
      title: 'Birthday',
      icon: Icons.cake_outlined,
      helper: 'Used to calculate your age. Only you can see your exact birthday.',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: DropdownButtonFormField<int>(
              key: const ValueKey('edit-birthday-day'),
              initialValue: _day,
              isExpanded: true,
              menuMaxHeight: 300,
              decoration: inputDecoration.copyWith(labelText: 'Day'),
              items: [
                for (int day = 1; day <= 31; day++)
                  DropdownMenuItem<int>(value: day, child: Text('$day')),
              ],
              onChanged: _saving ? null : (value) => setState(() => _day = value),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 4,
            child: DropdownButtonFormField<int>(
              key: const ValueKey('edit-birthday-month'),
              initialValue: _month,
              isExpanded: true,
              menuMaxHeight: 300,
              decoration: inputDecoration.copyWith(labelText: 'Month'),
              items: [
                for (int month = 1; month <= 12; month++)
                  DropdownMenuItem<int>(
                    value: month,
                    child: Text(_monthNames[month - 1]),
                  ),
              ],
              onChanged: _saving ? null : (value) => setState(() => _month = value),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 4,
            child: DropdownButtonFormField<int>(
              key: const ValueKey('edit-birthday-year'),
              initialValue: _year,
              isExpanded: true,
              menuMaxHeight: 300,
              decoration: inputDecoration.copyWith(labelText: 'Year'),
              items: [
                for (final year in years)
                  DropdownMenuItem<int>(value: year, child: Text('$year')),
              ],
              onChanged: _saving ? null : (value) => setState(() => _year = value),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationCard() {
    final cityOptions = _cityOptions;
    final cityKey = ValueKey('edit-city-${_country ?? 'none'}-${_city ?? 'none'}-${cityOptions.length}');
    return _buildCard(
      title: 'Location',
      icon: Icons.place_outlined,
      helper: 'Choose your country, then a city. City is optional.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            key: const ValueKey('edit-country'),
            initialValue: _country,
            isExpanded: true,
            menuMaxHeight: 320,
            decoration: const InputDecoration(
              labelText: 'Country',
              border: OutlineInputBorder(),
            ),
            hint: const Text('Select country'),
            items: _countries
                .map(
                  (country) => DropdownMenuItem<String>(
                    value: country['code'],
                    child: Text(country['name']!),
                  ),
                )
                .toList(),
            onChanged: _saving
                ? null
                : (value) {
                    setState(() {
                      _country = value;
                      final known = _citiesFor(value);
                      if (_city != null && !known.contains(_city)) _city = null;
                    });
                  },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: cityKey,
            initialValue: _city,
            isExpanded: true,
            menuMaxHeight: 320,
            decoration: const InputDecoration(
              labelText: 'City',
              border: OutlineInputBorder(),
            ),
            hint: Text(cityOptions.isEmpty ? 'Select a country first' : 'Select city'),
            items: cityOptions
                .map((city) => DropdownMenuItem<String>(value: city, child: Text(city)))
                .toList(),
            onChanged: (_saving || cityOptions.isEmpty)
                ? null
                : (value) => setState(() => _city = value),
          ),
        ],
      ),
    );
  }

  Widget _buildInterestsCard() {
    final options = _interestOptions;
    final atLimit = _interests.length >= _maxInterests;
    return _buildCard(
      title: 'Interests',
      icon: Icons.interests_outlined,
      helper: 'Choose up to $_maxInterests things you enjoy.',
      trailing: Text(
        '${_interests.length}/$_maxInterests',
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: atLimit ? _primary : _mutedText,
          fontSize: 12.5,
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: options.map((interest) {
          final selected = _interests.contains(interest);
          return FilterChip(
            label: Text(interest),
            selected: selected,
            onSelected: _saving
                ? null
                : (value) {
                    setState(() {
                      if (value) {
                        if (_interests.length >= _maxInterests) {
                          _snack('You can choose up to $_maxInterests interests.');
                        } else {
                          _interests.add(interest);
                        }
                      } else {
                        _interests.remove(interest);
                      }
                    });
                  },
            selectedColor: const Color(0xFFE3DFFF),
            checkmarkColor: const Color(0xFF3F37A8),
            side: BorderSide(color: selected ? _primary : const Color(0xFFDDE0E6)),
            labelStyle: TextStyle(
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? const Color(0xFF3F37A8) : const Color(0xFF3A3F4B),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildRelationshipCard() {
    final intents = _intents;
    return _buildCard(
      title: 'Relationship',
      icon: Icons.favorite_border_rounded,
      helper: 'You choose separately whether each of these is visible to others.',
      trailing: TextButton(
        onPressed: _saving ? null : _openRelationshipStatus,
        child: const Text('Visibility'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            key: const ValueKey('edit-relationship-status'),
            initialValue: _status,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Relationship status',
              border: OutlineInputBorder(),
            ),
            items: _statuses
                .map((status) => DropdownMenuItem<String>(value: status, child: Text(status)))
                .toList(),
            onChanged: _saving ? null : (value) => setState(() => _status = value ?? 'Single'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: const ValueKey('edit-relationship-intent'),
            initialValue: _intent,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Relationship intentions',
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem<String>(value: '', child: Text('Not specified')),
              for (final intent in intents)
                DropdownMenuItem<String>(value: intent, child: Text(intent)),
            ],
            onChanged: _saving ? null : (value) => setState(() => _intent = value ?? ''),
          ),
        ],
      ),
    );
  }

  Widget _buildCard({
    required String title,
    IconData? icon,
    String? helper,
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
          if (helper != null) ...[
            const SizedBox(height: 4),
            Text(helper, style: const TextStyle(color: _mutedText, fontSize: 12.5, height: 1.35)),
          ],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
