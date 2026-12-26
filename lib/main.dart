import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
import 'features/notifications/screens/notifications_screen.dart';
import 'features/notifications/utils/local_notification_service.dart';
import 'features/notifications/utils/notification_repository.dart';
import 'features/onboarding/screens/profile_setup_screen.dart';
import 'features/profile/screens/my_profile_settings_screen.dart';
import 'features/updates/utils/app_update_service.dart';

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

  try {
    await LocalNotificationService.instance.initialize();
  } catch (_) {
    // System tray alerts are best-effort; the in-app center still works.
  }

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
  final _notificationRepo = NotificationRepository();
  int _index = 0;
  Timer? _heartbeat;
  Timer? _notificationPoll;
  bool _foreground = true;
  bool _pollingNotifications = false;
  int _unreadNotifications = 0;
  final Set<String> _alertedNotificationIds = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startHeartbeat();
    _startNotificationPolling();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_pollNotifications());
      if (mounted) unawaited(AppUpdateService.checkOnColdStart(context));
    });
  }

  @override
  void dispose() {
    _stopHeartbeat();
    _notificationPoll?.cancel();
    _notificationPoll = null;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      _startHeartbeat();
      unawaited(_pollNotifications());
    } else {
      _foreground = false;
      _stopHeartbeat();
    }
  }

  void _startNotificationPolling() {
    _notificationPoll ??= Timer.periodic(
      const Duration(seconds: 15),
      (_) => unawaited(_pollNotifications()),
    );
  }

  Future<void> _pollNotifications() async {
    if (_pollingNotifications) return;
    final me = Supabase.instance.client.auth.currentUser;
    if (me == null) return;
    _pollingNotifications = true;
    try {
      final items = await _notificationRepo.loadNotifications(limit: 60);
      if (!mounted) return;
      final unread = items.where((item) => !item.isRead).length;
      if (unread != _unreadNotifications) {
        setState(() => _unreadNotifications = unread);
      }
      await _showTrayAlerts(me.id, items);
    } catch (_) {
      // Polling is best-effort; transient/offline errors are ignored.
    } finally {
      _pollingNotifications = false;
    }
  }

  /// Shows a real Android system tray alert for each new unread notification,
  /// persisting seen notification IDs so alerts are never duplicated across
  /// polls or restarts. Works without Firebase/FCM via local polling.
  Future<void> _showTrayAlerts(
    String userId,
    List<AppNotification> items,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'notified_notification_ids_$userId';
    final stored = prefs.getStringList(key);
    final seen = <String>{
      ..._alertedNotificationIds,
      ...?stored,
    };

    if (stored == null) {
      // First run baseline: don't buzz for historical unread items.
      final baseline = [for (final item in items) item.id];
      for (final id in baseline) {
        _alertedNotificationIds.add(id);
      }
      await prefs.setStringList(key, baseline.take(120).toList());
      return;
    }

    final fresh = [
      for (final item in items)
        if (!item.isRead && !seen.contains(item.id)) item,
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (fresh.isEmpty) return;

    for (final item in fresh) {
      if (_alertedNotificationIds.contains(item.id)) continue;
      _alertedNotificationIds.add(item.id);
      await LocalNotificationService.instance.show(
        id: item.id,
        title: item.displayTitle,
        body: item.displayBody,
      );
    }

    final updated = <String>[
      for (final item in fresh.reversed) item.id,
      for (final id in stored)
        if (!fresh.any((item) => item.id == id)) id,
    ];
    await prefs.setStringList(key, updated.take(120).toList());
  }

  void _openNotifications() {
    Navigator.of(context)
        .push<void>(
          MaterialPageRoute(
            builder: (_) => NotificationsScreen(
              onSwitchTab: (index) {
                if (mounted) setState(() => _index = index);
              },
            ),
          ),
        )
        .then((_) {
      if (mounted) unawaited(_pollNotifications());
    });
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

  void _openChat({
    required String userId,
    required String userName,
    String userAvatarUrl = '',
  }) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatRoomScreen(
          otherUserId: userId,
          otherUserName: userName,
          otherUserAvatarUrl: userAvatarUrl,
        ),
      ),
    );
  }

  void _openChatWith(NearbyUser user) {
    _openChat(
      userId: user.id,
      userName: user.fullName,
      userAvatarUrl: user.avatarUrl,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tabs = <Widget>[
      DiscoverScreen(
        onMessageUser: _openChatWith,
        onOpenNotifications: _openNotifications,
        unreadNotifications: _unreadNotifications,
      ),
      FeedScreen(
        onMessageUser: (userId, userName, userAvatarUrl) => _openChat(
          userId: userId,
          userName: userName,
          userAvatarUrl: userAvatarUrl,
        ),
        onOpenNotifications: _openNotifications,
        unreadNotifications: _unreadNotifications,
      ),
      ChatsOverviewScreen(
        onOpenNotifications: _openNotifications,
        unreadNotifications: _unreadNotifications,
      ),
      MyProfileSettingsScreen(
        onOpenNotifications: _openNotifications,
        unreadNotifications: _unreadNotifications,
      ),
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: IndexedStack(index: _index, children: tabs),
      bottomNavigationBar: _LoveHubBottomNav(
        index: _index,
        onChanged: (index) => setState(() => _index = index),
      ),
    );
  }
}

