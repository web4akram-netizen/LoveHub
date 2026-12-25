import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../utils/connection_repository.dart';

/// Compact connection status + actions used on Discover cards and profiles.
class ConnectionActionBar extends StatelessWidget {
  const ConnectionActionBar({
    super.key,
    required this.status,
    this.onConnect,
    this.onAccept,
    this.onDecline,
    this.onDisconnect,
    this.busy = false,
    this.showDisconnect = false,
  });

  final ConnectionStatus status;
  final VoidCallback? onConnect;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;
  final VoidCallback? onDisconnect;
  final bool busy;
  final bool showDisconnect;

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case ConnectionStatus.accepted:
        return Row(
          children: [
            const Expanded(
              child: _StatusPill(
                icon: Icons.favorite_rounded,
                label: 'Connected • Unlimited Chat',
                color: AppColors.success,
              ),
            ),
            if (showDisconnect && onDisconnect != null) ...[
              const SizedBox(width: 8),
              _SmallActionButton(
                label: 'Unfriend',
                icon: Icons.link_off_rounded,
                outlined: true,
                danger: true,
                onTap: busy ? null : onDisconnect,
              ),
            ],
          ],
        );
      case ConnectionStatus.pendingSent:
        return const _StatusPill(
          icon: Icons.schedule_rounded,
          label: 'Request Sent',
          color: AppColors.warning,
          fill: true,
        );
      case ConnectionStatus.pendingReceived:
        return Row(
          children: [
            Expanded(
              child: _SmallActionButton(
                label: 'Accept',
                icon: Icons.check_rounded,
                loading: busy,
                onTap: busy ? null : onAccept,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _SmallActionButton(
                label: 'Decline',
                icon: Icons.close_rounded,
                outlined: true,
                onTap: busy ? null : onDecline,
              ),
            ),
          ],
        );
      case ConnectionStatus.none:
      case ConnectionStatus.declined:
      case ConnectionStatus.disconnected:
        return _SmallActionButton(
          label: 'Connect',
          icon: Icons.person_add_rounded,
          loading: busy,
          onTap: busy ? null : onConnect,
        );
    }
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.icon,
    required this.label,
    required this.color,
    this.fill = false,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color.withOpacity(0.32)),
      ),
      child: Row(
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    if (!fill) return pill;
    return SizedBox(width: double.infinity, child: pill);
  }
}

class _SmallActionButton extends StatelessWidget {
  const _SmallActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.outlined = false,
    this.danger = false,
    this.loading = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool outlined;
  final bool danger;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    if (!outlined) {
      return GradientButton(
        label: label,
        icon: icon,
        onPressed: onTap,
        loading: loading,
        height: 38,
        radius: 12,
        fontSize: 12.5,
      );
    }
    final color = danger ? AppColors.error : AppColors.primaryLight;
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 38),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        foregroundColor: color,
        backgroundColor: color.withOpacity(0.06),
        side: BorderSide(color: color.withOpacity(0.45)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      icon: Icon(icon, size: 15),
      label: Text(label),
    );
  }
}
