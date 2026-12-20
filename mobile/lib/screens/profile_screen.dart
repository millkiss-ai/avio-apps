import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:camera/camera.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import '../api/pulse_api.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.watch<PulseApi>();
    final user = api.currentUser;
    final profile = user?['profile'] as Map<String, dynamic>?;
    final name = profile?['displayName'] as String? ?? user?['username'] as String? ?? 'User';
    final uniqueId = profile?['uniqueId'] as String? ?? '420957910';
    final age = profile?['age'] as int?;
    final relationshipStatus =
        profile?['relationshipStatus'] as String? ??
        'Single';

    return Container(
      color: const Color(0xFFF7F8FC),
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
          children: [
            _IdentityHeader(
              name: name,
              uniqueId: uniqueId,
              age: age,
              relationshipStatus: relationshipStatus,
            ),
            const SizedBox(height: 12),
            const Row(
              children: [
                Expanded(child: _ProfileStat(value: '0', label: 'Friends', keyName: 'Friends')),
                Expanded(child: _ProfileStat(value: '0', label: 'Following', keyName: 'Following')),
                Expanded(child: _ProfileStat(value: '0', label: 'Followers', keyName: 'Followers')),
                Expanded(child: _ProfileStat(value: '0', label: 'Visitors', keyName: 'Visitors')),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _WideAction(
                    label: 'Recharge',
                    background: const Color(0xFFF9C926),
                    foreground: const Color(0xFF17171B),
                    icon: Icons.account_balance_wallet_rounded,
                    onTap: () => _openRecharge(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _WideAction(
                    label: 'VIP',
                    background: const Color(0xFF9A7257),
                    foreground: Colors.white,
                    icon: Icons.diamond_rounded,
                    onTap: () => _openVip(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _RelationBanner(onTap: () => _openInvite(context)),
            const SizedBox(height: 12),
            _EarningBanner(onTap: () => _openCreatorZone(context)),
            const SizedBox(height: 12),
            _FeatureCard(onTap: (label) => _openFeature(context, label)),
            const SizedBox(height: 12),
            _SettingsCard(
              onLogout: api.logout,
              onAction: (label) => _openSetting(context, label),
            ),
          ],
        ),
      ),
    );
  }

  void _openRecharge(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => _RechargeSheet(),
    );
  }

  void _openVip(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => _VipSheet(),
    );
  }

  void _openInvite(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => const _InviteSheet(),
    );
  }

  void _openCreatorZone(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => const _CreatorZoneSheet(),
    );
  }

  void _openFeature(BuildContext context, String label) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => _FeatureSheet(title: label),
    );
  }

  void _openSetting(BuildContext context, String label) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => _SettingSheet(title: label),
    );
  }
}

class _IdentityHeader extends StatefulWidget {
  const _IdentityHeader({
    required this.name,
    required this.uniqueId,
    required this.age,
    required this.relationshipStatus,
  });

  final String name;
  final String uniqueId;
  final int? age;
  final String relationshipStatus;

  @override
  State<_IdentityHeader> createState() => _IdentityHeaderState();
}

class _IdentityHeaderState extends State<_IdentityHeader> {
  Uint8List? _selectedImage;

  @override
  void initState() {
    super.initState();
    _restoreProfilePhoto();
  }

