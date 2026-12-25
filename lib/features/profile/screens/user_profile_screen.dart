import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../utils/profile_repository.dart';

class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({
    super.key,
    required this.userId,
    this.initialName = '',
    this.initialAvatarUrl = '',
  });

  final String userId;
  final String initialName;
  final String initialAvatarUrl;

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  static const List<String> _reportReasons = [
    'Harassment or abuse',
    'Spam or scam',
    'Fake profile',
    'Inappropriate content',
    'Other',
  ];

  final _repo = ProfileRepository();
  UserProfile? _profile;
  bool _blockedByMe = false;
  bool _loading = true;
  bool _blocking = false;
  bool _reporting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<dynamic>([
        _repo.loadProfile(widget.userId),
        _repo.isBlockedByMe(widget.userId),
      ]);
      if (!mounted) return;
      setState(() {
        _profile = results[0] as UserProfile;
        _blockedByMe = results[1] as bool;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not load this profile.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String get _displayName {
    final name = _profile?.displayName ?? widget.initialName;
    return name.isEmpty ? 'this user' : name;
  }

  Future<void> _block() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Block $_displayName?'),
        content: const Text(
          'You will no longer see each other in Discover, Feed, and Chat.',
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
            child: const Text('Block'),
          ),
        ],
      ),
    );
    if (confirmed != true || _blocking) return;

    setState(() => _blocking = true);
    try {
      await _repo.blockUser(widget.userId);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _blocking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not block this user. Please retry.')),
      );
    }
  }

  Future<void> _unblock() async {
    if (_blocking) return;
    setState(() => _blocking = true);
    try {
      await _repo.unblockUser(widget.userId);
      if (!mounted) return;
      setState(() => _blockedByMe = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unblocked $_displayName.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not unblock this user. Please retry.')),
      );
    } finally {
      if (mounted) setState(() => _blocking = false);
    }
  }

  Future<void> _report() async {
    String? selected;
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Report $_displayName?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final reason in _reportReasons)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(reason),
                    trailing: selected == reason
                        ? Icon(
                            Icons.check_circle,
                            color: Theme.of(ctx).colorScheme.primary,
                          )
                        : const Icon(Icons.circle_outlined),
                    onTap: () => setDialogState(() => selected = reason),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: selected == null
                  ? null
                  : () => Navigator.pop(ctx, selected),
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
    if (reason == null || _reporting) return;

    setState(() => _reporting = true);
    try {
      await _repo.reportUser(userId: widget.userId, reason: reason);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Report submitted. Thank you for keeping LoveHub safe.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not submit report. Please retry.')),
      );
    } finally {
      if (mounted) setState(() => _reporting = false);
    }
  }

  IconData? _genderIcon(String gender) => switch (gender) {
        'female' => Icons.female_rounded,
        'male' => Icons.male_rounded,
        'other' => Icons.person_outline_rounded,
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final profile = _profile;
    final name = profile?.displayName.isNotEmpty == true
        ? profile!.displayName
        : (widget.initialName.isEmpty ? 'Profile' : widget.initialName);
    final avatarUrl = profile?.avatarUrl ?? widget.initialAvatarUrl;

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
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    HeaderIconButton(
                      icon: Icons.refresh_rounded,
                      onTap: _load,
                      tooltip: 'Refresh profile',
                    ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _load,
                  color: AppColors.primary,
                  backgroundColor: AppColors.surfaceHigh,
                  child: _buildBody(context, theme, profile, avatarUrl),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ThemeData theme,
    UserProfile? profile,
    String avatarUrl,
  ) {
    if (_loading && profile == null) {
      return const Center(child: CircularProgressIndicator());
    }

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

    final name = profile?.displayName.isNotEmpty == true
        ? profile!.displayName
        : (widget.initialName.isEmpty ? 'LoveHub member' : widget.initialName);
    final bio = profile?.bio.trim() ?? '';
    final gender = profile?.gender ?? '';
    final age = profile?.age;
    final genderIcon = _genderIcon(gender);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        GlassCard(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
          radius: 24,
          child: Column(
            children: [
              AvatarCircle(
                name: name,
                imageUrl: avatarUrl,
                radius: 48,
                showOnline: profile?.isOnline == true,
              ),
              const SizedBox(height: 14),
              Text(
                name,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              if (profile != null) ...[
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (age != null)
                      TagChip(label: '$age', icon: genderIcon)
                    else if (profile.genderLabel.isNotEmpty)
                      TagChip(
                        label: profile.genderLabel,
                        icon: genderIcon,
                      ),
                    if (profile.isOnline)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.success.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          border: Border.all(
                            color: AppColors.success.withOpacity(0.3),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.circle,
                              size: 7,
                              color: AppColors.success,
                            ),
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
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        const SectionLabel('About'),
        GlassCard(
          padding: const EdgeInsets.all(16),
          radius: 20,
          child: SizedBox(
            width: double.infinity,
            child: Text(
              bio.isEmpty ? 'No bio yet.' : bio,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: bio.isEmpty
                    ? AppColors.textMuted
                    : AppColors.textSecondary.withOpacity(0.92),
                fontSize: 14,
                height: 1.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionLabel('Safety'),
        if (_blockedByMe) ...[
          GlassCard(
            padding: const EdgeInsets.all(16),
            radius: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.block_rounded,
                      size: 18,
                      color: AppColors.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'You have blocked this user.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _blocking ? null : _unblock,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    foregroundColor: AppColors.primaryLight,
                    side: BorderSide(
                      color: AppColors.primary.withOpacity(0.5),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  icon: const Icon(Icons.lock_open_rounded, size: 17),
                  label: Text(_blocking ? 'Unblocking...' : 'Unblock'),
                ),
              ],
            ),
          ),
        ] else ...[
          OutlinedButton.icon(
            onPressed: _blocking ? null : _block,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              foregroundColor: AppColors.error,
              backgroundColor: AppColors.error.withOpacity(0.06),
              side: BorderSide(color: AppColors.error.withOpacity(0.5)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            icon: const Icon(Icons.block_rounded, size: 18),
            label: Text(_blocking ? 'Blocking...' : 'Block user'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _reporting ? null : _report,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              foregroundColor: AppColors.textSecondary,
              side: const BorderSide(color: AppColors.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            icon: const Icon(Icons.flag_outlined, size: 18),
            label: Text(_reporting ? 'Submitting...' : 'Report user'),
          ),
        ],
      ],
    );
  }
}
