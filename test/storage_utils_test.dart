import 'package:flutter_test/flutter_test.dart';
import 'package:lovehub/core/storage/storage_utils.dart';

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
}
