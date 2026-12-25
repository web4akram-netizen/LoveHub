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
      createdAt:
          DateTime.tryParse((map['created_at'] as String?) ?? '') ??
              DateTime.now(),
      updatedAt:
          DateTime.tryParse((map['updated_at'] as String?) ?? '') ??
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

class ConnectionActionResult {
  const ConnectionActionResult({
    required this.ok,
    this.error,
    this.status,
    this.connectionId,
  });

  final bool ok;
  final String? error;
  final String? status;
  final String? connectionId;

  bool get isBlocked => error == 'BLOCKED';
  bool get isUnauthenticated => error == 'UNAUTHENTICATED';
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

  String get _meId {
    final me = _client.auth.currentUser;
    if (me == null) throw StateError('Not signed in.');
    return me.id;
  }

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
    final all = await loadMyConnections();
    for (final connection in all) {
      if (connection.senderId == otherUserId ||
          connection.receiverId == otherUserId) {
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
        .select('id, full_name, avatar_url')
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

  Future<ConnectionActionResult> sendRequest(String targetUserId) async {
    final res = await _client.rpc(
      'send_connection_request',
      params: {'p_target_user_id': targetUserId},
    );
    return _parseResult(res);
  }

  Future<ConnectionActionResult> respond({
    required String senderId,
    required bool accept,
  }) async {
    final res = await _client.rpc(
      'respond_connection_request',
      params: {
        'p_sender_id': senderId,
        'p_accept': accept,
      },
    );
    return _parseResult(res);
  }

  Future<ConnectionActionResult> disconnect(String otherUserId) async {
    final res = await _client.rpc(
      'disconnect_user_connection',
      params: {'p_other_user_id': otherUserId},
    );
    return _parseResult(res);
  }

  ConnectionActionResult _parseResult(dynamic raw) {
    if (raw is! Map) {
      return const ConnectionActionResult(ok: false, error: 'UNKNOWN');
    }
    final map = Map<String, dynamic>.from(raw);
    return ConnectionActionResult(
      ok: map['ok'] == true,
      error: map['error'] as String?,
      status: map['status'] as String?,
      connectionId: map['connection_id'] as String?,
    );
  }

  static String _displayName(Map<String, dynamic>? user) {
    final name = (user?['full_name'] as String?)?.trim() ?? '';
    return name.isEmpty ? 'LoveHub member' : name;
  }
}
