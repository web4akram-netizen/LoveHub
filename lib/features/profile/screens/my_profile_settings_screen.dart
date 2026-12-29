import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/guards/auth_guard.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../../core/widgets/spinning_refresh_button.dart';
import '../../admin/screens/admin_panel_screen.dart';
import '../../admin/utils/admin_repository.dart';
import '../../connections/screens/connections_list_screen.dart';
import '../../notifications/widgets/notification_bell_button.dart';
import '../utils/profile_repository.dart';
import '../widgets/profile_skeleton.dart';
import 'blocked_users_screen.dart';
import 'chat_background_picker_screen.dart';
import 'edit_profile_screen.dart';
import 'font_picker_screen.dart';
import 'my_posts_screen.dart';
import 'saved_posts_screen.dart';
import 'taskbar_icons_picker_screen.dart';
import 'theme_picker_screen.dart';

class MyProfileSettingsScreen extends StatefulWidget {
  const MyProfileSettingsScreen({
    super.key,
    this.onOpenNotifications,
    this.unreadNotifications = 0,
  });

  final VoidCallback? onOpenNotifications;
  final int unreadNotifications;

  @override
  State<MyProfileSettingsScreen> createState() =>
      _MyProfileSettingsScreenState();
}

class _MyProfileSettingsScreenState extends State<MyProfileSettingsScreen> {
  final _repo = ProfileRepository();
  UserProfile? _profile;
  bool _loading = true;
  bool _updatingSetting = false;
  bool _deleting = false;
  String? _error;
  int? _connectionsCount;
  int? _postsCount;
  int? _blockedCount;
  int? _savedCount;

  bool get _isAdminEmail => AdminRepository.isAdminEmail(
        Supabase.instance.client.auth.currentUser?.email,
      );

  @override
  void initState() {
    super.initState();
    _load();
    _loadStats();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await _repo.loadMyProfile();
      if (!mounted) return;
      setState(() => _profile = profile);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not load your profile.');
      if (_profile != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Could not refresh profile. Please retry.'),
            ),
          );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<int?> _safeCount(Future<int> Function() loader) async {
    try {
      return await loader();
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadStats() async {
    final results = await Future.wait<int?>([
      _safeCount(_repo.loadSavedCount),
      _safeCount(_repo.loadPostsCount),
      _safeCount(_repo.loadBlockedCount),
      _safeCount(_repo.loadConnectionsCount),
    ]);
    if (!mounted) return;
    setState(() {
      _savedCount = results[0];
      _postsCount = results[1];
      _blockedCount = results[2];
      _connectionsCount = results[3];
    });
  }

  Future<void> _refreshAll() async {
    await Future.wait([_load(), _loadStats()]);
  }

  Future<void> _editProfile() async {
    final profile = _profile;
    if (profile == null) return;
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => EditProfileScreen(profile: profile)),
    );
    if (updated == true && mounted) await _load();
  }

