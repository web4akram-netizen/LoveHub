import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/guards/auth_guard.dart';
import '../utils/onboarding_repository.dart';
import '../widgets/avatar_picker.dart';

class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  static const _genders = <String, String>{
    'female': 'Female',
    'male': 'Male',
    'other': 'Other',
  };

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _bioController = TextEditingController();
  final _repo = OnboardingRepository();
  final _picker = ImagePicker();

  DateTime? _birthDate;
  String? _gender;
  Uint8List? _photoBytes;
  String? _photoExtension;
  bool _saving = false;
  String? _error;

  DateTime get _latestAdultDate {
    final now = DateTime.now();
    return DateTime(now.year - 18, now.month, now.day);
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
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? _latestAdultDate,
      firstDate: DateTime(DateTime.now().year - 100),
      lastDate: _latestAdultDate,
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
      setState(() => _error = 'Could not open photo picker. Please try again.');
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _error = null);

    final formValid = _formKey.currentState?.validate() ?? false;
    if (!formValid) return;

    if (_birthDate == null) {
      setState(() => _error = 'Please select your date of birth.');
      return;
    }
    if (!_isAdult(_birthDate!)) {
      setState(() => _error = 'You must be 18 or older to use LoveHub.');
      return;
    }
    if (_gender == null) {
      setState(() => _error = 'Please select your gender.');
      return;
    }
    if (_photoBytes == null) {
      setState(() => _error = 'Please add a profile photo.');
      return;
    }

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      setState(() => _error = 'Your session expired. Please log in again.');
      return;
    }
    final email = user.email;
    if (email == null || email.isEmpty) {
      setState(() => _error = 'Missing email on this account.');
      return;
    }

    setState(() => _saving = true);
    try {
      final avatarUrl = await _repo.uploadAvatar(
        userId: user.id,
        bytes: _photoBytes!,
        fileExtension: _photoExtension ?? 'jpg',
      );
      await _repo.saveProfile(
        userId: user.id,
        email: email,
        fullName: _nameController.text,
        birthDate: _birthDate!,
        gender: _gender!,
        bio: _bioController.text,
        avatarUrl: avatarUrl,
      );

      if (!mounted) return;
      AuthGuard.refresh(context);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error = 'Could not save your profile. Please check connection and retry.',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Set up your profile',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Tell others a little about you. You can edit this later.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurface.withOpacity(0.75),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Center(
                      child: AvatarPicker(
                        bytes: _photoBytes,
                        enabled: !_saving,
                        onPick: _pickPhoto,
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      maxLength: 60,
                      decoration: const InputDecoration(
                        labelText: 'Full name',
                        hintText: 'Your name',
                        counterText: '',
                      ),
                      validator: (value) {
                        final name = value?.trim() ?? '';
                        if (name.length < 2) {
                          return 'Enter your full name.';
                        }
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
                                  color: theme.colorScheme.onSurface
                                      .withOpacity(0.5),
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
                      validator: (value) {
                        final bio = value?.trim() ?? '';
                        if (bio.length > 200) return 'Bio must be 200 characters or less.';
                        return null;
                      },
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
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _saving ? null : _submit,
                      child: _saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Complete profile'),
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
}