  Future<void> _restoreProfilePhoto() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getString('profile_photo_base64');
    final api = context.read<PulseApi>();
    final serverAvatar = api.currentUser?['profile']?['avatarUrl'] as String?;
    if (!mounted) return;
    if (serverAvatar != null && serverAvatar.startsWith('data:image')) {
      setState(() => _selectedImage = base64Decode(serverAvatar.split(',').last));
    } else if (encoded != null) {
      final bytes = base64Decode(encoded);
      setState(() => _selectedImage = bytes);
      final api = context.read<PulseApi>();
      final avatarUrl = 'data:image/jpeg;base64,$encoded';
      await api.updateProfileOnServer({'avatarUrl': avatarUrl});
      api.updateProfileLocally({'avatarUrl': avatarUrl});
    }
  }

  Future<void> _saveProfilePhoto(Uint8List bytes) async {
    if (!mounted) return;
    setState(() => _selectedImage = bytes);
    final prefs = await SharedPreferences.getInstance();
    final encoded = base64Encode(bytes);
    await prefs.setString('profile_photo_base64', encoded);
    final api = context.read<PulseApi>();
    await api.updateProfileOnServer({
      'avatarUrl': 'data:image/jpeg;base64,$encoded',
    });
    api.updateProfileLocally({
      'avatarUrl': 'data:image/jpeg;base64,$encoded',
    });
  }

  Future<void> _pickProfilePhoto(ImageSource source) async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: source,
      preferredCameraDevice: CameraDevice.front,
      imageQuality: 90,
      maxWidth: 1200,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    await _saveProfilePhoto(bytes);
  }

  void _openProfilePhotoPicker(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => _SheetScaffold(
        title: 'Profile picture',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Choose how you want to update your profile photo.'),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => _LiveCameraSheet(
                          onCaptured: _saveProfilePhoto,
                        ),
                      );
                    },
                    icon: const Icon(Icons.photo_camera_rounded),
                    label: const Text('Camera'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _pickProfilePhoto(ImageSource.gallery);
                    },
                    icon: const Icon(Icons.photo_library_rounded),
                    label: const Text('Gallery'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openEditProfile(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _DatingProfileEditor(
        name: widget.name,
        uniqueId: widget.uniqueId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        GestureDetector(
          onTap: () => _openProfilePhotoPicker(context),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 78,
                height: 78,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF7A6FF0), width: 2),
                  color: Colors.white,
                ),
                child: CircleAvatar(
                  backgroundColor: const Color(0xFFEDEAFD),
                  backgroundImage: _selectedImage == null ? null : MemoryImage(_selectedImage!),
                  child: _selectedImage == null
                      ? const Icon(Icons.person_rounded, size: 46, color: Color(0xFF594F91))
                      : null,
                ),
              ),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: const BoxDecoration(
                    color: Color(0xFF17171B),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Text(
                      '+',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        height: 1,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      '${widget.name}${widget.age != null ? ', ${widget.age}' : ''}',
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                            letterSpacing: -1,
                          ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.verified, color: Color(0xFF63C99A), size: 20),
                ],
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF63C99A),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  widget.relationshipStatus,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'ID: ${widget.uniqueId}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(color: const Color(0xFF9AA0AB)),
              ),
            ],
          ),
        ),
        TextButton.icon(
          onPressed: () => _openEditProfile(context),
          icon: const Icon(Icons.edit_outlined, size: 16),
          label: const Text('Edit'),
        ),
      ],
    );
  }
}

class _LiveCameraSheet extends StatefulWidget {
  const _LiveCameraSheet({required this.onCaptured});

  final Future<void> Function(Uint8List bytes) onCaptured;

  @override
  State<_LiveCameraSheet> createState() => _LiveCameraSheetState();
}

