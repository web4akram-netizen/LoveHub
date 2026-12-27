import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../../core/widgets/spinning_refresh_button.dart';
import '../utils/admin_repository.dart';
import '../widgets/admin_widgets.dart';
import 'admin_user_detail_screen.dart';

/// Admin control center. Only reachable from My Profile for the admin email,
/// and every action is authorised server-side by Supabase RPCs.
class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  final _repo = AdminRepository();
  final _overviewKey = GlobalKey<_OverviewTabState>();
  final _usersKey = GlobalKey<_UsersTabState>();
  final _reportsKey = GlobalKey<_ReportsTabState>();
  int _tab = 0;
  bool _refreshing = false;

  Future<void> _refreshCurrent() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      switch (_tab) {
        case 0:
          await _overviewKey.currentState?.reload();
          break;
        case 1:
          await _usersKey.currentState?.reload();
          break;
        case 2:
          await _reportsKey.currentState?.reload();
          break;
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 12, 6),
                child: Row(
                  children: [
                    HeaderIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      onTap: () => Navigator.of(context).maybePop(),
                      tooltip: 'Back',
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: AppGradients.primarySoft,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withOpacity(0.36),
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.admin_panel_settings_rounded,
                        size: 20,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Admin Panel',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          Text(
                            'LoveHub control center',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SpinningRefreshButton(
                      spinning: _refreshing,
                      onTap: _refreshCurrent,
                      tooltip: 'Refresh admin data',
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh.withOpacity(0.8),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      _AdminTabButton(
                        icon: Icons.dashboard_rounded,
                        label: 'Overview',
                        selected: _tab == 0,
                        onTap: () => setState(() => _tab = 0),
                      ),
                      _AdminTabButton(
                        icon: Icons.people_alt_rounded,
                        label: 'Users',
                        selected: _tab == 1,
                        onTap: () => setState(() => _tab = 1),
                      ),
                      _AdminTabButton(
                        icon: Icons.flag_rounded,
                        label: 'Reports',
                        selected: _tab == 2,
                        onTap: () => setState(() => _tab = 2),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: IndexedStack(
                  index: _tab,
                  children: [
                    _OverviewTab(key: _overviewKey, repo: _repo),
                    _UsersTab(key: _usersKey, repo: _repo),
                    _ReportsTab(key: _reportsKey, repo: _repo),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdminTabButton extends StatelessWidget {
  const _AdminTabButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          decoration: BoxDecoration(
            gradient: selected ? AppGradients.primarySoft : null,
            borderRadius: BorderRadius.circular(12),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: AppColors.primary.withOpacity(0.32),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                      spreadRadius: -2,
                    ),
                  ]
                : const [],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? Colors.white : AppColors.textMuted,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? Colors.white : AppColors.textSecondary,
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _adminFriendlyError(Object error) {
  if (error is AdminAccessException) return error.message;
  if (error is AdminActionException) return error.toString();
  if (error is PostgrestException) {
    final code = error.code ?? '';
    if (code == 'PGRST202' || code == '42883' || code == '42P01') {
      return 'Admin Panel needs the latest database update. Please try again after the update is applied.';
    }
    if (code == '42501') return 'Admin access required.';
    if (error.message.toLowerCase().contains('permission denied')) {
      return 'Admin access required.';
    }
  }
  return 'Could not reach LoveHub servers. Check your connection and retry.';
}

class _OverviewTab extends StatefulWidget {
  const _OverviewTab({super.key, required this.repo});

  final AdminRepository repo;

  @override
  State<_OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends State<_OverviewTab>
    with AutomaticKeepAliveClientMixin {
  AdminOverview? _overview;
  bool _loading = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    setState(() {
      _loading = _overview == null;
      _error = null;
    });
    try {
      final overview = await widget.repo.loadOverview();
      if (!mounted) return;
      setState(() => _overview = overview);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _adminFriendlyError(error));
      if (_overview != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(_adminFriendlyError(error))),
          );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading && _overview == null) {
      return const AdminLoadingView(label: 'Loading overview...');
    }
    final overview = _overview;
    if (overview == null) {
      return RefreshIndicator(
        onRefresh: reload,
        color: AppColors.primary,
        backgroundColor: AppColors.surfaceHigh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 70),
            EmptyState(
              icon: Icons.admin_panel_settings_outlined,
              title: 'Overview unavailable',
              message: _error ?? 'Could not load admin overview.',
              actionLabel: 'Retry',
              onAction: reload,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: reload,
      color: AppColors.primary,
      backgroundColor: AppColors.surfaceHigh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          if (_error != null)
            AdminErrorBanner(message: _error!, onRetry: reload),
          GlassCard(
            padding: const EdgeInsets.all(16),
            radius: 22,
            gradient: AppGradients.cardElevated,
            borderColor: AppColors.primary.withOpacity(0.34),
            child: Row(
              children: [
                      AdminIconBadge(
                  icon: Icons.shield_rounded,
                  color: AppColors.accent,
                  size: 46,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                            Text(
                        'Welcome, Admin',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${overview.onlineUsers} online right now • '
                        '${overview.newUsers7d} joined in 7 days',
                        style:       TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11.5,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 5),
                      AdminStatusPill(
                        label: 'v${overview.latestVersion.isEmpty ? '—' : overview.latestVersion} live',
                        color: AppColors.success,
                        icon: Icons.verified_rounded,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionLabel('People'),
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: 112,
            ),
            children: [
              AdminStatCard(
                icon: Icons.people_alt_rounded,
                label: 'Total users',
                value: '${overview.totalUsers}',
                color: AppColors.primaryLight,
              ),
              AdminStatCard(
                icon: Icons.circle,
                label: 'Online now',
                value: '${overview.onlineUsers}',
                color: AppColors.success,
              ),
              AdminStatCard(
                icon: Icons.verified_user_rounded,
                label: 'Verified emails',
                value: '${overview.verifiedUsers}',
                color: AppColors.accent,
              ),
              AdminStatCard(
                icon: Icons.block_rounded,
                label: 'Suspended',
                value: '${overview.suspendedUsers}',
                color: AppColors.error,
              ),
            ],
          ),
          const SizedBox(height: 18),
          const SectionLabel('Content & Activity'),
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: 112,
            ),
            children: [
              AdminStatCard(
                icon: Icons.dynamic_feed_rounded,
                label: 'Posts',
                value: '${overview.totalPosts}',
                color: AppColors.accent,
              ),
              AdminStatCard(
                icon: Icons.favorite_rounded,
                label: 'Likes',
                value: '${overview.totalLikes}',
                color: AppColors.primaryLight,
              ),
              AdminStatCard(
                icon: Icons.bookmark_rounded,
                label: 'Saved posts',
                value: '${overview.totalSaved}',
                color: AppColors.warning,
              ),
              AdminStatCard(
                icon: Icons.forum_rounded,
                label: 'Messages',
                value: '${overview.totalMessages}',
                color: AppColors.purple,
              ),
              AdminStatCard(
                icon: Icons.people_outline_rounded,
                label: 'Connections',
                value: '${overview.totalConnections}',
                color: AppColors.success,
              ),
              AdminStatCard(
                icon: Icons.hourglass_top_rounded,
                label: 'Pending requests',
                value: '${overview.pendingConnections}',
                color: AppColors.warning,
              ),
            ],
          ),
          const SizedBox(height: 18),
          const SectionLabel('Safety'),
          Row(
            children: [
              Expanded(
                child: AdminStatCard(
                  icon: Icons.flag_rounded,
                  label: 'Open reports',
                  value: '${overview.openReports}',
                  color: AppColors.warning,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AdminStatCard(
                  icon: Icons.fact_check_rounded,
                  label: 'Reviewed / resolved',
                  value:
                      '${overview.reviewedReports + overview.resolvedReports}',
                  color: AppColors.success,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const SectionLabel('Most reported'),
          if (overview.topReported.isEmpty)
            GlassCard(
              padding: const EdgeInsets.all(16),
              radius: 18,
              child: Row(
                children:       [
                  Icon(Icons.verified_rounded, color: AppColors.success, size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No reports yet. The community is calm and safe.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            for (final user in overview.topReported) ...[
              _TopReportedTile(user: user),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

class _TopReportedTile extends StatelessWidget {
  const _TopReportedTile({required this.user});

  final AdminTopReportedUser user;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      radius: 18,
      onTap: () {
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => AdminUserDetailScreen(userId: user.userId),
          ),
        );
      },
      child: Row(
        children: [
          AvatarCircle(
            name: user.displayName,
            imageUrl: user.avatarUrl,
            radius: 21,
            showRing: false,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:       TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  user.email.isEmpty ? 'Email hidden' : user.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:       TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    AdminStatusPill(
                      label: '${user.reportCount} reports',
                      color: AppColors.warning,
                    ),
                    AdminStatusPill(
                      label: '${user.openCount} open',
                      color: AppColors.primaryLight,
                    ),
                    if (user.isSuspended)
                            AdminStatusPill(
                        label: 'Suspended',
                        color: AppColors.error,
                      ),
                  ],
                ),
              ],
            ),
          ),
                Icon(
            Icons.chevron_right_rounded,
            color: AppColors.textMuted,
            size: 20,
          ),
        ],
      ),
    );
  }
}

class _UsersTab extends StatefulWidget {
  const _UsersTab({super.key, required this.repo});

  final AdminRepository repo;

  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab>
    with AutomaticKeepAliveClientMixin {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _debounce;
  String _filter = 'all';
  List<AdminUser> _users = [];
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  static const _filters = <({String value, String label})>[
    (value: 'all', label: 'All'),
    (value: 'online', label: 'Online'),
    (value: 'new', label: 'New'),
    (value: 'verified', label: 'Verified'),
    (value: 'unverified', label: 'Unverified'),
    (value: 'reported', label: 'Reported'),
    (value: 'suspended', label: 'Suspended'),
  ];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_loading &&
        !_loadingMore &&
        _users.length < _total &&
        _scrollController.position.pixels >
            _scrollController.position.maxScrollExtent - 220) {
      _loadMore();
    }
  }

  Future<void> reload() async {
    _debounce?.cancel();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.repo.loadUsers(
        search: _searchController.text,
        filter: _filter,
        limit: 30,
        offset: 0,
      );
      if (!mounted) return;
      setState(() {
        _users = page.users;
        _total = page.total;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _adminFriendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _users.length >= _total) return;
    setState(() => _loadingMore = true);
    try {
      final page = await widget.repo.loadUsers(
        search: _searchController.text,
        filter: _filter,
        limit: 30,
        offset: _users.length,
      );
      if (!mounted) return;
      setState(() {
        final existing = {for (final user in _users) user.id};
        _users = [
          ..._users,
          for (final user in page.users)
            if (!existing.contains(user.id)) user,
        ];
        _total = page.total;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Could not load more users. Retry.')),
          );
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _onSearchChanged(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), reload);
  }

  Future<void> _openUser(AdminUser user) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AdminUserDetailScreen(
          userId: user.id,
          initialUser: user,
        ),
      ),
    );
    if (mounted) await reload();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
          child: TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            textInputAction: TextInputAction.search,
            style:       TextStyle(
              color: AppColors.textPrimary,
              fontSize: 13.5,
            ),
            decoration: InputDecoration(
              hintText: 'Search by name, email or user ID',
              hintStyle:       TextStyle(
                color: AppColors.textMuted,
                fontSize: 13,
              ),
              prefixIcon:       Icon(
                Icons.search_rounded,
                color: AppColors.accent,
                size: 20,
              ),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      icon:       Icon(
                        Icons.close_rounded,
                        color: AppColors.textMuted,
                        size: 18,
                      ),
                      onPressed: () {
                        _searchController.clear();
                        reload();
                      },
                    ),
              filled: true,
              fillColor: AppColors.surfaceHigh.withOpacity(0.75),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide:       BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide:       BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(
                  color: AppColors.primary.withOpacity(0.65),
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            itemCount: _filters.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final item = _filters[index];
              return AdminFilterChip(
                label: item.label,
                selected: _filter == item.value,
                onTap: () {
                  if (_filter == item.value) return;
                  setState(() => _filter = item.value);
                  reload();
                },
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
          child: Row(
            children: [
              Text(
                _loading
                    ? 'Searching...'
                    : '$_total ${_total == 1 ? 'user' : 'users'} found',
                style:       TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildList()),
      ],
    );
  }

  Widget _buildList() {
    if (_loading && _users.isEmpty) {
      return const AdminLoadingView(label: 'Loading users...');
    }
    if (_error != null && _users.isEmpty) {
      return RefreshIndicator(
        onRefresh: reload,
        color: AppColors.primary,
        backgroundColor: AppColors.surfaceHigh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 60),
            EmptyState(
              icon: Icons.people_outline_rounded,
              title: 'Users unavailable',
              message: _error!,
              actionLabel: 'Retry',
              onAction: reload,
            ),
          ],
        ),
      );
    }
    if (_users.isEmpty) {
      return RefreshIndicator(
        onRefresh: reload,
        color: AppColors.primary,
        backgroundColor: AppColors.surfaceHigh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 60),
            EmptyState(
              icon: Icons.person_search_rounded,
              title: 'No users found',
              message: 'Try a different search or filter.',
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: reload,
      color: AppColors.primary,
      backgroundColor: AppColors.surfaceHigh,
      child: ListView.builder(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        itemCount: _users.length + (_users.length < _total ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _users.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: _loadingMore
                    ?       SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: AppColors.primary,
                        ),
                      )
                    : TextButton(
                        onPressed: _loadMore,
                        child: const Text('Load more users'),
                      ),
              ),
            );
          }
          final user = _users[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _UserListTile(user: user, onTap: () => _openUser(user)),
          );
        },
      ),
    );
  }
}

class _UserListTile extends StatelessWidget {
  const _UserListTile({required this.user, required this.onTap});

  final AdminUser user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
      radius: 18,
      onTap: onTap,
      child: Row(
        children: [
          AvatarCircle(
            name: user.displayName,
            imageUrl: user.avatarUrl,
            radius: 23,
            showRing: false,
            showOnline: user.isOnline,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        user.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:       TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (user.isEmailVerified) ...[
                      const SizedBox(width: 4),
                            Icon(
                        Icons.verified_rounded,
                        size: 14,
                        color: AppColors.accent,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  user.email.isEmpty ? 'Email hidden' : user.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:       TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,height: 1.25,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  children: [
                    if (user.isOnline)
                            AdminStatusPill(
                        label: 'Online',
                        color: AppColors.success,
                      ),
                    if (user.isSuspended)
                            AdminStatusPill(
                        label: 'Suspended',
                        color: AppColors.error,
                      ),
                    AdminStatusPill(
                      label: user.locationSummary,
                      color: AppColors.primaryLight,
                    ),
                    if (user.reportsCount > 0)
                      AdminStatusPill(
                        label: '${user.reportsCount} reports',
                        color: AppColors.warning,
                      ),
                  ],
                ),
              ],
            ),
          ),
                Icon(
            Icons.chevron_right_rounded,
            color: AppColors.textMuted,
            size: 20,
          ),
        ],
      ),
    );
  }
}

class _ReportsTab extends StatefulWidget {
  const _ReportsTab({super.key, required this.repo});

  final AdminRepository repo;

  @override
  State<_ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<_ReportsTab>
    with AutomaticKeepAliveClientMixin {
  final _searchController = TextEditingController();
  Timer? _debounce;
  String _status = 'all';
  List<AdminReport> _reports = [];
  Map<String, int> _counts = const {};
  int _total = 0;
  bool _loading = true;
  String? _error;
  final Set<String> _busyIds = {};

  static const _statuses = <String>[
    'all',
    'open',
    'reviewed',
    'resolved',
    'dismissed',
  ];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> reload() async {
    _debounce?.cancel();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.repo.loadReports(
        status: _status,
        search: _searchController.text,
      );
      if (!mounted) return;
      setState(() {
        _reports = page.reports;
        _counts = page.counts;
        _total = page.total;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _adminFriendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearchChanged(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), reload);
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'all':
        return 'All (${_counts['all'] ?? 0})';
      case 'open':
        return 'Open (${_counts['open'] ?? 0})';
      case 'reviewed':
        return 'Reviewed (${_counts['reviewed'] ?? 0})';
      case 'resolved':
        return 'Resolved (${_counts['resolved'] ?? 0})';
      case 'dismissed':
        return 'Dismissed (${_counts['dismissed'] ?? 0})';
      default:
        return status;
    }
  }

  Future<void> _openReportActions(AdminReport report) async {
    if (_busyIds.contains(report.id)) return;
    final result = await showModalBottomSheet<_ReportAction>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.6),
      builder: (_) => _ReportActionsSheet(report: report),
    );
    if (result == null || !mounted) return;
    if (result.openUser) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => AdminUserDetailScreen(
            userId: report.reportedId,
            initialName: report.reportedDisplayName,
          ),
        ),
      );
      if (mounted) await reload();
      return;
    }
    if (result.status == null) return;
    setState(() => _busyIds.add(report.id));
    try {
      await widget.repo.updateReport(
        reportId: report.id,
        status: result.status!,
        note: result.note ?? '',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Report marked ${result.status}.',
            ),
          ),
        );
      await reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(_adminFriendlyError(error))));
    } finally {
      if (mounted) setState(() => _busyIds.remove(report.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
          child: TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            style:       TextStyle(
              color: AppColors.textPrimary,
              fontSize: 13.5,
            ),
            decoration: InputDecoration(
              hintText: 'Search reports, users or emails',
              hintStyle:       TextStyle(
                color: AppColors.textMuted,
                fontSize: 13,
              ),
              prefixIcon:       Icon(
                Icons.search_rounded,
                color: AppColors.accent,
                size: 20,
              ),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      icon:       Icon(
                        Icons.close_rounded,
                        color: AppColors.textMuted,
                        size: 18,
                      ),
                      onPressed: () {
                        _searchController.clear();
                        reload();
                      },
                    ),
              filled: true,
              fillColor: AppColors.surfaceHigh.withOpacity(0.75),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide:       BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide:       BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(
                  color: AppColors.primary.withOpacity(0.65),
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            itemCount: _statuses.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final status = _statuses[index];
              return AdminFilterChip(
                label: _statusLabel(status),
                selected: _status == status,
                onTap: () {
                  if (_status == status) return;
                  setState(() => _status = status);
                  reload();
                },
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
          child: Row(
            children: [
              Text(
                _loading
                    ? 'Loading reports...'
                    : '$_total ${_total == 1 ? 'report' : 'reports'} found',
                style:       TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildList()),
      ],
    );
  }

  Widget _buildList() {
    if (_loading && _reports.isEmpty) {
      return const AdminLoadingView(label: 'Loading reports...');
    }
    if (_error != null && _reports.isEmpty) {
      return RefreshIndicator(
        onRefresh: reload,
        color: AppColors.primary,
        backgroundColor: AppColors.surfaceHigh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 60),
            EmptyState(
              icon: Icons.flag_outlined,
              title: 'Reports unavailable',
              message: _error!,
              actionLabel: 'Retry',
              onAction: reload,
            ),
          ],
        ),
      );
    }
    if (_reports.isEmpty) {
      return RefreshIndicator(
        onRefresh: reload,
        color: AppColors.primary,
        backgroundColor: AppColors.surfaceHigh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 60),
            EmptyState(
              icon: Icons.verified_user_rounded,
              title: 'No reports here',
              message: 'Nothing matches this status or search.',
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: reload,
      color: AppColors.primary,
      backgroundColor: AppColors.surfaceHigh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        itemCount: _reports.length,
        itemBuilder: (context, index) {
          final report = _reports[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _ReportCard(
              report: report,
              busy: _busyIds.contains(report.id),
              onTap: () => _openReportActions(report),
            ),
          );
        },
      ),
    );
  }
}

