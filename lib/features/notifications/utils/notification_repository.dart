import 'package:supabase_flutter/supabase_flutter.dart';

/// A single in-app notification row (`public.notifications`).
class AppNotification {
  const AppNotification({
    required this.id,
    required this.userId,
    required this.actorId,
    required this.type,
    required this.entityId,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAt,
    this.actorName = '',
    this.actorAvatarUrl = '',
  });

  final String id;
  final String userId;
  final String? actorId;
  final String type;
  final String? entityId;
  final String title;
  final String body;
  final bool isRead;
  final DateTime createdAt;
  final String actorName;
  final String actorAvatarUrl;

  String get displayTitle {
    final name = actorName.trim();
    if (name.isNotEmpty) return name;
    final titleValue = title.trim();
    return titleValue.isEmpty ? 'LoveHub' : titleValue;
  }

  String get displayBody =>
      body.trim().isEmpty ? 'New activity on LoveHub.' : body.trim();

  AppNotification copyWith({
    bool? isRead,
    String? actorName,
    String? actorAvatarUrl,
  }) {
    return AppNotification(
      id: id,
      userId: userId,
      actorId: actorId,
      type: type,
      entityId: entityId,
      title: title,
      body: body,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
      actorName: actorName ?? this.actorName,
      actorAvatarUrl: actorAvatarUrl ?? this.actorAvatarUrl,
    );
  }

  factory AppNotification.fromMap(
    Map<String, dynamic> map, {
    String actorName = '',
    String actorAvatarUrl = '',
  }) {
    return AppNotification(
      id: (map['id'] ?? '').toString(),
      userId: (map['user_id'] ?? '').toString(),
      actorId: map['actor_id'] as String?,
      type: (map['type'] as String?) ?? 'system',
      entityId: map['entity_id'] as String?,
      title: (map['title'] as String?) ?? '',
      body: (map['body'] as String?) ?? '',
      isRead: map['is_read'] == true,
      createdAt: DateTime.tryParse((map['created_at'] ?? '').toString()) ??
          DateTime.now(),
      actorName: actorName,
      actorAvatarUrl: actorAvatarUrl,
    );
  }
}

/// Lightweight unread snapshot used by the main shell: exact server unread
/// count plus the newest unread rows. Tray alerts page all unread rows after
/// the persisted watermark separately, so this limited list is not treated as
/// the complete unread ID set.
class NotificationUnreadSnapshot {
  const NotificationUnreadSnapshot({
    required this.unreadCount,
    required this.items,
  });

  final int unreadCount;
  final List<AppNotification> items;
}

/// Data access for the notification center. All queries are scoped to the
/// signed-in user and protected by own-row RLS. Failures are surfaced to the
/// caller so screens can show retry states; background polling catches them.
class NotificationRepository {
  NotificationRepository({
    SupabaseClient? client,
    String? userId,
  })  : _client = client ?? Supabase.instance.client,
        _fixedUserId = userId;

  final SupabaseClient _client;
  final String? _fixedUserId;

  static const String _columns =
      'id, user_id, actor_id, type, entity_id, title, body, is_read, created_at';

  String get _meId {
    final fixed = _fixedUserId;
    if (fixed != null && fixed.isNotEmpty) return fixed;
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');
    return me.id;
  }

  Future<int> loadUnreadCount() async {
    final res = await _client
        .from('notifications')
        .select('id')
        .eq('user_id', _meId)
        .eq('is_read', false)
        .count(CountOption.exact);
    return res.count;
  }

  Future<NotificationUnreadSnapshot> loadUnreadSnapshot({
    int limit = 20,
  }) async {
    final me = _meId;
    final res = await _client
        .from('notifications')
        .select(_columns)
        .eq('user_id', me)
        .eq('is_read', false)
        .order('created_at', ascending: false)
        .limit(limit)
        .count(CountOption.exact);
    final rows = res.data;
    return NotificationUnreadSnapshot(
      unreadCount: res.count,
      items: [
        for (final row in rows)
          AppNotification.fromMap(Map<String, dynamic>.from(row)),
      ],
    );
  }