class _LiveCameraSheetState extends State<_LiveCameraSheet> {
  CameraController? _controller;
  String? _error;
  bool _capturing = false;

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) setState(() => _error = 'No camera is available on this device.');
        return;
      }
      final front = cameras.cast<CameraDescription?>().firstWhere(
            (camera) => camera?.lensDirection == CameraLensDirection.front,
            orElse: () => cameras.first,
          );
      final controller = CameraController(
        front!,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Camera permission was denied or the browser camera is unavailable.');
      }
    }
  }

  Future<void> _takePicture() async {
    final controller = _controller;
    if (controller == null || _capturing) return;
    setState(() => _capturing = true);
    try {
      final file = await controller.takePicture();
      final bytes = await file.readAsBytes();
      await widget.onCaptured(bytes);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not capture a photo.');
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return SafeArea(
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          automaticallyImplyLeading: false,
          leadingWidth: 44,
          leading: IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.chevron_left_rounded, size: 32),
          ),
          title: const Text('Capture profile photo'),
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (controller != null && controller.value.isInitialized)
              CameraPreview(controller)
            else
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _error ?? 'Requesting camera permission...',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
            Positioned(
              bottom: 24,
              left: 0,
              right: 0,
              child: Center(
                child: Semantics(
                  button: true,
                  label: 'Capture photo',
                  child: InkWell(
                    onTap: controller == null || _capturing ? null : _takePicture,
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 78,
                      height: 78,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 4),
                        color: Colors.black.withValues(alpha: 0.18),
                        boxShadow: const [
                          BoxShadow(color: Colors.black38, blurRadius: 12, spreadRadius: 1),
                        ],
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _capturing ? Colors.white70 : Colors.white,
                        ),
                        child: _capturing
                            ? const Center(
                                child: SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(strokeWidth: 2.5),
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DatingProfileEditor extends StatefulWidget {
  const _DatingProfileEditor({required this.name, required this.uniqueId});

  final String name;
  final String uniqueId;

  @override
  State<_DatingProfileEditor> createState() => _DatingProfileEditorState();
}

class _DatingProfileEditorState extends State<_DatingProfileEditor> {
  late final TextEditingController _name;
  late final TextEditingController _bio;
  late final TextEditingController _job;
  late final TextEditingController _education;
  late final TextEditingController _prompt;
  String _goal = 'Long-term relationship';
  String _lookingFor = 'Everyone';
  String _language = 'English';
  String _relationshipStatus = 'Single';
  double _age = 27;
  bool _privateProfile = false;
  final List<Uint8List?> _photos = List<Uint8List?>.filled(6, null);

  final List<String> _hobbies = const [
    'Travel',
    'Music',
    'Coffee',
    'Fitness',
    'Food',
    'Movies',
    'Gaming',
    'Photography',
    'Dancing',
    'Reading',
  ];
  final Set<String> _selectedHobbies = {'Travel', 'Music', 'Coffee'};

  @override
  void initState() {
    super.initState();
    _name = TextEditingController();
    _bio = TextEditingController();
    _job = TextEditingController();
    _education = TextEditingController();
    _prompt = TextEditingController();
    _restore();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _name.text = prefs.getString('profile_name') ?? widget.name;
      _bio.text = prefs.getString('profile_bio') ?? 'Coffee, live music and spontaneous weekend trips.';
      _job.text = prefs.getString('profile_job') ?? '';
      _education.text = prefs.getString('profile_education') ?? '';
      _prompt.text = prefs.getString('profile_prompt') ?? 'My ideal weekend starts with';
      _goal = prefs.getString('profile_goal') ?? _goal;
      _lookingFor = prefs.getString('profile_looking') ?? _lookingFor;
      _language = prefs.getString('profile_language') ?? _language;
      _relationshipStatus =
          prefs.getString('profile_relationship_status') ?? _relationshipStatus;
      _age = (prefs.getInt('profile_age') ?? 27).toDouble();
      _privateProfile = prefs.getBool('profile_private') ?? false;
      _selectedHobbies
        ..clear()
        ..addAll(prefs.getStringList('profile_hobbies') ?? const ['Travel', 'Music', 'Coffee']);
      for (var i = 0; i < _photos.length; i++) {
        final encoded = prefs.getString('profile_editor_photo_$i');
        _photos[i] = encoded == null ? null : base64Decode(encoded);
      }
    });
  }

  Future<void> _pickPhoto(int index) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_rounded),
                title: const Text('Take live photo'),
                onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded),
                title: const Text('Choose from gallery'),
                onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null) return;
    if (!mounted) return;
    if (source == ImageSource.camera) {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _LiveCameraSheet(
          onCaptured: (bytes) async {
            if (!mounted) return;
            setState(() => _photos[index] = bytes);
          },
        ),
      );
      return;
    }
    final file = await ImagePicker().pickImage(
      source: source,
      preferredCameraDevice: CameraDevice.front,
      imageQuality: 90,
      maxWidth: 1200,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() => _photos[index] = bytes);
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    _job.dispose();
    _education.dispose();
    _prompt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.94,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (context, scrollController) => Material(
        color: const Color(0xFFF8F8FB),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Container(
              height: 70,
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.chevron_left_rounded, size: 32),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Edit profile',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                    ),
                  ),
                  TextButton(
                    onPressed: _save,
                    child: const Text('Save', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  _SectionTitle(title: 'Photos', subtitle: 'Add 1–6 photos'),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 124,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _PhotoSlot(
                          primary: true,
                          image: _photos[0],
                          onTap: () => _pickPhoto(0),
                        ),
                        for (var i = 0; i < 5; i++)
                          _PhotoSlot(
                            image: _photos[i + 1],
                            onTap: () => _pickPhoto(i + 1),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  _SectionTitle(title: 'About me'),
                  const SizedBox(height: 8),
                  _TextField(label: 'Display name', controller: _name),
                  const SizedBox(height: 12),
                  _TextField(label: 'Bio', controller: _bio, maxLines: 4),
                  const SizedBox(height: 12),
                  _TextField(label: 'Job or profession', controller: _job),
                  const SizedBox(height: 12),
                  _TextField(label: 'Education', controller: _education),
                  const SizedBox(height: 18),
                  _SectionTitle(title: 'Age'),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Text('Age'),
                            const Spacer(),
                            Text('${_age.round()}'),
                          ],
                        ),
                        Slider(
                          value: _age,
                          min: 18,
                          max: 90,
                          divisions: 72,
                          label: '${_age.round()}',
                          onChanged: (value) => setState(() => _age = value),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  _SectionTitle(title: 'Relationship goal'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      'Long-term relationship',
                      'Something casual',
                      'Life partner',
                      'New friends',
                      'Not sure yet',
                    ].map((goal) => ChoiceChip(
                      label: Text(goal),
                      selected: _goal == goal,
                      onSelected: (_) => setState(() => _goal = goal),
                    )).toList(),
                  ),
                  const SizedBox(height: 18),
                  _SectionTitle(title: 'Relationship status'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      'Single',
                      'In a relationship',
                      'Engaged',
                      'Married',
                      'Separated',
                      'Divorced',
                      'Widowed',
                      'Prefer not to say',
                    ].map((status) => ChoiceChip(
                      label: Text(status),
                      selected: _relationshipStatus == status,
                      onSelected: (_) => setState(() => _relationshipStatus = status),
                    )).toList(),
                  ),
                  const SizedBox(height: 18),
                  _SectionTitle(title: 'Looking for'),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'Women', label: Text('Women')),
                      ButtonSegment(value: 'Men', label: Text('Men')),
                      ButtonSegment(value: 'Everyone', label: Text('Everyone')),
                    ],
                    selected: {_lookingFor},
                    onSelectionChanged: (value) => setState(() => _lookingFor = value.first),
                  ),
                  const SizedBox(height: 18),
                  _SectionTitle(title: 'Interests & hobbies', subtitle: 'Choose up to 10'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _hobbies.map((hobby) {
                      final selected = _selectedHobbies.contains(hobby);
                      return FilterChip(
                        label: Text(hobby),
                        selected: selected,
                        onSelected: (value) => setState(() {
                          if (value) {
                            if (_selectedHobbies.length < 10) _selectedHobbies.add(hobby);
                          } else {
                            _selectedHobbies.remove(hobby);
                          }
                        }),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  _SectionTitle(title: 'Prompt'),
                  const SizedBox(height: 8),
                  _TextField(label: 'My ideal weekend starts with...', controller: _prompt, maxLines: 3),
                  const SizedBox(height: 18),
                  _SectionTitle(title: 'Language'),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _language,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'English', child: Text('English')),
                      DropdownMenuItem(value: 'French', child: Text('French')),
                      DropdownMenuItem(value: 'Spanish', child: Text('Spanish')),
                      DropdownMenuItem(value: 'Arabic', child: Text('Arabic')),
                    ],
                    onChanged: (value) => setState(() => _language = value ?? 'English'),
                  ),
                  const SizedBox(height: 18),
                  SwitchListTile(
                    tileColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    title: const Text('Private profile'),
                    subtitle: const Text('Only approved followers can view photos'),
                    value: _privateProfile,
                    onChanged: (value) => setState(() => _privateProfile = value),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: const Text('Save profile', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('profile_name', _name.text.trim());
    await prefs.setString('profile_bio', _bio.text.trim());
    await prefs.setString('profile_job', _job.text.trim());
    await prefs.setString('profile_education', _education.text.trim());
    await prefs.setString('profile_prompt', _prompt.text.trim());
    await prefs.setString('profile_goal', _goal);
    await prefs.setString('profile_looking', _lookingFor);
    await prefs.setString('profile_language', _language);
    await prefs.setString('profile_relationship_status', _relationshipStatus);
    await prefs.setInt('profile_age', _age.round());
    await prefs.setBool('profile_private', _privateProfile);
    await prefs.setStringList('profile_hobbies', _selectedHobbies.toList());
    for (var i = 0; i < _photos.length; i++) {
      final bytes = _photos[i];
      if (bytes == null) {
        await prefs.remove('profile_editor_photo_$i');
      } else {
        await prefs.setString('profile_editor_photo_$i', base64Encode(bytes));
      }
    }

    if (!mounted) return;
    final profileUpdates = {
      'displayName': _name.text.trim(),
      'biography': _bio.text.trim(),
      'age': _age.round(),
      'interests': _selectedHobbies.toList(),
      'relationshipStatus': _relationshipStatus,
      'isPrivate': _privateProfile,
    };
    final api = context.read<PulseApi>();
    api.updateProfileLocally(profileUpdates);
    await api.updateProfileOnServer(profileUpdates);
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Dating profile saved')),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
        if (subtitle != null) ...[
          const Spacer(),
          Text(subtitle!, style: const TextStyle(color: Color(0xFF969BA7))),
        ],
      ],
    );
  }
}

