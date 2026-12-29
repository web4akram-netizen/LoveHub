import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/guards/auth_guard.dart';
import 'core/location/location_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'core/widgets/lovehub_widgets.dart';
import 'features/auth/screens/email_otp_screen.dart';
import 'features/auth/screens/welcome_screen.dart';
import 'features/chat/screens/chat_room_screen.dart';
import 'features/chat/screens/chats_overview_screen.dart';
import 'features/chat/utils/chat_repository.dart';
import 'features/discover/screens/discover_screen.dart';
import 'features/discover/utils/discover_repository.dart';
import 'features/feed/screens/feed_screen.dart';
import 'features/notifications/screens/notifications_screen.dart';
import 'features/notifications/utils/local_notification_service.dart';
import 'features/notifications/utils/notification_alert_logic.dart';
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

  await ThemeController.instance.load();

  try {
    await LocalNotificationService.instance.initialize();
  } catch (_) {
    // System tray alerts are best-effort; the in-app center still works.
  }

  runApp(const LoveHubApp());
}

class LoveHubApp extends StatefulWidget {
  const LoveHubApp({super.key});

  @override
  State<LoveHubApp> createState() => _LoveHubAppState();
}

class _LoveHubAppState extends State<LoveHubApp> {
  @override
  void initState() {
    super.initState();
    ThemeController.instance.addListener(_onThemeChanged);
  }

  @override
  void dispose() {
    ThemeController.instance.removeListener(_onThemeChanged);
    super.dispose();
  }

