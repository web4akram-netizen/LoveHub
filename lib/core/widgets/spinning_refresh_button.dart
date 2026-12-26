import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Header refresh button that spins smoothly while a refresh is in flight.
class SpinningRefreshButton extends StatefulWidget {
  const SpinningRefreshButton({
    super.key,
    required this.spinning,
    required this.onTap,
    this.tooltip = 'Refresh',
  });

  final bool spinning;
  final VoidCallback onTap;
  final String tooltip;

  @override
  State<SpinningRefreshButton> createState() => _SpinningRefreshButtonState();
}

class _SpinningRefreshButtonState extends State<SpinningRefreshButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );

  @override
  void initState() {
    super.initState();
    if (widget.spinning) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant SpinningRefreshButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.spinning && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.spinning && _controller.isAnimating) {
      _controller
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final button = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withOpacity(0.85),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.spinning ? null : widget.onTap,
          borderRadius: BorderRadius.circular(14),
          child: RotationTransition(
            turns: _controller,
            child: Icon(
              Icons.refresh_rounded,
              size: 20,
              color: widget.spinning
                  ? AppColors.primaryLight
                  : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Tooltip(message: widget.tooltip, child: button),
    );
  }
}
