import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/guards/auth_guard.dart';
import 'core/location/location_service.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/screens/email_otp_screen.dart';
import 'features/auth/screens/welcome_screen.dart';
import 'features/chat/screens/chat_room_screen.dart';
import 'features/chat/screens/chats_overview_screen.dart';
import 'features/discover/screens/discover_screen.dart';
import 'features/discover/utils/discover_repository.dart';
import 'features/feed/screens/feed_screen.dart';
import 'features/onboarding/screens/profile_setup_screen.dart';
import 'features/profile/screens/my_profile_settings_screen.dart';

const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (_supabaseUrl.isEmpty || _supabaseKey.isEmpty) {
    throw StateError(
      'Missing SUPABASE_URL or SUPABASE_PUBLISHABLE_KEY (use --dart-define).',
    );
  }

  await Supabase.initialize(
    url: _supabaseUrl,
    anonKey: _supabaseKey,
  );

  runApp(const LoveHubApp());
}

class LoveHubApp extends StatelessWidget {
  const LoveHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LoveHub',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: const _AuthGate(),
    );
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    return AuthGuard(
      signedOut: (_) => const WelcomeScreen(),
      unverified: (context) {
        final user = Supabase.instance.client.auth.currentUser;
        final email = user?.email;
        if (email == null || email.isEmpty) {
          return const WelcomeScreen();
        }
        // Reuse the OTP screen so an unverified signed-in session can verify.
        return EmailOtpScreen(email: email, isSignUp: true);
      },
      incompleteProfile: (_) => const ProfileSetupScreen(),
      ready: (_) => const _ReadyShell(),
    );
  }
}

class _ReadyShell extends StatefulWidget {
  const _ReadyShell();

  @override
  State<_ReadyShell> createState() => _ReadyShellState();
}

class _ReadyShellState extends State<_ReadyShell> with WidgetsBindingObserver {
  int _index = 0;
  Timer? _heartbeat;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startHeartbeat();
  }

  @override
  void dispose() {
    _stopHeartbeat();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      _startHeartbeat();
    } else {
      _foreground = false;
      _stopHeartbeat();
    }
  }

  void _startHeartbeat() {
    if (!_foreground) return;
    unawaited(_touchLastActive());
    unawaited(LocationService.syncCurrentLocation());
    _heartbeat ??= Timer.periodic(
      const Duration(minutes: 2),
      (_) => unawaited(_touchLastActive()),
    );
  }

  void _stopHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = null;
  }

  Future<void> _touchLastActive() async {
    if (!_foreground) return;
    try {
      await Supabase.instance.client.rpc('touch_last_active');
    } catch (_) {
      // Best-effort presence heartbeat; ignore transient failures.
    }
  }

  void _openChatWith(NearbyUser user) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatRoomScreen(
          otherUserId: user.id,
          otherUserName: user.fullName,
          otherUserAvatarUrl: user.avatarUrl,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tabs = <Widget>[
      DiscoverScreen(onMessageUser: _openChatWith),
      const FeedScreen(),
      const ChatsOverviewScreen(),
      const MyProfileSettingsScreen(),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: tabs),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: 'Discover',
          ),
          NavigationDestination(
            icon: Icon(Icons.dynamic_feed_outlined),
            selectedIcon: Icon(Icons.dynamic_feed),
            label: 'Feed',
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: 'Chats',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
