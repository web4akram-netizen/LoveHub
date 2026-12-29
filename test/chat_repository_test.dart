import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lovehub/features/chat/utils/chat_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('ChatRepository.parseSummaryPayload', () {
    test('parses conversations, unread counters and latest unread preview', () {
      final summary = ChatRepository.parseSummaryPayload({
        'ok': true,
        'total_unread': 4,
        'conversations': [
          {
            'id': 'conv-1',
            'other_user_id': 'user-2',
            'other_user_name': '  ',
            'other_user_avatar_url': ' https://cdn.example/avatar.png ',
            'last_message_id': 'msg-9',
            'last_message_body': 'See you soon',
            'last_message_at': '2026-12-27T10:15:00Z',
            'last_sender_is_me': false,
            'last_message_read': false,
            'last_message_read_at': null,
            'unreplied_streak': 2,
            'unread_count': 3,
          },
          {
            'id': 'conv-2',
            'other_user_id': 'user-3',
            'other_user_name': 'Alex',
            'other_user_handle': 'alex.01',
            'last_message_body': 'Hi',
            'last_message_at': '2026-12-27T09:00:00Z',
            'last_sender_is_me': true,
            'unreplied_streak': 5,
            'unread_count': 0,
            'last_message_read': true,
            'last_message_read_at': '2026-12-27T09:05:00Z',
          },
          'ignored-non-map-entry',
        ],
        'latest_unread': {
          'id': 'msg-10',
          'conversation_id': 'conv-1',
          'sender_id': 'user-2',
          'other_user_id': 'user-2',
          'sender_name': '',
          'sender_avatar_url': '',
          'body': 'Ping',
          'created_at': '2026-12-27T10:20:00Z',
          'unread_count': '4',
        },
      });

      expect(summary.totalUnread, 4);
      expect(summary.conversations, hasLength(2));

      final first = summary.conversations.first;
      expect(first.id, 'conv-1');
      expect(first.otherUserName, 'LoveHub member');
      expect(first.otherUserAvatarUrl, 'https://cdn.example/avatar.png');
      expect(first.lastMessageBody, 'See you soon');
      expect(first.lastSenderIsMe, isFalse);
      expect(first.unrepliedStreak, 2);
      expect(first.unreadCount, 3);
      expect(first.unread, isTrue);
      expect(first.waitingForReply, isFalse);

      final second = summary.conversations[1];
      expect(second.otherUserName, 'Alex');
      expect(second.otherUserHandle, 'alex.01');
      expect(second.lastSenderIsMe, isTrue);
      expect(second.waitingForReply, isTrue);
      expect(second.lastMessageRead, isTrue);
      expect(second.unread, isFalse);
      expect(summary.unreadConversations.map((c) => c.id), ['conv-1']);

      final latest = summary.latestUnread;
      expect(latest, isNotNull);
      expect(latest!.id, 'msg-10');
      expect(latest.senderName, 'LoveHub member');
      expect(latest.unreadCount, 4);
      expect(latest.createdAt.toUtc(), DateTime.utc(2026, 12, 27, 10, 20));
    });

    test('tolerates empty/malformed payloads', () {
      final summary = ChatRepository.parseSummaryPayload({
        'total_unread': 'not-a-number',
        'conversations': 'not-a-list',
        'latest_unread': {'id': ''},
      });
      expect(summary.totalUnread, 0);
      expect(summary.conversations, isEmpty);
      expect(summary.latestUnread, isNull);
    });
  });

  group('ChatMessage parsing and media URLs', () {
    test('fromRow defaults legacy text rows safely', () {
      final message = ChatMessage.fromRow({
        'id': 'm1',
        'sender_id': 'u1',
        'body': 'hello',
        'created_at': '2026-12-27T10:00:00Z',
      });
      expect(message.messageType, 'text');
      expect(message.body, 'hello');
      expect(message.mediaUrl, isNull);
      expect(message.hasMedia, isFalse);
      expect(message.effectiveMediaUrl, '');
      expect(message.createdAt.toUtc(), DateTime.utc(2026, 12, 27, 10));
    });

    test('effectiveMediaUrl prefers signed URL and falls back to stored URL',
        () {
      final base = ChatMessage(
        id: 'm2',
        senderId: 'u1',
        body: '',
        createdAt: DateTime.utc(2026, 12, 27),
        messageType: 'image',
        mediaUrl:
            'https://proj.supabase.co/storage/v1/object/public/chat-media/u1/a.jpg',
      );
      expect(base.hasMedia, isTrue);
      expect(base.effectiveMediaUrl, base.mediaUrl);

      final signed = base.copyWith(
        displayMediaUrl:
            'https://proj.supabase.co/storage/v1/object/sign/chat-media/u1/a.jpg?token=abc',
      );
      expect(signed.effectiveMediaUrl, contains('/object/sign/chat-media/'));
    });

    test('previewFor renders placeholders for empty media captions', () {
      expect(ChatMessage.previewFor('  ', 'image'), '[Photo]');
      expect(ChatMessage.previewFor('[Photo]', 'image'), '[Photo]');
      expect(ChatMessage.previewFor('', 'voice'), '[Voice message]');
      expect(ChatMessage.previewFor('  hello  ', 'text'), 'hello');
    });
  });

  group('ChatRepository pagination and fallback', () {
    Map<String, dynamic> row(int index) => {
          'id': 'm$index',
          'sender_id': 'u1',
          'body': 'message $index',
          'message_type': 'text',
          'media_url': null,
          'media_duration_ms': null,
          'created_at':
              DateTime.utc(2026, 12, 27, 10, 0, index).toIso8601String(),
          'read_at': null,
        };

    test('buildMessagePage uses limit + 1 rows to detect hasMore and trims',
        () {
      final limit = 3;
      final rows = [for (var i = 5; i >= 0; i--) row(i)];
      final page = ChatRepository.buildMessagePage(rows, limit: limit);

      expect(page.messages, hasLength(limit));
      expect(page.hasMore, isTrue);
      // Returned oldest-first, cursor points at the oldest returned row.
      expect(page.messages.first.id, 'm3');
      expect(page.messages.last.id, 'm5');
      expect(page.nextBeforeId, 'm3');
      expect(
        page.nextBeforeCreatedAt?.toUtc(),
        DateTime.utc(2026, 12, 27, 10, 0, 3),
      );
    });

    test('buildMessagePage reports no more when only limit rows exist', () {
      final limit = 3;
      final rows = [for (var i = 2; i >= 0; i--) row(i)];
      final page = ChatRepository.buildMessagePage(rows, limit: limit);

      expect(page.messages, hasLength(limit));
      expect(page.hasMore, isFalse);
      expect(page.nextBeforeId, isNull);
      expect(page.nextBeforeCreatedAt, isNull);
    });

    test('legacy fallback only recognizes missing-column/schema errors', () {
      expect(
        ChatRepository.isMissingMessageColumnError(
          PostgrestException(message: 'column does not exist', code: '42703'),
        ),
        isTrue,
      );
      expect(
        ChatRepository.isMissingMessageColumnError(
          PostgrestException(message: 'schema cache', code: 'PGRST204'),
        ),
        isTrue,
      );
      expect(
        ChatRepository.isMissingMessageColumnError(
          TimeoutException('network timeout'),
        ),
        isFalse,
      );
      expect(
        ChatRepository.isMissingMessageColumnError(
          PostgrestException(message: 'Bad Gateway', code: '502'),
        ),
        isFalse,
      );
    });

    SupabaseClient clientWith(MockClient mock) => SupabaseClient(
          'https://proj.supabase.co',
          'anon-key',
          httpClient: mock,
          postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
        );

    test('loadMessagesAfter backfills every full page during a backlog',
        () async {
      var calls = 0;
      final orFilters = <String>[];
      final mock = MockClient((request) async {
        calls++;
        orFilters.add(request.url.queryParameters['or'] ?? '');
        final rows = switch (calls) {
          1 => [row(1), row(2)],
          2 => [row(3), row(4)],
          _ => [row(5)],
        };
        return http.Response(
          jsonEncode(rows),
          200,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final repo = ChatRepository(client: clientWith(mock));

      final messages = await repo.loadMessagesAfter(
        'conv-1',
        afterCreatedAt: DateTime.utc(2026, 12, 27, 9),
        afterId: 'm0',
        limit: 2,
      );

      expect(calls, 3);
      expect(messages.map((m) => m.id), ['m1', 'm2', 'm3', 'm4', 'm5']);
      expect(orFilters[1], contains('m2'));
      expect(orFilters[2], contains('m4'));
    });

    test('loadMessagesAfter falls back to legacy columns on schema errors',
        () async {
      var calls = 0;
      final mock = MockClient((request) async {
        calls++;
        final columns = request.url.queryParameters['select'] ?? '';
        if (columns.contains('message_type')) {
          return http.Response(
            jsonEncode({
              'code': 'PGRST204',
              'message':
                  "Could not find the 'message_type' column of 'messages' in the schema cache",
            }),
            400,
            request: request,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(
          jsonEncode([
            {
              'id': 'legacy-1',
              'sender_id': 'u1',
              'body': 'old message',
              'created_at': '2026-12-27T10:00:00Z',
              'read_at': null,
            },
          ]),
          200,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final repo = ChatRepository(client: clientWith(mock));

      final messages = await repo.loadMessagesAfter(
        'conv-1',
        afterCreatedAt: DateTime.utc(2026, 12, 27, 9),
        afterId: 'm0',
      );

      expect(calls, 2);
      expect(messages.single.id, 'legacy-1');
      expect(messages.single.messageType, 'text');
    });

    test('loadMessagesAfter surfaces network timeouts without legacy retry',
        () async {
      var calls = 0;
      final mock = MockClient((request) async {
        calls++;
        throw TimeoutException('network timeout');
      });
      final repo = ChatRepository(client: clientWith(mock));

      await expectLater(
        repo.loadMessagesAfter(
          'conv-1',
          afterCreatedAt: DateTime.utc(2026, 12, 27, 9),
          afterId: 'm0',
        ),
        throwsA(isA<TimeoutException>()),
      );
      expect(calls, 1);
    });
  });
}