class _TextField extends StatelessWidget {
  const _TextField({
    required this.label,
    required this.controller,
    this.maxLines = 1,
  });

  final String label;
  final TextEditingController controller;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

class _PhotoSlot extends StatelessWidget {
  const _PhotoSlot({this.primary = false, required this.onTap, this.image});
  final bool primary;
  final VoidCallback onTap;
  final Uint8List? image;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 92,
          height: 124,
          decoration: BoxDecoration(
            color: primary ? const Color(0xFFEDEAFD) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: primary ? const Color(0xFF7A6FF0) : const Color(0xFFE2E4EA),
              width: primary ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: image == null ? [
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(color: Color(0xFF17171B), shape: BoxShape.circle),
                child: const Icon(Icons.add_rounded, color: Colors.white),
              ),
              const SizedBox(height: 8),
              Text(primary ? 'Main photo' : 'Add photo', style: const TextStyle(fontSize: 12)),
            ] : [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  image!,
                  width: 82,
                  height: 116,
                  fit: BoxFit.cover,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({
    required this.value,
    required this.label,
    required this.keyName,
  });

  final String value;
  final String label;
  final String keyName;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _showProfileList(context, keyName, value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
              ],
            ),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(color: Color(0xFF969BA7), fontSize: 16)),
          ],
        ),
      ),
    );
  }

  void _showProfileList(BuildContext context, String title, String count) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final isVisitors = title == 'Visitors';
        final entries = isVisitors
            ? const [
                ('Nova', 'Visited your profile recently'),
                ('Kai', 'Visited 12 minutes ago'),
                ('Lina', 'Visited 1 hour ago'),
                ('Sam', 'Visited today'),
              ]
            : const <(String, String)>[];

        return SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(sheetContext).height * 0.68,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: Row(
                    children: [
                      Text(
                        '$title ($count)',
                        style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w900,
                            ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: entries.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                title == 'Visitors' ? Icons.visibility_outlined : Icons.people_outline_rounded,
                                size: 52,
                                color: const Color(0xFF969BA7),
                              ),
                              const SizedBox(height: 12),
                              Text('No $title yet', style: Theme.of(sheetContext).textTheme.titleMedium),
                              const SizedBox(height: 4),
                              const Text(
                                'New activity will appear here.',
                                style: TextStyle(color: Color(0xFF969BA7)),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: entries.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, index) {
                            final entry = entries[index];
                            return ListTile(
                              leading: const CircleAvatar(
                                backgroundColor: Color(0xFFEDEAFD),
                                child: Icon(Icons.person_rounded, color: Color(0xFF594F91)),
                              ),
                              title: Text(entry.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text(entry.$2),
                              trailing: const Icon(Icons.chevron_right_rounded),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _WideAction extends StatelessWidget {
  const _WideAction({
    required this.label,
    required this.background,
    required this.foreground,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: 82,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: foreground),
              const SizedBox(width: 8),
              Text(label, style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: foreground, fontWeight: FontWeight.w900)),
            ],
          ),
        ),
      ),
    );
  }
}