class _ReportAction {
  const _ReportAction.update(this.status, this.note) : openUser = false;
  const _ReportAction.openReportedUser()
      : status = null,
        note = null,
        openUser = true;

  final String? status;
  final String? note;
  final bool openUser;
}

class _ReportActionsSheet extends StatefulWidget {
  const _ReportActionsSheet({required this.report});

  final AdminReport report;

  @override
  State<_ReportActionsSheet> createState() => _ReportActionsSheetState();
}

class _ReportActionsSheetState extends State<_ReportActionsSheet> {
  late final TextEditingController _noteController;
  late String _status;

  @override
  void initState() {
    super.initState();
    _noteController = TextEditingController(text: widget.report.adminNote);
    _status = widget.report.status;
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    return Container(
      decoration:       BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            12,
            18,
            16 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                          AdminIconBadge(
                      icon: Icons.flag_rounded,
                      color: AppColors.warning,
                      size: 38,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                                Text(
                            'Report actions',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Against ${report.reportedDisplayName} • '
                            '${adminFormatDateTime(report.createdAt)}',
                            style:       TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                          AdminStatusPill(
                      label: 'Report',
                      color: AppColors.primaryLight,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh.withOpacity(0.7),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    report.reason.isEmpty
                        ? 'No reason was provided.'
                        : report.reason,
                    style:       TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Reporter: ${report.reporterDisplayName}'
                  '${report.reporterEmail.isEmpty ? '' : ' (${report.reporterEmail})'}',
                  style:       TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final status in const [
                      'open',
                      'reviewed',
                      'resolved',
                      'dismissed',
                    ])
                      AdminFilterChip(
                        label: switch (status) {
                          'open' => 'Open',
                          'reviewed' => 'Reviewed',
                          'resolved' => 'Resolved',
                          _ => 'Dismissed',
                        },
                        selected: _status == status,
                        onTap: () => setState(() => _status = status),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _noteController,
                  maxLines: 2,
                  style:       TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Admin note (optional)',
                    hintStyle:       TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                    ),
                    filled: true,
                    fillColor: AppColors.surfaceHigh.withOpacity(0.75),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide:
                                BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide:
                                BorderSide(color: AppColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: AppColors.primary.withOpacity(0.65),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                GradientButton(
                  label: 'View reported user',
                  icon: Icons.person_rounded,
                  onPressed: () => Navigator.of(context).pop(
                    const _ReportAction.openReportedUser(),
                  ),
                  height: 46,
                  fontSize: 13.5,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                          foregroundColor: AppColors.textSecondary,
                          side:       BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(
                          _ReportAction.update(
                            _status,
                            _noteController.text.trim(),
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: const Text('Save decision'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.report,
    required this.busy,
    required this.onTap,
  });

  final AdminReport report;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = adminReportStatusColor(report.status);
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(13, 12, 12, 12),
      radius: 18,
      onTap: busy ? null : onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AdminStatusPill(
                label: report.statusLabel,
                color: color,
              ),
              const Spacer(),
              Text(
                adminFormatDateTime(report.createdAt),
                style:       TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 10.5,
                ),
              ),
              if (busy) ...[
                const SizedBox(width: 6),
                      SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 9),
          Text(
            report.reason.isEmpty ? 'No reason provided.' : report.reason,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style:       TextStyle(
              color: AppColors.textPrimary,
              fontSize: 13,
              height: 1.42,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              AvatarCircle(
                name: report.reportedDisplayName,
                imageUrl: report.reportedAvatarUrl,
                radius: 15,
                showRing: false,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      report.reportedDisplayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:       TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Reported by ${report.reporterDisplayName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:       TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
              AdminStatusPill(
                label: '${report.reportedReportsCount} total',
                color: report.reportedSuspended
                    ? AppColors.error
                    : AppColors.textSecondary,
              ),
              const SizedBox(width: 4),
                    Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMuted,
                size: 19,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
