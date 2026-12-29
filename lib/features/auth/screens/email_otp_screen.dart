import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../utils/otp_clipboard.dart';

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

class _EmailOtpScreenState extends State<EmailOtpScreen>
    with SingleTickerProviderStateMixin {
  static const int _resendSeconds = 60;
  Timer? _timer;
  late final AnimationController _cursorController;
  int _secondsLeft = _resendSeconds;
  String _code = '';
  bool _loading = false;
  bool _resending = false;
  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    _cursorController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    )..repeat(reverse: true);
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _cursorController.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _secondsLeft = _resendSeconds;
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

  void _appendDigit(String digit) {
    if (_loading || _code.length >= 6) return;
    HapticFeedback.selectionClick();
    setState(() {
      _code += digit;
      _error = null;
      _info = null;
    });
  }

  void _removeDigit() {
    if (_loading || _code.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _code = _code.substring(0, _code.length - 1);
      _error = null;
    });
  }

  Future<void> _pasteOtp() async {
    if (_loading) return;
    String? rawText;
    try {
      final data = await Clipboard.getData('text/plain');
      rawText = data?.text;
    } catch (_) {
      rawText = null;
    }
    if (!mounted) return;
    final pastedCode = extractOtpCodeFromClipboard(rawText);
    if (pastedCode == null) {
      setState(() {
        _error =
            'No 6-digit code found. Copy the code from Gmail and try again.';
        _info = null;
      });
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _code = pastedCode;
      _error = null;
      _info = 'Code pasted from clipboard.';
    });
  }

  String _formatTime(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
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
    if (_loading) return;
    if (_code.length != 6) {
      setState(() => _error = 'Enter the 6-digit code.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });

    try {
      final res = await Supabase.instance.client.auth.verifyOTP(
        email: widget.email,
        token: _code,
        type: OtpType.email,
      );

      final user = res.user ?? Supabase.instance.client.auth.currentUser;
      if (user != null) {
        try {
          await _ensureUserRow(user);
        } catch (_) {
          // Non-blocking: session is verified; profile row can be handled later.
        }
      }

      if (!mounted) return;
      // Auth state change will drive AuthGuard; pop back to root guard.
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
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
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not resend code. Please try again.');
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      resizeToAvoidBottomInset: false,
      body: LoveHubBackground(
        child: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 48,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      left: 8,
                      child: IconButton(
                        onPressed: _loading
                            ? null
                            : () => Navigator.of(context).maybePop(),
                        tooltip: 'Back',
                        icon: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          size: 19,
                        ),
                      ),
                    ),
                    const GlowHeartMark(size: 34),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Center(
                            child: LoveEnvelopeIllustration(size: 112),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Verify your email',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontSize: 25,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text.rich(
                            TextSpan(
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary.withOpacity(0.9),
                                fontSize: 13,
                                height: 1.5,
                              ),
                              children: [
                                const TextSpan(
                                  text:
                                      'We sent a 6-digit verification code to\n',
                                ),
                                TextSpan(
                                  text: widget.email,
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                WidgetSpan(
                                  alignment: PlaceholderAlignment.middle,
                                  child: Padding(
                                    padding: EdgeInsets.only(left: 5),
                                    child: Icon(
                                      Icons.edit_outlined,
                                      size: 14,
                                      color: AppColors.primaryLight,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 22),
                          GestureDetector(
                            key: const ValueKey('otp_paste_target'),
                            behavior: HitTestBehavior.opaque,
                            onLongPress: _loading ? null : _pasteOtp,
                            child: _buildOtpBoxes(theme),
                          ),
                          const SizedBox(height: 8),
                          Center(
                            child: TextButton.icon(
                              onPressed: _loading ? null : _pasteOtp,
                              icon: const Icon(
                                Icons.content_paste_rounded,
                                size: 16,
                              ),
                              label: const Text('Paste code'),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.primaryLight,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "If the code isn't in your inbox, check your Spam "
                            "folder and mark the email 'Not spam'.",
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                              height: 1.4,
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 14),
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: const Color(0xFFFF8FA6),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                          if (_info != null) ...[
                            const SizedBox(height: 14),
                            Text(
                              _info!,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.success,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          GradientButton(
                            label: 'Verify OTP',
                            loading: _loading,
                            onPressed: _loading ? null : _verify,
                          ),
                          const SizedBox(height: 12),
                          if (_secondsLeft > 0)
                            Text(
                              'Resend code in ${_formatTime(_secondsLeft)}',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color:
                                    AppColors.textSecondary.withOpacity(0.85),
                                fontSize: 13,
                              ),
                            )
                          else
                            Center(
                              child: TextButton(
                                onPressed: _resending ? null : _resend,
                                child: Text(
                                  _resending ? 'Sending...' : 'Resend code',
                                ),
                              ),
                            ),
                          Center(
                            child: TextButton(
                              onPressed: _loading
                                  ? null
                                  : () => Navigator.of(context).maybePop(),
                              child: const Text('Change email'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              _OtpKeypad(
                onDigit: _appendDigit,
                onBackspace: _removeDigit,
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOtpBoxes(ThemeData theme) {
    final activeIndex = _code.length < 6 ? _code.length : -1;
    return LayoutBuilder(
      builder: (context, constraints) {
        const count = 6;
        const spacing = 8.0;
        final boxWidth =
            ((constraints.maxWidth - spacing * (count - 1)) / count)
                .clamp(36.0, 52.0)
                .toDouble();
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < count; i++) ...[
              if (i > 0) const SizedBox(width: spacing),
              AnimatedContainer(
                key: ValueKey('otp_box_$i'),
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                width: boxWidth,
                height: 58,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: i < _code.length
                      ? const Color(0xFF2A151D)
                      : const Color(0xFF1A1117),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: i == activeIndex
                        ? AppColors.primary
                        : (i < _code.length
                            ? AppColors.primary.withOpacity(0.55)
                            : AppColors.border),
                    width: i == activeIndex ? 1.8 : 1.1,
                  ),
                  boxShadow: i == activeIndex
                      ? [
                          BoxShadow(
                            color: AppColors.primary.withOpacity(0.38),
                            blurRadius: 18,
                            spreadRadius: -2,
                          ),
                        ]
                      : const [],
                ),
                child: i < _code.length
                    ? Text(
                        _code[i],
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontSize: 23,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : (i == activeIndex
                        ? AnimatedBuilder(
                            animation: _cursorController,
                            builder: (_, __) => Opacity(
                              opacity: 0.25 + 0.75 * _cursorController.value,
                              child: Container(
                                width: 2,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: AppColors.primaryLight,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          )
                        : const SizedBox.shrink()),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _OtpKeypad extends StatelessWidget {
  const _OtpKeypad({required this.onDigit, required this.onBackspace});

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;

  static const List<List<(String, String)>> _rows = [
    [('1', ''), ('2', 'ABC'), ('3', 'DEF')],
    [('4', 'GHI'), ('5', 'JKL'), ('6', 'MNO')],
    [('7', 'PQRS'), ('8', 'TUV'), ('9', 'WXYZ')],
    [('', ''), ('0', ''), ('backspace', '')],
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final row in _rows)
            Row(
              children: [
                for (final key in row)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(3.5),
                      child: key.$1.isEmpty
                          ? const SizedBox(height: 50)
                          : key.$1 == 'backspace'
                              ? _KeyButton(
                                  onTap: onBackspace,
                                  child: Icon(
                                    Icons.backspace_outlined,
                                    size: 22,
                                    color: AppColors.textSecondary,
                                  ),
                                )
                              : _KeyButton(
                                  onTap: () => onDigit(key.$1),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        key.$1,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 21,
                                          fontWeight: FontWeight.w500,
                                          height: 1.05,
                                        ),
                                      ),
                                      if (key.$2.isNotEmpty)
                                        Text(
                                          key.$2,
                                          style: TextStyle(
                                            color:
                                                Colors.white.withOpacity(0.68),
                                            fontSize: 8.5,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing: 1.1,
                                            height: 1.3,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _KeyButton extends StatelessWidget {
  const _KeyButton({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3B3038), Color(0xFF292127)],
        ),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: const Color(0xFF4A3B43)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 6,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(11),
          child: Center(child: child),
        ),
      ),
    );
  }
}
