import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Deep romantic background with soft rose glow accents.
class LoveHubBackground extends StatelessWidget {
  const LoveHubBackground({
    super.key,
    required this.child,
    this.glowBottom = false,
  });

  final Widget child;
  final bool glowBottom;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF170D12),
                AppColors.background,
                AppColors.backgroundDeep,
              ],
              stops: [0, 0.48, 1],
            ),
          ),
        ),
        Positioned(
          top: -150,
          left: -90,
          right: -90,
          height: 380,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [
                    AppColors.primary.withOpacity(0.18),
                    AppColors.primaryDeep.withOpacity(0.05),
                    Colors.transparent,
                  ],
                  stops: const [0, 0.55, 1],
                ),
              ),
            ),
          ),
        ),
        if (glowBottom)
          Positioned(
            bottom: -170,
            right: -110,
            width: 360,
            height: 360,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [
                      AppColors.primaryDeep.withOpacity(0.13),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
        child,
      ],
    );
  }
}

/// Glowing neon heart loop brand mark.
class GlowHeartMark extends StatelessWidget {
  const GlowHeartMark({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: const CustomPaint(painter: _GlowHeartPainter()),
    );
  }
}

class _GlowHeartPainter extends CustomPainter {
  const _GlowHeartPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final heart = Path()
      ..moveTo(w * 0.50, h * 0.85)
      ..cubicTo(w * 0.16, h * 0.62, w * 0.06, h * 0.35, w * 0.22, h * 0.21)
      ..cubicTo(w * 0.36, h * 0.09, w * 0.50, h * 0.22, w * 0.50, h * 0.37)
      ..cubicTo(w * 0.50, h * 0.22, w * 0.64, h * 0.09, w * 0.78, h * 0.21)
      ..cubicTo(w * 0.94, h * 0.35, w * 0.84, h * 0.62, w * 0.50, h * 0.85);

    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.14
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = AppColors.primary.withOpacity(0.45)
      ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, w * 0.10);
    canvas.drawPath(heart, glow);

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.085
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFF9AB0), AppColors.primary, AppColors.primaryLight],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(heart, stroke);

    final ribbon = Path()
      ..moveTo(w * 0.27, h * 0.58)
      ..cubicTo(
        w * 0.40,
        h * 0.46,
        w * 0.48,
        h * 0.68,
        w * 0.70,
        h * 0.62,
      );
    final ribbonPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.072
      ..strokeCap = StrokeCap.round
      ..shader = const LinearGradient(
        colors: [AppColors.primaryLight, Color(0xFFFFC0D0), AppColors.primary],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(ribbon, ribbonPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Stylised couple-under-the-stars hero illustration for the Welcome screen.
class CoupleIllustration extends StatelessWidget {
  const CoupleIllustration({super.key, this.height = 248});

  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: const CustomPaint(painter: _CouplePainter()),
    );
  }
}

class _CouplePainter extends CustomPainter {
  const _CouplePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.height < size.width ? size.height : size.width;
    final origin = Offset(
      (size.width - s) / 2,
      (size.height - s) / 2,
    );
    Offset p(double x, double y) => Offset(origin.dx + x * s, origin.dy + y * s);

