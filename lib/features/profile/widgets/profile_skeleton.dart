import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/skeleton.dart';

/// Shimmer skeleton shown while profile content is loading or refreshing.
class ProfileSkeleton extends StatelessWidget {
  const ProfileSkeleton({super.key, this.showStats = false});

  /// My Profile shows the stats tiles; public profile does not.
  final bool showStats;

  @override
  Widget build(BuildContext context) {
    return SkeletonLoader(
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
            decoration: BoxDecoration(
              gradient: AppGradients.card,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                if (showStats) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SkeletonCircle(size: 68),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            SizedBox(height: 4),
                            SkeletonBox(width: 150, height: 18, radius: 7),
                            SizedBox(height: 10),
                            SkeletonBox(width: 90, height: 14, radius: 10),
                            SizedBox(height: 10),
                            SkeletonBox(width: 170, height: 11, radius: 6),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const SkeletonBox(
                    width: double.infinity,
                    height: 12,
                    radius: 6,
                  ),
                  const SizedBox(height: 8),
                  const SkeletonBox(width: 220, height: 12, radius: 6),
                  const SizedBox(height: 18),
                  const SkeletonBox(
                    width: double.infinity,
                    height: 44,
                    radius: 13,
                  ),
                ] else ...[
                  const SkeletonCircle(size: 96),
                  const SizedBox(height: 16),
                  const SkeletonBox(width: 160, height: 20, radius: 8),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      SkeletonBox(width: 54, height: 22, radius: 11),
                      SizedBox(width: 8),
                      SkeletonBox(width: 62, height: 22, radius: 11),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (showStats) ...[
            const SizedBox(height: 12),
            Row(
              children: const [
                Expanded(
                  child: SkeletonBox(
                    width: double.infinity,
                    height: 72,
                    radius: 18,
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: SkeletonBox(
                    width: double.infinity,
                    height: 72,
                    radius: 18,
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: SkeletonBox(
                    width: double.infinity,
                    height: 72,
                    radius: 18,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          const SkeletonBox(width: 110, height: 13, radius: 6),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: AppGradients.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                SkeletonBox(width: double.infinity, height: 12, radius: 6),
                SizedBox(height: 9),
                SkeletonBox(width: 240, height: 12, radius: 6),
                SizedBox(height: 9),
                SkeletonBox(width: 180, height: 12, radius: 6),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SkeletonBox(width: 130, height: 13, radius: 6),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: AppGradients.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                SkeletonBox(width: double.infinity, height: 12, radius: 6),
                SizedBox(height: 9),
                SkeletonBox(width: 200, height: 12, radius: 6),
                SizedBox(height: 9),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
