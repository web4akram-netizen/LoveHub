import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_read_store.dart';

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String senderId;
  final String body;
  final DateTime createdAt;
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
    required this.unread,
  });

  final String id;
  final String otherUserId;
  final String otherUserName;
  final String otherUserAvatarUrl;
  final String lastMessageBody;
  final DateTime? lastMessageAt;
  final bool lastSenderIsMe;
  final int unrepliedStreak;
  final bool unread;

  bool get waitingForReply => lastSenderIsMe && unrepliedStreak > 0;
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
/// reply-gate; daily DMs are unlimited).
class ChatRepository {
  ChatRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const int replyGateLimit = 5;

  Future<List<ConversationSummary>> loadInbox() async {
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

    if (allConvRows.isEmpty) return const [];

    // Mutual invisibility: hide conversations with users I have blocked.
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
    if (convRows.isEmpty) return const [];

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

    for (var i = 0; i < convRows.length; i++) {
      final row = convRows[i];
      final last = lastMessages[i];
      final otherId = row['user_a'] == me.id
          ? row['user_b'] as String
          : row['user_a'] as String;
      final other = usersById[otherId];
      final readAt = await readStore.lastRead(row['id'] as String);
      final lastSenderIsMe = row['last_sender_id'] == me.id;

      summaries.add(
        ConversationSummary(
          id: row['id'] as String,
          otherUserId: otherId,
          otherUserName: _displayName(other),
          otherUserAvatarUrl: (other?['avatar_url'] as String?) ?? '',
          lastMessageBody: last?.body ?? '',
          lastMessageAt: last?.createdAt ??
              DateTime.tryParse((row['updated_at'] as String?) ?? ''),
          lastSenderIsMe: lastSenderIsMe,
          unrepliedStreak: (row['unreplied_streak'] as num?)?.toInt() ?? 0,
          unread: last != null &&
              last.senderId != me.id &&
              (readAt == null || last.createdAt.isAfter(readAt)),
        ),
      );
    }

    return summaries;
  }

  Future<List<ChatMessage>> loadMessages(String conversationId) async {
    final rows = await _client
        .from('messages')
        .select('id, sender_id, body, created_at')
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: true)
        .limit(200);

    return [
      for (final row in rows)
        ChatMessage(
          id: row['id'] as String,
          senderId: row['sender_id'] as String,
          body: (row['body'] as String?) ?? '',
          createdAt:
              DateTime.tryParse(row['created_at'] as String) ?? DateTime.now(),
        ),
    ];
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

  Future<ChatMessage?> _lastMessage(String conversationId) async {
    final row = await _client
        .from('messages')
        .select('id, sender_id, body, created_at')
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (row == null) return null;
    return ChatMessage(
      id: row['id'] as String,
      senderId: row['sender_id'] as String,
      body: (row['body'] as String?) ?? '',
      createdAt:
          DateTime.tryParse(row['created_at'] as String) ?? DateTime.now(),
    );
  }

  /// Matches `users_ordered` (user_a < user_b) uuid ordering from schema.sql.
  static (String, String) _orderedPair(String me, String other) =>
      me.compareTo(other) <= 0 ? (me, other) : (other, me);

  static String _displayName(Map<String, dynamic>? user) {
    final name = (user?['full_name'] as String?)?.trim() ?? '';
    return name.isEmpty ? 'LoveHub member' : name;
  }
}
