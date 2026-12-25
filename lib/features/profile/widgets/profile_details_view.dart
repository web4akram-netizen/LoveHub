import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../utils/profile_details.dart';

/// Clean compact rows/chips for extended partner details.
///
/// Public payloads are already privacy-masked by Supabase RPCs, so null values
/// simply mean "not shared / hidden" and are omitted.
class ProfileDetailsSection extends StatelessWidget {
  const ProfileDetailsSection({
    super.key,
    required this.details,
    this.bio = '',
    this.showBio = false,
  });

  final ProfileDetails details;
  final String bio;
  final bool showBio;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = <Widget>[];
    final height = formatHeightCm(details.heightCm);
    final weight = formatWeightKg(details.weightKg);
    final smoking = details.smokingLabel;
    final drinking = details.drinkingLabel;
    final job = details.jobLine;
    final income = details.incomeRange?.trim();
    final currentCity = details.currentCity?.trim();
    final hometown = details.hometown?.trim();
    final trimmedBio = bio.trim();

    if (showBio && trimmedBio.isNotEmpty) {
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            trimmedBio,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary.withOpacity(0.92),
              fontSize: 13.5,
              height: 1.45,
            ),
          ),
        ),
      );
    }

    void addRow(IconData icon, String label, String? value) {
      if (value == null || value.trim().isEmpty) return;
      rows.add(
        _DetailRow(
          icon: icon,
          label: label,
          value: value.trim(),
        ),
      );
    }

    addRow(Icons.height_rounded, 'Height', height);
    addRow(Icons.monitor_weight_outlined, 'Weight', weight);
    addRow(Icons.smoke_free_rounded, 'Smoking', smoking);
    addRow(Icons.local_bar_outlined, 'Drinking', drinking);
    addRow(Icons.work_outline_rounded, 'Work', job);
    addRow(Icons.payments_outlined, 'Income range', income);
    addRow(Icons.location_city_rounded, 'Current city', currentCity);
    addRow(Icons.home_outlined, 'Hometown', hometown);

    final hobbies = details.hobbies
        .map((hobby) => hobby.trim())
        .where((hobby) => hobby.isNotEmpty)
        .toList(growable: false);
    if (hobbies.isNotEmpty) {
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.interests_outlined,
                    size: 15,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    'Hobbies',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final hobby in hobbies)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        hobby,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (rows.isEmpty) {
      return Text(
        'No partner details shared yet.',
        style: theme.textTheme.bodySmall?.copyWith(
          color: AppColors.textMuted,
          fontSize: 12.5,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: AppColors.accent),
          const SizedBox(width: 7),
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
                height: 1.4,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lightweight full-profile bottom sheet opened from a Discover card.
class ProfileDetailsSheet extends StatelessWidget {
  const ProfileDetailsSheet({
    super.key,
    required this.name,
    required this.avatarUrl,
    required this.bio,
    required this.details,
    this.ageLabel,
    this.genderLabel,
    this.distanceLabel,
    this.isOnline = false,
  });

  final String name;
  final String avatarUrl;
  final String bio;
  final ProfileDetails details;
  final String? ageLabel;
  final String? genderLabel;
  final String? distanceLabel;
  final bool isOnline;

  static Future<void> show(
    BuildContext context, {
    required String name,
    required String avatarUrl,
    required String bio,
    required ProfileDetails details,
    String? ageLabel,
    String? genderLabel,
    String? distanceLabel,
    bool isOnline = false,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.58),
      builder: (_) => ProfileDetailsSheet(
        name: name,
        avatarUrl: avatarUrl,
        bio: bio,
        details: details,
        ageLabel: ageLabel,
        genderLabel: genderLabel,
        distanceLabel: distanceLabel,
        isOnline: isOnline,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxHeight = MediaQuery.of(context).size.height * 0.82;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF261920), Color(0xFF120B0F)],
          ),
          border: Border.all(color: AppColors.primary.withOpacity(0.20)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.45),
              blurRadius: 28,
              offset: const Offset(0, -8),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.textMuted.withOpacity(0.35),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      AvatarCircle(
                        name: name,
                        imageUrl: avatarUrl,
                        radius: 28,
                        showRing: false,
                        showOnline: isOnline,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (ageLabel != null)
                                  TagChip(label: ageLabel!),
                                if (genderLabel != null &&
                                    genderLabel!.isNotEmpty)
                                  TagChip(label: genderLabel!),
                                if (distanceLabel != null)
                                  TagChip(
                                    label: distanceLabel!,
                                    icon: Icons.location_on_outlined,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const SectionLabel('Full Profile'),
                  GlassCard(
                    padding: const EdgeInsets.all(15),
                    radius: 20,
                    child: ProfileDetailsSection(
                      details: details,
                      bio: bio,
                      showBio: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
