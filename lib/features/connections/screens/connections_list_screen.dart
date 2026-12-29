import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/spinning_refresh_button.dart';
import '../../chat/screens/chat_room_screen.dart';
import '../../profile/screens/user_profile_screen.dart';
import '../utils/connection_repository.dart';
import 'connection_requests_screen.dart';

/// Dedicated list of all accepted connections with quick Chat and Disconnect.
class ConnectionsListScreen extends StatefulWidget {
  const ConnectionsListScreen({super.key});

  @override
  State<ConnectionsListScreen> createState() => _ConnectionsListScreenState();
}

class _ConnectionsListScreenState extends State<ConnectionsListScreen> {
  final _repo = ConnectionRepository();
  List<ConnectedUser>? _connections;
  bool _loading = true;
  String? _error;
  Set<String> _busyIds = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final connections = await _repo.loadConnectedUsers();
      if (!mounted) return;
      setState(() => _connections = connections);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (_connections == null) {
          _error = 'Could not load your connections. Pull to retry.';
        }
      });
      if (_connections != null) {
        _showSnack('Could not refresh connections. Please retry.');
      }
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

  Future<void> _openRequests() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const ConnectionRequestsScreen()),
    );
    if (mounted) await _load();
  }

  void _openChat(ConnectedUser user) {
    Navigator.of(context)
        .push(
      MaterialPageRoute(
        builder: (_) => ChatRoomScreen(
          otherUserId: user.userId,
          otherUserName: user.displayName,
          otherUserAvatarUrl: user.avatarUrl,
          otherUserHandle: user.handle,
        ),
      ),
    )
        .then((_) {
      if (mounted) unawaited(_load());
    });
  }

  void _openProfile(ConnectedUser user) {
    Navigator.of(context)
        .push(
      MaterialPageRoute(
        builder: (_) => UserProfileScreen(
          userId: user.userId,
          initialName: user.displayName,
          initialAvatarUrl: user.avatarUrl,
        ),
      ),
    )
        .then((_) {
      if (mounted) unawaited(_load());
    });
  }

  Future<void> _disconnect(ConnectedUser user) async {
    if (_busyIds.contains(user.userId)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: AppColors.primary.withOpacity(0.3)),
        ),
        title: Text('Disconnect ${user.displayName}?'),
        content: const Text(
          'Your connection will end and the 5-message reply limit will apply '
          'again. You can send a new connection request later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busyIds = {..._busyIds, user.userId});
    try {
      final result = await _repo.disconnect(user.userId);
      if (!mounted) return;
      if (result.ok) {
        setState(() {
          _connections = [
            for (final item in _connections ?? const <ConnectedUser>[])
              if (item.userId != user.userId) item,
          ];
        });
        _showSnack(
          'Disconnected from ${user.displayName}. 5-message reply limit applies again.',
        );
      } else {
        _showSnack(connectionErrorMessage(result));
      }
    } catch (_) {
      if (mounted) _showSnack('Could not disconnect. Please retry.');
    } finally {
      if (mounted) {
        setState(() => _busyIds = {..._busyIds}..remove(user.userId));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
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
                            child: Text(
                              'Connections',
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
                          ),
                        ],
                      ),
                    ),
                    HeaderIconButton(
                      icon: Icons.person_add_alt_1_rounded,
                      onTap: _openRequests,
                      tooltip: 'Connection requests',
                    ),
                    SpinningRefreshButton(
                      spinning: _loading,
                      onTap: _load,
                      tooltip: 'Refresh connections',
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
    if (_loading && _connections == null) {
      return const _ConnectionsSkeleton();
    }

    if (_error != null && _connections == null) {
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

    final connections = _connections ?? const <ConnectedUser>[];
    if (connections.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 70),
          EmptyState(
            icon: Icons.people_outline_rounded,
            title: 'No connections yet',
            message:
                'Accept a connection request or send one from Discover. Once connected, you can message without the 5-message reply limit.',
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
      itemCount: connections.length,
      itemBuilder: (context, index) {
        final user = connections[index];
        final busy = _busyIds.contains(user.userId);
        return GlassCard(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          radius: 20,
          child: Row(
            children: [
              GestureDetector(
                onTap: () => _openProfile(user),
                child: AvatarCircle(
                  name: user.displayName,
                  imageUrl: user.avatarUrl,
                  radius: 25,
                  showRing: false,
                  showOnline: user.isOnline,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: () => _openProfile(user),
                  behavior: HitTestBehavior.opaque,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      if (user.handleLabel.isNotEmpty) ...[
                        const SizedBox(height: 1),
                        Text(
                          user.handleLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: AppColors.accent,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                      ],
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Icon(
                            Icons.circle,
                            size: 7,
                            color: user.isOnline
                                ? AppColors.success
                                : AppColors.textMuted,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            user.isOnline ? 'Online now' : 'Offline',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  color: user.isOnline
                                      ? AppColors.success
                                      : AppColors.textMuted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GradientButton(
                label: 'Chat',
                icon: Icons.chat_bubble_rounded,
                onPressed: () => _openChat(user),
                expand: false,
                height: 36,
                radius: 11,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                fontSize: 12,
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 36,
                height: 36,
                child: OutlinedButton(
                  onPressed: busy ? null : () => _disconnect(user),
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    foregroundColor: AppColors.error,
                    backgroundColor: AppColors.error.withOpacity(0.06),
                    side: BorderSide(
                      color: AppColors.error.withOpacity(0.45),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  child: busy
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.error,
                          ),
                        )
                      : const Icon(Icons.person_remove_rounded, size: 17),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ConnectionsSkeleton extends StatelessWidget {
  const _ConnectionsSkeleton();

  @override
  Widget build(BuildContext context) {
    return SkeletonLoader(
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
        itemCount: 5,
        itemBuilder: (context, index) => Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: AppGradients.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: const [
              SkeletonCircle(size: 50),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 130, height: 14, radius: 7),
                    SizedBox(height: 8),
                    SkeletonBox(width: 80, height: 11, radius: 6),
                  ],
                ),
              ),
              SizedBox(width: 8),
              SkeletonBox(width: 68, height: 36, radius: 11),
              SizedBox(width: 6),
              SkeletonBox(width: 36, height: 36, radius: 11),
            ],
          ),
        ),
      ),
    );
  }
}
