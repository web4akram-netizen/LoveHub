import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_read_store.dart';

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.body,
    required this.createdAt,
    this.messageType = 'text',
    this.mediaUrl,
    this.mediaDurationMs,
    this.readAt,
  });

  final String id;
  final String senderId;
  final String body;
  final DateTime createdAt;
  final String messageType;
  final String? mediaUrl;
  final int? mediaDurationMs;

  /// When the other participant read this message (server timestamp).
  /// Null means it is still unread / not yet seen.
  final DateTime? readAt;

  bool get isImage => messageType == 'image';
  bool get isVoice => messageType == 'voice';
  bool get hasMedia => (isImage || isVoice) && (mediaUrl ?? '').trim().isNotEmpty;

  ChatMessage copyWith({DateTime? readAt}) {
    return ChatMessage(
      id: id,
      senderId: senderId,
      body: body,
      createdAt: createdAt,
      messageType: messageType,
      mediaUrl: mediaUrl,
      mediaDurationMs: mediaDurationMs,
      readAt: readAt ?? this.readAt,
    );
  }

  static String previewFor(String body, String messageType) {
    final clean = body.trim();
    if (messageType == 'image' && (clean.isEmpty || clean == '[Photo]')) {
      return '[Photo]';
    }
    if (messageType == 'voice' &&
        (clean.isEmpty || clean == '[Voice message]')) {
      return '[Voice message]';
    }
    return clean;
  }
}

class ConversationSummary {
  const ConversationSummary({
    required this.id,
    required this.otherUserId,
    required this.otherUserName,
    required this.otherUserAvatarUrl,
    required this.lastMessageBody,
    required this.lastMessageAt,
    required this.lastSenderIsMe,
    required this.unrepliedStreak,
    required this.unreadCount,
    this.lastMessageId,
    this.lastMessageRead = false,
    this.lastMessageReadAt,
  });

  final String id;
  final String otherUserId;
  final String otherUserName;
  final String otherUserAvatarUrl;
  final String? lastMessageId;
  final String lastMessageBody;
  final DateTime? lastMessageAt;
  final bool lastSenderIsMe;
  final int unrepliedStreak;
  final int unreadCount;
  final bool lastMessageRead;
  final DateTime? lastMessageReadAt;

  bool get unread => unreadCount > 0;
  bool get waitingForReply => lastSenderIsMe && unrepliedStreak > 0;
}

class LatestUnreadMessage {
  const LatestUnreadMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.otherUserId,
    required this.senderName,
    required this.senderAvatarUrl,
    required this.body,
    required this.createdAt,
    required this.unreadCount,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String otherUserId;
  final String senderName;
  final String senderAvatarUrl;
  final String body;
  final DateTime createdAt;
  final int unreadCount;
}

class ChatSummary {
  const ChatSummary({
    required this.totalUnread,
    required this.conversations,
    this.latestUnread,
  });

  final int totalUnread;
  final List<ConversationSummary> conversations;
  final LatestUnreadMessage? latestUnread;

  List<ConversationSummary> get unreadConversations => [
        for (final conversation in conversations)
          if (conversation.unread) conversation,
      ];
}

class ConversationState {
  const ConversationState({
    required this.lastSenderId,
    required this.unrepliedStreak,
  });

  final String? lastSenderId;
  final int unrepliedStreak;
}

class SendMessageResult {
  const SendMessageResult({
    required this.ok,
    this.error,
    this.conversationId,
    this.unrepliedStreak = 0,
    this.unlimited = false,
  });

  final bool ok;
  final String? error;
  final String? conversationId;
  final int unrepliedStreak;
  final bool unlimited;

  bool get isReplyGateLocked => error == 'REPLY_GATE_LOCKED';
  bool get isBlocked => error == 'BLOCKED';
}

/// Chat data access. Writes always go through `public.send_message_guarded`
/// (server-enforced block, connection-aware unlimited chat and 5-message
/// reply-gate; daily DMs are unlimited). Reads use `get_my_chat_summary` and
/// `mark_conversation_read` for server-side unread counts and read receipts.
class ChatRepository {
  ChatRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const int replyGateLimit = 5;

  Future<ChatSummary> loadChatSummary() async {
    try {
      final raw = await _client.rpc('get_my_chat_summary');
      if (raw is Map) {
        final map = Map<String, dynamic>.from(raw);
        if (map['ok'] != false) {
          return _parseSummary(map);
        }
      }
    } catch (_) {
      // Older deployments without migration 013 fall back to direct queries.
    }
    return _loadLegacySummary();
  }

