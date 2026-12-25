import 'package:flutter/material.dart';

import '../widgets/auth_shell.dart';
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
    return AuthShell(
      title: 'LoveHub',
      subtitle: 'A calm, respectful place to meet real people.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Minimal. Ad-free. Safe.',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Connect with intention. Your privacy and comfort come first.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withOpacity(0.75),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => _openEmail(context, isSignUp: true),
            child: const Text('Create Account'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => _openEmail(context, isSignUp: false),
            child: const Text('Log In'),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              '18+ only. By continuing, you confirm you are at least 18 years old.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withOpacity(0.8),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
