import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../connections/utils/connection_repository.dart';
import '../../connections/widgets/connection_action_bar.dart';
import '../../profile/utils/profile_details.dart';
import '../../profile/widgets/profile_details_view.dart';
import '../utils/discover_preferences.dart';
import '../utils/discover_repository.dart';

class NearbyUserCard extends StatelessWidget {
  const NearbyUserCard({
    super.key,
    required this.user,
    required this.onMessage,
    this.onTap,
    this.distanceMode = DiscoverDistanceMode.kilometers,
    this.connectionStatus = ConnectionStatus.none,
    this.connectionBusy = false,
    this.onConnect,
    this.onAccept,
    this.onDecline,
  });

  final NearbyUser user;
  final VoidCallback onMessage;
  final VoidCallback? onTap;
  final DiscoverDistanceMode distanceMode;
  final ConnectionStatus connectionStatus;
  final bool connectionBusy;
  final VoidCallback? onConnect;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;

  IconData? get _genderIcon => switch (user.gender) {
        'female' => Icons.female_rounded,
        'male' => Icons.male_rounded,
        'other' => Icons.person_outline_rounded,
        _ => null,
      };

  String? get _chipLabel {
    final age = user.age;
    if (age != null) return '$age';
    final label = user.genderLabel;
    return label.isEmpty ? null : label;
  }

  void _openFullProfile(BuildContext context) {
    ProfileDetailsSheet.show(
      context,
      name: user.fullName,
      avatarUrl: user.avatarUrl,
      bio: user.bio,
      details: user.details,
      ageLabel: user.age?.toString(),
      genderLabel: user.genderLabel,
      distanceLabel: user.distanceLabelFor(
        approximate: distanceMode == DiscoverDistanceMode.nearby,
      ),
      isOnline: user.isOnline,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chipLabel = _chipLabel;
    final onlineText = user.isOnline ? 'Online' : null;
    final distanceText = user.distanceLabelFor(
      approximate: distanceMode == DiscoverDistanceMode.nearby,
    );
    final summaryBadges = <Widget>[];
    void addBadge(IconData icon, String? value) {
      if (summaryBadges.length >= 4) return;
      final text = value?.trim() ?? '';
      if (text.isEmpty) return;
      final short = text.length > 24 ? '${text.substring(0, 23)}…' : text;
      summaryBadges.add(_SummaryBadge(icon: icon, label: short));
    }

    addBadge(Icons.height_rounded, formatHeightCm(user.heightCm));
    addBadge(Icons.smoke_free_rounded, user.details.smokingLabel);
    addBadge(Icons.local_bar_outlined, user.details.drinkingLabel);
    addBadge(Icons.work_outline_rounded, user.details.jobTitle);
    addBadge(
      Icons.location_city_rounded,
      user.currentCity ?? user.hometown,
    );

    return GlassCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      radius: 20,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AvatarCircle(
                name: user.fullName,
                imageUrl: user.avatarUrl,
                radius: 29,
                showRing: false,
                showOnline: user.isOnline,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            user.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        if (chipLabel != null) ...[
                          const SizedBox(width: 6),
                          TagChip(label: chipLabel, icon: _genderIcon),
                        ],
                      ],
                    ),
                    if (user.bio.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        user.bio,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary.withOpacity(0.88),
                          fontSize: 12.5,
                          height: 1.38,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 13,
                          color: AppColors.accent.withOpacity(0.85),
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            onlineText == null
                                ? distanceText
                                : '$distanceText • $onlineText',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                              letterSpacing: 0.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              GradientButton(
                label: 'Message',
                onPressed: onMessage,
                expand: false,
                height: 38,
                radius: 12,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                fontSize: 12.5,
              ),
            ],
          ),
          if (summaryBadges.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: summaryBadges,
            ),
          ],
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => _openFullProfile(context),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primaryLight,
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                minimumSize: const Size(0, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              icon: const Icon(Icons.badge_outlined, size: 15),
              label: const Text('View full profile'),
            ),
          ),
          const SizedBox(height: 2),
          ConnectionActionBar(
            status: connectionStatus,
            busy: connectionBusy,
            onConnect: onConnect,
            onAccept: onAccept,
            onDecline: onDecline,
          ),
        ],
      ),
    );
  }
}

class _SummaryBadge extends StatelessWidget {
  const _SummaryBadge({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withOpacity(0.85),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: AppColors.accent),
          const SizedBox(width: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              height: 1.15,
            ),
          ),
        ],
      ),
    );
  }
}
