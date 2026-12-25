import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/auth_shell.dart';

class EmailOtpScreen extends StatefulWidget {
  const EmailOtpScreen({
    super.key,
    required this.email,
    required this.isSignUp,
  });

  final String email;
  final bool isSignUp;

  @override
  State<EmailOtpScreen> createState() => _EmailOtpScreenState();
}

class _EmailOtpScreenState extends State<EmailOtpScreen> {
  static const int _resendSeconds = 60;
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  Timer? _timer;
  int _secondsLeft = _resendSeconds;
  bool _loading = false;
  bool _resending = false;
  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _secondsLeft = _resendSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_secondsLeft <= 1) {
        timer.cancel();
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft -= 1);
      }
    });
  }

  Future<void> _markEmailVerified(String userId) async {
    // Best-effort sync with app-level flag used by AuthGuard.
    // Server-side RLS should allow users to update only their own row.
    await Supabase.instance.client
        .from('users')
        .update({'is_email_verified': true}).eq('id', userId);
  }

  Future<void> _ensureUserRow(User user) async {
    final client = Supabase.instance.client;
    final existing =
        await client.from('users').select('id').eq('id', user.id).maybeSingle();
    if (existing == null) {
      await client.from('users').insert({
        'id': user.id,
        'email': user.email ?? widget.email,
        'is_email_verified': true,
      });
    }
  }

  Future<void> _verify() async {
    FocusScope.of(context).unfocus();
    final valid = _formKey.currentState?.validate() ?? false;
    if (!valid) return;

    final code = _codeController.text.trim();
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });

    try {
      final res = await Supabase.instance.client.auth.verifyOTP(
        email: widget.email,
        token: code,
        type: OtpType.email,
      );

      final user = res.user ?? Supabase.instance.client.auth.currentUser;
      if (user != null) {
        try {
          await _ensureUserRow(user);
          await _markEmailVerified(user.id);
        } catch (_) {
          // Non-blocking: session is verified; profile row can be handled later.
        }
      }

      if (!mounted) return;
      // Auth state change will drive AuthGuard; pop back to root guard.
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Invalid or expired code. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    if (_secondsLeft > 0 || _resending) return;
    setState(() {
      _resending = true;
      _error = null;
      _info = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithOtp(
        email: widget.email,
        shouldCreateUser: widget.isSignUp,
      );
      if (!mounted) return;
      _startTimer();
      setState(() => _info = 'A new code was sent to your email.');
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Could not resend code. Please try again.');
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canResend = _secondsLeft == 0 && !_resending;

    return AuthShell(
      title: 'Verify your email',
      subtitle: 'Enter the 6-digit code sent to ${widget.email}.',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _codeController,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration: const InputDecoration(
                labelText: '6-digit code',
                hintText: '123456',
              ),
              validator: (value) {
                final code = value?.trim() ?? '';
                if (code.length != 6) return 'Enter the 6-digit code.';
                return null;
              },
              onFieldSubmitted: (_) => _loading ? null : _verify(),
            ),
            const SizedBox(height: 12),
            Text(
              _secondsLeft > 0
                  ? 'Resend code in ${_secondsLeft}s'
                  : 'You can resend the code now.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withOpacity(0.75),
              ),
            ),
            if (_info != null) ...[
              const SizedBox(height: 10),
              Text(
                _info!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.tertiary,
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _loading ? null : _verify,
              child: _loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Verify'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: canResend ? _resend : null,
              child: _resending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Resend code'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _loading ? null : () => Navigator.of(context).maybePop(),
              child: const Text('Change email'),
            ),
          ],
        ),
      ),
    );
  }
}
