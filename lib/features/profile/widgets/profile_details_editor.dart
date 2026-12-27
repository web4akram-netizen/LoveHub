import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../utils/profile_details.dart';

/// Optional partner-selection details editor shared by onboarding and
/// Edit Profile. All fields are optional; privacy toggles default to
/// "Hide income" ON and "Hide exact weight" OFF.
class ProfileDetailsEditor extends StatefulWidget {
  const ProfileDetailsEditor({
    super.key,
    required this.initialDetails,
    required this.onChanged,
    this.enabled = true,
  });

  final ProfileDetails initialDetails;
  final ValueChanged<ProfileDetails> onChanged;
  final bool enabled;

  @override
  State<ProfileDetailsEditor> createState() => _ProfileDetailsEditorState();
}

class _ProfileDetailsEditorState extends State<ProfileDetailsEditor> {
  late final TextEditingController _heightController;
  late final TextEditingController _weightController;
  late final TextEditingController _jobTitleController;
  late final TextEditingController _companyController;
  late final TextEditingController _hometownController;
  late final TextEditingController _currentCityController;
  final _customHobbyController = TextEditingController();

  String? _smokingHabit;
  String? _drinkingHabit;
  String? _incomeRange;
  final Set<String> _hobbies = <String>{};
  bool _hideIncome = true;
  bool _hideExactWeight = false;

  @override
  void initState() {
    super.initState();
    final details = widget.initialDetails;
    _heightController =
        TextEditingController(text: details.heightCm?.toString() ?? '');
    _weightController =
        TextEditingController(text: details.weightKg?.toString() ?? '');
    _jobTitleController = TextEditingController(text: details.jobTitle ?? '');
    _companyController = TextEditingController(text: details.company ?? '');
    _hometownController = TextEditingController(text: details.hometown ?? '');
    _currentCityController =
        TextEditingController(text: details.currentCity ?? '');
    _smokingHabit = smokingHabitOptions.containsKey(details.smokingHabit)
        ? details.smokingHabit
        : null;
    _drinkingHabit = drinkingHabitOptions.containsKey(details.drinkingHabit)
        ? details.drinkingHabit
        : null;
    _incomeRange = incomeRangeOptions.contains(details.incomeRange)
        ? details.incomeRange
        : null;
    _hobbies.addAll(details.hobbies);
    _hideIncome = details.hideIncome;
    _hideExactWeight = details.hideExactWeight;
  }

  @override
  void dispose() {
    _heightController.dispose();
    _weightController.dispose();
    _jobTitleController.dispose();
    _companyController.dispose();
    _hometownController.dispose();
    _currentCityController.dispose();
    _customHobbyController.dispose();
    super.dispose();
  }

