import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/skeleton.dart';

/// Shimmer placeholders shown while the Feed loads posts.
class FeedSkeletonList extends StatelessWidget {
  const FeedSkeletonList({super.key});

  @override
  Widget build(BuildContext context) {
    return SkeletonLoader(
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        itemCount: 3,
        itemBuilder: (context, index) => const _FeedSkeletonCard(),
      ),
    );
  }
}

class _FeedSkeletonCard extends StatelessWidget {
  const _FeedSkeletonCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppGradients.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SkeletonCircle(size: 46),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    SkeletonBox(width: 112, height: 12, radius: 6),
                    SizedBox(height: 7),
                    SkeletonBox(width: 62, height: 9, radius: 5),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const SkeletonBox(width: 74, height: 34, radius: 11),
            ],
          ),
          const SizedBox(height: 14),
          const SkeletonBox(width: double.infinity, height: 11, radius: 6),
          const SizedBox(height: 7),
          const SkeletonBox(width: 210, height: 11, radius: 6),
          const SizedBox(height: 13),
          const AspectRatio(
            aspectRatio: 4 / 3,
            child: SkeletonBox(
              width: double.infinity,
              height: null,
              radius: 16,
            ),
          ),
          const SizedBox(height: 14),
          Container(height: 1, color: AppColors.borderSoft),
          const SizedBox(height: 12),
          Row(
            children: const [
              SkeletonCircle(size: 18),
              SizedBox(width: 6),
              SkeletonBox(width: 42, height: 10, radius: 5),
              SizedBox(width: 20),
              SkeletonCircle(size: 18),
              SizedBox(width: 6),
              SkeletonBox(width: 62, height: 10, radius: 5),
              Spacer(),
              SkeletonCircle(size: 18),
              SizedBox(width: 12),
              SkeletonCircle(size: 18),
            ],
          ),
        ],
      ),
    );
  }
}
