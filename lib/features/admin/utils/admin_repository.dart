import 'package:supabase_flutter/supabase_flutter.dart';

/// Thrown when the signed-in account is not the server-recognised admin.
class AdminAccessException implements Exception {
  const AdminAccessException([this.message = 'Admin access required.']);
  final String message;

  @override
  String toString() => message;
}

/// Thrown when an admin moderation RPC returns `{ ok: false, error: ... }`.
class AdminActionException implements Exception {
  const AdminActionException(this.error);
  final String error;

  @override
  String toString() => adminErrorMessage(error);
}

String adminErrorMessage(String? error) {
  switch ((error ?? '').trim().toUpperCase()) {
    case 'FORBIDDEN':
      return 'Admin access required.';
    case 'USER_NOT_FOUND':
      return 'This user no longer exists.';
    case 'POST_NOT_FOUND':
      return 'This post no longer exists.';
    case 'REPORT_NOT_FOUND':
      return 'This report no longer exists.';
    case 'CANNOT_BLOCK_SELF':
      return 'You cannot suspend your own admin account.';
    case 'INVALID_STATUS':
      return 'Invalid report status.';
    case 'ACCOUNT_SUSPENDED':
      return 'This account is suspended.';
    default:
      return 'Action failed. Please retry.';
  }
}

