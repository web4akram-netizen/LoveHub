import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/guards/auth_guard.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../profile/utils/handle_repository.dart';
import '../../profile/utils/profile_details.dart';
import '../../profile/utils/profile_errors.dart';
import '../../profile/utils/user_handle.dart';
import '../../profile/widgets/profile_details_editor.dart';
import '../../profile/widgets/user_handle_field.dart';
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
  final _handleController = TextEditingController();
  final _bioController = TextEditingController();
  final _repo = OnboardingRepository();
  final _handleRepo = HandleRepository();
  final _picker = ImagePicker();

  DateTime? _birthDate;
  String? _gender;
  ProfileDetails _details = const ProfileDetails();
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
    _handleController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<String?> _checkHandleAvailable() async {
    final handle = normalizeUserHandle(_handleController.text);
    final localError = validateUserHandle(handle);
    if (localError != null) return localError;
    try {
      final result = await _handleRepo.check(handle);
      if (result.available) return null;
      if (result.isTaken) {
        return 'That User ID is already taken. Please choose another.';
      }
      return 'Choose a valid User ID (3–24 lowercase letters, numbers, dots or underscores).';
    } catch (_) {
      return 'Could not check User ID availability. Please try again.';
    }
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
    final handleError = await _checkHandleAvailable();
    if (!mounted) return;
    if (handleError != null) {
      setState(() {
        _saving = false;
        _error = handleError;
      });
      return;
    }
    String? uploadedAvatarUrl;
    try {
      uploadedAvatarUrl = await _repo.uploadAvatar(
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
        avatarUrl: uploadedAvatarUrl,
        handle: normalizeUserHandle(_handleController.text),
        details: _details,
      );

      if (!mounted) return;
      AuthGuard.refresh(context);
    } catch (error) {
      if (uploadedAvatarUrl != null) {
        await _repo.cleanupAvatarAfterFailure(
          avatarUrl: uploadedAvatarUrl,
          userId: user.id,
          error: error,
        );
      }
      if (!mounted) return;
      setState(
        () => _error = profileSaveErrorMessage(
          error,
          fallback:
              'Could not save your profile. Please check connection and retry.',
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        glowBottom: true,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Row(
                  children: [
                    const GlowHeartMark(size: 32),
                    const SizedBox(width: 8),
                    Text(
                      'Profile Setup',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'Step 1 of 1',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    gradient: AppGradients.primaryButton,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withOpacity(0.4),
                        blurRadius: 8,
                        spreadRadius: -1,
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Create Your Profile',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontSize: 25,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.6,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Let people know who you are',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color:
                                    AppColors.textSecondary.withOpacity(0.85),
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Center(
                              child: AvatarPicker(
                                bytes: _photoBytes,
                                enabled: !_saving,
                                onPick: _pickPhoto,
                              ),
                            ),
                            const SizedBox(height: 14),
                            GlassCard(
                              padding:
                                  const EdgeInsets.fromLTRB(14, 12, 14, 14),
                              radius: 20,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const _FieldLabel('Full Name'),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    controller: _nameController,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    textInputAction: TextInputAction.next,
                                    maxLength: 60,
                                    style: theme.textTheme.bodyMedium
                                        ?.copyWith(fontSize: 14),
                                    decoration: const InputDecoration(
                                      hintText: 'Enter your name',
                                      counterText: '',
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 13,
                                      ),
                                    ),
                                    validator: (value) {
                                      final name = value?.trim() ?? '';
                                      if (name.length < 2) {
                                        return 'Enter your full name.';
                                      }
                                      return null;
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            GlassCard(
                              padding:
                                  const EdgeInsets.fromLTRB(14, 12, 14, 14),
                              radius: 20,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const _FieldLabel('User ID'),
                                  const SizedBox(height: 8),
                                  UserHandleField(
                                    controller: _handleController,
                                    enabled: !_saving,
                                    checkAvailability: _handleRepo.check,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            GlassCard(
                              padding:
                                  const EdgeInsets.fromLTRB(14, 12, 14, 14),
                              radius: 20,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 5,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const _FieldLabel('Date of Birth'),
                                        const SizedBox(height: 8),
                                        GestureDetector(
                                          onTap:
                                              _saving ? null : _pickBirthDate,
                                          child: Container(
                                            height: 46,
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 11),
                                            alignment: Alignment.centerLeft,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF140E12),
                                              borderRadius:
                                                  BorderRadius.circular(13),
                                              border: Border.all(
                                                color: AppColors.border,
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    _birthDate == null
                                                        ? 'DD / MM / YYYY'
                                                        : '${_birthDate!.day.toString().padLeft(2, '0')} / '
                                                            '${_birthDate!.month.toString().padLeft(2, '0')} / '
                                                            '${_birthDate!.year}',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: theme
                                                        .textTheme.bodySmall
                                                        ?.copyWith(
                                                      color: _birthDate == null
                                                          ? AppColors.textMuted
                                                          : AppColors
                                                              .textPrimary,
                                                      fontSize: 12.5,
                                                      fontWeight:
                                                          _birthDate == null
                                                              ? FontWeight.w400
                                                              : FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                                Icon(
                                                  Icons.calendar_today_outlined,
                                                  size: 15,
                                                  color: AppColors.accent,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          'Must be 18+',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color: AppColors.textMuted,
                                            fontSize: 10.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    flex: 6,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const _FieldLabel('Gender'),
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children:
                                              _genders.entries.map((entry) {
                                            final selected =
                                                _gender == entry.key;
                                            final icon = switch (entry.key) {
                                              'female' => Icons.female_rounded,
                                              'male' => Icons.male_rounded,
                                              _ => Icons.person_outline_rounded,
                                            };
                                            return GestureDetector(
                                              onTap: _saving
                                                  ? null
                                                  : () => setState(() {
                                                        _gender = selected
                                                            ? null
                                                            : entry.key;
                                                        _error = null;
                                                      }),
                                              child: AnimatedContainer(
                                                duration: const Duration(
                                                  milliseconds: 160,
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 8,
                                                ),
                                                decoration: BoxDecoration(
                                                  gradient: selected
                                                      ? AppGradients.primarySoft
                                                      : null,
                                                  color: selected
                                                      ? null
                                                      : AppColors.surfaceHigh,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                    AppRadius.pill,
                                                  ),
                                                  border: Border.all(
                                                    color: selected
                                                        ? Colors.transparent
                                                        : AppColors.border,
                                                  ),
                                                  boxShadow: selected
                                                      ? [
                                                          BoxShadow(
                                                            color: AppColors
                                                                .primary
                                                                .withOpacity(
                                                                    0.3),
                                                            blurRadius: 10,
                                                            offset:
                                                                const Offset(
                                                                    0, 3),
                                                          ),
                                                        ]
                                                      : const [],
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      icon,
                                                      size: 12,
                                                      color: selected
                                                          ? Colors.white
                                                          : AppColors
                                                              .textSecondary,
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      entry.value,
                                                      style: TextStyle(
                                                        color: selected
                                                            ? Colors.white
                                                            : AppColors
                                                                .textSecondary,
                                                        fontSize: 11.5,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        height: 1.1,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            );
                                          }).toList(),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            GlassCard(
                              padding:
                                  const EdgeInsets.fromLTRB(14, 12, 14, 14),
                              radius: 20,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const _FieldLabel('Short Bio'),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    controller: _bioController,
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    maxLines: 3,
                                    maxLength: 200,
                                    style: theme.textTheme.bodyMedium
                                        ?.copyWith(fontSize: 14),
                                    decoration: const InputDecoration(
                                      hintText:
                                          "What's on your mind? E.g., Looking for good friendship with decent people…",
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 13,
                                      ),
                                    ),
                                    validator: (value) {
                                      final bio = value?.trim() ?? '';
                                      if (bio.length > 200) {
                                        return 'Bio must be 200 characters or less.';
                                      }
                                      return null;
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            ProfileDetailsEditor(
                              initialDetails: _details,
                              enabled: !_saving,
                              onChanged: (details) => _details = details,
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.error.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AppColors.error.withOpacity(0.3),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.error_outline_rounded,
                                      size: 16,
                                      color: AppColors.error,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _error!,
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          color: const Color(0xFFFF8FA6),
                                          fontWeight: FontWeight.w500,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            GradientButton(
                              label: 'Complete Profile',
                              loading: _saving,
                              onPressed: _saving ? null : _submit,
                            ),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.lock_outline_rounded,
                                  size: 13,
                                  color: AppColors.textMuted,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    '18+ only • Your email stays private',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: AppColors.textMuted,
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: AppColors.textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
    );
  }
}
