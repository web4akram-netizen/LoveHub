import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/profile_repository.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, required this.profile});

  final UserProfile profile;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  static const Map<String, String> _genders = {
    'female': 'Female',
    'male': 'Male',
    'other': 'Other',
  };

  final _formKey = GlobalKey<FormState>();
  final _repo = ProfileRepository();
  final _picker = ImagePicker();
  late final TextEditingController _nameController;
  late final TextEditingController _bioController;

  late DateTime? _birthDate;
  late String? _gender;
  late String _avatarUrl;
  Uint8List? _photoBytes;
  String? _photoExtension;
  bool _saving = false;
  String? _error;

  DateTime get _latestAdultDate {
    final now = DateTime.now();
    return DateTime(now.year - 18, now.month, now.day);
  }

  @override
  void initState() {
    super.initState();
    final profile = widget.profile;
    _nameController = TextEditingController(text: profile.fullName);
    _bioController = TextEditingController(text: profile.bio);
    _birthDate = profile.birthDate;
    _gender = profile.gender.isEmpty ? null : profile.gender;
    _avatarUrl = profile.avatarUrl;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  bool _isAdult(DateTime birthDate) {
    final latest = _latestAdultDate;
    final dateOnly = DateTime(birthDate.year, birthDate.month, birthDate.day);
    return !dateOnly.isAfter(latest);
  }

  Future<void> _pickBirthDate() async {
    if (_saving) return;
    final initial = _birthDate;
    final latest = _latestAdultDate;
    final picked = await showDatePicker(
      context: context,
      initialDate:
          initial != null && !initial.isAfter(latest) ? initial : latest,
      firstDate: DateTime(DateTime.now().year - 100),
      lastDate: latest,
      helpText: 'Select your date of birth (18+)',
    );
    if (picked != null) {
      setState(() {
        _birthDate = picked;
        _error = null;
      });
    }
  }

  Future<void> _pickPhoto() async {
    if (_saving) return;
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
      if (!mounted) return;
      setState(() {
        _photoBytes = bytes;
        _photoExtension = ext;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not open photo picker. Please retry.');
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _error = null);

    final formValid = _formKey.currentState?.validate() ?? false;
    if (!formValid) return;

    if (_birthDate != null && !_isAdult(_birthDate!)) {
      setState(() => _error = 'You must be 18 or older to use LoveHub.');
      return;
    }
    if (_gender == null) {
      setState(() => _error = 'Please select your gender.');
      return;
    }

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      setState(() => _error = 'Session expired. Please log in again.');
      return;
    }

    setState(() => _saving = true);
    try {
      var avatarUrl = _avatarUrl;
      if (_photoBytes != null) {
        avatarUrl = await _repo.uploadAvatar(
          userId: user.id,
          bytes: _photoBytes!,
          fileExtension: _photoExtension ?? 'jpg',
        );
      }
      await _repo.updateProfile(
        userId: user.id,
        fullName: _nameController.text,
        bio: _bioController.text,
        gender: _gender,
        birthDate: _birthDate,
        avatarUrl: avatarUrl,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error = 'Could not save your profile. Check connection and retry.',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasPhoto = _photoBytes != null;
    final hasNetworkPhoto = !hasPhoto && _avatarUrl.isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: _saving ? null : _pickPhoto,
                        child: CircleAvatar(
                          radius: 52,
                          backgroundColor: theme.colorScheme.surface,
                          backgroundImage: hasPhoto
                              ? MemoryImage(_photoBytes!)
                              : (hasNetworkPhoto
                                  ? NetworkImage(_avatarUrl)
                                  : null),
                          child: !hasPhoto && !hasNetworkPhoto
                              ? Icon(
                                  Icons.add_a_photo_outlined,
                                  size: 30,
                                  color:
                                      theme.colorScheme.onSurface.withOpacity(0.6),
                                )
                              : null,
                        ),
                      ),
                      TextButton(
                        onPressed: _saving ? null : _pickPhoto,
                        child: const Text('Change photo'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 60,
                  decoration: const InputDecoration(
                    labelText: 'Full name',
                    counterText: '',
                  ),
                  validator: (value) {
                    final name = value?.trim() ?? '';
                    if (name.length < 2) return 'Enter your full name.';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                InkWell(
                  onTap: _pickBirthDate,
                  borderRadius: BorderRadius.circular(16),
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Date of birth (18+)',
                      suffixIcon: Icon(Icons.calendar_today_outlined),
                    ),
                    child: Text(
                      _birthDate == null
                          ? 'Select date of birth'
                          : '${_birthDate!.day.toString().padLeft(2, '0')}/'
                              '${_birthDate!.month.toString().padLeft(2, '0')}/'
                              '${_birthDate!.year}',
                      style: _birthDate == null
                          ? theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurface.withOpacity(0.5),
                            )
                          : theme.textTheme.bodyMedium,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Gender',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withOpacity(0.75),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: _genders.entries.map((entry) {
                    return ChoiceChip(
                      label: Text(entry.value),
                      selected: _gender == entry.key,
                      onSelected: _saving
                          ? null
                          : (selected) => setState(() {
                                _gender = selected ? entry.key : null;
                                _error = null;
                              }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _bioController,
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 3,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    labelText: 'Short bio',
                    hintText: 'A few words about you',
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save changes'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
