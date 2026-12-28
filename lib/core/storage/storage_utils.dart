import 'package:supabase_flutter/supabase_flutter.dart';

/// Extracts the bucket-relative object path from a Supabase Storage public,
/// signed or authenticated URL. Returns null when the URL does not belong to
/// [bucket].
String? storageObjectPathFromUrl(String? url, String bucket) {
  final raw = (url ?? '').trim();
  if (raw.isEmpty || bucket.isEmpty) return null;

  String pathPart;
  if (raw.contains('://')) {
    final uri = Uri.tryParse(raw);
    if (uri == null) return null;
    pathPart = uri.path;
  } else {
    pathPart = raw.split('?').first.split('#').first;
  }

  final markers = <String>[
    '/storage/v1/object/public/$bucket/',
    '/storage/v1/object/sign/$bucket/',
    '/storage/v1/object/authenticated/$bucket/',
  ];
  for (final marker in markers) {
    final index = pathPart.indexOf(marker);
    if (index < 0) continue;
    final rest = pathPart.substring(index + marker.length);
    if (rest.isEmpty) return null;
    try {
      return Uri.decodeComponent(rest);
    } catch (_) {
      return rest;
    }
  }
  return null;
}

bool isSafeStorageObjectPath(String? path) {
  if (path == null || path.isEmpty || path.length > 512) return false;
  if (path.startsWith('/') || path.contains('..') || path.contains('//')) {
    return false;
  }
  return true;
}

/// Best-effort removal of one storage object. Cleanup failures never block the
/// primary operation that made the object obsolete.
Future<void> removeStorageObject(
  SupabaseClient client,
  String bucket,
  String? path,
) async {
  if (!isSafeStorageObjectPath(path)) return;
  try {
    await client.storage.from(bucket).remove([path!]);
  } catch (_) {
    // Orphaned storage cleanup is best-effort.
  }
}

Future<void> removeStorageObjectByUrl(
  SupabaseClient client,
  String bucket,
  String? url, {
  required String ownerPrefix,
}) async {
  final path = storageObjectPathFromUrl(url, bucket);
  if (path == null || !path.startsWith('$ownerPrefix/')) return;
  await removeStorageObject(client, bucket, path);
}

/// Returns true only when [error] is a definite server-side rejection that
/// proves the write was not committed. Network timeouts, socket failures and
/// opaque 5xx/gateway responses are ambiguous because the server may have
/// committed before the client lost the response.
bool isConfirmedServerRejection(Object error) {
  if (error is! PostgrestException) return false;
  final code = (error.code ?? '').trim().toUpperCase();
  if (code.isEmpty) return false;

  // Three-digit values are HTTP status codes; five-character numeric values
  // are SQLSTATE codes handled below.
  if (code.length == 3) {
    final status = int.tryParse(code);
    if (status != null) {
      return status >= 400 &&
          status < 500 &&
          status != 408 &&
          status != 429;
    }
  }

  // SQLSTATE classes and PostgREST error codes represent server-side
  // validation/authorization failures, so the statement was rejected.
  return code.startsWith('PGRST') ||
      code.startsWith('P0') ||
      code.startsWith('22') ||
      code.startsWith('23') ||
      code.startsWith('42');
}

/// Removes an uploaded media object only when the reference check succeeds
/// and confirms no database row still points at it. Any check failure leaves
/// the object in place so live media is never deleted blindly.
Future<bool> removeMediaIfUnreferenced({
  required Future<bool> Function() isReferenced,
  required Future<void> Function() remove,
}) async {
  bool referenced;
  try {
    referenced = await isReferenced();
  } catch (_) {
    return false;
  }
  if (referenced) return false;
  try {
    await remove();
    return true;
  } catch (_) {
    return false;
  }
}

/// Safe cleanup for a just-uploaded object after a failed associated write.
///
/// Confirmed rejections can delete immediately. Ambiguous failures (timeouts,
/// transport errors, 5xx) must first verify no database row references the
/// object, otherwise the server may have committed the write before the
/// client gave up.
Future<void> cleanupUploadedMediaAfterFailure({
  required Object error,
  required Future<bool> Function() isReferenced,
  required Future<void> Function() remove,
}) async {
  if (isConfirmedServerRejection(error)) {
    try {
      await remove();
    } catch (_) {
      // Best-effort cleanup.
    }
    return;
  }
  await removeMediaIfUnreferenced(
    isReferenced: isReferenced,
    remove: remove,
  );
}
