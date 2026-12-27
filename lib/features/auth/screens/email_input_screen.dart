import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../utils/email_domain_guard.dart';
import '../widgets/auth_shell.dart';
import 'email_otp_screen.dart';

class EmailInputScreen extends StatefulWidget {
  const EmailInputScreen({super.key, required this.isSignUp});

  final bool isSignUp;

  @override
  State<EmailInputScreen> createState() => _EmailInputScreenState();
}

class _EmailInputScreenState extends State<EmailInputScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  bool _isAdult = false;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final valid = _formKey.currentState?.validate() ?? false;
    if (!valid) return;
    if (!_isAdult) {
      setState(() => _error = 'You must confirm you are 18 or older.');
      return;
    }

    final email = EmailDomainGuard.normalize(_emailController.text)!;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // Server-side preflight mirrors the database trigger so disposable
      // domains are rejected before an OTP is requested.
      try {
        final check = await Supabase.instance.client.rpc(
          'check_email_allowed',
          params: {'p_email': email},
        );
        final rejection = EmailDomainGuard.serverRejectionMessage(check);
        if (rejection != null) {
          if (!mounted) return;
          setState(() => _error = rejection);
          return;
        }
      } catch (_) {
        // If the RPC is unavailable, signInWithOtp / the signup trigger still
        // enforce the server-side rule.
      }

      await Supabase.instance.client.auth.signInWithOtp(
        email: email,
        shouldCreateUser: widget.isSignUp,
      );
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => EmailOtpScreen(email: email, isSignUp: widget.isSignUp),
        ),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = EmailDomainGuard.authErrorMessage(
          e.message,
          fallback: 'Something went wrong. Please try again.',
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AuthShell(
      barTitle: 'Login or Sign Up',
      title: 'Enter your email address',
      subtitle: 'We’ll send a 6-digit verification code to your email.\nNo password needed.',
      footer: Text(
        'Safe & secure • 100% genuine users only',
        style: theme.textTheme.labelSmall?.copyWith(
          color: AppColors.textMuted,
        ),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GlassCard(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'EMAIL ADDRESS',
                    style: theme.textTheme.labelSmall?.copyWith(
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    textInputAction: TextInputAction.done,
                    style: theme.textTheme.bodyMedium,
                    decoration: const InputDecoration(
                      hintText: 'name@example.com',
                      prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
                    ),
                    validator: (value) => EmailDomainGuard.validate(value ?? ''),
                    onFieldSubmitted: (_) => _loading ? null : _submit(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Semantics(
              checked: _isAdult,
              button: true,
              label: 'I am 18 years of age or older',
              child: InkWell(
                onTap: _loading
                    ? null
                    : () => setState(() {
                          _isAdult = !_isAdult;
                          _error = null;
                        }),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          gradient: _isAdult ? AppGradients.primarySoft : null,
                          color: _isAdult ? null : AppColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: _isAdult
                                ? Colors.transparent
                                : AppColors.border,
                            width: 1.4,
                          ),
                          boxShadow: _isAdult
                              ? [
                                  BoxShadow(
                                    color: AppColors.primary.withOpacity(0.35),
                                    blurRadius: 10,
                                    spreadRadius: -2,
                                  ),
                                ]
                              : const [],
                        ),
                        child: _isAdult
                            ? const Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: Colors.white,
                              )
                            : null,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'I am 18 years of age or older',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            const InfoTile(
              text: 'A 6-digit code keeps your account safe — never share it with anyone.',
              icon: Icons.info_outline_rounded,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: const Color(0xFFFF8FA6),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            const SizedBox(height: 20),
            GradientButton(
              label: 'Send Verification Code',
              loading: _loading,
              onPressed: _loading ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}
