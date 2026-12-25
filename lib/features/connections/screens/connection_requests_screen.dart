import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../../core/widgets/skeleton.dart';
import '../utils/connection_repository.dart';
import '../widgets/connection_action_bar.dart';

/// Manage incoming (and sent) connection requests with Accept / Decline.
class ConnectionRequestsScreen extends StatefulWidget {
  const ConnectionRequestsScreen({super.key});

  @override
  State<ConnectionRequestsScreen> createState() =>
      _ConnectionRequestsScreenState();
}

class _ConnectionRequestsScreenState extends State<ConnectionRequestsScreen> {
  final _repo = ConnectionRepository();
  ConnectionOverview? _overview;
  bool _loading = true;
  String? _error;
  Set<String> _busyIds = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = _overview == null;
        _error = null;
      });
    }
    try {
      final overview = await _repo.loadOverview();
      if (!mounted) return;
      setState(() {
        _overview = overview;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load connection requests. Pull to retry.';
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

  Future<void> _respond(ConnectionRequestItem item, {required bool accept}) async {
    if (_busyIds.contains(item.connectionId)) return;
    setState(() {
      _busyIds = {..._busyIds, item.connectionId};
    });
    try {
      final result = await _repo.respond(
        senderId: item.userId,
        accept: accept,
      );
      if (!mounted) return;
      if (result.ok) {
        final current = _overview;
        if (current != null) {
          setState(() {
            _overview = ConnectionOverview(
              incoming: [
                for (final entry in current.incoming)
                  if (entry.connectionId != item.connectionId) entry,
              ],
              outgoing: current.outgoing,
            );
          });
        }
        _showSnack(
          accept
              ? 'Connected with ${item.name} • Unlimited chat unlocked.'
              : 'Request from ${item.name} declined.',
        );
        await _load(silent: true);
      } else {
        _showSnack(connectionErrorMessage(result));
      }
    } catch (_) {
      if (mounted) _showSnack('Could not update request. Please retry.');
    } finally {
      if (mounted) {
        setState(() {
          _busyIds = {..._busyIds}..remove(item.connectionId);
        });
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
                              'Connection Requests',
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
                      icon: Icons.refresh_rounded,
                      onTap: _load,
                      tooltip: 'Refresh requests',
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
    if (_loading && _overview == null) {
      return const _RequestsSkeleton();
    }

    if (_error != null && _overview == null) {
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

    final overview = _overview ?? const ConnectionOverview();
    if (overview.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 70),
          EmptyState(
            icon: Icons.person_add_rounded,
            title: 'No pending requests',
            message:
                'When someone sends you a connect request, it will appear here so you can accept or decline it.',
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        if (overview.incoming.isNotEmpty) ...[
          const SectionLabel('Incoming Requests'),
          for (final item in overview.incoming)
            _buildRequestCard(context, item, incoming: true),
        ],
        if (overview.outgoing.isNotEmpty) ...[
          if (overview.incoming.isNotEmpty) const SizedBox(height: 8),
          const SectionLabel('Sent Requests'),
          for (final item in overview.outgoing)
            _buildRequestCard(context, item, incoming: false),
        ],
      ],
    );
  }

  Widget _buildRequestCard(
    BuildContext context,
    ConnectionRequestItem item, {
    required bool incoming,
  }) {
    final theme = Theme.of(context);
    final busy = _busyIds.contains(item.connectionId);
    return GlassCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      radius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AvatarCircle(
                name: item.name,
                imageUrl: item.avatarUrl,
                radius: 26,
                showRing: false,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      incoming
                          ? 'Wants to connect with you'
                          : 'Waiting for them to accept',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ConnectionActionBar(
            status: incoming
                ? ConnectionStatus.pendingReceived
                : ConnectionStatus.pendingSent,
            busy: busy,
            onAccept: incoming
                ? () => unawaited(_respond(item, accept: true))
                : null,
            onDecline: incoming
                ? () => unawaited(_respond(item, accept: false))
                : null,
          ),
        ],
      ),
    );
  }
}

class _RequestsSkeleton extends StatelessWidget {
  const _RequestsSkeleton();

  @override
  Widget build(BuildContext context) {
    return SkeletonLoader(
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        itemCount: 4,
        itemBuilder: (context, index) => Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: AppGradients.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const SkeletonCircle(size: 52),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        SkeletonBox(width: 140, height: 14, radius: 7),
                        SizedBox(height: 8),
                        SkeletonBox(width: 100, height: 11, radius: 6),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Row(
                children: [
                  Expanded(
                    child: SkeletonBox(
                      width: double.infinity,
                      height: 38,
                      radius: 12,
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: SkeletonBox(
                      width: double.infinity,
                      height: 38,
                      radius: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