class _RelationBanner extends StatelessWidget {
  const _RelationBanner({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFE8EBFF),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RichText(
                text: const TextSpan(
                  style: TextStyle(color: Color(0xFF17171B), fontSize: 18),
                  children: [
                    TextSpan(text: 'Friend ', style: TextStyle(fontWeight: FontWeight.w900)),
                    TextSpan(text: 'No Relationship'),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 9),
                decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(10)),
                child: const Text('Invite', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EarningBanner extends StatelessWidget {
  const _EarningBanner({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(color: Color(0xFFFFF2A8), shape: BoxShape.circle),
                child: const Icon(Icons.workspace_premium_rounded, color: Color(0xFFE5B800)),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Make money zone', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                    Text('Complete Say Hi to unlock creator rewards', style: TextStyle(color: Color(0xFF686C75))),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFFFB45E), Color(0xFFFF4D79)]),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text('Complete', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({required this.onTap});
  final void Function(String label) onTap;

  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.savings_rounded, 'Income'),
      (Icons.shopping_bag_rounded, 'Store'),
      (Icons.military_tech_rounded, 'Aristocracy'),
    ];
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      child: Row(
        children: items.map((item) => Expanded(
          child: InkWell(
            onTap: () => onTap(item.$2),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(color: Color(0xFFFFF2A8), shape: BoxShape.circle),
                  child: Icon(item.$1, color: const Color(0xFFE4B600), size: 30),
                ),
                const SizedBox(height: 8),
                Text(item.$2, style: const TextStyle(fontSize: 16)),
              ],
            ),
          ),
        )).toList(),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.onLogout, required this.onAction});

