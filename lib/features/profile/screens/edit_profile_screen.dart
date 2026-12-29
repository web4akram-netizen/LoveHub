import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../utils/handle_repository.dart';
import '../utils/profile_errors.dart';
import '../utils/profile_repository.dart';
import '../utils/user_handle.dart';
import '../widgets/profile_details_editor.dart';
import '../widgets/user_handle_field.dart';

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
  final _handleRepo = HandleRepository();
  final _picker = ImagePicker();
  late final TextEditingController _nameController;
  late final TextEditingController _handleController;
  late final TextEditingController _bioController;

  late DateTime? _birthDate;
  late String? _gender;
  late String _avatarUrl;
  late ProfileDetails _details;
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
    _handleController = TextEditingController(
      text: normalizeUserHandle(profile.handle),
    );
    _bioController = TextEditingController(text: profile.bio);
    _birthDate = profile.birthDate;
    _gender = profile.gender.isEmpty ? null : profile.gender;
    _avatarUrl = profile.avatarUrl;
    _details = profile.details;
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
    if (handle == normalizeUserHandle(widget.profile.handle)) return null;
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
    final handleError = await _checkHandleAvailable();
    if (!mounted) return;
    if (handleError != null) {
      setState(() {
        _saving = false;
        _error = handleError;
      });
      return;
    }
    final previousAvatarUrl = _avatarUrl;
    String? uploadedAvatarUrl;
    var avatarSaved = false;
    try {
      var avatarUrl = _avatarUrl;
      if (_photoBytes != null) {
        uploadedAvatarUrl = await _repo.uploadAvatar(
          userId: user.id,
          bytes: _photoBytes!,
          fileExtension: _photoExtension ?? 'jpg',
        );
        avatarUrl = uploadedAvatarUrl;
      }
      await _repo.updateProfile(
        userId: user.id,
        fullName: _nameController.text,
        bio: _bioController.text,
        gender: _gender,
        birthDate: _birthDate,
        avatarUrl: avatarUrl,
        handle: normalizeUserHandle(_handleController.text),
        details: _details,
      );
      avatarSaved = true;
      if (uploadedAvatarUrl != null &&
          previousAvatarUrl.isNotEmpty &&
          previousAvatarUrl != uploadedAvatarUrl) {
        await _repo.deleteAvatarIfUnreferenced(
          previousAvatarUrl,
          userId: user.id,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!avatarSaved && uploadedAvatarUrl != null) {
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
          fallback: 'Could not save your profile. Check connection and retry.',
        ),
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
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 16, 4),
                child: Row(
                  children: [
                    HeaderIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      onTap: () => Navigator.of(context).maybePop(),
                      tooltip: 'Back',
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Edit Profile',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    const GlowHeartMark(size: 32),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: GestureDetector(
                            onTap: _saving ? null : _pickPhoto,
                            child: SizedBox(
                              width: 156,
                              height: 146,
                              child: Stack(
                                alignment: Alignment.topCenter,
                                clipBehavior: Clip.none,
                                children: [
                                  Container(
                                    width: 126,
                                    height: 126,
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: AppGradients.avatarRing,
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.primary
                                              .withOpacity(0.3),
                                          blurRadius: 26,
                                          spreadRadius: -2,
                                        ),
                                      ],
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        color: AppColors.background,
                                        shape: BoxShape.circle,
                                      ),
                                      child: ClipOval(
                                        child: SizedBox(
                                          width: 114,
                                          height: 114,
                                          child: hasPhoto
                                              ? Image.memory(
                                                  _photoBytes!,
                                                  fit: BoxFit.cover,
                                                )
                                              : hasNetworkPhoto
                                                  ? Image.network(
                                                      _avatarUrl,
                                                      fit: BoxFit.cover,
                                                      errorBuilder:
                                                          (_, __, ___) =>
                                                              _fallbackAvatar(),
                                                    )
                                                  : _fallbackAvatar(),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    bottom: 0,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        gradient: AppGradients.primaryButton,
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.pill,
                                        ),
                                        border: Border.all(
                                          color: AppColors.background
                                              .withOpacity(0.85),
                                          width: 2,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: AppColors.primary
                                                .withOpacity(0.4),
                                            blurRadius: 16,
                                            offset: const Offset(0, 5),
                                          ),
                                        ],
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.camera_alt_rounded,
                                            size: 14,
                                            color: Colors.white,
                                          ),
                                          SizedBox(width: 6),
                                          Text(
                                            'Change Photo',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        GlassCard(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                          radius: 20,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _FieldLabel('Full Name'),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: _nameController,
                                textCapitalization: TextCapitalization.words,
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
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                          radius: 20,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _FieldLabel('User ID'),
                              const SizedBox(height: 8),
                              UserHandleField(
                                controller: _handleController,
                                enabled: !_saving,
                                initialHandle: widget.profile.handle,
                                checkAvailability: _handleRepo.check,
                                showCopyButton: true,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        GlassCard(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                          radius: 20,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 5,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _FieldLabel('Date of Birth'),
                                    const SizedBox(height: 8),
                                    GestureDetector(
                                      onTap: _saving ? null : _pickBirthDate,
                                      child: Container(
                                        height: 46,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 11,
                                        ),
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
                                                overflow: TextOverflow.ellipsis,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                  color: _birthDate == null
                                                      ? AppColors.textMuted
                                                      : AppColors.textPrimary,
                                                  fontSize: 12.5,
                                                  fontWeight: _birthDate == null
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
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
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
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _FieldLabel('Gender'),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: _genders.entries.map((entry) {
                                        final selected = _gender == entry.key;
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
                                            padding: const EdgeInsets.symmetric(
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
                                                        color: AppColors.primary
                                                            .withOpacity(0.3),
                                                        blurRadius: 10,
                                                        offset:
                                                            const Offset(0, 3),
                                                      ),
                                                    ]
                                                  : const [],
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  icon,
                                                  size: 12,
                                                  color: selected
                                                      ? Colors.white
                                                      : AppColors.textSecondary,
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
                                                    fontWeight: FontWeight.w600,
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
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                          radius: 20,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _FieldLabel('Short Bio'),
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
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.error,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        GradientButton(
                          label: 'Save Changes',
                          loading: _saving,
                          onPressed: _saving ? null : _save,
                        ),
                      ],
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

  Widget _fallbackAvatar() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4A3A43), Color(0xFF2B2027)],
        ),
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.person_rounded,
        size: 64,
        color: Color(0xD9FFFFFF),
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