  Future<List<ConversationSummary>> loadInbox() async {
    final summary = await loadChatSummary();
    return summary.conversations;
  }

  ChatSummary _parseSummary(Map<String, dynamic> map) {
    final rawConversations = map['conversations'];
    final conversations = <ConversationSummary>[];
    if (rawConversations is List) {
      for (final item in rawConversations) {
        if (item is Map) {
          conversations.add(
            _conversationFromMap(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    LatestUnreadMessage? latestUnread;
    final rawLatest = map['latest_unread'];
    if (rawLatest is Map) {
      final latest = Map<String, dynamic>.from(rawLatest);
      final id = (latest['id'] ?? '').toString();
      if (id.isNotEmpty) {
        latestUnread = LatestUnreadMessage(
          id: id,
          conversationId: (latest['conversation_id'] ?? '').toString(),
          senderId: (latest['sender_id'] ?? '').toString(),
          otherUserId: (latest['other_user_id'] ?? '').toString(),
          senderName: _displayNameText(latest['sender_name']),
          senderAvatarUrl:
              (latest['sender_avatar_url'] ?? '').toString().trim(),
          body: (latest['body'] ?? '').toString(),
          createdAt: _parseDate(latest['created_at']) ?? DateTime.now(),
          unreadCount: _asInt(latest['unread_count'], fallback: 1),
        );
      }
    }

    return ChatSummary(
      totalUnread: _asInt(map['total_unread']),
      conversations: conversations,
      latestUnread: latestUnread,
    );
  }

  ConversationSummary _conversationFromMap(Map<String, dynamic> map) {
    return ConversationSummary(
      id: (map['id'] ?? '').toString(),
      otherUserId: (map['other_user_id'] ?? '').toString(),
      otherUserName: _displayNameText(map['other_user_name']),
      otherUserAvatarUrl:
          (map['other_user_avatar_url'] ?? '').toString().trim(),
      lastMessageId: map['last_message_id']?.toString(),
      lastMessageBody: (map['last_message_body'] ?? '').toString(),
      lastMessageAt: _parseDate(map['last_message_at']),
      lastSenderIsMe: map['last_sender_is_me'] == true,
      unrepliedStreak: _asInt(map['unreplied_streak']),
      unreadCount: _asInt(map['unread_count']),
      lastMessageRead: map['last_message_read'] == true,
      lastMessageReadAt: _parseDate(map['last_message_read_at']),
    );
  }

  /// Marks every incoming unread message in a conversation as read and
  /// returns how many rows were updated. Only a participant can call it.
  Future<int> markConversationRead(String conversationId) async {
    final res = await _client.rpc(
      'mark_conversation_read',
      params: {'p_conversation_id': conversationId},
    );
    if (res is Map) {
      final map = Map<String, dynamic>.from(res);
      if (map['ok'] == true) return _asInt(map['updated']);
    }
    return 0;
  }

  Future<List<ChatMessage>> loadMessages(String conversationId) async {
    List<Map<String, dynamic>> rows;
    try {
      final raw = await _client
          .from('messages')
          .select(
            'id, sender_id, body, message_type, media_url, '
            'media_duration_ms, created_at, read_at',
          )
          .eq('conversation_id', conversationId)
          .order('created_at', ascending: true)
          .limit(200);
      rows = [for (final row in raw) Map<String, dynamic>.from(row)];
    } catch (_) {
      // Older deployments without migration 014 fall back to text columns.
      final raw = await _client
          .from('messages')
          .select('id, sender_id, body, created_at, read_at')
          .eq('conversation_id', conversationId)
          .order('created_at', ascending: true)
          .limit(200);
      rows = [for (final row in raw) Map<String, dynamic>.from(row)];
    }

    return [
      for (final row in rows)
        ChatMessage(
          id: row['id'] as String,
          senderId: row['sender_id'] as String,
          body: (row['body'] as String?) ?? '',
          createdAt: _parseDate(row['created_at']) ?? DateTime.now(),
          messageType: (row['message_type'] as String?) ?? 'text',
          mediaUrl: (row['media_url'] as String?)?.trim(),
          mediaDurationMs: _asIntOrNull(row['media_duration_ms']),
          readAt: _parseDate(row['read_at']),
        ),
    ];
  }

  /// Uploads a chat image or voice file into the public `chat-media` bucket
  /// under the signed-in user's folder and returns its public URL.
  Future<String> uploadChatMedia({
    required Uint8List bytes,
    required String extension,
    required bool isVoice,
  }) async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');
    final ext = extension.toLowerCase().replaceAll('.', '');
    final safeExt = ext.isEmpty ? (isVoice ? 'm4a' : 'jpg') : ext;
    final kind = isVoice ? 'voice' : 'photo';
    final path =
        '${me.id}/${DateTime.now().millisecondsSinceEpoch}_$kind.$safeExt';
    final contentType = _mediaContentType(safeExt, isVoice: isVoice);
    await _client.storage.from('chat-media').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: false,
            cacheControl: '3600',
            contentType: contentType,
          ),
        );
    return _client.storage.from('chat-media').getPublicUrl(path);
  }

  Future<SendMessageResult> sendMediaMessage({
    required String recipientId,
    required String body,
    required String messageType,
    required String mediaUrl,
    int? mediaDurationMs,
  }) async {
    final res = await _client.rpc(
      'send_media_message_guarded',
      params: {
        'p_recipient_id': recipientId,
        'p_body': body,
        'p_reply_gate_limit': replyGateLimit,
        'p_message_type': messageType,
        'p_media_url': mediaUrl,
        'p_media_duration_ms': mediaDurationMs,
      },
    );

    final map = Map<String, dynamic>.from(res as Map);
    return SendMessageResult(
      ok: map['ok'] == true,
      error: map['error'] as String?,
      conversationId: map['conversation_id'] as String?,
      unrepliedStreak: (map['unreplied_streak'] as num?)?.toInt() ?? 0,
      unlimited: map['unlimited_chat'] == true,
    );
  }

  Future<ConversationState?> loadConversationState(
    String conversationId,
  ) async {
    final row = await _client
        .from('conversations')
        .select('last_sender_id, unreplied_streak')
        .eq('id', conversationId)
        .maybeSingle();
    if (row == null) return null;
    return ConversationState(
      lastSenderId: row['last_sender_id'] as String?,
      unrepliedStreak: (row['unreplied_streak'] as num?)?.toInt() ?? 0,
    );
  }

  /// Existing conversation id with [otherUserId], or null when none yet.
  Future<String?> findConversationId(String otherUserId) async {
    final me = _client.auth.currentUser;
    if (me == null) return null;
    final (userA, userB) = _orderedPair(me.id, otherUserId);
    final row = await _client
        .from('conversations')
        .select('id')
        .eq('user_a', userA)
        .eq('user_b', userB)
        .maybeSingle();
    return row?['id'] as String?;
  }

  Future<SendMessageResult> sendMessage({
    required String recipientId,
    required String body,
  }) async {
    final res = await _client.rpc(
      'send_message_guarded',
      params: {
        'p_recipient_id': recipientId,
        'p_body': body,
        'p_reply_gate_limit': replyGateLimit,
      },
    );

    final map = Map<String, dynamic>.from(res as Map);
    return SendMessageResult(
      ok: map['ok'] == true,
      error: map['error'] as String?,
      conversationId: map['conversation_id'] as String?,
      unrepliedStreak: (map['unreplied_streak'] as num?)?.toInt() ?? 0,
      unlimited: map['unlimited_chat'] == true,
    );
  }

  /// Fallback for deployments that have not applied migration 013 yet.
  Future<ChatSummary> _loadLegacySummary() async {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');

    final allConvRows = await _client
        .from('conversations')
        .select(
          'id, user_a, user_b, last_sender_id, unreplied_streak, updated_at',
        )
        .or('user_a.eq.${me.id},user_b.eq.${me.id}')
        .order('updated_at', ascending: false)
        .limit(50);

    if (allConvRows.isEmpty) {
      return const ChatSummary(totalUnread: 0, conversations: []);
    }

    final blockRows = await _client
        .from('user_blocks')
        .select('blocked_id')
        .eq('blocker_id', me.id);
    final blockedIds = {
      for (final row in blockRows) row['blocked_id'] as String,
    };

    final convRows = [
      for (final row in allConvRows)
        if (!blockedIds.contains(
          row['user_a'] == me.id
              ? row['user_b'] as String
              : row['user_a'] as String,
        ))
          row,
    ];
    if (convRows.isEmpty) {
      return const ChatSummary(totalUnread: 0, conversations: []);
    }

    final otherIds = <String>{
      for (final row in convRows)
        row['user_a'] == me.id
            ? row['user_b'] as String
            : row['user_a'] as String,
    };

    final userRows = await _client
        .from('users')
        .select('id, full_name, avatar_url')
        .inFilter('id', otherIds.toList());
    final usersById = {
      for (final user in userRows) user['id'] as String: user,
    };

    final lastMessages = await Future.wait([
      for (final row in convRows) _lastMessage(row['id'] as String),
    ]);

    final readStore = ChatReadStore();
    final summaries = <ConversationSummary>[];
    LatestUnreadMessage? latestUnread;
    var totalUnread = 0;

    for (var i = 0; i < convRows.length; i++) {
      final row = convRows[i];
      final last = lastMessages[i];
      final otherId = row['user_a'] == me.id
          ? row['user_b'] as String
          : row['user_a'] as String;
      final other = usersById[otherId];
      final readAt = await readStore.lastRead(row['id'] as String);
      final lastSenderIsMe = row['last_sender_id'] == me.id;
      final unread = last != null &&
          last.senderId != me.id &&
          (readAt == null || last.createdAt.isAfter(readAt));
      if (unread) totalUnread += 1;

      final otherName = _displayName(other);
      final avatarUrl = (other?['avatar_url'] as String?) ?? '';
      if (unread &&
          (latestUnread == null ||
              last.createdAt.isAfter(latestUnread.createdAt))) {
        latestUnread = LatestUnreadMessage(
          id: last.id,
          conversationId: row['id'] as String,
          senderId: last.senderId,
          otherUserId: otherId,
          senderName: otherName,
          senderAvatarUrl: avatarUrl,
          body: last.body,
          createdAt: last.createdAt,
          unreadCount: 1,
        );
      }

      summaries.add(
        ConversationSummary(
          id: row['id'] as String,
          otherUserId: otherId,
          otherUserName: otherName,
          otherUserAvatarUrl: avatarUrl,
          lastMessageId: last?.id,
          lastMessageBody: last?.body ?? '',
          lastMessageAt: last?.createdAt ??
              DateTime.tryParse((row['updated_at'] as String?) ?? ''),
          lastSenderIsMe: lastSenderIsMe,
          unrepliedStreak: (row['unreplied_streak'] as num?)?.toInt() ?? 0,
          unreadCount: unread ? 1 : 0,
          lastMessageRead: last?.readAt != null,
          lastMessageReadAt: last?.readAt,
        ),
      );
    }

    return ChatSummary(
      totalUnread: totalUnread,
      conversations: summaries,
      latestUnread: latestUnread,
    );
  }

  Future<ChatMessage?> _lastMessage(String conversationId) async {
    Map<String, dynamic>? row;
    try {
      final raw = await _client
          .from('messages')
          .select('id, sender_id, body, message_type, created_at')
          .eq('conversation_id', conversationId)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      row = raw == null ? null : Map<String, dynamic>.from(raw);
    } catch (_) {
      final raw = await _client
          .from('messages')
          .select('id, sender_id, body, created_at')
          .eq('conversation_id', conversationId)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      row = raw == null ? null : Map<String, dynamic>.from(raw);
    }
    if (row == null) return null;
    final type = (row['message_type'] as String?) ?? 'text';
    final body = (row['body'] as String?) ?? '';
    return ChatMessage(
      id: row['id'] as String,
      senderId: row['sender_id'] as String,
      body: body,
      messageType: type,
      createdAt: _parseDate(row['created_at']) ?? DateTime.now(),
    );
  }

  static String _mediaContentType(String ext, {required bool isVoice}) {
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'm4a':
        return 'audio/mp4';
      case 'aac':
        return 'audio/aac';
      case 'mp3':
        return 'audio/mpeg';
      case '3gp':
        return 'audio/3gpp';
      case 'ogg':
        return 'audio/ogg';
      case 'wav':
        return 'audio/wav';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      default:
        return isVoice ? 'audio/mp4' : 'image/jpeg';
    }
  }

  static int? _asIntOrNull(Object? value) {
    if (value == null) return null;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  /// Matches `users_ordered` (user_a < user_b) uuid ordering from schema.sql.
  static (String, String) _orderedPair(String me, String other) =>
      me.compareTo(other) <= 0 ? (me, other) : (other, me);

  static String _displayName(Map<String, dynamic>? user) {
    return _displayNameText(user?['full_name']);
  }

  static String _displayNameText(Object? value) {
    final name = (value ?? '').toString().trim();
    return name.isEmpty ? 'LoveHub member' : name;
  }

  static int _asInt(Object? value, {int fallback = 0}) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }

  static DateTime? _parseDate(Object? value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    final text = value.toString().trim();
    if (text.isEmpty) return null;
    return DateTime.tryParse(text);
  }
}
