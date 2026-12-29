import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lovehub/features/notifications/utils/notification_alert_logic.dart';
import 'package:lovehub/features/notifications/utils/notification_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

AppNotification notification(
  int index, {
  bool isRead = false,
  DateTime? createdAt,
}) {
  return AppNotification(
    id: 'n$index',
    userId: 'u1',
    actorId: 'a1',
    type: 'like',
    entityId: 'e$index',
    title: 'Title $index',
    body: 'Body $index',
    isRead: isRead,
    createdAt: createdAt ?? DateTime.utc(2026, 12, 28, 10, 0, index),
  );
}

SupabaseClient clientWith(MockClient mock) => SupabaseClient(
      'https://proj.supabase.co',
      'anon-key',
      httpClient: mock,
      postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
    );

void main() {
  group('notification alert helpers', () {
    test('selectFreshNotifications filters and orders deterministically', () {
      final watermark = DateTime.utc(2026, 12, 28, 10, 0, 10);
      final items = [
        notification(12, createdAt: DateTime.utc(2026, 12, 28, 10, 0, 12)),
        notification(10, createdAt: DateTime.utc(2026, 12, 28, 10, 0, 10)),
        notification(11, createdAt: DateTime.utc(2026, 12, 28, 10, 0, 11)),
        notification(11, createdAt: DateTime.utc(2026, 12, 28, 10, 0, 11)),
        notification(13, isRead: true),
        notification(9, createdAt: DateTime.utc(2026, 12, 28, 10, 0, 9)),
      ];

      final fresh = selectFreshNotifications(
        items: items,
        seenIds: {'n12'},
        watermark: watermark,
      );

      expect(fresh.map((item) => item.id), ['n11']);
    });

    test('nextNotificationWatermark never moves backwards', () {
      final watermark = DateTime.utc(2026, 12, 28, 10, 0, 10);
      final next = nextNotificationWatermark(
        watermark: watermark,
        processedItems: [
          notification(1, createdAt: DateTime.utc(2026, 12, 28, 10, 0, 9)),
          notification(2, createdAt: DateTime.utc(2026, 12, 28, 10, 0, 15)),
        ],
      );
      expect(next, DateTime.utc(2026, 12, 28, 10, 0, 15));
      expect(
        nextNotificationWatermark(
          watermark: watermark,
          processedItems: const [],
        ),
        watermark,
      );
    });

    test('delivers a burst larger than 20 and advances watermark last',
        () async {
      final watermark = DateTime.utc(2026, 12, 28, 10, 0, 0);
      final items = [
        for (var i = 1; i <= 25; i++) notification(i),
      ];
      final events = <String>[];
      final stored = <String>[];
      DateTime? savedWatermark;

      final result = await deliverNotificationBatch(
        fresh: selectFreshNotifications(
          items: items,
          seenIds: const <String>{},
          watermark: watermark,
        ),
        watermark: watermark,
        storedIds: stored,
        showAlert: (item) async {
          events.add('alert:${item.id}');
          return true;
        },
        persistSeenIds: (ids) async {
          events.add('ids:${ids.length}');
          stored
            ..clear()
            ..addAll(ids);
          return true;
        },
        persistWatermark: (next) async {
          events.add('watermark');
          savedWatermark = next;
          return true;
        },
      );

      expect(result.completed, isTrue);
      expect(result.deliveredItems.map((item) => item.id),
          [for (var i = 1; i <= 25; i++) 'n$i']);
      expect(stored, hasLength(25));
      expect(stored.first, 'n25');
      expect(savedWatermark, DateTime.utc(2026, 12, 28, 10, 0, 25));
      expect(events.last, 'watermark');
      expect(events.where((event) => event == 'watermark'), hasLength(1));
      expect(events[0], 'alert:n1');
      expect(events[1], 'ids:1');
    });

    test('partial alert failure keeps watermark and retries remaining',
        () async {
      final watermark = DateTime.utc(2026, 12, 28, 10, 0, 0);
      final items = [
        for (var i = 1; i <= 25; i++) notification(i),
      ];
      final stored = <String>[];
      final alerted = <String>[];
      var savedWatermark = watermark;
      var failOnce = true;

      Future<NotificationAlertBatchResult> run() {
        final fresh = selectFreshNotifications(
          items: items,
          seenIds: stored.toSet(),
          watermark: savedWatermark,
        );
        return deliverNotificationBatch(
          fresh: fresh,
          watermark: savedWatermark,
          storedIds: stored,
          showAlert: (item) async {
            if (item.id == 'n11' && failOnce) {
              failOnce = false;
              return false;
            }
            alerted.add(item.id);
            return true;
          },
          persistSeenIds: (ids) async {
            stored
              ..clear()
              ..addAll(ids);
            return true;
          },
          persistWatermark: (next) async {
            savedWatermark = next;
            return true;
          },
        );
      }

      final first = await run();
      expect(first.completed, isFalse);
      expect(first.failedItemId, 'n11');
      expect(stored, hasLength(10));
      expect(savedWatermark, watermark);

      final retry = await run();
      expect(retry.completed, isTrue);
      expect(stored, hasLength(25));
      expect(savedWatermark, DateTime.utc(2026, 12, 28, 10, 0, 25));
      expect(alerted, [for (var i = 1; i <= 25; i++) 'n$i']);
    });

    test('crash before seen-ID persist retries without losing alerts',
        () async {
      final watermark = DateTime.utc(2026, 12, 28, 10, 0, 0);
      final items = [notification(1), notification(2), notification(3)];
      final stored = <String>[];
      final alerted = <String>[];
      var savedWatermark = watermark;
      var crashOnce = true;

      Future<NotificationAlertBatchResult> run() {
        final fresh = selectFreshNotifications(
          items: items,
          seenIds: stored.toSet(),
          watermark: savedWatermark,
        );
        return deliverNotificationBatch(
          fresh: fresh,
          watermark: savedWatermark,
          storedIds: stored,
          showAlert: (item) async {
            alerted.add(item.id);
            return true;
          },
          persistSeenIds: (ids) async {
            if (ids.contains('n1') && crashOnce) {
              crashOnce = false;
              throw StateError('process killed before persist');
            }
            stored
              ..clear()
              ..addAll(ids);
            return true;
          },
          persistWatermark: (next) async {
            savedWatermark = next;
            return true;
          },
        );
      }

      final first = await run();
      expect(first.completed, isFalse);
      expect(stored, isEmpty);
      expect(savedWatermark, watermark);

      final second = await run();
      expect(second.completed, isTrue);
      expect(stored, ['n3', 'n2', 'n1']);
      expect(savedWatermark, DateTime.utc(2026, 12, 28, 10, 0, 3));
      // n1 was shown before the crash and is shown again rather than lost.
      expect(alerted, ['n1', 'n1', 'n2', 'n3']);
    });

    test('failed seen-ID write stops batch and watermark until retry',
        () async {
      final watermark = DateTime.utc(2026, 12, 28, 10, 0, 0);
      final items = [notification(1), notification(2), notification(3)];
      final stored = <String>[];
      var savedWatermark = watermark;
      var failPersistOnce = true;

      Future<NotificationAlertBatchResult> run() {
        return deliverNotificationBatch(
          fresh: selectFreshNotifications(
            items: items,
            seenIds: stored.toSet(),
            watermark: savedWatermark,
          ),
          watermark: savedWatermark,
          storedIds: stored,
          showAlert: (_) async => true,
          persistSeenIds: (ids) async {
            if (ids.contains('n2') && failPersistOnce) {
              failPersistOnce = false;
              return false;
            }
            stored
              ..clear()
              ..addAll(ids);
            return true;
          },
          persistWatermark: (next) async {
            savedWatermark = next;
            return true;
          },
        );
      }

      final first = await run();
      expect(first.completed, isFalse);
      expect(first.failedItemId, 'n2');
      expect(stored, ['n1']);
      expect(savedWatermark, watermark);

      final retry = await run();
      expect(retry.completed, isTrue);
      expect(stored, ['n3', 'n2', 'n1']);
      expect(savedWatermark, DateTime.utc(2026, 12, 28, 10, 0, 3));
    });

    test('seen-ID recovery with no fresh items can heal watermark', () async {
      final watermark = DateTime.utc(2026, 12, 28, 10, 0, 0);
      final items = [notification(1), notification(2)];
      final stored = ['n2', 'n1'];

      final fresh = selectFreshNotifications(
        items: items,
        seenIds: stored.toSet(),
        watermark: watermark,
      );
      expect(fresh, isEmpty);

      final next = nextNotificationWatermark(
        watermark: watermark,
        processedItems: items,
      );
      expect(next, DateTime.utc(2026, 12, 28, 10, 0, 2));
    });
  });

  group('NotificationRepository unread pagination', () {
    Map<String, dynamic> row(int index) => {
          'id': 'n$index',
          'user_id': 'u1',
          'actor_id': 'a1',
          'type': 'like',
          'entity_id': 'e$index',
          'title': 'Title $index',
          'body': 'Body $index',
          'is_read': false,
          'created_at':
              DateTime.utc(2026, 12, 28, 10, 0, index).toIso8601String(),
        };

    test('pages every unread row after watermark in ascending order', () async {
      var calls = 0;
      final urls = <Uri>[];
      final mock = MockClient((request) async {
        calls++;
        urls.add(request.url);
        final start = (calls - 1) * 20 + 1;
        final end = start + 19 > 45 ? 45 : start + 19;
        final rows = [
          for (var i = start; i <= end; i++) row(i),
        ];
        return http.Response(
          jsonEncode(rows),
          200,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final repo = NotificationRepository(
        client: clientWith(mock),
        userId: 'u1',
      );
      final watermark = DateTime.utc(2026, 12, 28, 9, 59, 0);

      final items = await repo.loadUnreadNotificationsAfter(
        watermark,
        pageSize: 20,
      );

      expect(calls, 3);
      expect(items, hasLength(45));
      expect(items.first.id, 'n1');
      expect(items.last.id, 'n45');
      expect(
        urls[0].queryParameters['created_at'],
        'gt.${watermark.toIso8601String()}',
      );
      expect(urls[0].queryParameters['is_read'], 'eq.false');
      expect(urls[0].queryParameters['limit'], '20');
      expect(urls[1].queryParameters['or'], contains('n20'));
      expect(urls[2].queryParameters['or'], contains('n40'));
    });
  });
}