  final Future<void> Function() onLogout;
  final void Function(String label) onAction;

  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.shopping_bag_outlined, 'Bag', false),
      (Icons.shield_outlined, 'Level', false),
      (Icons.military_tech_outlined, 'Badge', false),
      (Icons.verified_outlined, 'Certification', true),
      (Icons.support_agent_rounded, 'Customer service', false),
      (Icons.rate_review_outlined, 'User feedback', false),
      (Icons.settings_outlined, 'Settings', true),
    ];

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            ListTile(
              onTap: () => onAction(items[i].$2),
              leading: Icon(items[i].$1, color: const Color(0xFF17171B)),
              title: Text(items[i].$2, style: const TextStyle(fontSize: 18)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (items[i].$2 == 'Certification')
                    const Text('Uncertified', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w900)),
                  if (items[i].$3)
                    const Padding(
                      padding: EdgeInsets.only(left: 8),
                      child: CircleAvatar(radius: 4, backgroundColor: Colors.redAccent),
                    ),
                  const SizedBox(width: 8),
                  const Icon(Icons.chevron_right_rounded, color: Color(0xFFCACDD5)),
                ],
              ),
            ),
            if (i != items.length - 1) const Divider(height: 1, indent: 62),
          ],
          const Divider(height: 1, indent: 62),
          ListTile(
            onTap: onLogout,
            leading: const Icon(Icons.logout_rounded, color: Colors.redAccent),
            title: const Text('Sign out', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

class _SheetScaffold extends StatelessWidget {
  const _SheetScaffold({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

class _RechargeSheet extends StatefulWidget {
  @override
  State<_RechargeSheet> createState() => _RechargeSheetState();
}

class _RechargeSheetState extends State<_RechargeSheet> {
  int _selected = 1;

  @override
  Widget build(BuildContext context) {
    const packages = [
      (100, '\$0.99', '+5 bonus'),
      (500, '\$4.99', '+50 bonus'),
      (1200, '\$9.99', '+180 bonus'),
    ];
    return _SheetScaffold(
      title: 'Recharge coins',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < packages.length; i++)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              color: _selected == i ? const Color(0xFFFFF6C7) : null,
              child: RadioListTile<int>(
                value: i,
                groupValue: _selected,
                onChanged: (value) => setState(() => _selected = value ?? i),
                title: Text('${packages[i].$1 + int.parse(packages[i].$3.replaceAll(RegExp(r'[^0-9]'), ''))} coins'),
                subtitle: Text(packages[i].$3),
                secondary: Text(packages[i].$2, style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
            ),
          const SizedBox(height: 6),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Secure payment checkout opened')),
              );
            },
            child: const SizedBox(width: double.infinity, height: 48, child: Center(child: Text('Continue securely'))),
          ),
        ],
      ),
    );
  }
}

class _VipSheet extends StatefulWidget {
  @override
  State<_VipSheet> createState() => _VipSheetState();
}

class _VipSheetState extends State<_VipSheet> {
  int _period = 0;

