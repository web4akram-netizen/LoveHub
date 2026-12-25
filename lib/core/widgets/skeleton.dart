import 'package:flutter/material.dart';

const _skeletonBase = Color(0xFF261A21);
const _skeletonHighlight = Color(0xFF3F2934);

/// Custom shimmer effect used for skeleton loading states.
///
/// Wrap any tree of [SkeletonBox] / [SkeletonCircle] widgets in a single
/// [SkeletonLoader] so one animation controller drives the whole shimmer
/// while card backgrounds and borders stay untouched.
class SkeletonLoader extends StatefulWidget {
  const SkeletonLoader({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 1400),
  });

  final Widget child;
  final Duration duration;

  @override
  State<SkeletonLoader> createState() => _SkeletonLoaderState();
}

class _SkeletonLoaderState extends State<SkeletonLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _SkeletonScope(
      animation: _controller,
      child: widget.child,
    );
  }
}

class _SkeletonScope extends InheritedWidget {
  const _SkeletonScope({
    required this.animation,
    required super.child,
  });

  final Animation<double> animation;

  static Animation<double>? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_SkeletonScope>()
        ?.animation;
  }

  @override
  bool updateShouldNotify(covariant _SkeletonScope oldWidget) =>
      animation != oldWidget.animation;
}

class _SlidingGradientTransform extends GradientTransform {
  const _SlidingGradientTransform(this.slidePercent);

  final double slidePercent;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.translationValues(
      bounds.width * (slidePercent * 2 - 1),
      0,
      0,
    );
  }
}

/// Rounded placeholder block that inherits the shimmer from [SkeletonLoader].
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 12,
    this.radius = 8,
    this.shape = BoxShape.rectangle,
  });

  final double? width;
  final double? height;
  final double radius;
  final BoxShape shape;

  BoxDecoration _decoration(Gradient? gradient) {
    return BoxDecoration(
      color: gradient == null ? _skeletonBase : null,
      gradient: gradient,
      shape: shape,
      borderRadius:
          shape == BoxShape.circle ? null : BorderRadius.circular(radius),
    );
  }

  @override
  Widget build(BuildContext context) {
    final animation = _SkeletonScope.maybeOf(context);
    if (animation == null) {
      return Container(
        width: width,
        height: height,
        decoration: _decoration(null),
      );
    }
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        return Container(
          width: width,
          height: height,
          decoration: _decoration(
            LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: const [
                _skeletonBase,
                _skeletonHighlight,
                _skeletonBase,
              ],
              stops: const [0.1, 0.5, 0.9],
              transform: _SlidingGradientTransform(animation.value),
            ),
          ),
        );
      },
    );
  }
}

/// Circular skeleton placeholder (avatars, badges, icons).
class SkeletonCircle extends StatelessWidget {
  const SkeletonCircle({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SkeletonBox(
      width: size,
      height: size,
      shape: BoxShape.circle,
    );
  }
}