    // Soft backdrop glow.
    final glowRect = Rect.fromCircle(center: p(0.5, 0.45), radius: s * 0.40);
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF6A304E).withOpacity(0.78),
          const Color(0xFF3A1C31).withOpacity(0.34),
          Colors.transparent,
        ],
        stops: const [0, 0.58, 1],
      ).createShader(glowRect);
    canvas.drawCircle(p(0.5, 0.45), s * 0.40, glowPaint);

    // Sparkles / stars.
    final stars = <List<double>>[
      [0.24, 0.22, 0.020],
      [0.76, 0.18, 0.023],
      [0.82, 0.38, 0.012],
      [0.16, 0.40, 0.012],
      [0.63, 0.08, 0.011],
      [0.34, 0.09, 0.010],
      [0.88, 0.26, 0.009],
      [0.10, 0.30, 0.009],
    ];
    for (final star in stars) {
      _sparkle(
        canvas,
        p(star[0], star[1]),
        s * star[2],
        Colors.white.withOpacity(0.55),
      );
    }

    // Ground reflection.
    final groundRect = Rect.fromCenter(
      center: p(0.5, 0.83),
      width: s * 0.62,
      height: s * 0.12,
    );
    final groundPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.primary.withOpacity(0.24),
          Colors.transparent,
        ],
      ).createShader(groundRect);
    canvas.drawOval(groundRect, groundPaint);

    const silhouette = Color(0xFF0B0709);
    const hair = Color(0xFF160D13);
    final fill = Paint()..color = silhouette;

    Paint limb(double width) => Paint()
      ..color = silhouette
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Woman's hair behind her head.
    final hairPaint = Paint()..color = hair;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromPoints(p(0.552, 0.245), p(0.672, 0.465)),
        Radius.circular(s * 0.058),
      ),
      hairPaint,
    );

    // Woman: legs + feet.
    canvas.drawLine(p(0.578, 0.755), p(0.568, 0.842), limb(0.030));
    canvas.drawLine(p(0.624, 0.755), p(0.634, 0.842), limb(0.030));
    canvas.drawOval(
      Rect.fromCenter(
        center: p(0.558, 0.848),
        width: s * 0.075,
        height: s * 0.028,
      ),
      fill,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: p(0.646, 0.848),
        width: s * 0.075,
        height: s * 0.028,
      ),
      fill,
    );

    // Woman: dress / torso.
    final dress = Path()
      ..moveTo(p(0.574, 0.36).dx, p(0.574, 0.36).dy)
      ..quadraticBezierTo(
        p(0.607, 0.338).dx,
        p(0.607, 0.338).dy,
        p(0.640, 0.36).dx,
        p(0.640, 0.36).dy,
      )
      ..quadraticBezierTo(
        p(0.645, 0.43).dx,
        p(0.645, 0.43).dy,
        p(0.626, 0.545).dx,
        p(0.626, 0.545).dy,
      )
      ..lineTo(p(0.696, 0.752).dx, p(0.696, 0.752).dy)
      ..quadraticBezierTo(
        p(0.607, 0.792).dx,
        p(0.607, 0.792).dy,
        p(0.518, 0.752).dx,
        p(0.518, 0.752).dy,
      )
      ..lineTo(p(0.574, 0.545).dx, p(0.574, 0.545).dy)
      ..quadraticBezierTo(
        p(0.558, 0.43).dx,
        p(0.558, 0.43).dy,
        p(0.574, 0.36).dx,
        p(0.574, 0.36).dy,
      )
      ..close();
    canvas.drawPath(dress, fill);

    // Woman: head.
    canvas.drawCircle(p(0.605, 0.305), s * 0.050, fill);
    final hairFront = Path()
      ..moveTo(p(0.566, 0.30).dx, p(0.566, 0.30).dy)
      ..quadraticBezierTo(
        p(0.575, 0.235).dx,
        p(0.575, 0.235).dy,
        p(0.622, 0.245).dx,
        p(0.622, 0.245).dy,
      )
      ..quadraticBezierTo(
        p(0.652, 0.26).dx,
        p(0.652, 0.26).dy,
        p(0.650, 0.33).dx,
        p(0.650, 0.33).dy,
      )
      ..quadraticBezierTo(
        p(0.618, 0.285).dx,
        p(0.618, 0.285).dy,
        p(0.566, 0.30).dx,
        p(0.566, 0.30).dy,
      )
      ..close();
    canvas.drawPath(hairFront, hairPaint);

    // Woman: arms (left joins man's hand).
    canvas.drawLine(p(0.572, 0.398), p(0.548, 0.49), limb(0.028));
    canvas.drawLine(p(0.548, 0.49), p(0.536, 0.565), limb(0.028));
    canvas.drawLine(p(0.640, 0.398), p(0.674, 0.53), limb(0.028));
    canvas.drawLine(p(0.674, 0.53), p(0.660, 0.615), limb(0.028));

    // Man: legs + feet.
    canvas.drawLine(p(0.398, 0.61), p(0.382, 0.842), limb(0.050));
    canvas.drawLine(p(0.452, 0.61), p(0.462, 0.842), limb(0.050));
    canvas.drawOval(
      Rect.fromCenter(
        center: p(0.370, 0.848),
        width: s * 0.088,
        height: s * 0.030,
      ),
      fill,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: p(0.476, 0.848),
        width: s * 0.088,
        height: s * 0.030,
      ),
      fill,
    );

    // Man: torso / jacket.
    final jacket = RRect.fromRectAndCorners(
      Rect.fromPoints(p(0.360, 0.342), p(0.480, 0.640)),
      topLeft: Radius.circular(s * 0.070),
      topRight: Radius.circular(s * 0.070),
      bottomLeft: Radius.circular(s * 0.030),
      bottomRight: Radius.circular(s * 0.030),
    );
    canvas.drawRRect(jacket, fill);

    // Man: head.
    canvas.drawCircle(p(0.420, 0.288), s * 0.056, fill);
    final manHair = Path()
      ..moveTo(p(0.370, 0.262).dx, p(0.370, 0.262).dy)
      ..quadraticBezierTo(
        p(0.395, 0.205).dx,
        p(0.395, 0.205).dy,
        p(0.445, 0.218).dx,
        p(0.445, 0.218).dy,
      )
      ..quadraticBezierTo(
        p(0.478, 0.232).dx,
        p(0.478, 0.232).dy,
        p(0.474, 0.278).dx,
        p(0.474, 0.278).dy,
      )
      ..quadraticBezierTo(
        p(0.430, 0.250).dx,
        p(0.430, 0.250).dy,
        p(0.370, 0.262).dx,
        p(0.370, 0.262).dy,
      )
      ..close();
    canvas.drawPath(manHair, hairPaint);

    // Man: arms (right reaches to joined hand).
    canvas.drawLine(p(0.376, 0.392), p(0.342, 0.545), limb(0.036));
    canvas.drawLine(p(0.342, 0.545), p(0.322, 0.625), limb(0.036));
    canvas.drawLine(p(0.470, 0.392), p(0.512, 0.505), limb(0.036));
    canvas.drawLine(p(0.512, 0.505), p(0.536, 0.565), limb(0.036));

    // Joined hands.
    canvas.drawCircle(p(0.536, 0.568), s * 0.025, fill);

    // Ground shadow under feet.
    final shadowPaint = Paint()
      ..color = Colors.black.withOpacity(0.35)
      ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, s * 0.025);
    canvas.drawOval(
      Rect.fromCenter(
        center: p(0.5, 0.858),
        width: s * 0.50,
        height: s * 0.032,
      ),
      shadowPaint,
    );
  }

  void _sparkle(Canvas canvas, Offset center, double radius, Color color) {
    final r = radius;
    final path = Path()
      ..moveTo(center.dx, center.dy - r)
      ..quadraticBezierTo(
        center.dx + r * 0.16,
        center.dy - r * 0.16,
        center.dx + r,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx + r * 0.16,
        center.dy + r * 0.16,
        center.dx,
        center.dy + r,
      )
      ..quadraticBezierTo(
        center.dx - r * 0.16,
        center.dy + r * 0.16,
        center.dx - r,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx - r * 0.16,
        center.dy - r * 0.16,
        center.dx,
        center.dy - r,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Glassmorphic dark surface with a subtle rose border.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.onTap,
    this.radius = AppRadius.card,
    this.blur = false,
    this.gradient,
    this.borderColor,
    this.boxShadow,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final double radius;
  final bool blur;
  final Gradient? gradient;
  final Color? borderColor;
  final List<BoxShadow>? boxShadow;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: gradient ?? AppGradients.card,
        border: Border.all(color: borderColor ?? AppColors.border),
        boxShadow: boxShadow ??
            const [
              BoxShadow(
                color: Color(0x4D000000),
                blurRadius: 18,
                offset: Offset(0, 10),
              ),
            ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius),
          splashColor: AppColors.primary.withOpacity(0.09),
          highlightColor: AppColors.primary.withOpacity(0.04),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );

    Widget card = content;
    if (blur) {
      card = ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: content,
        ),
      );
    }
    return margin == null ? card : Padding(padding: margin!, child: card);
  }
}

