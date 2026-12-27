import 'package:flutter_test/flutter_test.dart';
import 'package:lovehub/features/chat/utils/chat_repository.dart';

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
}
