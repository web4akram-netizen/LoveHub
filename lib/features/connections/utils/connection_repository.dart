import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Connection lifecycle state for a pair, from the current user's perspective.
///
/// Named [ConnectionStatus] (not `ConnectionState`) to avoid clashing with
/// Flutter's `ConnectionState` enum from `FutureBuilder` / `StreamBuilder`.
enum ConnectionStatus {
  none,
  pendingSent,
  pendingReceived,
  accepted,
  declined,
  disconnected;

  bool get isConnected => this == ConnectionStatus.accepted;
  bool get isPendingSent => this == ConnectionStatus.pendingSent;
  bool get isPendingReceived => this == ConnectionStatus.pendingReceived;

  bool get canRequest =>
      this == ConnectionStatus.none ||
      this == ConnectionStatus.declined ||
      this == ConnectionStatus.disconnected;
}

class UserConnection {
  const UserConnection({
    required this.id,
    required this.senderId,
    required this.receiverId,
    required this.rawStatus,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String senderId;
  final String receiverId;

  /// Raw DB value: pending, accepted, declined or disconnected.
  final String rawStatus;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory UserConnection.fromMap(Map<String, dynamic> map) {
    return UserConnection(
      id: map['id'] as String,
      senderId: map['sender_id'] as String,
      receiverId: map['receiver_id'] as String,
      rawStatus: (map['status'] as String?) ?? 'pending',
      createdAt: DateTime.tryParse((map['created_at'] as String?) ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse((map['updated_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }

  String counterpartIdFor(String meId) =>
      senderId == meId ? receiverId : senderId;

  ConnectionStatus statusFor(String meId) {
    switch (rawStatus) {
      case 'accepted':
        return ConnectionStatus.accepted;
      case 'declined':
        return ConnectionStatus.declined;
      case 'disconnected':
        return ConnectionStatus.disconnected;
      case 'pending':
        return senderId == meId
            ? ConnectionStatus.pendingSent
            : ConnectionStatus.pendingReceived;
      default:
        return ConnectionStatus.none;
    }
  }
}

class ConnectionRequestItem {
  const ConnectionRequestItem({
    required this.connectionId,
    required this.userId,
    required this.name,
    required this.avatarUrl,
    required this.createdAt,
    required this.incoming,
  });

  final String connectionId;
  final String userId;
  final String name;
  final String avatarUrl;
  final DateTime createdAt;
  final bool incoming;
}

class ConnectionOverview {
  const ConnectionOverview({
    this.incoming = const [],
    this.outgoing = const [],
  });

  final List<ConnectionRequestItem> incoming;
  final List<ConnectionRequestItem> outgoing;

  bool get isEmpty => incoming.isEmpty && outgoing.isEmpty;
}

/// An accepted connection shown in the dedicated Connections list.
class ConnectedUser {
  const ConnectedUser({
    required this.connectionId,
    required this.userId,
    required this.fullName,
    required this.avatarUrl,
    required this.isOnline,
    this.handle = '',
    this.connectedAt,
  });

  final String connectionId;
  final String userId;
  final String fullName;
  final String avatarUrl;
  final String handle;
  final bool isOnline;
  final DateTime? connectedAt;

  String get displayName {
    final name = fullName.trim();
    return name.isEmpty ? 'LoveHub member' : name;
  }

  String get handleLabel {
    final value = handle.trim();
    return value.isEmpty ? '' : '@$value';
  }

  factory ConnectedUser.fromMap(Map<String, dynamic> map) {
    return ConnectedUser(
      connectionId: (map['connection_id'] as String?) ?? '',
      userId: (map['user_id'] as String?) ?? '',
      fullName: (map['full_name'] as String?)?.trim() ?? '',
      avatarUrl: (map['avatar_url'] as String?) ?? '',
      handle: (map['handle'] as String?)?.trim() ?? '',
      isOnline: map['is_online'] == true,
      connectedAt: DateTime.tryParse((map['connected_at'] as String?) ?? ''),
    );
  }
}

class ConnectionActionResult {
  const ConnectionActionResult({
    required this.ok,
    this.error,
    this.status,
    this.connectionId,
    this.senderId,
    this.receiverId,
    this.changed = false,
  });

  final bool ok;
  final String? error;
  final String? status;
  final String? connectionId;
  final String? senderId;
  final String? receiverId;
  final bool changed;

  bool get isBlocked => error == 'BLOCKED';
  bool get isUnauthenticated => error == 'UNAUTHENTICATED';

  /// Resolves the post-action status locally so the UI stays accurate even if
  /// the follow-up status refresh fails transiently.
  ConnectionStatus? inferredStatus(String meId) {
    switch (status) {
      case 'accepted':
        return ConnectionStatus.accepted;
      case 'declined':
        return ConnectionStatus.declined;
      case 'disconnected':
        return ConnectionStatus.disconnected;
      case 'pending':
        if (senderId != null && senderId == meId) {
          return ConnectionStatus.pendingSent;
        }
        if (receiverId != null && receiverId == meId) {
          return ConnectionStatus.pendingReceived;
        }
        return ConnectionStatus.pendingSent;
      default:
        return null;
    }
  }
}

String connectionErrorMessage(ConnectionActionResult result) {
  switch (result.error) {
    case 'BLOCKED':
      return 'You cannot connect with this user.';
    case 'UNAUTHENTICATED':
      return 'Session expired. Please log in again.';
    case 'SELF_CONNECTION':
      return 'You cannot connect with yourself.';
    case 'USER_NOT_FOUND':
      return 'This user is no longer available.';
    case 'REQUEST_NOT_FOUND':
      return 'This request is no longer available.';
    case 'INVALID_USER_ID':
      return 'This profile link is invalid. Please refresh and retry.';
    case 'RPC_MISSING':
      return 'Connect service needs an update. Please update LoveHub and retry.';
    case 'TABLE_MISSING':
      return 'Connect is not set up yet. Please update LoveHub and retry.';
    case 'PERMISSION_DENIED':
      return 'You do not have permission for this action. Please log in again.';
    case 'ALREADY_EXISTS':
      return 'A connection with this user already exists. Refreshing status.';
    case 'CONFLICT':
      return 'A connection request is already being processed. Please retry.';
    case 'SERVER_ERROR':
      return 'The server could not complete this action. Please retry.';
    case 'NETWORK_ERROR':
      return 'Network issue. Check your connection and retry.';
    default:
      return 'Connection action failed. Please retry.';
  }
}

/// Connection data access. Mutations go through server-enforced RPCs
/// (`send_connection_request`, `respond_connection_request`,
/// `disconnect_user_connection`) and reads respect participant-only RLS.
class ConnectionRepository {
  ConnectionRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String _columns =
      'id, sender_id, receiver_id, status, created_at, updated_at';
  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
    r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  String? get currentUserId => _client.auth.currentUser?.id;

  String get _meId {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');
    return _normalizeId(me.id);
  }

  static String _normalizeId(String value) => value.trim().toLowerCase();

  static bool _isValidUuid(String value) => _uuidPattern.hasMatch(value);

  Future<List<UserConnection>> loadMyConnections() async {
    final me = _meId;
    final rows = await _client
        .from('user_connections')
        .select(_columns)
        .or('sender_id.eq.$me,receiver_id.eq.$me')
        .order('updated_at', ascending: false);
    return [
      for (final row in rows)
        UserConnection.fromMap(Map<String, dynamic>.from(row)),
    ];
  }

  Future<UserConnection?> loadConnection(String otherUserId) async {
    final other = _normalizeId(otherUserId);
    if (!_isValidUuid(other)) return null;
    final all = await loadMyConnections();
    for (final connection in all) {
      if (connection.senderId == other || connection.receiverId == other) {
        return connection;
      }
    }
    return null;
  }

  Future<ConnectionStatus> loadStatus(String otherUserId) async {
    final me = _meId;
    final connection = await loadConnection(otherUserId);
    if (connection == null) return ConnectionStatus.none;
    return connection.statusFor(me);
  }

  /// Reloads the pair status after a successful action. If the follow-up
  /// read fails transiently, falls back to the status returned by the RPC so
  /// the UI never silently regresses to "Not connected".
  Future<ConnectionStatus> resolveStatusAfterAction(
    String otherUserId,
    ConnectionActionResult result,
  ) async {
    try {
      return await loadStatus(otherUserId);
    } catch (_) {
      try {
        return result.inferredStatus(_meId) ?? ConnectionStatus.none;
      } catch (_) {
        return ConnectionStatus.none;
      }
    }
  }

  /// Status map keyed by the other user's id (for Discover cards).
  Future<Map<String, ConnectionStatus>> loadStatuses() async {
    final me = _meId;
    final all = await loadMyConnections();
    final map = <String, ConnectionStatus>{};
    for (final connection in all) {
      map[connection.counterpartIdFor(me)] = connection.statusFor(me);
    }
    return map;
  }

  /// Accepted connections with online state for the Connections list.
  /// Uses the migration 010 RPC, with a direct participant query fallback.
  Future<List<ConnectedUser>> loadConnectedUsers() async {
    try {
      final raw = await _client.rpc('get_my_connections');
      dynamic value = raw;
      if (value is String) {
        try {
          value = jsonDecode(value);
        } catch (_) {
          value = null;
        }
      }
      if (value is List) {
        return [
          for (final row in value)
            if (row is Map)
              ConnectedUser.fromMap(Map<String, dynamic>.from(row)),
        ];
      }
    } catch (_) {
      // Fall through to direct participant query (e.g. RPC not deployed yet).
    }

    final me = _meId;
    final all = await loadMyConnections();
    final accepted = [
      for (final connection in all)
        if (connection.statusFor(me) == ConnectionStatus.accepted) connection,
    ];
    if (accepted.isEmpty) return const [];

    final otherIds = <String>{
      for (final connection in accepted) connection.counterpartIdFor(me),
    };
    final userRows = await _client
        .from('users')
        .select('id, full_name, avatar_url, handle')
        .inFilter('id', otherIds.toList());
    final usersById = {
      for (final row in userRows)
        row['id'] as String: Map<String, dynamic>.from(row),
    };

    return [
      for (final connection in accepted)
        if (usersById[connection.counterpartIdFor(me)] != null)
          ConnectedUser(
            connectionId: connection.id,
            userId: connection.counterpartIdFor(me),
            fullName: (usersById[connection.counterpartIdFor(me)]!['full_name']
                        as String?)
                    ?.trim() ??
                '',
            avatarUrl:
                (usersById[connection.counterpartIdFor(me)]!['avatar_url']
                        as String?) ??
                    '',
            handle: (usersById[connection.counterpartIdFor(me)]!['handle']
                        as String?)
                    ?.trim() ??
                '',
            isOnline: false,
            connectedAt: connection.updatedAt,
          ),
    ];
  }

  Future<ConnectionOverview> loadOverview() async {
    final me = _meId;
    final all = await loadMyConnections();
    final pending = [
      for (final connection in all)
        if (connection.rawStatus == 'pending') connection,
    ];
    if (pending.isEmpty) return const ConnectionOverview();

    final otherIds = <String>{
      for (final connection in pending) connection.counterpartIdFor(me),
    };
    final userRows = await _client
        .from('users')
        .select('id, full_name, avatar_url, handle')
        .inFilter('id', otherIds.toList());
    final usersById = {
      for (final row in userRows)
        row['id'] as String: Map<String, dynamic>.from(row),
    };

    final incoming = <ConnectionRequestItem>[];
    final outgoing = <ConnectionRequestItem>[];
    for (final connection in pending) {
      final otherId = connection.counterpartIdFor(me);
      final user = usersById[otherId];
      final item = ConnectionRequestItem(
        connectionId: connection.id,
        userId: otherId,
        name: _displayName(user),
        avatarUrl: (user?['avatar_url'] as String?) ?? '',
        createdAt: connection.createdAt,
        incoming: connection.receiverId == me,
      );
      if (item.incoming) {
        incoming.add(item);
      } else {
        outgoing.add(item);
      }
    }
    incoming.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    outgoing.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return ConnectionOverview(incoming: incoming, outgoing: outgoing);
  }

  Future<ConnectionActionResult> sendRequest(String targetUserId) {
    final target = _normalizeId(targetUserId);
    return _runRpc(
      'send_connection_request',
      params: {'p_target_user_id': target},
      validateUserId: target,
    );
  }

  Future<ConnectionActionResult> respond({
    required String senderId,
    required bool accept,
  }) {
    final sender = _normalizeId(senderId);
    return _runRpc(
      'respond_connection_request',
      params: {
        'p_sender_id': sender,
        'p_accept': accept,
      },
      validateUserId: sender,
    );
  }

  Future<ConnectionActionResult> disconnect(String otherUserId) {
    final other = _normalizeId(otherUserId);
    return _runRpc(
      'disconnect_user_connection',
      params: {'p_other_user_id': other},
      validateUserId: other,
    );
  }

  Future<ConnectionActionResult> _runRpc(
    String name, {
    required Map<String, dynamic> params,
    required String validateUserId,
  }) async {
    if (!_isValidUuid(validateUserId)) {
      return const ConnectionActionResult(ok: false, error: 'INVALID_USER_ID');
    }
    try {
      final raw = await _client.rpc(name, params: params);
      return _parseResult(raw);
    } on PostgrestException catch (error) {
      return _mapPostgrestError(error);
    } catch (_) {
      return const ConnectionActionResult(ok: false, error: 'NETWORK_ERROR');
    }
  }

  ConnectionActionResult _mapPostgrestError(PostgrestException error) {
    final code = error.code ?? '';
    final message = error.message.toLowerCase();
    final details = error.details?.toString().toLowerCase() ?? '';
    if (code == 'PGRST202' ||
        (message.contains('could not find the function') &&
            message.contains('public.'))) {
      return const ConnectionActionResult(ok: false, error: 'RPC_MISSING');
    }
    if (code == '42P01' ||
        (message.contains('relation') && message.contains('does not exist'))) {
      return const ConnectionActionResult(ok: false, error: 'TABLE_MISSING');
    }
    if (code == '42501' || message.contains('permission denied')) {
      return const ConnectionActionResult(
          ok: false, error: 'PERMISSION_DENIED');
    }
    if (code == '23505') {
      return const ConnectionActionResult(ok: false, error: 'ALREADY_EXISTS');
    }
    if (code == 'P0001' &&
        (message.contains('blocked') ||
            message.contains('user_block') ||
            details.contains('blocked'))) {
      return const ConnectionActionResult(ok: false, error: 'BLOCKED');
    }
    if (message.contains('invalid_connection')) {
      return const ConnectionActionResult(ok: false, error: 'CONFLICT');
    }
    if (message.contains('forbidden_connection_transition')) {
      return const ConnectionActionResult(ok: false, error: 'CONFLICT');
    }
    return const ConnectionActionResult(ok: false, error: 'SERVER_ERROR');
  }

  ConnectionActionResult _parseResult(dynamic raw) {
    dynamic value = raw;
    if (value is String) {
      try {
        value = jsonDecode(value);
      } catch (_) {
        return const ConnectionActionResult(ok: false, error: 'SERVER_ERROR');
      }
    }
    if (value is List && value.isNotEmpty) value = value.first;
    if (value is! Map) {
      return const ConnectionActionResult(ok: false, error: 'SERVER_ERROR');
    }
    final map = Map<String, dynamic>.from(value);
    String? readString(String key) {
      final item = map[key];
      if (item == null) return null;
      return item is String ? item : item.toString();
    }

    final okValue = map['ok'];
    final ok = okValue == true || okValue == 'true';
    return ConnectionActionResult(
      ok: ok,
      error: readString('error'),
      status: readString('status'),
      connectionId: readString('connection_id'),
      senderId: readString('sender_id'),
      receiverId: readString('receiver_id'),
      changed: map['changed'] == true || map['changed'] == 'true',
    );
  }

  static String _displayName(Map<String, dynamic>? user) {
    final name = (user?['full_name'] as String?)?.trim() ?? '';
    return name.isEmpty ? 'LoveHub member' : name;
  }
}