Map<String, dynamic> _asMap(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const <String, dynamic>{};

List<Map<String, dynamic>> _asMapList(Object? value) {
  if (value is! List) return const <Map<String, dynamic>>[];
  return [
    for (final item in value)
      if (item is Map) Map<String, dynamic>.from(item),
  ];
}

String _str(Object? value) => value is String ? value : '';

int _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

int? _intOrNull(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

double? _doubleOrNull(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

bool _bool(Object? value) => value is bool ? value : false;

DateTime? _date(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return DateTime.tryParse(value);
}

List<String> _strList(Object? value) {
  if (value is! List) return const <String>[];
  return [
    for (final item in value)
      if (item != null && item.toString().trim().isNotEmpty)
        item.toString().trim(),
  ];
}

String _displayName(String? name) {
  final trimmed = (name ?? '').trim();
  return trimmed.isEmpty ? 'LoveHub member' : trimmed;
}

class AdminTopReportedUser {
  const AdminTopReportedUser({
    required this.userId,
    required this.fullName,
    required this.email,
    required this.avatarUrl,
    required this.isSuspended,
    required this.reportCount,
    required this.openCount,
  });

  final String userId;
  final String fullName;
  final String email;
  final String avatarUrl;
  final bool isSuspended;
  final int reportCount;
  final int openCount;

  String get displayName => _displayName(fullName);

  factory AdminTopReportedUser.fromMap(Map<String, dynamic> map) {
    return AdminTopReportedUser(
      userId: _str(map['user_id']),
      fullName: _displayName(_str(map['full_name'])),
      email: _str(map['email']),
      avatarUrl: _str(map['avatar_url']),
      isSuspended: _bool(map['is_suspended']),
      reportCount: _int(map['report_count']),
      openCount: _int(map['open_count']),
    );
  }
}

class AdminOverview {
  const AdminOverview({
    required this.generatedAt,
    required this.totalUsers,
    required this.onlineUsers,
    required this.verifiedUsers,
    required this.unverifiedUsers,
    required this.suspendedUsers,
    required this.newUsers7d,
    required this.totalPosts,
    required this.totalLikes,
    required this.totalSaved,
    required this.totalConnections,
    required this.pendingConnections,
    required this.totalMessages,
    required this.totalBlocks,
    required this.totalReports,
    required this.openReports,
    required this.reviewedReports,
    required this.resolvedReports,
    required this.latestVersion,
    required this.topReported,
  });

  final DateTime? generatedAt;
  final int totalUsers;
  final int onlineUsers;
  final int verifiedUsers;
  final int unverifiedUsers;
  final int suspendedUsers;
  final int newUsers7d;
  final int totalPosts;
  final int totalLikes;
  final int totalSaved;
  final int totalConnections;
  final int pendingConnections;
  final int totalMessages;
  final int totalBlocks;
  final int totalReports;
  final int openReports;
  final int reviewedReports;
  final int resolvedReports;
  final String latestVersion;
  final List<AdminTopReportedUser> topReported;

  factory AdminOverview.fromMap(Map<String, dynamic> map) {
    return AdminOverview(
      generatedAt: _date(map['generated_at']),
      totalUsers: _int(map['total_users']),
      onlineUsers: _int(map['online_users']),
      verifiedUsers: _int(map['verified_users']),
      unverifiedUsers: _int(map['unverified_users']),
      suspendedUsers: _int(map['suspended_users']),
      newUsers7d: _int(map['new_users_7d']),
      totalPosts: _int(map['total_posts']),
      totalLikes: _int(map['total_likes']),
      totalSaved: _int(map['total_saved']),
      totalConnections: _int(map['total_connections']),
      pendingConnections: _int(map['pending_connections']),
      totalMessages: _int(map['total_messages']),
      totalBlocks: _int(map['total_blocks']),
      totalReports: _int(map['total_reports']),
      openReports: _int(map['open_reports']),
      reviewedReports: _int(map['reviewed_reports']),
      resolvedReports: _int(map['resolved_reports']),
      latestVersion: _str(map['latest_version']),
      topReported: [
        for (final item in _asMapList(map['top_reported']))
          AdminTopReportedUser.fromMap(item),
      ],
    );
  }
}

class AdminUser {
  const AdminUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.avatarUrl,
    required this.bio,
    required this.gender,
    required this.birthDate,
    required this.isEmailVerified,
    required this.isSuspended,
    required this.suspendedAt,
    required this.suspendedReason,
    required this.isOnline,
    required this.lastActiveAt,
    required this.createdAt,
    required this.lat,
    required this.lng,
    required this.currentCity,
    required this.hometown,
    required this.jobTitle,
    required this.company,
    required this.incomeRange,
    required this.heightCm,
    required this.weightKg,
    required this.smokingHabit,
    required this.drinkingHabit,
    required this.hobbies,
    required this.showOnlineStatus,
    required this.hideApproximateDistance,
    required this.hideIncome,
    required this.hideExactWeight,
    required this.postsCount,
    required this.connectionsCount,
    required this.pendingConnectionsCount,
    required this.messagesCount,
    required this.likesGivenCount,
    required this.savedCount,
    required this.reportsCount,
    required this.openReportsCount,
    required this.reportsCreatedCount,
    required this.blocksCount,
  });

  final String id;
  final String email;
  final String fullName;
  final String avatarUrl;
  final String bio;
  final String gender;
  final DateTime? birthDate;
  final bool isEmailVerified;
  final bool isSuspended;
  final DateTime? suspendedAt;
  final String suspendedReason;
  final bool isOnline;
  final DateTime? lastActiveAt;
  final DateTime? createdAt;
  final double? lat;
  final double? lng;
  final String currentCity;
  final String hometown;
  final String jobTitle;
  final String company;
  final String incomeRange;
  final int? heightCm;
  final int? weightKg;
  final String smokingHabit;
  final String drinkingHabit;
  final List<String> hobbies;
  final bool showOnlineStatus;
  final bool hideApproximateDistance;
  final bool hideIncome;
  final bool hideExactWeight;
  final int postsCount;
  final int connectionsCount;
  final int pendingConnectionsCount;
  final int messagesCount;
  final int likesGivenCount;
  final int savedCount;
  final int reportsCount;
  final int openReportsCount;
  final int reportsCreatedCount;
  final int blocksCount;

  String get displayName => _displayName(fullName);

  int? get age {
    final dob = birthDate;
    if (dob == null) return null;
    final now = DateTime.now();
    var years = now.year - dob.year;
    if (now.month < dob.month ||
        (now.month == dob.month && now.day < dob.day)) {
      years -= 1;
    }
    return years < 0 ? null : years;
  }

  String get genderLabel => switch (gender.trim().toLowerCase()) {
        'female' => 'Female',
        'male' => 'Male',
        'other' => 'Other',
        _ => 'Not shared',
      };

  String get locationSummary {
    final city = currentCity.trim();
    final home = hometown.trim();
    if (city.isNotEmpty && home.isNotEmpty && city.toLowerCase() != home.toLowerCase()) {
      return '$city • From $home';
    }
    if (city.isNotEmpty) return city;
    if (home.isNotEmpty) return 'From $home';
    return 'Location not shared';
  }

  bool get hasCoordinates => lat != null && lng != null;

  String get coordinatesLabel => hasCoordinates
      ? '${lat!.toStringAsFixed(5)}, ${lng!.toStringAsFixed(5)}'
      : 'Not shared';

  factory AdminUser.fromMap(Map<String, dynamic> map) {
    return AdminUser(
      id: _str(map['id']),
      email: _str(map['email']),
      fullName: _str(map['full_name']),
      avatarUrl: _str(map['avatar_url']),
      bio: _str(map['bio']),
      gender: _str(map['gender']),
      birthDate: _date(map['birth_date']),
      isEmailVerified: _bool(map['is_email_verified']),
      isSuspended: _bool(map['is_suspended']),
      suspendedAt: _date(map['suspended_at']),
      suspendedReason: _str(map['suspended_reason']),
      isOnline: _bool(map['is_online']),
      lastActiveAt: _date(map['last_active_at']),
      createdAt: _date(map['created_at']),
      lat: _doubleOrNull(map['lat']),
      lng: _doubleOrNull(map['lng']),
      currentCity: _str(map['current_city']),
      hometown: _str(map['hometown']),
      jobTitle: _str(map['job_title']),
      company: _str(map['company']),
      incomeRange: _str(map['income_range']),
      heightCm: _intOrNull(map['height_cm']),
      weightKg: _intOrNull(map['weight_kg']),
      smokingHabit: _str(map['smoking_habit']),
      drinkingHabit: _str(map['drinking_habit']),
      hobbies: _strList(map['hobbies']),
      showOnlineStatus: _bool(map['show_online_status']),
      hideApproximateDistance: _bool(map['hide_approximate_distance']),
      hideIncome: _bool(map['hide_income']),
      hideExactWeight: _bool(map['hide_exact_weight']),
      postsCount: _int(map['posts_count']),
      connectionsCount: _int(map['connections_count']),
      pendingConnectionsCount: _int(map['pending_connections_count']),
      messagesCount: _int(map['messages_count']),
      likesGivenCount: _int(map['likes_given_count']),
      savedCount: _int(map['saved_count']),
      reportsCount: _int(map['reports_count']),
      openReportsCount: _int(map['open_reports_count']),
      reportsCreatedCount: _int(map['reports_created_count']),
      blocksCount: _int(map['blocks_count']),
    );
  }
}

class AdminPost {
  const AdminPost({
    required this.id,
    required this.body,
    required this.imageUrl,
    required this.createdAt,
    required this.likeCount,
  });

  final String id;
  final String body;
  final String imageUrl;
  final DateTime? createdAt;
  final int likeCount;

  factory AdminPost.fromMap(Map<String, dynamic> map) {
    return AdminPost(
      id: _str(map['id']),
      body: _str(map['body']),
      imageUrl: _str(map['image_url']),
      createdAt: _date(map['created_at']),
      likeCount: _int(map['like_count']),
    );
  }
}

class AdminReport {
  const AdminReport({
    required this.id,
    required this.reason,
    required this.status,
    required this.adminNote,
    required this.createdAt,
    required this.reviewedAt,
    required this.reporterId,
    required this.reporterName,
    required this.reporterEmail,
    required this.reportedId,
    required this.reportedName,
    required this.reportedEmail,
    required this.reportedAvatarUrl,
    required this.reportedSuspended,
    required this.reportedReportsCount,
    required this.reportedOpenReportsCount,
  });

  final String id;
  final String reason;
  final String status;
  final String adminNote;
  final DateTime? createdAt;
  final DateTime? reviewedAt;
  final String reporterId;
  final String reporterName;
  final String reporterEmail;
  final String reportedId;
  final String reportedName;
  final String reportedEmail;
  final String reportedAvatarUrl;
  final bool reportedSuspended;
  final int reportedReportsCount;
  final int reportedOpenReportsCount;

  String get reportedDisplayName => _displayName(reportedName);
  String get reporterDisplayName => _displayName(reporterName);

  String get statusLabel => switch (status) {
        'open' => 'Open',
        'reviewed' => 'Reviewed',
        'resolved' => 'Resolved',
        'dismissed' => 'Dismissed',
        _ => status.isEmpty ? 'Open' : status,
      };

  factory AdminReport.fromMap(Map<String, dynamic> map) {
    return AdminReport(
      id: _str(map['id']),
      reason: _str(map['reason']),
      status: _str(map['status']).isEmpty ? 'open' : _str(map['status']),
      adminNote: _str(map['admin_note']),
      createdAt: _date(map['created_at']),
      reviewedAt: _date(map['reviewed_at']),
      reporterId: _str(map['reporter_id']),
      reporterName: _str(map['reporter_name']),
      reporterEmail: _str(map['reporter_email']),
      reportedId: _str(map['reported_id']),
      reportedName: _str(map['reported_name']),
      reportedEmail: _str(map['reported_email']),
      reportedAvatarUrl: _str(map['reported_avatar_url']),
      reportedSuspended: _bool(map['reported_suspended']),
      reportedReportsCount: _int(map['reported_reports_count']),
      reportedOpenReportsCount: _int(map['reported_open_reports_count']),
    );
  }
}

class AdminUsersPage {
  const AdminUsersPage({
    required this.total,
    required this.limit,
    required this.offset,
    required this.users,
  });

  final int total;
  final int limit;
  final int offset;
  final List<AdminUser> users;

  factory AdminUsersPage.fromMap(Map<String, dynamic> map) {
    return AdminUsersPage(
      total: _int(map['total']),
      limit: _int(map['limit']),
      offset: _int(map['offset']),
      users: [
        for (final item in _asMapList(map['users'])) AdminUser.fromMap(item),
      ],
    );
  }
}

class AdminReportsPage {
  const AdminReportsPage({
    required this.total,
    required this.limit,
    required this.offset,
    required this.counts,
    required this.reports,
  });

  final int total;
  final int limit;
  final int offset;
  final Map<String, int> counts;
  final List<AdminReport> reports;

  factory AdminReportsPage.fromMap(Map<String, dynamic> map) {
    final rawCounts = _asMap(map['counts']);
    return AdminReportsPage(
      total: _int(map['total']),
      limit: _int(map['limit']),
      offset: _int(map['offset']),
      counts: {
        for (final entry in rawCounts.entries) entry.key: _int(entry.value),
      },
      reports: [
        for (final item in _asMapList(map['reports']))
          AdminReport.fromMap(item),
      ],
    );
  }
}

class AdminUserDetail {
  const AdminUserDetail({
    required this.user,
    required this.recentPosts,
    required this.reportsAgainst,
  });

  final AdminUser user;
  final List<AdminPost> recentPosts;
  final List<AdminReport> reportsAgainst;

  factory AdminUserDetail.fromMap(Map<String, dynamic> map) {
    return AdminUserDetail(
      user: AdminUser.fromMap(_asMap(map['user'])),
      recentPosts: [
        for (final item in _asMapList(map['recent_posts']))
          AdminPost.fromMap(item),
      ],
      reportsAgainst: [
        for (final item in _asMapList(map['reports_against']))
          AdminReport.fromMap(item),
      ],
    );
  }
}

/// Admin control-center API. Every RPC is authorised server-side against the
/// confirmed admin email; client-side email checks only decide whether to show
/// the entry point.
class AdminRepository {
  AdminRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// The panel was requested for web4akram@gmail.com; the owner's live
  /// account is akram.mobile1998@gmail.com and uses the same server-side
  /// admin gate.
  static const Set<String> adminEmails = <String>{
    'web4akram@gmail.com',
    'akram.mobile1998@gmail.com',
  };

  static bool isAdminEmail(String? email) =>
      adminEmails.contains((email ?? '').trim().toLowerCase());

  Future<Map<String, dynamic>> _call(
    String function, [
    Map<String, dynamic>? params,
  ]) async {
    final raw = await _client.rpc(function, params: params);
    final map = _asMap(raw);
    if (map['ok'] != true) {
      final error = _str(map['error']);
      if (error.toUpperCase() == 'FORBIDDEN') {
        throw const AdminAccessException();
      }
      throw AdminActionException(error.toUpperCase());
    }
    return map;
  }

  Future<AdminOverview> loadOverview() async {
    return AdminOverview.fromMap(await _call('admin_overview'));
  }

  Future<AdminUsersPage> loadUsers({
    String search = '',
    String filter = 'all',
    int limit = 30,
    int offset = 0,
  }) async {
    return AdminUsersPage.fromMap(
      await _call('admin_list_users', {
        'p_search': search.trim(),
        'p_filter': filter,
        'p_limit': limit,
        'p_offset': offset,
      }),
    );
  }

  Future<AdminUserDetail> loadUser(String userId) async {
    return AdminUserDetail.fromMap(
      await _call('admin_get_user', {'p_user_id': userId}),
    );
  }

  Future<void> setUserSuspended({
    required String userId,
    required bool suspended,
    String reason = '',
  }) async {
    await _call('admin_set_user_suspended', {
      'p_user_id': userId,
      'p_suspended': suspended,
      'p_reason': reason.trim(),
    });
  }

  Future<AdminReportsPage> loadReports({
    String status = 'all',
    String search = '',
    int limit = 20,
    int offset = 0,
  }) async {
    return AdminReportsPage.fromMap(
      await _call('admin_list_reports', {
        'p_status': status,
        'p_search': search.trim(),
        'p_limit': limit,
        'p_offset': offset,
      }),
    );
  }

  Future<Map<String, dynamic>> updateReport({
    required String reportId,
    required String status,
    String note = '',
  }) {
    return _call('admin_update_report', {
      'p_report_id': reportId,
      'p_status': status,
      'p_note': note.trim(),
    });
  }

  Future<void> deletePost(String postId) async {
    await _call('admin_delete_post', {'p_post_id': postId});
  }
}
