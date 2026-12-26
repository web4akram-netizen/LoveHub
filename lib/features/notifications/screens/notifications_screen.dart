import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/spinning_refresh_button.dart';
import '../../chat/screens/chat_room_screen.dart';
import '../../connections/screens/connection_requests_screen.dart';
import '../../connections/screens/connections_list_screen.dart';
import '../../profile/screens/user_profile_screen.dart';
import '../utils/notification_repository.dart';

/// In-app notification center with mark-read and deep links to the relevant
/// post feed, profile, chat or connection request screen.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    this.onSwitchTab,
  });

  /// Switches the main shell tab (used for like notifications -> Feed).
  final ValueChanged<int>? onSwitchTab;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _repo = NotificationRepository();
  List<AppNotification>? _items;
  bool _loading = true;
  bool _markingAll = false;
  String? _error;
  final Set<String> _markingIds = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  int get _unreadCount =>
      (_items ?? const <AppNotification>[]).where((n) => !n.isRead).length;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await _repo.loadNotifications();
      if (!mounted) return;
      setState(() => _items = items);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load notifications. Pull to retry.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _markAllRead() async {
    if (_markingAll || _unreadCount == 0) return;
    setState(() => _markingAll = true);
    try {
      await _repo.markAllRead();
      if (!mounted) return;
      setState(() {
        _items = [
          for (final item in _items ?? const <AppNotification>[])
            item.copyWith(isRead: true),
        ];
      });
      _showSnack('All notifications marked as read.');
    } catch (_) {
      if (mounted) _showSnack('Could not mark notifications as read.');
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  Future<void> _onTapNotification(AppNotification notification) async {
    if (!notification.isRead && !_markingIds.contains(notification.id)) {
      setState(() => _markingIds.add(notification.id));
      try {
        await _repo.markRead(notification.id);
        if (!mounted) return;
        setState(() {
          _items = [
            for (final item in _items ?? const <AppNotification>[])
              if (item.id == notification.id)
                item.copyWith(isRead: true)
              else
                item,
          ];
        });
      } catch (_) {
        if (mounted) _showSnack('Could not mark notification as read.');
      } finally {
        if (mounted) setState(() => _markingIds.remove(notification.id));
      }
    }
    if (!mounted) return;
    await _openDestination(notification);
  }

  Future<void> _openDestination(AppNotification notification) async {
    final actorId = notification.actorId;
    final entityId = notification.entityId;
    switch (notification.type) {
      case 'like':
        // Deep-link to the Feed tab where the liked post lives.
        if (widget.onSwitchTab != null) {
          Navigator.of(context).pop();
          widget.onSwitchTab!(1);
        } else {
          _showSnack('Open Feed to view your post likes.');
        }
        break;
      case 'connection_request':
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => const ConnectionRequestsScreen(),
          ),
        );
        if (mounted) await _load();
        break;
      case 'connection_accepted':
        if (actorId != null && actorId.isNotEmpty) {
          await Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => UserProfileScreen(
                userId: actorId,
                initialName: notification.displayTitle,
                initialAvatarUrl: notification.actorAvatarUrl,
              ),
            ),
          );
        } else {
          await Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => const ConnectionsListScreen(),
            ),
          );
        }
        if (mounted) await _load();
        break;
      case 'message':
        if (actorId != null && actorId.isNotEmpty) {
          await Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => ChatRoomScreen(
                conversationId: entityId,
                otherUserId: actorId,
                otherUserName: notification.displayTitle,
                otherUserAvatarUrl: notification.actorAvatarUrl,
              ),
            ),
          );
          if (mounted) await _load();
        } else if (widget.onSwitchTab != null) {
          Navigator.of(context).pop();
          widget.onSwitchTab!(2);
        }
        break;
      case 'system':
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final unread = _unreadCount;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 12, 4),
                child: Row(
                  children: [
                    HeaderIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      onTap: () => Navigator.of(context).maybePop(),
                      tooltip: 'Back',
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Row(
                        children: [
                          const GlowHeartMark(size: 30),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Notifications',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.3,
                                      ),
                                ),
                                Text(
                                  unread > 0
                                      ? '$unread unread'
                                      : 'You are all caught up',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(
                                        color: AppColors.textMuted,
                                        fontSize: 11,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    HeaderIconButton(
                      icon: Icons.done_all_rounded,
                      onTap: unread > 0 && !_markingAll
                          ? _markAllRead
                          : () {},
                      tooltip: 'Mark all as read',
                    ),
                    SpinningRefreshButton(
                      spinning: _loading,
                      onTap: _load,
                      tooltip: 'Refresh notifications',
                    ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _load,
                  color: AppColors.primary,
                  backgroundColor: AppColors.surfaceHigh,
                  child: _buildBody(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final items = _items ?? const <AppNotification>[];

    if (_loading && _items == null) {
      return const _NotificationsSkeleton();
    }

    if (_error != null && _items == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 70),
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

    if (items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 70),
          EmptyState(
            icon: Icons.notifications_none_rounded,
            title: 'No notifications yet',
            message:
                'Likes, connection requests, accepted connections and new messages will appear here.',
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final busy = _markingIds.contains(item.id);
        return _NotificationCard(
          notification: item,
          busy: busy,
          onTap: () => _onTapNotification(item),
        );
      },
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notification,
    required this.busy,
    required this.onTap,
  });

  final AppNotification notification;
  final bool busy;
  final VoidCallback onTap;

  ({IconData icon, Color color}) get _visual {
    switch (notification.type) {
      case 'like':
        return (icon: Icons.favorite_rounded, color: AppColors.primary);
      case 'connection_request':
        return (icon: Icons.person_add_rounded, color: AppColors.warning);
      case 'connection_accepted':
        return (icon: Icons.handshake_rounded, color: AppColors.success);
      case 'message':
        return (icon: Icons.chat_bubble_rounded, color: AppColors.accent);
      default:
        return (
          icon: Icons.notifications_rounded,
          color: AppColors.purple,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visual = _visual;
    final unread = !notification.isRead;
    return GlassCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.zero,
      radius: 20,
      borderColor: unread
          ? AppColors.primary.withOpacity(0.45)
          : AppColors.border,
      gradient: unread
          ? const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF23141C), Color(0xFF1A1015)],
            )
          : null,
      onTap: () {
        if (!busy) onTap();
      },
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                if ((notification.actorId ?? '').isNotEmpty)
                  AvatarCircle(
                    name: notification.displayTitle,
                    imageUrl: notification.actorAvatarUrl,
                    radius: 22,
                    showRing: false,
                  )
                else
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: visual.color.withOpacity(0.14),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: visual.color.withOpacity(0.32),
                      ),
                    ),
                    child: Icon(visual.icon, size: 20, color: visual.color),
                  ),
                if ((notification.actorId ?? '').isNotEmpty)
                  Positioned(
                    right: -3,
                    bottom: -3,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: visual.color.withOpacity(0.22),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.background,
                          width: 1.5,
                        ),
                      ),
                      child: Icon(
                        visual.icon,
                        size: 10.5,
                        color: visual.color,
                      ),
                    ),
                  ),
              ],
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
                          notification.displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 14.5,
                            fontWeight:
                                unread ? FontWeight.w800 : FontWeight.w700,
                          ),
                        ),
                      ),
                      if (unread) ...[
                        const SizedBox(width: 8),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    notification.displayBody,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary.withOpacity(0.9),
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _timeAgo(notification.createdAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.textMuted,
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
            if (busy)
              const Padding(
                padding: EdgeInsets.only(left: 8, top: 4),
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _timeAgo(DateTime time) {
    final diff = DateTime.now().difference(time.toLocal());
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${time.day}/${time.month}/${time.year}';
  }
}

class _NotificationsSkeleton extends StatelessWidget {
  const _NotificationsSkeleton();

  @override
  Widget build(BuildContext context) {
    return SkeletonLoader(
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
        itemCount: 5,
        itemBuilder: (context, index) => Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            gradient: AppGradients.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              SkeletonCircle(size: 44),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 120, height: 13, radius: 6),
                    SizedBox(height: 8),
                    SkeletonBox(width: double.infinity, height: 11, radius: 6),
                    SizedBox(height: 6),
                    SkeletonBox(width: 140, height: 11, radius: 6),
                    SizedBox(height: 8),
                    SkeletonBox(width: 60, height: 9, radius: 5),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