  /// Loads every unread notification strictly newer than [afterCreatedAt],
  /// oldest first, paging with a `(created_at, id)` keyset cursor. Returns a
  /// failure instead of silently dropping rows if the cursor cannot advance.
  Future<List<AppNotification>> loadUnreadNotificationsAfter(
    DateTime afterCreatedAt, {
    int pageSize = 100,
  }) async {
    final safePageSize = pageSize < 1 ? 1 : pageSize;
    final me = _meId;
    final watermark = afterCreatedAt.toUtc();
    final items = <AppNotification>[];
    final seenIds = <String>{};
    DateTime? cursorCreatedAt;
    String? cursorId;
    var completed = false;

    const maxPages = 1000;
    for (var page = 0; page < maxPages; page++) {
      var query = _client
          .from('notifications')
          .select(_columns)
          .eq('user_id', me)
          .eq('is_read', false);
      if (cursorCreatedAt != null && cursorId != null) {
        final iso = cursorCreatedAt.toUtc().toIso8601String();
        query = query.or(
          'created_at.gt.$iso,and(created_at.eq.$iso,id.gt.$cursorId)',
        );
      } else {
        query = query.gt('created_at', watermark.toIso8601String());
      }
      final rows = await query
          .order('created_at', ascending: true)
          .order('id', ascending: true)
          .limit(safePageSize);
      if (rows.isEmpty) {
        completed = true;
        break;
      }

      var lastCreatedRaw = '';
      var lastId = '';
      for (final row in rows) {
        final map = Map<String, dynamic>.from(row);
        final item = AppNotification.fromMap(map);
        if (seenIds.add(item.id)) items.add(item);
        lastCreatedRaw = (map['created_at'] ?? '').toString();
        lastId = (map['id'] ?? '').toString();
      }
      if (rows.length < safePageSize) {
        completed = true;
        break;
      }

      final parsedLast = DateTime.tryParse(lastCreatedRaw)?.toUtc();
      if (parsedLast == null || lastId.isEmpty) {
        throw StateError('Notification pagination returned an invalid row.');
      }
      final cursorAdvanced = cursorCreatedAt == null
          ? parsedLast.isAfter(watermark)
          : parsedLast.isAfter(cursorCreatedAt) ||
              (parsedLast.isAtSameMomentAs(cursorCreatedAt) &&
                  lastId != cursorId);
      if (!cursorAdvanced) {
        throw StateError('Notification pagination cursor did not advance.');
      }
      cursorCreatedAt = parsedLast;
      cursorId = lastId;
    }
    if (!completed) {
      throw StateError('Notification pagination exceeded page limit.');
    }
    return items;
  }

  Future<List<AppNotification>> loadNotifications({int limit = 100}) async {
    final me = _meId;
    final rows = await _client
        .from('notifications')
        .select(_columns)
        .eq('user_id', me)
        .order('created_at', ascending: false)
        .limit(limit);
    if (rows.isEmpty) return const [];

    final actorIds = <String>{
      for (final row in rows)
        if (row['actor_id'] is String) row['actor_id'] as String,
    };
    final actorsById = <String, Map<String, dynamic>>{};
    if (actorIds.isNotEmpty) {
      try {
        final users = await _client
            .from('users')
            .select('id, full_name, avatar_url')
            .inFilter('id', actorIds.toList());
        for (final user in users) {
          final id = user['id'];
          if (id is String) {
            actorsById[id] = Map<String, dynamic>.from(user);
          }
        }
      } catch (_) {
        // Notifications still render with stored title if actor lookup fails.
      }
    }

    return [
      for (final row in rows)
        AppNotification.fromMap(
          Map<String, dynamic>.from(row),
          actorName:
              (actorsById[row['actor_id']]?['full_name'] as String?)?.trim() ??
                  '',
          actorAvatarUrl:
              (actorsById[row['actor_id']]?['avatar_url'] as String?) ?? '',
        ),
    ];
  }

  Future<void> markRead(String notificationId) async {
    final me = _meId;
    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('id', notificationId)
        .eq('user_id', me);
  }

  Future<void> markAllRead() async {
    final me = _meId;
    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('user_id', me)
        .eq('is_read', false);
  }
}
