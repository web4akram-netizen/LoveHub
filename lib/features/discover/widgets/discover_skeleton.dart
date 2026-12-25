import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/skeleton.dart';

/// Shimmer placeholders shown while Discover loads nearby people.
class DiscoverSkeletonList extends StatelessWidget {
  const DiscoverSkeletonList({super.key});

  @override
  Widget build(BuildContext context) {
    return SkeletonLoader(
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        itemCount: 4,
        itemBuilder: (context, index) => const _DiscoverSkeletonCard(),
      ),
    );
  }
}

class _DiscoverSkeletonCard extends StatelessWidget {
  const _DiscoverSkeletonCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        gradient: AppGradients.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              const SkeletonCircle(size: 58),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    shape: BoxShape.circle,
                  ),
                  child: const SkeletonCircle(size: 13),
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    SkeletonBox(width: 118, height: 14, radius: 7),
                    SizedBox(width: 7),
                    SkeletonBox(width: 38, height: 19, radius: 10),
                  ],
                ),
                const SizedBox(height: 9),
                const SkeletonBox(width: double.infinity, height: 10, radius: 6),
                const SizedBox(height: 6),
                const SkeletonBox(width: 150, height: 10, radius: 6),
                const SizedBox(height: 10),
                Row(
                  children: const [
                    SkeletonCircle(size: 12),
                    SizedBox(width: 5),
                    SkeletonBox(width: 86, height: 9, radius: 5),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          const SkeletonBox(width: 72, height: 38, radius: 12),
        ],
      ),
    );
  }
}
