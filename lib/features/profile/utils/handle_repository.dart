import 'package:supabase_flutter/supabase_flutter.dart';

import 'user_handle.dart';

/// Calls the server-side uniqueness check from migration 017.
class HandleRepository {
  HandleRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<HandleCheckResult> check(String rawHandle) async {
    final normalized = normalizeUserHandle(rawHandle);
    final localError = validateUserHandle(normalized);
    if (localError != null) {
      return HandleCheckResult(
        available: false,
        normalized: normalized,
        error: 'INVALID_HANDLE',
      );
    }

    final raw = await _client.rpc(
      'check_handle_available',
      params: {'p_handle': normalized},
    );
    final map =
        raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{};
    final error = map['error']?.toString();
    if (map['ok'] == false) {
      return HandleCheckResult(
        available: false,
        normalized: normalized,
        error: error ?? 'CHECK_FAILED',
      );
    }
    final returned = normalizeUserHandle(map['handle']?.toString() ?? '');
    return HandleCheckResult(
      available: map['available'] == true,
      normalized: returned.isEmpty ? normalized : returned,
      error: error,
    );
  }
}
