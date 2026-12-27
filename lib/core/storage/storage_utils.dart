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