  String? _trimmed(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  void _emit() {
    widget.onChanged(
      ProfileDetails(
        heightCm: int.tryParse(_heightController.text.trim()),
        weightKg: int.tryParse(_weightController.text.trim()),
        smokingHabit: _smokingHabit,
        drinkingHabit: _drinkingHabit,
        hobbies: _hobbies.toList(growable: false),
        jobTitle: _trimmed(_jobTitleController),
        company: _trimmed(_companyController),
        incomeRange: _incomeRange,
        hometown: _trimmed(_hometownController),
        currentCity: _trimmed(_currentCityController),
        hideIncome: _hideIncome,
        hideExactWeight: _hideExactWeight,
      ),
    );
  }

  void _toggleHobby(String hobby) {
    if (!widget.enabled) return;
    setState(() {
      if (_hobbies.contains(hobby)) {
        _hobbies.remove(hobby);
      } else {
        if (_hobbies.length >= 12) return;
        _hobbies.add(hobby);
      }
    });
    _emit();
  }

  void _addCustomHobby() {
    if (!widget.enabled) return;
    final value = _customHobbyController.text.trim();
    if (value.isEmpty) return;
    if (value.length > 24) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Hobby must be 24 characters or less.')),
        );
      return;
    }
    if (_hobbies.contains(value)) {
      _customHobbyController.clear();
      return;
    }
    if (_hobbies.length >= 12) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('You can add up to 12 hobbies.')),
        );
      return;
    }
    setState(() => _hobbies.add(value));
    _customHobbyController.clear();
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allHobbies = <String>[
      ...hobbySuggestions,
      for (final hobby in _hobbies)
        if (!hobbySuggestions.contains(hobby)) hobby,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassCard(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          radius: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _EditorHeading(
                icon: Icons.accessibility_new_rounded,
                title: 'Partner Details',
                subtitle:
                    'Optional details that help people know you better. You control what stays private.',
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _EditorLabel('Height (cm)'),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _heightController,
                          enabled: widget.enabled,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          maxLength: 3,
                          onChanged: (_) => _emit(),
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontSize: 14),
                          decoration: const InputDecoration(
                            hintText: 'e.g., 170',
                            counterText: '',
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
                          ),
                          validator: (value) {
                            final text = value?.trim() ?? '';
                            if (text.isEmpty) return null;
                            final cm = int.tryParse(text);
                            if (cm == null || cm < 100 || cm > 250) {
                              return 'Enter 100–250 cm.';
                            }
                            return null;
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _EditorLabel('Weight (kg)'),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _weightController,
                          enabled: widget.enabled,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          maxLength: 3,
                          onChanged: (_) => _emit(),
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontSize: 14),
                          decoration: const InputDecoration(
                            hintText: 'e.g., 65',
                            counterText: '',
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
                          ),
                          validator: (value) {
                            final text = value?.trim() ?? '';
                            if (text.isEmpty) return null;
                            final kg = int.tryParse(text);
                            if (kg == null || kg < 30 || kg > 300) {
                              return 'Enter 30–300 kg.';
                            }
                            return null;
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              _ToggleRow(
                icon: Icons.visibility_off_outlined,
                title: 'Hide exact weight',
                subtitle:
                    'Weight stays hidden on your public profile and Discover',
                value: _hideExactWeight,
                onChanged: widget.enabled
                    ? (value) {
                        setState(() => _hideExactWeight = value);
                        _emit();
                      }
                    : null,
              ),
              const SizedBox(height: 12),
              const _EditorLabel('Smoking'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  _ChoicePill(
                    label: 'Not specified',
                    selected: _smokingHabit == null,
                    onTap: widget.enabled
                        ? () {
                            setState(() => _smokingHabit = null);
                            _emit();
                          }
                        : null,
                  ),
                  for (final entry in smokingHabitOptions.entries)
                    _ChoicePill(
                      label: entry.value,
                      selected: _smokingHabit == entry.key,
                      onTap: widget.enabled
                          ? () {
                              setState(() => _smokingHabit = entry.key);
                              _emit();
                            }
                          : null,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const _EditorLabel('Drinking'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  _ChoicePill(
                    label: 'Not specified',
                    selected: _drinkingHabit == null,
                    onTap: widget.enabled
                        ? () {
                            setState(() => _drinkingHabit = null);
                            _emit();
                          }
                        : null,
                  ),
                  for (final entry in drinkingHabitOptions.entries)
                    _ChoicePill(
                      label: entry.value,
                      selected: _drinkingHabit == entry.key,
                      onTap: widget.enabled
                          ? () {
                              setState(() => _drinkingHabit = entry.key);
                              _emit();
                            }
                          : null,
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          radius: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _EditorHeading(
                icon: Icons.interests_outlined,
                title: 'Hobbies & Interests',
                subtitle: 'Pick a few or add your own (up to 12)',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final hobby in allHobbies)
                    _ChoicePill(
                      label: hobby,
                      selected: _hobbies.contains(hobby),
                      onTap: widget.enabled ? () => _toggleHobby(hobby) : null,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customHobbyController,
                      enabled: widget.enabled,
                      maxLength: 24,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _addCustomHobby(),
                      style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13.5),
                      decoration: const InputDecoration(
                        hintText: 'Add custom hobby',
                        counterText: '',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GradientButton(
                    label: 'Add',
                    icon: Icons.add_rounded,
                    onPressed: widget.enabled ? _addCustomHobby : null,
                    expand: false,
                    height: 46,
                    radius: 14,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    fontSize: 12.5,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          radius: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _EditorHeading(
                icon: Icons.work_outline_rounded,
                title: 'Work & Background',
                subtitle: 'Optional • share only what feels comfortable',
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _EditorLabel('Job / Profession'),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _jobTitleController,
                          enabled: widget.enabled,
                          textCapitalization: TextCapitalization.words,
                          maxLength: 60,
                          onChanged: (_) => _emit(),
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontSize: 13.5),
                          decoration: const InputDecoration(
                            hintText: 'e.g., Designer',
                            counterText: '',
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _EditorLabel('Company'),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _companyController,
                          enabled: widget.enabled,
                          textCapitalization: TextCapitalization.words,
                          maxLength: 60,
                          onChanged: (_) => _emit(),
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontSize: 13.5),
                          decoration: const InputDecoration(
                            hintText: 'e.g., Acme',
                            counterText: '',
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const _EditorLabel('Income range'),
              const SizedBox(height: 8),
              Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF140E12),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: AppColors.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    value: _incomeRange ?? '',
                    dropdownColor: AppColors.surfaceHigh,
                    icon:       Icon(
                      Icons.expand_more_rounded,
                      color: AppColors.accent,
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 13.5,
                      color: AppColors.textPrimary,
                    ),
                    onChanged: widget.enabled
                        ? (value) {
                            setState(() {
                              _incomeRange = (value == null || value.isEmpty)
                                  ? null
                                  : value;
                            });
                            _emit();
                          }
                        : null,
                    items: [
                      const DropdownMenuItem<String>(
                        value: '',
                        child: Text('Prefer not to say'),
                      ),
                      for (final option in incomeRangeOptions)
                        DropdownMenuItem<String>(
                          value: option,
                          child: Text(option),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Use a preset bracket only — never enter bank account or raw financial details.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.textMuted,
                  fontSize: 10.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 6),
              _ToggleRow(
                icon: Icons.visibility_off_outlined,
                title: 'Hide income',
                subtitle:
                    'On by default — income range is never shown publicly',
                value: _hideIncome,
                onChanged: widget.enabled
                    ? (value) {
                        setState(() => _hideIncome = value);
                        _emit();
                      }
                    : null,
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _EditorLabel('Current city'),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _currentCityController,
                          enabled: widget.enabled,
                          textCapitalization: TextCapitalization.words,
                          maxLength: 60,
                          onChanged: (_) => _emit(),
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontSize: 13.5),
                          decoration: const InputDecoration(
                            hintText: 'e.g., Mumbai',
                            counterText: '',
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _EditorLabel('Hometown'),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _hometownController,
                          enabled: widget.enabled,
                          textCapitalization: TextCapitalization.words,
                          maxLength: 60,
                          onChanged: (_) => _emit(),
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontSize: 13.5),
                          decoration: const InputDecoration(
                            hintText: 'e.g., Pune',
                            counterText: '',
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                        Icon(
                    Icons.info_outline_rounded,
                    size: 14,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'City and hometown are text details only. Nearby distance still uses your live GPS location and respects your distance privacy setting.',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EditorHeading extends StatelessWidget {
  const _EditorHeading({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.primary.withOpacity(0.12),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: AppColors.primary.withOpacity(0.28)),
          ),
          child: Icon(icon, size: 17, color: AppColors.accent),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.textMuted,
                  fontSize: 11,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EditorLabel extends StatelessWidget {
  const _EditorLabel(this.text);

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

class _ChoicePill extends StatelessWidget {
  const _ChoicePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          gradient: selected ? AppGradients.primarySoft : null,
          color: selected ? null : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: selected ? Colors.transparent : AppColors.border,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: AppColors.primary.withOpacity(0.28),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : const [],
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : AppColors.textSecondary,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            height: 1.15,
          ),
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.accent),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.textMuted,
                  fontSize: 11,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Switch(value: value, onChanged: onChanged),
      ],
    );
  }
}
