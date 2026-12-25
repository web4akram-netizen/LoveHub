import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../utils/chat_repository.dart';
import '../utils/chat_time.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isMine,
  });

  final ChatMessage message;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onBubble = isMine ? Colors.white : AppColors.textPrimary;

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.76,
        ),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 7),
        decoration: BoxDecoration(
          gradient: isMine ? AppGradients.primarySoft : null,
          color: isMine ? null : AppColors.surfaceHigh.withOpacity(0.9),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isMine ? 18 : 5),
            bottomRight: Radius.circular(isMine ? 5 : 18),
          ),
          border: isMine
              ? null
              : Border.all(color: AppColors.border.withOpacity(0.9)),
          boxShadow: [
            BoxShadow(
              color: isMine
                  ? AppColors.primary.withOpacity(0.22)
                  : Colors.black.withOpacity(0.22),
              blurRadius: isMine ? 16 : 10,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment:
              isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Text(
              message.body,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: onBubble,
                fontSize: 14,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              chatClock(message.createdAt),
              style: theme.textTheme.labelSmall?.copyWith(
                color: onBubble.withOpacity(0.7),
                fontSize: 9.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
