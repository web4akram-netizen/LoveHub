import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../utils/chat_repository.dart';
import '../utils/chat_time.dart';

class ConversationTile extends StatelessWidget {
  const ConversationTile({
    super.key,
    required this.conversation,
    required this.onTap,
  });

  final ConversationSummary conversation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = conversation.otherUserName;
    final hasLastMessage = conversation.lastMessageBody.isNotEmpty;
    final unreadCount = conversation.unreadCount;

    return GlassCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(13),
      radius: 20,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AvatarCircle(
            name: name,
            imageUrl: conversation.otherUserAvatarUrl,
            radius: 27,
            showRing: conversation.unread,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 15,
                          fontWeight: conversation.unread
                              ? FontWeight.w700
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      chatTimeAgo(conversation.lastMessageAt),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: conversation.unread
                            ? AppColors.accent
                            : AppColors.textMuted,
                        fontSize: 11,
                        fontWeight: conversation.unread
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (conversation.lastSenderIsMe && hasLastMessage) ...[
                      Icon(
                        conversation.lastMessageRead
                            ? Icons.done_all_rounded
                            : Icons.done_rounded,
                        size: 14,
                        color: conversation.lastMessageRead
                            ? AppColors.accent
                            : AppColors.textMuted,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Expanded(
                      child: Text(
                        hasLastMessage
                            ? conversation.lastMessageBody
                            : 'No messages yet — say hello',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: conversation.unread
                              ? AppColors.textPrimary.withOpacity(0.94)
                              : AppColors.textSecondary.withOpacity(0.82),
                          fontWeight: conversation.unread
                              ? FontWeight.w600
                              : FontWeight.w400,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    if (conversation.lastSenderIsMe &&
                        hasLastMessage &&
                        unreadCount == 0) ...[
                      const SizedBox(width: 6),
                      Text(
                        conversation.lastMessageRead ? 'Read' : 'Sent',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: conversation.lastMessageRead
                              ? AppColors.accent
                              : AppColors.textMuted,
                          fontSize: 10,
                          fontWeight: conversation.lastMessageRead
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                    if (unreadCount > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        constraints: const BoxConstraints(
                          minWidth: 22,
                          minHeight: 22,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: AppGradients.primarySoft,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.45),
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withOpacity(0.45),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Text(
                          unreadCount > 99 ? '99+' : '$unreadCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            height: 1.05,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (conversation.waitingForReply) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: AppColors.warning.withOpacity(0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                              Icon(
                          Icons.hourglass_bottom_rounded,
                          size: 12,
                          color: AppColors.warning,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Waiting for reply',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.warning,
                            fontWeight: FontWeight.w700,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
