import 'package:shared_preferences/shared_preferences.dart';

/// Local, per-device read timestamps used for the unread indicator.
/// (schema.sql has no read-receipt column; kept client-side by design.)
class ChatReadStore {
  static const String _prefix = 'chat_read_at_';

  Future<DateTime?> lastRead(String conversationId) async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt('$_prefix$conversationId');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> markRead(String conversationId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      '$_prefix$conversationId',
      DateTime.now().millisecondsSinceEpoch,
    );
  }
}
