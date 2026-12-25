import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ASSUMED schema: verify these four names against schema.sql.
const _table = 'profiles';
const _idColumn = 'id';
const _verifiedColumn = 'is_email_verified';
const _completeColumn = 'is_profile_complete';

enum AuthStatus { signedOut, unverified, incompleteProfile, ready }

/// Shows the screen matching the user's auth state. Fails closed.
/// UX gating only: data access must still be enforced with RLS.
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

  /// Call after verifying email or saving the profile.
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
      // Offline token refresh errors surface here; keep the current screen.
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

  Future<AuthStatus> _resolve() async {
    final user = _client.auth.currentSession?.user;
    if (user == null) return AuthStatus.signedOut;

    final profile = await _client
        .from(_table)
        .select('$_verifiedColumn, $_completeColumn')
        .eq(_idColumn, user.id)
        .maybeSingle();

    if (profile?[_verifiedColumn] != true) return AuthStatus.unverified;
    if (profile?[_completeColumn] != true) return AuthStatus.incompleteProfile;
    return AuthStatus.ready;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AuthStatus>(
      future: _status,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: _refresh,
                child: const Text('Couldn’t load your account. Retry'),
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
