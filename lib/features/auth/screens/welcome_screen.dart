import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import 'email_input_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  void _openEmail(BuildContext context, {required bool isSignUp}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EmailInputScreen(isSignUp: isSignUp),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        glowBottom: true,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 22),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 8),
                      const Center(child: GlowHeartMark(size: 104)),
                      const SizedBox(height: 18),
                      Text(
                        'LoveHub',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineLarge?.copyWith(
                          fontSize: 36,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.1,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Simple connection, genuine conversations',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary.withOpacity(0.85),
                          fontSize: 14.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const CoupleIllustration(height: 248),
                      const SizedBox(height: 4),
                      Text(
                        'Discover people nearby, share thoughts,\nand connect directly.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontSize: 16,
                          height: 1.45,
                          color: AppColors.textPrimary.withOpacity(0.95),
                        ),
                      ),
                      const SizedBox(height: 26),
                      GradientButton(
                        label: 'Create Account',
                        onPressed: () => _openEmail(context, isSignUp: true),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => _openEmail(context, isSignUp: false),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                          backgroundColor: AppColors.surface.withOpacity(0.62),
                          foregroundColor: Colors.white,
                          side:       BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.button),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: const Text('Log In'),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                                Icon(
                            Icons.lock_outline_rounded,
                            size: 14,
                            color: AppColors.textMuted,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Safe & secure • 100% genuine users only',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'By continuing, you agree to our Terms & Privacy Policy • 18+ Only',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.textMuted.withOpacity(0.8),
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
