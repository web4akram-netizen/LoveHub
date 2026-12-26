import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../utils/admin_repository.dart';
import '../widgets/admin_widgets.dart';

/// Full user dossier for admins: location, profile details, activity and
/// moderation controls (suspend / restore, inspect reports, delete posts).
class AdminUserDetailScreen extends StatefulWidget {
  const AdminUserDetailScreen({
    super.key,
    required this.userId,
    this.initialUser,
    this.initialName = '',
  });

  final String userId;
  final AdminUser? initialUser;
  final String initialName;

  @override
  State<AdminUserDetailScreen> createState() => _AdminUserDetailScreenState();
}

class _AdminUserDetailScreenState extends State<AdminUserDetailScreen> {
  final _repo = AdminRepository();
  AdminUserDetail? _detail;
  bool _loading = true;
  bool _acting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _detail == null && widget.initialUser == null;
      _error = null;
    });
    try {
      final detail = await _repo.loadUser(widget.userId);
      if (!mounted) return;
      setState(() => _detail = detail);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _friendlyError(Object error) {
    if (error is AdminAccessException) return error.message;
    if (error is AdminActionException) return error.toString();
    return 'Could not load this user. Check your connection and retry.';
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggleSuspension(AdminUser user) async {
    if (_acting) return;
    final suspend = !user.isSuspended;
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _SuspendDialog(
        suspend: suspend,
        displayName: user.displayName,
        initialReason: user.suspendedReason,
      ),
    );
    if (reason == null || !mounted) return;

    setState(() => _acting = true);
    try {
      await _repo.setUserSuspended(
        userId: user.id,
        suspended: suspend,
        reason: reason.trim(),
      );
      if (!mounted) return;
      _showSnack(
        suspend
            ? '${user.displayName} is now suspended.'
            : '${user.displayName} can use LoveHub again.',
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      _showSnack(
        error is AdminActionException || error is AdminAccessException
            ? error.toString()
            : _friendlyError(error),
      );
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _deletePost(AdminPost post) async {
    if (_acting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: AppColors.primary.withOpacity(0.32)),
        ),
        title: const Text('Delete this post?'),
        content: const Text(
          'The post, its likes, comments and saves will be permanently '
          'removed. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete post'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _acting = true);
    try {
      await _repo.deletePost(post.id);
      if (!mounted) return;
      _showSnack('Post deleted.');
      await _load();
    } catch (error) {
      if (!mounted) return;
      _showSnack(
        error is AdminActionException || error is AdminAccessException
            ? error.toString()
            : 'Could not delete this post. Please retry.',
      );
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = _detail?.user ?? widget.initialUser;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 12, 4),
                child: Row(
                  children: [
                    HeaderIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      onTap: () => Navigator.of(context).maybePop(),
                      tooltip: 'Back',
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'User Details',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            user?.displayName ?? widget.initialName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    HeaderIconButton(
                      icon: Icons.refresh_rounded,
                      onTap: _load,
                      tooltip: 'Refresh user details',
                    ),
                  ],
                ),
              ),
              Expanded(child: _buildBody(user)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(AdminUser? user) {
    if (user == null) {
      if (_loading) {
        return const AdminLoadingView(label: 'Loading user details...');
      }
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 70),
          EmptyState(
            icon: Icons.person_off_rounded,
            title: 'User unavailable',
            message: _error ?? 'Could not load this user.',
            actionLabel: 'Retry',
            onAction: _load,
          ),
        ],
      );
    }

    final detail = _detail;
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.primary,
      backgroundColor: AppColors.surfaceHigh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),
        children: [
          if (_error != null)
            AdminErrorBanner(message: _error!, onRetry: _load),
          _buildHero(user),
          const SizedBox(height: 14),
          if (user.isSuspended) ...[
            GlassCard(
              padding: const EdgeInsets.all(13),
              radius: 18,
              gradient: AppGradients.card,
              borderColor: AppColors.error.withOpacity(0.45),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.block_rounded,
                    color: AppColors.error,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Account suspended',
                          style: TextStyle(
                            color: Color(0xFFFFB3C1),
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${user.suspendedReason.isEmpty ? 'No reason recorded.' : user.suspendedReason}'
                          '${user.suspendedAt == null ? '' : '\nSince ${adminFormatDateTime(user.suspendedAt)}'}',
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          GradientButton(
            label: _acting
                ? 'Please wait...'
                : user.isSuspended
                    ? 'Restore Account'
                    : 'Suspend Account',
            icon: user.isSuspended
                ? Icons.lock_open_rounded
                : Icons.block_rounded,
            onPressed: _acting ? null : () => _toggleSuspension(user),
            height: 48,
            fontSize: 14,
          ),
          if (detail == null && _loading) ...[
            const SizedBox(height: 16),
            const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          const SectionLabel('Account'),
          GlassCard(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            radius: 18,
            child: Column(
              children: [
                AdminDetailRow(
                  icon: Icons.badge_rounded,
                  label: 'User ID',
                  value: user.id,
                ),
                AdminDetailRow(
                  icon: Icons.alternate_email_rounded,
                  label: 'Email',
                  value: user.email.isEmpty ? 'Not available' : user.email,
                ),
                AdminDetailRow(
                  icon: Icons.verified_user_rounded,
                  label: 'Email status',
                  value: user.isEmailVerified ? 'Verified' : 'Unverified',
                  valueColor: user.isEmailVerified
                      ? AppColors.success
                      : AppColors.warning,
                ),
                AdminDetailRow(
                  icon: Icons.cake_rounded,
                  label: 'Age / Gender',
                  value: '${user.age == null ? 'Not shared' : '${user.age} yrs'}'
                      ' • ${user.genderLabel}',
                ),
                AdminDetailRow(
                  icon: Icons.login_rounded,
                  label: 'Joined',
                  value: adminFormatDateTime(user.createdAt),
                ),
                AdminDetailRow(
                  icon: Icons.timelapse_rounded,
                  label: 'Last active',
                  value: adminFormatDateTime(user.lastActiveAt),
                  valueColor:
                      user.isOnline ? AppColors.success : AppColors.textPrimary,
                ),
                AdminDetailRow(
                  icon: Icons.schedule_rounded,
                  label: 'Online now',
                  value: user.isOnline ? 'Yes' : 'No',
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionLabel('Location'),
          GlassCard(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            radius: 18,
            child: Column(
              children: [
                AdminDetailRow(
                  icon: Icons.location_on_rounded,
                  label: 'Area',
                  value: user.locationSummary,
                ),
                AdminDetailRow(
                  icon: Icons.gps_fixed_rounded,
                  label: 'Coordinates',
                  value: user.coordinatesLabel,
                ),
                AdminDetailRow(
                  icon: Icons.my_location_rounded,
                  label: 'Current city',
                  value: user.currentCity.trim().isEmpty
                      ? 'Not shared'
                      : user.currentCity,
                ),
                AdminDetailRow(
                  icon: Icons.home_rounded,
                  label: 'Hometown',
                  value: user.hometown.trim().isEmpty
                      ? 'Not shared'
                      : user.hometown,
                ),
                AdminDetailRow(
                  icon: Icons.visibility_off_rounded,
                  label: 'Privacy',
                  value: user.hideApproximateDistance
                      ? 'Distance hidden by user'
                      : 'Distance visible to others',
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionLabel('Profile Details'),
          GlassCard(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            radius: 18,
            child: Column(
              children: [
                AdminDetailRow(
                  icon: Icons.notes_rounded,
                  label: 'Bio',
                  value: user.bio.trim().isEmpty ? 'No bio' : user.bio,
                ),
                AdminDetailRow(
                  icon: Icons.work_rounded,
                  label: 'Work',
                  value: [
                    if (user.jobTitle.trim().isNotEmpty) user.jobTitle.trim(),
                    if (user.company.trim().isNotEmpty) user.company.trim(),
                  ].join(' • ').isEmpty
                      ? 'Not shared'
                      : [
                          if (user.jobTitle.trim().isNotEmpty)
                            user.jobTitle.trim(),
                          if (user.company.trim().isNotEmpty)
                            user.company.trim(),
                        ].join(' • '),
                ),
                AdminDetailRow(
                  icon: Icons.payments_rounded,
                  label: 'Income',
                  value: user.incomeRange.trim().isEmpty
                      ? 'Not shared'
                      : user.incomeRange,
                ),
                AdminDetailRow(
                  icon: Icons.height_rounded,
                  label: 'Height / Weight',
                  value: '${user.heightCm == null ? '—' : '${user.heightCm} cm'}'
                      ' • ${user.weightKg == null ? '—' : '${user.weightKg} kg'}',
                ),
                AdminDetailRow(
                  icon: Icons.smoke_free_rounded,
                  label: 'Lifestyle',
                  value: [
                    user.smokingHabit.trim().isEmpty
                        ? 'Smoking not shared'
                        : 'Smoking: ${user.smokingHabit.trim()}',
                    user.drinkingHabit.trim().isEmpty
                        ? 'Drinking not shared'
                        : 'Drinking: ${user.drinkingHabit.trim()}',
                  ].join(' • '),
                ),
                if (user.hobbies.isNotEmpty)
                  AdminDetailRow(
                    icon: Icons.interests_rounded,
                    label: 'Hobbies',
                    value: user.hobbies.join(', '),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionLabel('Activity'),
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              mainAxisExtent: 82,
            ),
            children: [
              _CountTile(label: 'Posts', value: '${user.postsCount}'),
              _CountTile(
                label: 'Connections',
                value: '${user.connectionsCount}',
              ),
              _CountTile(label: 'Messages', value: '${user.messagesCount}'),
              _CountTile(label: 'Saved', value: '${user.savedCount}'),
              _CountTile(
                label: 'Reports against',
                value: '${user.reportsCount}',
              ),
              _CountTile(
                label: 'Open reports',
                value: '${user.openReportsCount}',
              ),
              _CountTile(
                label: 'Likes given',
                value: '${user.likesGivenCount}',
              ),
              _CountTile(
                label: 'Blocks made',
                value: '${user.blocksCount}',
              ),
              _CountTile(
                label: 'Reports sent',
                value: '${user.reportsCreatedCount}',
              ),
            ],
          ),
          const SizedBox(height: 20),
          SectionLabel('Reports against (${detail?.reportsAgainst.length ?? 0})'),
          if (detail == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: Text(
                  'Loading reports...',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ),
            )
          else if (detail.reportsAgainst.isEmpty)
            const _InlineEmpty(
              icon: Icons.verified_rounded,
              color: AppColors.success,
              text: 'No reports have been filed against this user.',
            )
          else
            for (final report in detail.reportsAgainst) ...[
              GlassCard(
                padding: const EdgeInsets.all(12),
                radius: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AdminStatusPill(
                          label: report.statusLabel,
                          color: adminReportStatusColor(report.status),
                        ),
                        const Spacer(),
                        Text(
                          adminFormatDateTime(report.createdAt),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      report.reason.isEmpty
                          ? 'No reason provided.'
                          : report.reason,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'By ${report.reporterDisplayName}'
                      '${report.reporterEmail.isEmpty ? '' : ' • ${report.reporterEmail}'}',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                    if (report.adminNote.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Admin note: ${report.adminNote}',
                        style: const TextStyle(
                          color: AppColors.accent,
                          fontSize: 11,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          const SizedBox(height: 20),
          SectionLabel('Recent posts (${detail?.recentPosts.length ?? 0})'),
          if (detail == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: Text(
                  'Loading posts...',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ),
            )
          else if (detail.recentPosts.isEmpty)
            const _InlineEmpty(
              icon: Icons.dynamic_feed_outlined,
              color: AppColors.accent,
              text: 'This user has not posted anything yet.',
            )
          else
            for (final post in detail.recentPosts) ...[
              GlassCard(
                padding: const EdgeInsets.all(12),
                radius: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      post.body.trim().isEmpty
                          ? 'Photo post'
                          : post.body.trim(),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12.5,
                        height: 1.42,
                      ),
                    ),
                    if (post.imageUrl.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      const AdminStatusPill(
                        label: 'Includes photo',
                        color: AppColors.primaryLight,
                        icon: Icons.image_rounded,
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.favorite_rounded,
                          size: 13,
                          color: AppColors.primary.withOpacity(0.85),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${post.likeCount}',
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            adminFormatDateTime(post.createdAt),
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 10.5,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _acting ? null : () => _deletePost(post),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.error,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 30),
                            textStyle: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 15,
                          ),
                          label: const Text('Delete'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  Widget _buildHero(AdminUser user) {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      radius: 22,
      gradient: AppGradients.cardElevated,
      borderColor: user.isSuspended
          ? AppColors.error.withOpacity(0.45)
          : AppColors.primary.withOpacity(0.32),
      child: Column(
        children: [
          Row(
            children: [
              AvatarCircle(
                name: user.displayName,
                imageUrl: user.avatarUrl,
                radius: 34,
                showOnline: user.isOnline,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      user.email.isEmpty ? 'Email hidden' : user.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: [
                        if (user.isOnline)
                          const AdminStatusPill(
                            label: 'Online',
                            color: AppColors.success,
                          ),
                        if (user.isSuspended)
                          const AdminStatusPill(
                            label: 'Suspended',
                            color: AppColors.error,
                          ),
                        AdminStatusPill(
                          label: user.isEmailVerified
                              ? 'Email verified'
                              : 'Email unverified',
                          color: user.isEmailVerified
                              ? AppColors.accent
                              : AppColors.warning,
                        ),
                        AdminStatusPill(
                          label: user.locationSummary,
                          color: AppColors.primaryLight,
                          icon: Icons.location_on_rounded,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InlineEmpty extends StatelessWidget {
  const _InlineEmpty({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withOpacity(0.55),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}


class _CountTile extends StatelessWidget {
  const _CountTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        gradient: AppGradients.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border.withOpacity(0.9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 19,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}


class _SuspendDialog extends StatefulWidget {
  const _SuspendDialog({
    required this.suspend,
    required this.displayName,
    required this.initialReason,
  });

  final bool suspend;
  final String displayName;
  final String initialReason;

  @override
  State<_SuspendDialog> createState() => _SuspendDialogState();
}

class _SuspendDialogState extends State<_SuspendDialog> {
  late final TextEditingController _reasonController;

  @override
  void initState() {
    super.initState();
    _reasonController = TextEditingController(text: widget.initialReason);
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final suspend = widget.suspend;
    return AlertDialog(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: AppColors.primary.withOpacity(0.32)),
      ),
      title: Text(
        suspend
            ? 'Suspend ${widget.displayName}?'
            : 'Restore this account?',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            suspend
                ? 'Suspended users cannot post, send messages, connect, '
                    'appear in Discover, or start new actions.'
                : 'This user will be able to use LoveHub normally again.',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          if (suspend) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _reasonController,
              maxLines: 2,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
              ),
              decoration: InputDecoration(
                hintText: 'Reason (optional, kept for admin records)',
                hintStyle: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                ),
                filled: true,
                fillColor: AppColors.surfaceHigh,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(
                    color: AppColors.primary.withOpacity(0.65),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_reasonController.text),
          style: FilledButton.styleFrom(
            backgroundColor: suspend ? AppColors.error : AppColors.success,
            foregroundColor: Colors.white,
          ),
          child: Text(suspend ? 'Suspend user' : 'Restore account'),
        ),
      ],
    );
  }
}