  void _onThemeChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final controller = ThemeController.instance;
    return MaterialApp(
      title: 'LoveHub',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.forSpec(controller.theme, font: controller.font),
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
  final _chatRepo = ChatRepository();
  static int _lastMainTab = 0;
  late int _index = _lastMainTab;
  Timer? _heartbeat;
  Timer? _notificationFallbackPoll;
  Timer? _chatFallbackPoll;
  Timer? _notificationDebounce;
  Timer? _chatDebounce;
  RealtimeChannel? _notificationsChannel;
  RealtimeChannel? _chatChannel;
  int _channelSerial = 0;
  bool _foreground = true;
  bool _pollingNotifications = false;
  bool _pollingChat = false;
  bool _chatBaselineReady = false;
  String? _alertedMessageId;
  int _unreadNotifications = 0;
  int _unreadMessages = 0;
  final Set<String> _alertedNotificationIds = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startHeartbeat();
    _startRealtime();
    _startFallbackPolling();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_pollNotifications());
      if (mounted) unawaited(_pollChatSummary());
      if (mounted) unawaited(AppUpdateService.checkOnColdStart(context));
    });
  }

  @override
  void dispose() {
    _stopHeartbeat();
    _stopRealtime();
    _notificationFallbackPoll?.cancel();
    _notificationFallbackPoll = null;
    _chatFallbackPoll?.cancel();
    _chatFallbackPoll = null;
    _notificationDebounce?.cancel();
    _chatDebounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      _startHeartbeat();
      _startRealtime();
      _startFallbackPolling();
      unawaited(_pollNotifications());
      unawaited(_pollChatSummary());
    } else {
      _foreground = false;
      _stopHeartbeat();
      _stopRealtime();
      _notificationFallbackPoll?.cancel();
      _notificationFallbackPoll = null;
      _chatFallbackPoll?.cancel();
      _chatFallbackPoll = null;
      _notificationDebounce?.cancel();
      _notificationDebounce = null;
      _chatDebounce?.cancel();
      _chatDebounce = null;
    }
  }

  /// Low-frequency, foreground-only safety polling. Realtime is the primary
  /// update path; this fallback only runs while the app is visible.
  void _startFallbackPolling() {
    if (!_foreground) return;
    _notificationFallbackPoll ??= Timer.periodic(
      const Duration(seconds: 45),
      (_) {
        if (_foreground) unawaited(_pollNotifications());
      },
    );
    _chatFallbackPoll ??= Timer.periodic(
      const Duration(seconds: 45),
      (_) {
        if (_foreground) unawaited(_pollChatSummary());
      },
    );
  }

  void _startRealtime() {
    if (!_foreground || _notificationsChannel != null || _chatChannel != null) {
      return;
    }
    final me = Supabase.instance.client.auth.currentUser;
    if (me == null) return;
    final client = Supabase.instance.client;
    _channelSerial += 1;
    final serial = _channelSerial;

    final notifications = client.channel(
      'lovehub_main_notifications_${me.id}_$serial',
    );
    notifications.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'notifications',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'user_id',
        value: me.id,
      ),
      callback: (_) => _scheduleNotificationsRefresh(),
    );
    notifications.subscribe((status, error) {
      if (!mounted) return;
      if (status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.timedOut) {
        if (_foreground) unawaited(_pollNotifications());
      }
    });
    _notificationsChannel = notifications;

    final chat = client.channel('lovehub_main_chat_${me.id}_$serial');
    chat
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          callback: (_) => _scheduleChatRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'conversations',
          callback: (_) => _scheduleChatRefresh(),
        );
    chat.subscribe((status, error) {
      if (!mounted) return;
      if (status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.timedOut) {
        if (_foreground) unawaited(_pollChatSummary());
      }
    });
    _chatChannel = chat;
  }

  void _stopRealtime() {
    final client = Supabase.instance.client;
    final notifications = _notificationsChannel;
    _notificationsChannel = null;
    if (notifications != null) unawaited(client.removeChannel(notifications));
    final chat = _chatChannel;
    _chatChannel = null;
    if (chat != null) unawaited(client.removeChannel(chat));
  }

  void _scheduleNotificationsRefresh() {
    if (!_foreground || !mounted) return;
    _notificationDebounce?.cancel();
    _notificationDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted && _foreground) unawaited(_pollNotifications());
    });
  }

  void _scheduleChatRefresh() {
    if (!_foreground || !mounted) return;
    _chatDebounce?.cancel();
    _chatDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted && _foreground) unawaited(_pollChatSummary());
    });
  }

  Future<void> _pollChatSummary() async {
    if (_pollingChat) return;
    final me = Supabase.instance.client.auth.currentUser;
    if (me == null) return;
    _pollingChat = true;
    try {
      final summary = await _chatRepo.loadChatSummary();
      if (!mounted) return;
      if (summary.totalUnread != _unreadMessages) {
        setState(() => _unreadMessages = summary.totalUnread);
      }
      final latest = summary.latestUnread;
      if (!_chatBaselineReady) {
        _chatBaselineReady = true;
        _alertedMessageId = latest?.id;
        return;
      }
      if (latest == null) {
        _alertedMessageId = null;
        return;
      }
      if (latest.id == _alertedMessageId) return;
      _alertedMessageId = latest.id;
      final routeIsCurrent = ModalRoute.of(context)?.isCurrent ?? true;
      if (_foreground && routeIsCurrent) {
        _showIncomingMessageBanner(latest);
      }
      unawaited(_pollNotifications());
    } catch (_) {
      // Polling is best-effort; transient/offline errors are ignored.
    } finally {
      _pollingChat = false;
    }
  }

  void _showIncomingMessageBanner(LatestUnreadMessage latest) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final count = latest.unreadCount;
    final title = count > 1
        ? '${latest.senderName} • $count new messages'
        : 'New message from ${latest.senderName}';
    final previewText = latest.body.trim();
    final preview = previewText.isEmpty ? 'Sent you a message' : previewText;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.surfaceHigh,
          elevation: 10,
          duration: const Duration(seconds: 6),
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 14),
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: AppColors.primary.withOpacity(0.4)),
          ),
          content: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
            child: Row(
              children: [
                AvatarCircle(
                  name: latest.senderName,
                  imageUrl: latest.senderAvatarUrl,
                  radius: 19,
                  showRing: true,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          action: SnackBarAction(
            label: 'Open',
            textColor: AppColors.accent,
            onPressed: () {
              _openChat(
                conversationId: latest.conversationId,
                userId: latest.otherUserId,
                userName: latest.senderName,
                userAvatarUrl: latest.senderAvatarUrl,
              );
            },
          ),
        ),
      );
  }

  Future<void> _pollNotifications() async {
    if (_pollingNotifications) return;
    final me = Supabase.instance.client.auth.currentUser;
    if (me == null) return;
    _pollingNotifications = true;
    try {
      final snapshot = await _notificationRepo.loadUnreadSnapshot();
      if (!mounted) return;
      final unread = snapshot.unreadCount;
      if (unread != _unreadNotifications) {
        setState(() => _unreadNotifications = unread);
      }
      await _showTrayAlerts(me.id, snapshot.items);
    } catch (_) {
      // Best-effort; transient/offline errors are ignored.
    } finally {
      _pollingNotifications = false;
    }
  }

  /// Shows a real Android system tray alert for each new unread notification,
  /// persisting seen notification IDs so alerts are never duplicated across
  /// polls or restarts. Unread rows after the watermark are paged completely,
  /// each seen ID is persisted after its alert, and the watermark advances
  /// only after the whole batch has been delivered and saved.
  Future<void> _showTrayAlerts(
    String userId,
    List<AppNotification> baselineItems,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'notified_notification_ids_$userId';
    final watermarkKey = 'notified_notification_watermark_$userId';
    final stored = prefs.getStringList(key) ?? const <String>[];

    final watermarkRaw = prefs.getString(watermarkKey);
    final watermark = DateTime.tryParse(watermarkRaw ?? '')?.toUtc();
    if (watermark == null) {
      // First run (or upgrade from the old 20-ID baseline): anchor to the
      // newest existing unread server timestamp so historical backlog never
      // alerts later as the tray snapshot changes.
      final baseline = initialNotificationWatermark(baselineItems);
      for (final item in baselineItems) {
        _alertedNotificationIds.add(item.id);
      }
      final baselineIds = mergeNotificationIds(
        addedIds: [for (final item in baselineItems) item.id],
        existingIds: stored,
      );
      try {
        final idsSaved = await prefs.setStringList(key, baselineIds);
        if (!idsSaved) return;
        await prefs.setString(watermarkKey, baseline.toIso8601String());
      } catch (_) {
        // Leave the watermark unset so the next poll can retry baseline setup.
      }
      return;
    }

    final itemsAfter =
        await _notificationRepo.loadUnreadNotificationsAfter(watermark);
    if (!mounted) return;
    final seen = <String>{
      ..._alertedNotificationIds,
      ...stored,
    };
    final fresh = selectFreshNotifications(
      items: itemsAfter,
      seenIds: seen,
      watermark: watermark,
    );

    if (fresh.isEmpty) {
      // All fetched rows were already seen (for example a crash happened
      // after IDs were saved but before the watermark write). Safe to heal.
      final healed = nextNotificationWatermark(
        watermark: watermark,
        processedItems: itemsAfter,
      );
      if (healed.isAfter(watermark)) {
        try {
          await prefs.setString(watermarkKey, healed.toIso8601String());
        } catch (_) {
          // Retried on the next poll.
        }
      }
      return;
    }

    final result = await deliverNotificationBatch(
      fresh: fresh,
      watermark: watermark,
      storedIds: stored,
      showAlert: (item) => LocalNotificationService.instance.show(
        id: item.id,
        title: item.displayTitle,
        body: item.displayBody,
      ),
      persistSeenIds: (ids) async {
        try {
          return await prefs.setStringList(key, ids);
        } catch (_) {
          return false;
        }
      },
      persistWatermark: (next) async {
        try {
          return await prefs.setString(
            watermarkKey,
            next.toIso8601String(),
          );
        } catch (_) {
          return false;
        }
      },
    );
    for (final item in result.deliveredItems) {
      _alertedNotificationIds.add(item.id);
    }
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
    String? conversationId,
    required String userId,
    required String userName,
    String userAvatarUrl = '',
  }) {
    Navigator.of(context)
        .push(
      MaterialPageRoute(
        builder: (_) => ChatRoomScreen(
          conversationId: conversationId,
          otherUserId: userId,
          otherUserName: userName,
          otherUserAvatarUrl: userAvatarUrl,
        ),
      ),
    )
        .then((_) {
      if (mounted) _scheduleChatRefresh();
    });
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
        onUnreadChanged: (count) {
          if (!mounted || count == _unreadMessages) return;
          setState(() => _unreadMessages = count);
        },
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
        unreadMessages: _unreadMessages,
        onChanged: (index) {
          if (index == _index) return;
          _lastMainTab = index;
          setState(() => _index = index);
          if (index == 2) unawaited(_pollChatSummary());
        },
      ),
    );
  }
}