class _LoveHubBottomNav extends StatelessWidget {
  const _LoveHubBottomNav({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  static const _items = <({IconData icon, IconData activeIcon, String label})>[
    (
      icon: Icons.explore_outlined,
      activeIcon: Icons.explore_rounded,
      label: 'Discover',
    ),
    (
      icon: Icons.dynamic_feed_outlined,
      activeIcon: Icons.dynamic_feed_rounded,
      label: 'Feed',
    ),
    (
      icon: Icons.chat_bubble_outline_rounded,
      activeIcon: Icons.chat_bubble_rounded,
      label: 'Chats',
    ),
    (
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
      label: 'Profile',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1E141A), Color(0xFF140D11)],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(
          top: BorderSide(color: AppColors.primary.withOpacity(0.22), width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.5),
            blurRadius: 24,
            offset: const Offset(0, -10),
          ),
          BoxShadow(
            color: AppColors.primary.withOpacity(0.10),
            blurRadius: 22,
            spreadRadius: -8,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 68,
          child: Row(
            children: [
              for (var i = 0; i < _items.length; i++)
                Expanded(
                  child: _BottomNavItem(
                    item: _items[i],
                    selected: i == index,
                    onTap: () {
                      unawaited(HapticFeedback.selectionClick());
                      onChanged(i);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomNavItem extends StatefulWidget {
  const _BottomNavItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final ({IconData icon, IconData activeIcon, String label}) item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_BottomNavItem> createState() => _BottomNavItemState();
}

class _BottomNavItemState extends State<_BottomNavItem> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final item = widget.item;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.9 : (selected ? 1.0 : 0.96),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              width: selected ? 58 : 44,
              height: 34,
              decoration: BoxDecoration(
                gradient: selected ? AppGradients.primarySoft : null,
                color: selected
                    ? null
                    : AppColors.surfaceHigh.withOpacity(0.45),
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(
                  color: selected
                      ? Colors.transparent
                      : AppColors.border.withOpacity(0.7),
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: AppColors.primary.withOpacity(0.45),
                          blurRadius: 16,
                          spreadRadius: -2,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : const [],
              ),
              child: Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  switchInCurve: Curves.easeOutBack,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (child, animation) {
                    return FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        scale: Tween<double>(begin: 0.72, end: 1.0)
                            .animate(animation),
                        child: child,
                      ),
                    );
                  },
                  child: Icon(
                    selected ? item.activeIcon : item.icon,
                    key: ValueKey<bool>(selected),
                    size: 21,
                    color: selected ? Colors.white : AppColors.textMuted,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppColors.primaryLight : AppColors.textMuted,
                letterSpacing: selected ? 0.25 : 0.1,
                height: 1.1,
              ),
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(height: 3),
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutBack,
              width: selected ? 16 : 4,
              height: 3,
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.primaryLight
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: AppColors.primary.withOpacity(0.55),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ]
                    : const [],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
