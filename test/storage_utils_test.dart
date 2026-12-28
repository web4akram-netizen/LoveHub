import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lovehub/core/storage/storage_utils.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('storageObjectPathFromUrl', () {
    test('parses public, signed and authenticated object URLs', () {
      expect(
        storageObjectPathFromUrl(
          'https://proj.supabase.co/storage/v1/object/public/chat-media/u1/a.jpg',
          'chat-media',
        ),
        'u1/a.jpg',
      );
      expect(
        storageObjectPathFromUrl(
          'https://proj.supabase.co/storage/v1/object/sign/chat-media/u1/a.jpg?token=abc',
          'chat-media',
        ),
        'u1/a.jpg',
      );
      expect(
        storageObjectPathFromUrl(
          '/storage/v1/object/authenticated/avatars/u1/avatar_1.png',
          'avatars',
        ),
        'u1/avatar_1.png',
      );
    });

    test('decodes URL-encoded names and rejects other buckets/URLs', () {
      expect(
        storageObjectPathFromUrl(
          'https://proj.supabase.co/storage/v1/object/public/post-images/u1/my%20photo.jpg',
          'post-images',
        ),
        'u1/my photo.jpg',
      );
      expect(
        storageObjectPathFromUrl(
          'https://proj.supabase.co/storage/v1/object/public/avatars/u1/a.jpg',
          'chat-media',
        ),
        isNull,
      );
      expect(storageObjectPathFromUrl('', 'chat-media'), isNull);
      expect(storageObjectPathFromUrl('https://evil.test/a.jpg', 'chat-media'),
          isNull);
    });
  });

  group('isSafeStorageObjectPath', () {
    test('accepts bucket-relative paths only', () {
      expect(isSafeStorageObjectPath('u1/avatar_1.png'), isTrue);
      expect(isSafeStorageObjectPath(''), isFalse);
      expect(isSafeStorageObjectPath('/u1/a.png'), isFalse);
      expect(isSafeStorageObjectPath('../secret.png'), isFalse);
      expect(isSafeStorageObjectPath('u1//a.png'), isFalse);
      expect(isSafeStorageObjectPath(null), isFalse);
    });
  });

  group('media cleanup safety', () {
    test('classifies confirmed rejections and ambiguous failures', () {
      expect(
        isConfirmedServerRejection(
          PostgrestException(message: 'permission denied', code: '42501'),
        ),
        isTrue,
      );
      expect(
        isConfirmedServerRejection(
          PostgrestException(message: 'check failed', code: '23514'),
        ),
        isTrue,
      );
      expect(
        isConfirmedServerRejection(
          PostgrestException(message: 'schema cache', code: 'PGRST204'),
        ),
        isTrue,
      );
      expect(
        isConfirmedServerRejection(TimeoutException('request timed out')),
        isFalse,
      );
      expect(
        isConfirmedServerRejection(
          PostgrestException(message: 'bad gateway', code: '502'),
        ),
        isFalse,
      );
      expect(
        isConfirmedServerRejection(
          PostgrestException(message: 'too many requests', code: '429'),
        ),
        isFalse,
      );
    });

    test('ambiguous timeout never deletes referenced or unverifiable media',
        () async {
      var removeCalls = 0;
      var referenceCalls = 0;

      await cleanupUploadedMediaAfterFailure(
        error: TimeoutException('timeout'),
        isReferenced: () async {
          referenceCalls++;
          return true;
        },
        remove: () async => removeCalls++,
      );
      expect(referenceCalls, 1);
      expect(removeCalls, 0);

      await cleanupUploadedMediaAfterFailure(
        error: TimeoutException('timeout'),
        isReferenced: () async => throw Exception('offline'),
        remove: () async => removeCalls++,
      );
      expect(removeCalls, 0);
    });

    test('ambiguous timeout deletes only after proving unreferenced', () async {
      var removeCalls = 0;
      await cleanupUploadedMediaAfterFailure(
        error: TimeoutException('timeout'),
        isReferenced: () async => false,
        remove: () async => removeCalls++,
      );
      expect(removeCalls, 1);
    });

    test('confirmed rejection can delete without a reference lookup', () async {
      var removeCalls = 0;
      var referenceCalls = 0;
      await cleanupUploadedMediaAfterFailure(
        error: PostgrestException(message: 'not allowed', code: '42501'),
        isReferenced: () async {
          referenceCalls++;
          return true;
        },
        remove: () async => removeCalls++,
      );
      expect(referenceCalls, 0);
      expect(removeCalls, 1);
    });

    test('removeMediaIfUnreferenced skips referenced media and failed checks',
        () async {
      var removeCalls = 0;
      expect(
        await removeMediaIfUnreferenced(
          isReferenced: () async => true,
          remove: () async => removeCalls++,
        ),
        isFalse,
      );
      expect(
        await removeMediaIfUnreferenced(
          isReferenced: () async => throw Exception('offline'),
          remove: () async => removeCalls++,
        ),
        isFalse,
      );
      expect(removeCalls, 0);

      expect(
        await removeMediaIfUnreferenced(
          isReferenced: () async => false,
          remove: () async => removeCalls++,
        ),
        isTrue,
      );
      expect(removeCalls, 1);
    });
  });
}
