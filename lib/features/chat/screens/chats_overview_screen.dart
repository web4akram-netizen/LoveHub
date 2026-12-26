import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../connections/screens/connection_requests_screen.dart';
import '../../connections/screens/connections_list_screen.dart';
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
  });

  final VoidCallback? onOpenNotifications;
  final int unreadNotifications;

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
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not load chats. Pull to retry.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openRequests() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const ConnectionRequestsScreen()),
    );
    if (mounted) await _load();
  }

  Future<void> _openConnections() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const ConnectionsListScreen()),
    );
    if (mounted) await _load();
  }

  Future<void> _openConversation(ConversationSummary conversation) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatRoomScreen(
          conversationId: conversation.id,
          otherUserId: conversation.otherUserId,
          otherUserName: conversation.otherUserName,
          otherUserAvatarUrl: conversation.otherUserAvatarUrl,
        ),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final conversations = _conversations ?? const <ConversationSummary>[];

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
                    icon: Icons.people_alt_outlined,
                    onTap: _openConnections,
                    tooltip: 'Connections',
                  ),
                  HeaderIconButton(
                    icon: Icons.person_add_rounded,
                    onTap: _openRequests,
                    tooltip: 'Connection requests',
                  ),
                  HeaderIconButton(
                    icon: Icons.refresh_rounded,
                    onTap: _load,
                    tooltip: 'Refresh chats',
                  ),
                ],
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