/// Signature rose gradient CTA button with glow.
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.height = 54,
    this.radius = AppRadius.button,
    this.expand = true,
    this.padding,
    this.fontSize = 15,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final double height;
  final double radius;
  final bool expand;
  final EdgeInsetsGeometry? padding;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final active = enabled || loading;

    final button = Opacity(
      opacity: active ? 1 : 0.5,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: AppGradients.primaryButton,
          boxShadow: active
              ? [
                  BoxShadow(
                    color: AppColors.primary.withOpacity(0.38),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                    spreadRadius: -3,
                  ),
                ]
              : const [],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? onPressed : null,
            borderRadius: BorderRadius.circular(radius),
            child: Padding(
              padding: padding ??
                  EdgeInsets.symmetric(horizontal: expand ? 16 : 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                children: [
                  if (loading)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  else ...[
                    if (icon != null) ...[
                      Icon(icon, size: 18, color: Colors.white),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      label,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: fontSize,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Rose-tinted age / gender / status chip.
class TagChip extends StatelessWidget {
  const TagChip({
    super.key,
    required this.label,
    this.icon,
    this.leadingText,
  });

  final String label;
  final IconData? icon;
  final String? leadingText;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.primary.withOpacity(0.14),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.primary.withOpacity(0.32)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            Icon(icon, size: 13, color: AppColors.accent)
          else if (leadingText != null)
            Text(
              leadingText!,
              style: const TextStyle(
                color: AppColors.accent,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
          if (icon != null || leadingText != null) const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFFFFB0C2),
              fontSize: 12,
              fontWeight: FontWeight.w700,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          color: AppColors.textMuted,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.3,
        ),
      ),
    );
  }
}

/// Pulsing green online indicator.
class OnlineDot extends StatefulWidget {
  const OnlineDot({super.key, this.size = 12});

  final double size;

  @override
  State<OnlineDot> createState() => _OnlineDotState();
}

class _OnlineDotState extends State<OnlineDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final value = _controller.value;
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: AppColors.success,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.background, width: 2),
            boxShadow: [
              BoxShadow(
                color: AppColors.success.withOpacity(0.35 + 0.35 * value),
                blurRadius: 6 + 6 * value,
                spreadRadius: 0.5 + 1.5 * value,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Circular avatar with gradient ring, graceful fallback and optional badge.
class AvatarCircle extends StatelessWidget {
  const AvatarCircle({
    super.key,
    required this.name,
    this.imageUrl = '',
    this.radius = 28,
    this.showRing = true,
    this.showOnline = false,
    this.badge,
    this.ringWidth = 2,
  });

  final String name;
  final String imageUrl;
  final double radius;
  final bool showRing;
  final bool showOnline;
  final Widget? badge;
  final double ringWidth;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      color: AppColors.surfaceHigh,
      alignment: Alignment.center,
      child: Text(
        name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase(),
        style: TextStyle(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w700,
          fontSize: radius * 0.78,
        ),
      ),
    );

    final image = ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: imageUrl.isEmpty
            ? fallback
            : Image.network(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback,
                loadingBuilder: (context, child, progress) =>
                    progress == null ? child : fallback,
              ),
      ),
    );

    final avatar = showRing
        ? Container(
            padding: EdgeInsets.all(ringWidth),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppGradients.avatarRing,
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withOpacity(0.22),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                color: AppColors.background,
                shape: BoxShape.circle,
              ),
              child: image,
            ),
          )
        : image;

    if (!showOnline && badge == null) return avatar;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        if (showOnline)
          Positioned(
            right: 1,
            bottom: 1,
            child: OnlineDot(size: (radius * 0.36).clamp(11, 18).toDouble()),
          ),
        if (badge != null)
          Positioned(right: -2, bottom: -2, child: badge!),
      ],
    );
  }
}

