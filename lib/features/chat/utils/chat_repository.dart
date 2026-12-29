import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/storage/storage_utils.dart';
import 'chat_read_store.dart';

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.body,
    required this.createdAt,
    this.messageType = 'text',
    this.mediaUrl,
    this.displayMediaUrl,
    this.mediaDurationMs,
    this.readAt,
  });

  final String id;
  final String senderId;
  final String body;
  final DateTime createdAt;
  final String messageType;

  /// Canonical storage URL stored in `public.messages.media_url`.
  final String? mediaUrl;

  /// Short-lived signed URL resolved for display/playback of private
  /// `chat-media` objects. Never persisted back to the database.
  final String? displayMediaUrl;
  final int? mediaDurationMs;

  /// When the other participant read this message (server timestamp).
  /// Null means it is still unread / not yet seen.
  final DateTime? readAt;

  bool get isImage => messageType == 'image';
  bool get isVoice => messageType == 'voice';
  bool get hasMedia =>
      (isImage || isVoice) && (mediaUrl ?? '').trim().isNotEmpty;

  /// URL the UI should load. Falls back to the stored URL when no signed URL
  /// has been resolved yet (public legacy objects) or for non-media messages.
  String get effectiveMediaUrl {
    final signed = (displayMediaUrl ?? '').trim();
    if (signed.isNotEmpty) return signed;
    return (mediaUrl ?? '').trim();
  }

  ChatMessage copyWith({DateTime? readAt, String? displayMediaUrl}) {
    return ChatMessage(
      id: id,
      senderId: senderId,
      body: body,
      createdAt: createdAt,
      messageType: messageType,
      mediaUrl: mediaUrl,
      displayMediaUrl: displayMediaUrl ?? this.displayMediaUrl,
      mediaDurationMs: mediaDurationMs,
      readAt: readAt ?? this.readAt,
    );
  }

  factory ChatMessage.fromRow(Map<String, dynamic> row) {
    return ChatMessage(
      id: row['id'] as String,
      senderId: row['sender_id'] as String,
      body: (row['body'] as String?) ?? '',
      createdAt: ChatRepository._parseDate(row['created_at']) ?? DateTime.now(),
      messageType: (row['message_type'] as String?) ?? 'text',
      mediaUrl: (row['media_url'] as String?)?.trim(),
      mediaDurationMs: ChatRepository._asIntOrNull(row['media_duration_ms']),
      readAt: ChatRepository._parseDate(row['read_at']),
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

/// One page of messages in ascending chronological order (oldest first) with
/// a cursor for loading an older page.
class ChatMessagePage {
  const ChatMessagePage({
    required this.messages,
    required this.hasMore,
    this.nextBeforeCreatedAt,
    this.nextBeforeId,
  });

  final List<ChatMessage> messages;
  final bool hasMore;
  final DateTime? nextBeforeCreatedAt;
  final String? nextBeforeId;
}

class ConversationSummary {
  const ConversationSummary({
    required this.id,
    required this.otherUserId,
    required this.otherUserName,
    required this.otherUserAvatarUrl,
    this.otherUserHandle = '',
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
  final String otherUserHandle;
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

  static const String mediaBucket = 'chat-media';
  static const int replyGateLimit = 5;
  static const int defaultMessagePageSize = 100;
  static const int olderMessagePageSize = 50;
  static const int signedMediaExpiresInSeconds = 3600;

  static const String _messageColumns =
      'id, sender_id, body, message_type, media_url, '
      'media_duration_ms, created_at, read_at';
  static const String _legacyMessageColumns =
      'id, sender_id, body, created_at, read_at';

  Future<ChatSummary> loadChatSummary() async {
    try {
      final raw = await _client.rpc('get_my_chat_summary');
      if (raw is Map) {
        final map = Map<String, dynamic>.from(raw);
        if (map['ok'] != false) {
          return parseSummaryPayload(map);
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

  /// Parses the JSON returned by `public.get_my_chat_summary`. Kept static so
  /// it can be unit-tested without a Supabase client.
  static ChatSummary parseSummaryPayload(Map<String, dynamic> map) {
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

  static ConversationSummary _conversationFromMap(Map<String, dynamic> map) {
    return ConversationSummary(
      id: (map['id'] ?? '').toString(),
      otherUserId: (map['other_user_id'] ?? '').toString(),
      otherUserName: _displayNameText(map['other_user_name']),
      otherUserAvatarUrl:
          (map['other_user_avatar_url'] ?? '').toString().trim(),
      otherUserHandle:
          (map['other_user_handle'] ?? '').toString().trim().toLowerCase(),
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

  /// Detects missing media-column/schema errors only. Network timeouts and
  /// transport errors must surface instead of triggering the legacy query.
  static bool isMissingMessageColumnError(Object error) {
    if (error is! PostgrestException) return false;
    final code = (error.code ?? '').trim();
    if (code == 'PGRST204' || code == '42703') return true;
    final message = error.message.toLowerCase();
    return message.contains('schema cache') ||
        (message.contains('column') && message.contains('does not exist'));
  }

  /// Builds a page from rows fetched with `limit + 1` so [hasMore] reflects
  /// whether another older page exists, then trims the extra row.
  static ChatMessagePage buildMessagePage(
    List<Map<String, dynamic>> rawRows, {
    required int limit,
  }) {
    final safeLimit = limit < 1 ? 1 : limit;
    final hasMore = rawRows.length > safeLimit;
    final pageRows = rawRows.take(safeLimit).toList(growable: false);
    final oldestRow = pageRows.isEmpty ? null : pageRows.last;
    final messages = [
      for (final row in pageRows.reversed) ChatMessage.fromRow(row),
    ];
    return ChatMessagePage(
      messages: messages,
      hasMore: hasMore,
      nextBeforeCreatedAt: hasMore && oldestRow != null
          ? _parseDate(oldestRow['created_at'])
          : null,
      nextBeforeId:
          hasMore && oldestRow != null ? oldestRow['id'] as String? : null,
    );
  }

  /// Loads the newest [limit] messages (returned oldest-first for display)
  /// with a keyset cursor for loading older pages on scroll-up.
  Future<ChatMessagePage> loadMessagePage(
    String conversationId, {
    DateTime? beforeCreatedAt,
    String? beforeId,
    int limit = defaultMessagePageSize,
  }) async {
    final safeLimit = limit < 1 ? 1 : limit;
    final rawRows = await _fetchMessageRowsWithLegacyFallback(
      conversationId,
      beforeCreatedAt: beforeCreatedAt,
      beforeId: beforeId,
      limit: safeLimit + 1,
      ascending: false,
    );
    return buildMessagePage(rawRows, limit: safeLimit);
  }

  Future<List<ChatMessage>> loadMessages(String conversationId) async {
    final page = await loadMessagePage(conversationId);
    return page.messages;
  }

  /// Fetches messages newer than the given `(created_at, id)` cursor in
  /// ascending order. Used for scoped delta polling as a Realtime fallback.
  /// Keeps paging when a page hits [limit] so a backlog accumulated during a
  /// Realtime disconnect is fully backfilled.
  Future<List<ChatMessage>> loadMessagesAfter(
    String conversationId, {
    required DateTime afterCreatedAt,
    required String afterId,
    int limit = 50,
  }) async {
    final safeLimit = limit < 1 ? 1 : limit;
    final messages = <ChatMessage>[];
    final seenIds = <String>{};
    var cursorCreatedAt = afterCreatedAt;
    var cursorId = afterId;

    // Bounded safety guard against malformed cursor responses.
    for (var pageIndex = 0; pageIndex < 200; pageIndex++) {
      final rawRows = await _fetchMessageRowsWithLegacyFallback(
        conversationId,
        afterCreatedAt: cursorCreatedAt,
        afterId: cursorId,
        limit: safeLimit,
        ascending: true,
      );
      if (rawRows.isEmpty) break;

      for (final row in rawRows) {
        final message = ChatMessage.fromRow(row);
        if (seenIds.add(message.id)) messages.add(message);
      }
      if (rawRows.length < safeLimit) break;

      final lastRow = rawRows.last;
      final nextCreatedAt = _parseDate(lastRow['created_at']);
      final nextId = lastRow['id'] as String?;
      if (nextCreatedAt == null || nextId == null) break;
      final didAdvance = nextCreatedAt.isAfter(cursorCreatedAt) ||
          (nextCreatedAt.isAtSameMomentAs(cursorCreatedAt) &&
              nextId != cursorId);
      if (!didAdvance) break;
      cursorCreatedAt = nextCreatedAt;
      cursorId = nextId;
    }
    return messages;
  }

  Future<List<Map<String, dynamic>>> _fetchMessageRowsWithLegacyFallback(
    String conversationId, {
    required int limit,
    required bool ascending,
    DateTime? beforeCreatedAt,
    String? beforeId,
    DateTime? afterCreatedAt,
    String? afterId,
  }) async {
    try {
      return await _fetchMessageRows(
        conversationId,
        columns: _messageColumns,
        beforeCreatedAt: beforeCreatedAt,
        beforeId: beforeId,
        afterCreatedAt: afterCreatedAt,
        afterId: afterId,
        limit: limit,
        ascending: ascending,
      );
    } catch (error) {
      if (!isMissingMessageColumnError(error)) rethrow;
      // Older deployments without migration 014 fall back to text columns.
      return _fetchMessageRows(
        conversationId,
        columns: _legacyMessageColumns,
        beforeCreatedAt: beforeCreatedAt,
        beforeId: beforeId,
        afterCreatedAt: afterCreatedAt,
        afterId: afterId,
        limit: limit,
        ascending: ascending,
      );
    }
  }

  Future<List<Map<String, dynamic>>> _fetchMessageRows(
    String conversationId, {
    required String columns,
    required int limit,
    required bool ascending,
    DateTime? beforeCreatedAt,
    String? beforeId,
    DateTime? afterCreatedAt,
    String? afterId,
  }) async {
    var query = _client
        .from('messages')
        .select(columns)
        .eq('conversation_id', conversationId);

    if (beforeCreatedAt != null && beforeId != null) {
      final iso = beforeCreatedAt.toUtc().toIso8601String();
      query = query
          .or('created_at.lt.$iso,and(created_at.eq.$iso,id.lt.$beforeId)');
    } else if (afterCreatedAt != null && afterId != null) {
      final iso = afterCreatedAt.toUtc().toIso8601String();
      query = query.or(
        'created_at.gt.$iso,and(created_at.eq.$iso,id.gt.$afterId)',
      );
    }

    final raw = await query
        .order('created_at', ascending: ascending)
        .order('id', ascending: ascending)
        .limit(limit);
    return [for (final row in raw) Map<String, dynamic>.from(row)];
  }

  /// Resolves short-lived signed URLs for canonical private `chat-media`
  /// storage URLs, returning a map from canonical URL -> signed URL.
  Future<Map<String, String>> createSignedMediaUrls(
    Iterable<String> canonicalUrls, {
    int expiresIn = signedMediaExpiresInSeconds,
  }) async {
    final canonicalToPath = <String, String>{};
    for (final url in canonicalUrls) {
      final trimmed = url.trim();
      if (trimmed.isEmpty || canonicalToPath.containsKey(trimmed)) continue;
      final path = storageObjectPathFromUrl(trimmed, mediaBucket);
      if (path != null && isSafeStorageObjectPath(path)) {
        canonicalToPath[trimmed] = path;
      }
    }
    if (canonicalToPath.isEmpty) return const {};

    final uniquePaths = canonicalToPath.values.toSet().toList();
    final results = await _client.storage
        .from(mediaBucket)
        .createSignedUrlsResult(uniquePaths, expiresIn);
    final signedByPath = <String, String>{};
    for (final result in results) {
      if (result is SignedUrlSuccess) {
        signedByPath[result.path] = result.signedUrl;
      }
    }
    final resolved = <String, String>{};
    canonicalToPath.forEach((canonical, path) {
      final signed = signedByPath[path];
      if (signed != null && signed.isNotEmpty) resolved[canonical] = signed;
    });
    return resolved;
  }

  /// Uploads a chat image or voice file into the private `chat-media` bucket
  /// under the signed-in user's folder and returns its canonical storage URL.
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
    await _client.storage.from(mediaBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: false,
            cacheControl: '3600',
            contentType: contentType,
          ),
        );
    return _client.storage.from(mediaBucket).getPublicUrl(path);
  }

  /// Best-effort cleanup of an uploaded `chat-media` object that was never
  /// attached to an accepted message (confirmed rejection or cancelled flow).
  Future<void> deleteChatMediaUrl(String? mediaUrl) async {
    await removeStorageObjectByUrl(
      _client,
      mediaBucket,
      mediaUrl,
      ownerPrefix: _client.auth.currentUser?.id ?? '',
    );
  }

  Future<bool> isChatMediaUrlReferenced(String? mediaUrl) async {
    final url = (mediaUrl ?? '').trim();
    if (url.isEmpty) return false;
    final row = await _client
        .from('messages')
        .select('id')
        .eq('media_url', url)
        .limit(1)
        .maybeSingle();
    return row != null;
  }

  /// Safe cleanup after a media send throws. Confirmed server rejections can
  /// delete immediately; ambiguous failures verify the database first.
  Future<void> cleanupChatMediaAfterFailure(
    String? mediaUrl,
    Object error,
  ) async {
    final owner = _client.auth.currentUser?.id ?? '';
    if (owner.isEmpty) return;
    final path = storageObjectPathFromUrl(mediaUrl, mediaBucket);
    if (path == null || !path.startsWith('$owner/')) return;
    await cleanupUploadedMediaAfterFailure(
      error: error,
      isReferenced: () => isChatMediaUrlReferenced(mediaUrl),
      remove: () => removeStorageObject(_client, mediaBucket, path),
    );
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
        .select('blocker_id, blocked_id')
        .or('blocker_id.eq.${me.id},blocked_id.eq.${me.id}');
    final blockedIds = {
      for (final row in blockRows)
        row['blocker_id'] == me.id
            ? row['blocked_id'] as String
            : row['blocker_id'] as String,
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

    List<Map<String, dynamic>> userRows;
    try {
      final rows = await _client
          .from('users')
          .select('id, full_name, avatar_url, handle')
          .inFilter('id', otherIds.toList());
      userRows = [for (final row in rows) Map<String, dynamic>.from(row)];
    } catch (_) {
      final rows = await _client
          .from('users')
          .select('id, full_name, avatar_url')
          .inFilter('id', otherIds.toList());
      userRows = [for (final row in rows) Map<String, dynamic>.from(row)];
    }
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
      final otherHandle =
          (other?['handle'] as String?)?.trim().toLowerCase() ?? '';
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
          otherUserHandle: otherHandle,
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
          .select('id, sender_id, body, message_type, created_at, read_at')
          .eq('conversation_id', conversationId)
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .limit(1)
          .maybeSingle();
      row = raw == null ? null : Map<String, dynamic>.from(raw);
    } catch (_) {
      final raw = await _client
          .from('messages')
          .select('id, sender_id, body, created_at, read_at')
          .eq('conversation_id', conversationId)
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .limit(1)
          .maybeSingle();
      row = raw == null ? null : Map<String, dynamic>.from(raw);
    }
    if (row == null) return null;
    return ChatMessage.fromRow(row);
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
