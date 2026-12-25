import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_theme.dart';
import '../widgets/lovehub_widgets.dart';

/// Own verification/profile fields via `public.get_my_profile()`
/// (private columns on public.users are not directly selectable by clients).
const _verifiedColumn = 'is_email_verified';

enum AuthStatus { signedOut, unverified, incompleteProfile, ready }

/// Routes to the correct screen based on auth state. Fails closed.
/// UX gating only: data access must still be enforced with RLS/RPC.
class AuthGuard extends StatefulWidget {
  const AuthGuard({
    super.key,
    required this.signedOut,
    required this.unverified,
    required this.incompleteProfile,
    required this.ready,
  });

  final WidgetBuilder signedOut;
  final WidgetBuilder unverified;
  final WidgetBuilder incompleteProfile;
  final WidgetBuilder ready;

  /// Call after verifying email or saving the profile to re-evaluate state.
  static void refresh(BuildContext context) =>
      context.findAncestorStateOfType<_AuthGuardState>()?._refresh();

  @override
  State<AuthGuard> createState() => _AuthGuardState();
}

class _AuthGuardState extends State<AuthGuard> {
  final _client = Supabase.instance.client;
  late final StreamSubscription<AuthState> _subscription;
  late Future<AuthStatus> _status;
  String? _userId;

  @override
  void initState() {
    super.initState();
    _userId = _client.auth.currentUser?.id;
    _status = _resolve();
    _subscription = _client.auth.onAuthStateChange.listen(
      (state) {
        final userId = state.session?.user.id;
        if (userId != _userId || state.event == AuthChangeEvent.userUpdated) {
          _userId = userId;
          _refresh();
        }
      },
      // Keep current screen on transient token-refresh errors.
      onError: (Object error) => debugPrint('Auth stream error: $error'),
    );
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {
      _status = _resolve();
    });
  }

  bool _isProfileComplete(Map<String, dynamic> row) {
    final fullName = (row['full_name'] as String?)?.trim() ?? '';
    final avatarUrl = (row['avatar_url'] as String?)?.trim() ?? '';
    final birthDate = row['birth_date'];
    final gender = row['gender'];
    return fullName.isNotEmpty &&
        avatarUrl.isNotEmpty &&
        birthDate != null &&
        gender != null;
  }

  Future<AuthStatus> _resolve() async {
    final user = _client.auth.currentSession?.user;
    if (user == null) return AuthStatus.signedOut;

    final raw = await _client.rpc('get_my_profile');
    final row = raw == null ? null : Map<String, dynamic>.from(raw as Map);

    // Fail closed: missing row or unverified email blocks progression.
    if (row == null || row[_verifiedColumn] != true) {
      return AuthStatus.unverified;
    }
    if (!_isProfileComplete(row)) return AuthStatus.incompleteProfile;
    return AuthStatus.ready;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AuthStatus>(
      future: _status,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: LoveHubBackground(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    GlowHeartMark(size: 104),
                    SizedBox(height: 20),
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        if (snapshot.hasError) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: LoveHubBackground(
              child: Center(
                child: EmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Could not load your account',
                  message: 'Check your connection and try again.',
                  actionLabel: 'Retry',
                  onAction: _refresh,
                ),
              ),
            ),
          );
        }
        return switch (snapshot.requireData) {
          AuthStatus.signedOut => widget.signedOut(context),
          AuthStatus.unverified => widget.unverified(context),
          AuthStatus.incompleteProfile => widget.incompleteProfile(context),
          AuthStatus.ready => widget.ready(context),
        };
      },
    );
  }
}
