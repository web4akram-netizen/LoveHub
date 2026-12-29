import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../notifications/widgets/notification_bell_button.dart';
import '../utils/chat_repository.dart';
import '../widgets/chat_skeletons.dart';
import '../widgets/conversation_tile.dart';
import 'chat_room_screen.dart';

class ChatsOverviewScreen extends StatefulWidget {
  const ChatsOverviewScreen({
    super.key,
    this.onOpenNotifications,
    this.unreadNotifications = 0,
    this.onUnreadChanged,
  });

  final VoidCallback? onOpenNotifications;
  final int unreadNotifications;
  final ValueChanged<int>? onUnreadChanged;

  @override
  State<ChatsOverviewScreen> createState() => _ChatsOverviewScreenState();
}

class _ChatsOverviewScreenState extends State<ChatsOverviewScreen> {
  final _repo = ChatRepository();
  List<ConversationSummary>? _conversations;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _conversations == null;
      _error = null;
    });
    try {
      final conversations = await _repo.loadInbox();
      if (!mounted) return;
      setState(() => _conversations = conversations);
      final unreadTotal = conversations.fold<int>(
        0,
        (sum, conversation) => sum + conversation.unreadCount,
      );
      widget.onUnreadChanged?.call(unreadTotal);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not load chats. Pull to retry.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openConversation(ConversationSummary conversation) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatRoomScreen(
          conversationId: conversation.id,
          otherUserId: conversation.otherUserId,
          otherUserName: conversation.otherUserName,
          otherUserAvatarUrl: conversation.otherUserAvatarUrl,
          otherUserHandle: conversation.otherUserHandle,
        ),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final conversations = _conversations ?? const <ConversationSummary>[];
    final unreadConversations = [
      for (final conversation in conversations)
        if (conversation.unread) conversation,
    ];
    final totalUnread = unreadConversations.fold<int>(
      0,
      (sum, conversation) => sum + conversation.unreadCount,
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              BrandHeader(
                title: 'Chats',
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                actions: [
                  if (widget.onOpenNotifications != null)
                    NotificationBellButton(
                      unreadCount: widget.unreadNotifications,
                      onTap: widget.onOpenNotifications!,
                    ),
                  HeaderIconButton(
                    icon: Icons.refresh_rounded,
                    onTap: _load,
                    tooltip: 'Refresh chats',
                  ),
                ],
              ),
              if (_conversations != null && totalUnread > 0)
                _UnreadSummaryCard(
                  totalUnread: totalUnread,
                  conversations: unreadConversations,
                ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _load,
                  color: AppColors.primary,
                  backgroundColor: AppColors.surfaceHigh,
                  child: _buildBody(context, conversations),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    List<ConversationSummary> conversations,
  ) {
    if (_loading && _conversations == null) {
      return const ChatListSkeleton();
    }

    if (_error != null && _conversations == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 80),
          EmptyState(
            icon: Icons.wifi_off_rounded,
            title: 'Connection hiccup',
            message: _error!,
            actionLabel: 'Retry',
            onAction: _load,
          ),
        ],
      );
    }

    if (conversations.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 70),
          EmptyState(
            icon: Icons.chat_bubble_outline_rounded,
            title: 'No conversations yet',
            message:
                'Find someone in Discover and send a message to start chatting.',
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      itemCount: conversations.length,
      itemBuilder: (context, index) {
        final conversation = conversations[index];
        return ConversationTile(
          conversation: conversation,
          onTap: () => _openConversation(conversation),
        );
      },
    );
  }
}

class _UnreadSummaryCard extends StatelessWidget {
  const _UnreadSummaryCard({
    required this.totalUnread,
    required this.conversations,
  });

  final int totalUnread;
  final List<ConversationSummary> conversations;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final previewNames = conversations
        .take(3)
        .map(
          (conversation) => conversation.unreadCount > 1
              ? '${conversation.otherUserName} (${conversation.unreadCount})'
              : conversation.otherUserName,
        )
        .join(', ');
    final moreCount = conversations.length - 3;
    final senderText =
        moreCount > 0 ? '$previewNames +$moreCount more' : previewNames;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary.withOpacity(0.22),
            AppColors.primaryDeep.withOpacity(0.10),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.primary.withOpacity(0.38)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withOpacity(0.16),
            blurRadius: 18,
            spreadRadius: -4,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              gradient: AppGradients.primarySoft,
              borderRadius: BorderRadius.circular(13),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withOpacity(0.4),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              Icons.mark_chat_unread_rounded,
              color: Colors.white,
              size: 19,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  totalUnread == 1
                      ? '1 new message'
                      : '$totalUnread new messages',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'From $senderText',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.accent,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
