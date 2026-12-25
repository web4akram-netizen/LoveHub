import 'package:flutter/material.dart';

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final profile = _profile;
    final name = profile?.displayName.isNotEmpty == true
        ? profile!.displayName
        : (widget.initialName.isEmpty ? 'Profile' : widget.initialName);
    final avatarUrl = profile?.avatarUrl ?? widget.initialAvatarUrl;
    final metaParts = <String>[
      if (profile?.age != null) '${profile!.age} yrs',
      if (profile?.genderLabel.isNotEmpty == true) profile!.genderLabel,
    ];

    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _buildBody(context, theme, profile, avatarUrl, metaParts),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ThemeData theme,
    UserProfile? profile,
    String avatarUrl,
    List<String> metaParts,
  ) {
    if (_loading && profile == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && profile == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
            ),
          ),
        ],
      );
    }

    final hasAvatar = avatarUrl.isNotEmpty;
    final name = profile?.displayName ?? widget.initialName;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 48,
                  backgroundColor: theme.colorScheme.surface,
                  backgroundImage: hasAvatar ? NetworkImage(avatarUrl) : null,
                  child: hasAvatar
                      ? null
                      : Text(
                          name.isEmpty
                              ? '?'
                              : name.characters.first.toUpperCase(),
                          style: theme.textTheme.headlineMedium,
                        ),
                ),
                const SizedBox(height: 12),
                Text(
                  name,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (metaParts.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    metaParts.join(' • '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withOpacity(0.7),
                    ),
                  ),
                ],
                if (profile?.isOnline == true) ...[
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.tertiary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Online',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.tertiary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('About', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                Text(
                  (profile?.bio ?? '').isEmpty
                      ? 'No bio yet.'
                      : profile!.bio,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface.withOpacity(0.85),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        if (_blockedByMe) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'You have blocked this user.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _blocking ? null : _unblock,
                    child: Text(_blocking ? 'Unblocking...' : 'Unblock'),
                  ),
                ],
              ),
            ),
          ),
        ] else ...[
          OutlinedButton.icon(
            onPressed: _blocking ? null : _block,
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
              side: BorderSide(
                color: theme.colorScheme.error.withOpacity(0.5),
              ),
            ),
            icon: const Icon(Icons.block, size: 18),
            label: Text(_blocking ? 'Blocking...' : 'Block user'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _reporting ? null : _report,
            icon: const Icon(Icons.flag_outlined, size: 18),
            label: Text(_reporting ? 'Submitting...' : 'Report user'),
          ),
        ],
      ],
    );
  }
}
