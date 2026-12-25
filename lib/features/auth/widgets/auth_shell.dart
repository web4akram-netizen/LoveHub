import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';

/// Shared layout shell for the email + OTP auth screens.
class AuthShell extends StatelessWidget {
  const AuthShell({
    super.key,
    this.barTitle,
    this.hero,
    required this.title,
    this.subtitle,
    this.subtitleWidget,
    required this.child,
    this.footer,
  });

  final String? barTitle;
  final Widget? hero;
  final String title;
  final String? subtitle;
  final Widget? subtitleWidget;
  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        child: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 52,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      left: 8,
                      child: IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        tooltip: 'Back',
                        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
                      ),
                    ),
                    barTitle == null
                        ? const GlowHeartMark(size: 34)
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const GlowHeartMark(size: 28),
                              const SizedBox(width: 8),
                              Text(
                                barTitle!,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: hero ?? const GlowHeartMark(size: 88),
                          ),
                          const SizedBox(height: 22),
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontSize: 27,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (subtitle != null || subtitleWidget != null) ...[
                            const SizedBox(height: 10),
                            subtitleWidget ??
                                Text(
                                  subtitle!,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: AppColors.textSecondary.withOpacity(0.9),
                                    height: 1.5,
                                  ),
                                ),
                          ],
                          const SizedBox(height: 26),
                          child,
                          if (footer != null) ...[
                            const SizedBox(height: 24),
                            Center(child: footer!),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