  @override
  Widget build(BuildContext context) {
    return _SheetScaffold(
      title: 'Pulse VIP',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Unlock a premium profile badge, priority discovery and exclusive customization.',
            style: TextStyle(color: Color(0xFF686C75)),
          ),
          const SizedBox(height: 14),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Monthly')),
              ButtonSegment(value: 1, label: Text('Annual')),
            ],
            selected: {_period},
            onSelectionChanged: (value) => setState(() => _period = value.first),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(_period == 0 ? 'Monthly VIP selected' : 'Annual VIP selected')),
              );
            },
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: Center(child: Text(_period == 0 ? 'Subscribe for \$9.99/month' : 'Subscribe for \$79.99/year')),
            ),
          ),
        ],
      ),
    );
  }
}

class _InviteSheet extends StatelessWidget {
  const _InviteSheet();

  @override
  Widget build(BuildContext context) {
    return _SheetScaffold(
      title: 'Invite friends',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Share your profile and grow your circle.'),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF2F3F7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text('pulse.app/invite/420957910'),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Invite link ready to share')),
              );
            },
            icon: const Icon(Icons.share_rounded),
            label: const Text('Share invite'),
          ),
        ],
      ),
    );
  }
}

class _CreatorZoneSheet extends StatelessWidget {
  const _CreatorZoneSheet();

  @override
  Widget build(BuildContext context) {
    return _SheetScaffold(
      title: 'Creator earnings',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Available: 0 coins'),
          const SizedBox(height: 12),
          const LinearProgressIndicator(value: 0.15),
          const SizedBox(height: 8),
          const Text('Complete Say Hi to unlock creator rewards'),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Creator quest marked in progress')),
              );
            },
            child: const Text('Start quest'),
          ),
        ],
      ),
    );
  }
}

class _FeatureSheet extends StatefulWidget {
  const _FeatureSheet({required this.title});
  final String title;

  @override
  State<_FeatureSheet> createState() => _FeatureSheetState();
}

class _FeatureSheetState extends State<_FeatureSheet> {
  @override
  Widget build(BuildContext context) {
    final descriptions = {
      'Income': 'Review earnings, gift income and withdrawal history.',
      'Store': 'Browse profile effects, frames and profile enhancements.',
      'Aristocracy': 'Track your community rank and level rewards.',
    };
    return _SheetScaffold(
      title: widget.title,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(descriptions[widget.title] ?? ''),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: widget.title == 'Aristocracy' ? 0.08 : 0,
            color: const Color(0xFFE4B600),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('${widget.title} view opened')),
              );
            },
            child: const Text('Open'),
          ),
        ],
      ),
    );
  }
}

class _SettingSheet extends StatelessWidget {
  const _SettingSheet({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    if (title == 'Settings') {
      return _SheetScaffold(
        title: 'Settings',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile(title: const Text('Private account'), value: false, onChanged: (_) {}),
            SwitchListTile(title: const Text('Message notifications'), value: true, onChanged: (_) {}),
            SwitchListTile(title: const Text('Dark mode'), value: false, onChanged: (_) {}),
            FilledButton.tonal(
              onPressed: () => Navigator.pop(context),
              child: const Text('Save settings'),
            ),
          ],
        ),
      );
    }

    final isCertification = title == 'Certification';
    return _SheetScaffold(
      title: title,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isCertification
                ? 'Add identity documents and request account verification.'
                : _settingDescription(title),
            style: const TextStyle(color: Color(0xFF686C75)),
          ),
          const SizedBox(height: 14),
          if (isCertification)
            OutlinedButton.icon(
              onPressed: () {},
              icon: const Icon(Icons.upload_file_rounded),
              label: const Text('Choose document'),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('$title updated')),
              );
            },
            child: Text(isCertification ? 'Submit request' : 'Done'),
          ),
        ],
      ),
    );
  }

  String _settingDescription(String title) {
    switch (title) {
      case 'Bag':
        return 'Manage frames, entry effects and profile items.';
      case 'Level':
        return 'Your current level is 1. Earn activity points to advance.';
      case 'Badge':
        return 'View unlocked badges and active achievements.';
      case 'Customer service':
        return 'Describe a problem or chat with support.';
      case 'User feedback':
        return 'Report an issue or suggest an improvement.';
      default:
        return 'Manage this account feature.';
    }
  }
}
