import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/skeleton.dart';

/// Shimmer placeholders for the chat inbox list.
class ChatListSkeleton extends StatelessWidget {
  const ChatListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return SkeletonLoader(
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        itemCount: 6,
        itemBuilder: (context, index) => const _ChatTileSkeleton(),
      ),
    );
  }
}

class _ChatTileSkeleton extends StatelessWidget {
  const _ChatTileSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        gradient: AppGradients.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const SkeletonCircle(size: 54),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: const [
                    SkeletonBox(width: 104, height: 12, radius: 6),
                    Spacer(),
                    SkeletonBox(width: 38, height: 8, radius: 4),
                  ],
                ),
                const SizedBox(height: 10),
                const SkeletonBox(width: double.infinity, height: 10, radius: 5),
                const SizedBox(height: 6),
                const SkeletonBox(width: 138, height: 10, radius: 5),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shimmer message bubbles shown while a chat room loads.
class ChatMessagesSkeleton extends StatelessWidget {
  const ChatMessagesSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return SkeletonLoader(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        children: const [
          _BubbleSkeleton(mine: false, width: 210, height: 42),
          SizedBox(height: 12),
          _BubbleSkeleton(mine: true, width: 176, height: 54),
          SizedBox(height: 12),
          _BubbleSkeleton(mine: false, width: 248, height: 66),
          SizedBox(height: 12),
          _BubbleSkeleton(mine: true, width: 150, height: 40),
          SizedBox(height: 12),
          _BubbleSkeleton(mine: false, width: 190, height: 46),
          SizedBox(height: 12),
          _BubbleSkeleton(mine: true, width: 226, height: 52),
        ],
      ),
    );
  }
}

class _BubbleSkeleton extends StatelessWidget {
  const _BubbleSkeleton({
    required this.mine,
    required this.width,
    required this.height,
  });

  final bool mine;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: SkeletonBox(
        width: width,
        height: height,
        radius: 18,
      ),
    );
  }
}
