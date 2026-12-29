import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Thin wrapper around `flutter_local_notifications` for LoveHub system tray
/// alerts. All calls are best-effort and never throw to the UI; if the plugin
/// or icon is unavailable the in-app notification center still works.
class LocalNotificationService {
  LocalNotificationService._();

  static final LocalNotificationService instance = LocalNotificationService._();

  static const String _channelId = 'lovehub_notifications';
  static const String _channelName = 'LoveHub Alerts';
  static const String _channelDescription =
      'Connection requests, likes, messages and account alerts';
  static const String _iconName = 'ic_stat_lovehub';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _permissionRequested = false;

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings(_iconName),
      );
      await _plugin.initialize(settings);
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        await android.createNotificationChannel(
          const AndroidNotificationChannel(
            _channelId,
            _channelName,
            description: _channelDescription,
            importance: Importance.high,
          ),
        );
        if (!_permissionRequested) {
          _permissionRequested = true;
          try {
            await android.requestNotificationsPermission();
          } catch (_) {
            // Older Android versions / denied permission fall back silently.
          }
        }
      }
      _initialized = true;
    } catch (error) {
      debugPrint('Local notifications unavailable: $error');
    }
  }

  /// Returns `true` only when the tray notification was actually shown.
  /// Failures are logged and reported as `false` so callers can retry later
  /// without advancing their watermark.
  Future<bool> show({
    required String id,
    required String title,
    required String body,
  }) async {
    if (!_initialized) await initialize();
    if (!_initialized) {
      debugPrint('Local notifications unavailable; alert not shown.');
      return false;
    }
    try {
      final notificationId = id.hashCode & 0x7fffffff;
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          icon: _iconName,
        ),
      );
      await _plugin.show(
        notificationId,
        title,
        body,
        details,
        payload: id,
      );
      return true;
    } catch (error) {
      debugPrint('Could not show local notification: $error');
      return false;
    }
  }
}