  Future<void> _openBlockedUsers() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const BlockedUsersScreen()),
    );
    if (mounted) await _loadStats();
  }

  Future<void> _openConnections() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const ConnectionsListScreen()),
    );
    if (mounted) await _loadStats();
  }

  Future<void> _openSavedPosts() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const SavedPostsScreen()),
    );
    if (mounted) await _loadStats();
  }

  Future<void> _openMyPosts() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const MyPostsScreen()),
    );
    if (mounted) await _loadStats();
  }

  Future<void> _openThemes() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const ThemePickerScreen()),
    );
  }

  Future<void> _openFonts() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const FontPickerScreen()),
    );
  }

  Future<void> _openChatBackgrounds() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const ChatBackgroundPickerScreen()),
    );
  }

  Future<void> _openTaskbarIcons() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const TaskbarIconsPickerScreen()),
    );
  }

  Future<void> _openAdminPanel() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const AdminPanelScreen()),
    );
    if (mounted) await _refreshAll();
  }

  Future<void> _openHelp() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        Widget tip(IconData icon, String title, String body) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: AppColors.primary.withOpacity(0.28),
                      ),
                    ),
                    child: Icon(icon, size: 18, color: AppColors.accent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          body,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary.withOpacity(0.85),
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );

        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Report & Help',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                tip(
                  Icons.flag_outlined,
                  'Report a user',
                  'Open their profile and tap Report user. Our team reviews '
                      'every report.',
                ),
                tip(
                  Icons.block_outlined,
                  'Block someone',
                  'Block from any profile. They will no longer appear in '
                      'Discover, Feed, or Chat.',
                ),
                tip(
                  Icons.shield_outlined,
                  'Stay safe',
                  'Never share OTP codes, passwords, or money. LoveHub will '
                      'never ask for them in chat.',
                ),
                tip(
                  Icons.health_and_safety_outlined,
                  'Urgent safety',
                  'If you feel unsafe or threatened, contact your local '
                      'emergency services first.',
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _updateSetting({
    bool? showOnlineStatus,
    bool? hideApproximateDistance,
    bool? hideIncome,
    bool? hideExactWeight,
  }) async {
    final profile = _profile;
    if (profile == null || _updatingSetting) return;
    final previous = profile;

    setState(() {
      _updatingSetting = true;
      _profile = profile.copyWith(
        showOnlineStatus: showOnlineStatus,
        hideApproximateDistance: hideApproximateDistance,
        details: profile.details.copyWith(
          hideIncome: hideIncome,
          hideExactWeight: hideExactWeight,
        ),
      );
    });

    try {
      await _repo.updateSafetySetting(
        userId: profile.id,
        showOnlineStatus: showOnlineStatus,
        hideApproximateDistance: hideApproximateDistance,
        hideIncome: hideIncome,
        hideExactWeight: hideExactWeight,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _profile = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Could not update setting. Please retry.')),
      );
    } finally {
      if (mounted) setState(() => _updatingSetting = false);
    }
  }

  Future<void> _copyHandle(String handle) async {
    final label = handle.trim().isEmpty ? '' : '@${handle.trim()}';
    if (label.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: label));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('User ID copied.')));
  }

  Future<void> _logout() async {
    await Supabase.instance.client.auth.signOut();
    if (!mounted) return;
    AuthGuard.refresh(context);
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'This permanently removes your profile, posts, chats, and blocks. '
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || _deleting) return;

    setState(() => _deleting = true);
    try {
      await _repo.deleteAccount();
      if (!mounted) return;
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {
        // Session may already be invalidated by account deletion.
      }
      if (!mounted) return;
      AuthGuard.refresh(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not delete account. Please try again later.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              BrandHeader(
                title: 'My Profile & Settings',
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                actions: [
                  if (widget.onOpenNotifications != null)
                    NotificationBellButton(
                      unreadCount: widget.unreadNotifications,
                      onTap: widget.onOpenNotifications!,
                    ),
                  SpinningRefreshButton(
                    spinning: _loading,
                    onTap: _refreshAll,
                    tooltip: 'Refresh profile',
                  ),
                ],
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refreshAll,
                  color: AppColors.primary,
                  backgroundColor: AppColors.surfaceHigh,
                  child: _buildBody(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final profile = _profile;
    if (_error != null && profile == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 70),
          EmptyState(
            icon: Icons.person_off_outlined,
            title: 'Profile unavailable',
            message: _error!,
            actionLabel: 'Retry',
            onAction: _load,
          ),
        ],
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: _loading
          ? const ProfileSkeleton(
              key: ValueKey('my-profile-skeleton'),
              showStats: true,
            )
          : KeyedSubtree(
              key: const ValueKey('my-profile-content'),
              child: _buildContent(context, profile),
            ),
    );
  }

  Widget _buildContent(BuildContext context, UserProfile? profile) {
    final theme = Theme.of(context);

    if (profile == null) return const SizedBox.shrink();

    final name = profile.displayName;
    final bio = profile.bio.trim();
    final genderIcon = switch (profile.gender) {
      'female' => Icons.female_rounded,
      'male' => Icons.male_rounded,
      'other' => Icons.person_outline_rounded,
      _ => null,
    };
    final chipLabel = profile.age != null
        ? '${profile.age}'
        : (profile.genderLabel.isEmpty ? null : profile.genderLabel);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        GlassCard(
          padding: const EdgeInsets.all(16),
          radius: 22,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: _editProfile,
                    child: AvatarCircle(
                      name: name,
                      imageUrl: profile.avatarUrl,
                      radius: 34,
                      showOnline: profile.isOnline,
                      badge: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          gradient: AppGradients.primarySoft,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.background,
                            width: 2,
                          ),
                        ),
                        child: const Icon(
                          Icons.camera_alt_rounded,
                          size: 12,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 2),
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        if (profile.handle.trim().isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  profile.handleLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.accent,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              InkWell(
                                onTap: () => _copyHandle(profile.handle),
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Icon(
                                    Icons.copy_rounded,
                                    size: 14,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (chipLabel != null)
                              TagChip(label: chipLabel, icon: genderIcon),
                            if (profile.isOnline) const _OnlinePill(),
                          ],
                        ),
                        if (profile.email.isNotEmpty) ...[
                          const SizedBox(height: 7),
                          Text(
                            profile.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                bio.isEmpty
                    ? 'Add a short bio so people can get to know you.'
                    : bio,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: bio.isEmpty
                      ? AppColors.textMuted
                      : AppColors.textSecondary.withOpacity(0.9),
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _editProfile,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                  foregroundColor: AppColors.primaryLight,
                  backgroundColor: AppColors.primary.withOpacity(0.07),
                  side: BorderSide(
                    color: AppColors.primary.withOpacity(0.55),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                icon: const Icon(Icons.edit_outlined, size: 17),
                label: const Text('Edit Profile'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _StatTile(
                value: _savedCount?.toString() ?? '–',
                label: 'Saved',
                icon: Icons.bookmark_rounded,
                onTap: _openSavedPosts,
                highlighted: true,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatTile(
                value: _postsCount?.toString() ?? '–',
                label: 'Posts',
                icon: Icons.dynamic_feed_rounded,
                onTap: _openMyPosts,
                highlighted: true,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatTile(
                value: _blockedCount?.toString() ?? '–',
                label: 'Blocked',
                icon: Icons.block_rounded,
                onTap: _openBlockedUsers,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        GlassCard(
          padding: EdgeInsets.zero,
          radius: 20,
          onTap: _openConnections,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: AppColors.primary.withOpacity(0.28),
                    ),
                  ),
                  child: Icon(
                    Icons.people_alt_rounded,
                    size: 19,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Connections (${_connectionsCount ?? '–'})',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'View connected people and chat',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textMuted,
                          fontSize: 11.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppColors.textMuted,
                ),
              ],
            ),
          ),
        ),
        if (_isAdminEmail) ...[
          const SizedBox(height: 12),
          GlassCard(
            padding: EdgeInsets.zero,
            radius: 20,
            gradient: AppGradients.cardElevated,
            borderColor: AppColors.primary.withOpacity(0.45),
            onTap: _openAdminPanel,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      gradient: AppGradients.primarySoft,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withOpacity(0.38),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.admin_panel_settings_rounded,
                      size: 21,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'Admin Panel',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 7),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withOpacity(0.18),
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                                border: Border.all(
                                  color: AppColors.primary.withOpacity(0.4),
                                ),
                              ),
                              child: Text(
                                'ADMIN',
                                style: TextStyle(
                                  color: AppColors.chipText,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Users, locations, reports & account controls',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.textMuted,
                            fontSize: 11.5,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: AppColors.accent,
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        const SectionLabel('Appearance'),
        GlassCard(
          padding: EdgeInsets.zero,
          radius: 20,
          child: Column(
            children: [
              _SettingsTile(
                icon: Icons.palette_rounded,
                title: 'Theme',
                subtitle: 'Change colors and overall mood',
                onTap: _openThemes,
              ),
              const _MenuDivider(),
              _SettingsTile(
                icon: Icons.text_fields_rounded,
                title: 'Font',
                subtitle: 'Choose the font used across the app',
                onTap: _openFonts,
              ),
              const _MenuDivider(),
              _SettingsTile(
                icon: Icons.wallpaper_rounded,
                title: 'Chat Background',
                subtitle: 'Choose the image behind your chats',
                onTap: _openChatBackgrounds,
              ),
              const _MenuDivider(),
              _SettingsTile(
                icon: Icons.dashboard_customize_rounded,
                title: 'Taskbar Icons',
                subtitle: 'Change the bottom navigation icon style',
                onTap: _openTaskbarIcons,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const SectionLabel('Safety & Privacy'),
        GlassCard(
          padding: EdgeInsets.zero,
          radius: 20,
          child: Column(
            children: [
              _SettingSwitchRow(
                icon: Icons.online_prediction_outlined,
                title: 'Show online status',
                subtitle: 'Let others see when you are active',
                value: profile.showOnlineStatus,
                onChanged: _updatingSetting
                    ? null
                    : (value) => _updateSetting(showOnlineStatus: value),
              ),
              const _MenuDivider(),
              _SettingSwitchRow(
                icon: Icons.location_off_outlined,
                title: 'Hide approximate distance',
                subtitle: 'Show “Nearby” instead of distance in km',
                value: profile.hideApproximateDistance,
                onChanged: _updatingSetting
                    ? null
                    : (value) => _updateSetting(hideApproximateDistance: value),
              ),
              const _MenuDivider(),
              _SettingSwitchRow(
                icon: Icons.payments_outlined,
                title: 'Hide income range',
                subtitle: 'Keep income hidden from public profile & Discover',
                value: profile.hideIncome,
                onChanged: _updatingSetting
                    ? null
                    : (value) => _updateSetting(hideIncome: value),
              ),
              const _MenuDivider(),
              _SettingSwitchRow(
                icon: Icons.monitor_weight_outlined,
                title: 'Hide exact weight',
                subtitle: 'Show weight as hidden to other people',
                value: profile.hideExactWeight,
                onChanged: _updatingSetting
                    ? null
                    : (value) => _updateSetting(hideExactWeight: value),
              ),
              const _MenuDivider(),
              _SettingsTile(
                icon: Icons.block_outlined,
                title: 'Blocked Users',
                subtitle: _blockedCount == null
                    ? 'Manage your blocked accounts'
                    : 'Manage $_blockedCount blocked '
                        '${_blockedCount == 1 ? 'account' : 'accounts'}',
                onTap: _openBlockedUsers,
              ),
              const _MenuDivider(),
              _SettingsTile(
                icon: Icons.help_outline_rounded,
                title: 'Report & Help',
                subtitle: 'Report harassment or get support',
                onTap: _openHelp,
              ),
              const _MenuDivider(),
              _SettingsTile(
                icon: Icons.delete_outline_rounded,
                title: _deleting ? 'Deleting account...' : 'Delete Account',
                subtitle: 'Permanently remove your profile and data',
                danger: true,
                onTap: _deleting ? null : _deleteAccount,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: _logout,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            foregroundColor: AppColors.error,
            backgroundColor: AppColors.error.withOpacity(0.06),
            side: BorderSide(color: AppColors.error.withOpacity(0.55)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
            textStyle: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          icon: const Icon(Icons.logout_rounded, size: 18),
          label: const Text('Log Out'),
        ),
        const SizedBox(height: 14),
        Center(
          child: Text(
            'LoveHub • Be kind, stay safe',
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.textMuted.withOpacity(0.8),
              fontSize: 10.5,
              letterSpacing: 0.4,
            ),
          ),
        ),
      ],
    );
  }
}

class _OnlinePill extends StatelessWidget {
  const _OnlinePill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.success.withOpacity(0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.success.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 7, color: AppColors.success),
          SizedBox(width: 4),
          Text(
            'Online',
            style: TextStyle(
              color: AppColors.success,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.value,
    required this.label,
    this.icon,
    this.onTap,
    this.highlighted = false,
  });

  final String value;
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: onTap != null,
      label: '$label $value',
      child: GlassCard(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
        radius: 18,
        onTap: onTap,
        gradient: highlighted ? AppGradients.cardElevated : null,
        borderColor: highlighted ? AppColors.primary.withOpacity(0.42) : null,
        child: Column(
          children: [
            if (icon != null) ...[
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(
                    highlighted ? 0.22 : 0.12,
                  ),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: AppColors.primary.withOpacity(
                      highlighted ? 0.45 : 0.22,
                    ),
                  ),
                ),
                child: Icon(
                  icon,
                  size: 15,
                  color:
                      highlighted ? AppColors.accent : AppColors.primaryLight,
                ),
              ),
              const SizedBox(height: 6),
            ],
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: highlighted ? AppColors.accent : AppColors.textMuted,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingIcon extends StatelessWidget {
  const _SettingIcon({required this.icon, this.danger = false});

  final IconData icon;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.error : AppColors.accent;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: color.withOpacity(0.26)),
      ),
      child: Icon(icon, size: 18, color: color),
    );
  }
}

class _SettingSwitchRow extends StatelessWidget {
  const _SettingSwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 11, 8, 11),
      child: Row(
        children: [
          _SettingIcon(icon: icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleColor = danger ? AppColors.error : AppColors.textPrimary;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
          child: Row(
            children: [
              _SettingIcon(icon: icon, danger: danger),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 11.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: danger
                    ? AppColors.error.withOpacity(0.75)
                    : AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuDivider extends StatelessWidget {
  const _MenuDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Container(height: 1, color: AppColors.borderSoft.withOpacity(0.8)),
    );
  }
}