/// Shared brand app header (glowing heart + wordmark + actions).
class BrandHeader extends StatelessWidget {
  const BrandHeader({
    super.key,
    required this.title,
    this.actions = const <Widget>[],
    this.showHeart = true,
    this.padding = const EdgeInsets.fromLTRB(20, 10, 12, 8),
  });

  final String title;
  final List<Widget> actions;
  final bool showHeart;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Row(
        children: [
          if (showHeart) ...[
            const GlowHeartMark(size: 30),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

class HeaderIconButton extends StatelessWidget {
  const HeaderIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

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
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Icon(icon, size: 20, color: AppColors.textSecondary),
        ),
      ),
    );
    final wrapped =
        tooltip == null ? button : Tooltip(message: tooltip!, child: button);
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: wrapped,
    );
  }
}

/// Shared empty / error state with optional CTA.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.padding = const EdgeInsets.all(28),
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppGradients.cardElevated,
                border: Border.all(color: AppColors.primary.withOpacity(0.28)),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withOpacity(0.14),
                    blurRadius: 26,
                    spreadRadius: -4,
                  ),
                ],
              ),
              child: Icon(icon, size: 36, color: AppColors.accent),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary.withOpacity(0.85),
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              GradientButton(
                label: actionLabel!,
                onPressed: onAction,
                expand: false,
                height: 44,
                radius: 14,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                fontSize: 13.5,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Envelope + heart illustration used in the OTP verification screen.
class LoveEnvelopeIllustration extends StatelessWidget {
  const LoveEnvelopeIllustration({super.key, this.size = 118});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  AppColors.primary.withOpacity(0.34),
                  AppColors.primaryDeep.withOpacity(0.08),
                  Colors.transparent,
                ],
                stops: const [0, 0.55, 1],
              ),
            ),
          ),
          Transform.rotate(
            angle: -0.06,
            child: Container(
              width: size * 0.66,
              height: size * 0.52,
              decoration: BoxDecoration(
                gradient: AppGradients.primarySoft,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white.withOpacity(0.2)),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withOpacity(0.45),
                    blurRadius: 26,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Icon(
                Icons.favorite_rounded,
                color: Colors.white,
                size: size * 0.28,
              ),
            ),
          ),
          Positioned(
            top: size * 0.10,
            right: size * 0.14,
            child: Icon(
              Icons.auto_awesome,
              size: size * 0.15,
              color: const Color(0xFFFFC2D1),
            ),
          ),
          Positioned(
            bottom: size * 0.16,
            left: size * 0.10,
            child: Icon(
              Icons.auto_awesome,
              size: size * 0.10,
              color: AppColors.primaryLight.withOpacity(0.8),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small info tile used by auth/security hints.
class InfoTile extends StatelessWidget {
  const InfoTile({
    super.key,
    required this.text,
    this.icon = Icons.info_outline_rounded,
  });

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withOpacity(0.72),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.textSecondary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary.withOpacity(0.9),
                    height: 1.4,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Rounded icon button with soft pink fill (used for small standalone actions).
class SoftIconButton extends StatelessWidget {
  const SoftIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.size = 42,
    this.iconSize = 20,
    this.color = AppColors.primaryLight,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Icon(icon, size: iconSize, color: color),
        ),
      ),
    );
  }
}