class _LoveHubBottomNav extends StatelessWidget {
  const _LoveHubBottomNav({
    required this.index,
    required this.unreadMessages,
    required this.onChanged,
  });

  final int index;
  final int unreadMessages;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final icons = ThemeController.instance.icons;
    final items = <({IconData icon, IconData activeIcon, String label})>[
      (
        icon: icons.discover,
        activeIcon: icons.discoverActive,
        label: 'Discover',
      ),
      (
        icon: icons.feed,
        activeIcon: icons.feedActive,
        label: 'Feed',
      ),
      (
        icon: icons.chats,
        activeIcon: icons.chatsActive,
        label: 'Chats',
      ),
      (
        icon: icons.profile,
        activeIcon: icons.profileActive,
        label: 'Profile',
      ),
    ];
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: Container(
        height: 66,
        decoration: BoxDecoration(
          gradient: AppGradients.navBackground,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: AppColors.border.withOpacity(0.65)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.55),
              blurRadius: 26,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: AppColors.primary.withOpacity(0.10),
              blurRadius: 30,
              spreadRadius: -10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final itemWidth = constraints.maxWidth / items.length;
              return Stack(
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    left: itemWidth * index + 5,
                    top: 6,
                    bottom: 6,
                    width: itemWidth - 10,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            AppColors.primary.withOpacity(0.34),
                            AppColors.primaryDeep.withOpacity(0.26),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppColors.accent.withOpacity(0.40),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withOpacity(0.30),
                            blurRadius: 16,
                            spreadRadius: -2,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < items.length; i++)
                        Expanded(
                          child: _BottomNavItem(
                            item: items[i],
                            selected: i == index,
                            badgeCount: i == 2 ? unreadMessages : 0,
                            onTap: () {
                              if (i != index) {
                                unawaited(HapticFeedback.selectionClick());
                              }
                              onChanged(i);
                            },
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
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
    required this.badgeCount,
    required this.onTap,
  });

  final ({IconData icon, IconData activeIcon, String label}) item;
  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  State<_BottomNavItem> createState() => _BottomNavItemState();
}

class _BottomNavItemState extends State<_BottomNavItem> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final item = widget.item;
    final badge = widget.badgeCount;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.92 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedScale(
                  scale: selected ? 1.05 : 1.0,
                  duration: const Duration(milliseconds: 170),
                  curve: Curves.easeOutCubic,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder: (child, animation) {
                      return FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: 0.86, end: 1.0)
                              .animate(animation),
                          child: child,
                        ),
                      );
                    },
                    child: Icon(
                      selected ? item.activeIcon : item.icon,
                      key: ValueKey<bool>(selected),
                      size: 21.5,
                      color: selected ? Colors.white : AppColors.textMuted,
                    ),
                  ),
                ),
                if (badge > 0)
                  Positioned(
                    top: -7,
                    right: -13,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      switchInCurve: Curves.easeOutCubic,
                      transitionBuilder: (child, animation) {
                        return ScaleTransition(
                          scale: Tween<double>(begin: 0.7, end: 1.0)
                              .animate(animation),
                          child: FadeTransition(
                            opacity: animation,
                            child: child,
                          ),
                        );
                      },
                      child: Container(
                        key: ValueKey<String>('$badge'),
                        constraints: const BoxConstraints(
                          minWidth: 18,
                          minHeight: 18,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: AppGradients.primarySoft,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.9),
                            width: 1.3,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.35),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          badge > 99 ? '99+' : '$badge',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              style: TextStyle(
                fontFamily: Theme.of(context).textTheme.labelSmall?.fontFamily,
                fontSize: 10,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? Colors.white : AppColors.textMuted,
                letterSpacing: selected ? 0.2 : 0.1,
                height: 1.05,
              ),
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
