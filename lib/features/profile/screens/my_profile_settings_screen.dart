import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/guards/auth_guard.dart';
import '../utils/profile_repository.dart';
import 'blocked_users_screen.dart';
import 'edit_profile_screen.dart';

class MyProfileSettingsScreen extends StatefulWidget {
  const MyProfileSettingsScreen({super.key});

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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _profile == null;
      _error = null;
    });
    try {
      final profile = await _repo.loadMyProfile();
      if (!mounted) return;
      setState(() => _profile = profile);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not load your profile.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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
  }

  Future<void> _updateSetting({
    bool? showOnlineStatus,
    bool? hideApproximateDistance,
  }) async {
    final profile = _profile;
    if (profile == null || _updatingSetting) return;
    final previous = profile;

    setState(() {
      _updatingSetting = true;
      _profile = profile.copyWith(
        showOnlineStatus: showOnlineStatus,
        hideApproximateDistance: hideApproximateDistance,
      );
    });

    try {
      await _repo.updateSafetySetting(
        userId: profile.id,
        showOnlineStatus: showOnlineStatus,
        hideApproximateDistance: hideApproximateDistance,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _profile = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update setting. Please retry.')),
      );
    } finally {
      if (mounted) setState(() => _updatingSetting = false);
    }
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
      appBar: AppBar(title: const Text('My Profile')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _buildBody(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final theme = Theme.of(context);
    final profile = _profile;

    if (_loading && profile == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && profile == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          Center(
            child: Column(
              children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(onPressed: _load, child: const Text('Retry')),
              ],
            ),
          ),
        ],
      );
    }

    if (profile == null) return const SizedBox.shrink();

    final hasAvatar = profile.avatarUrl.isNotEmpty;
    final name = profile.displayName;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: theme.colorScheme.surface,
                  backgroundImage:
                      hasAvatar ? NetworkImage(profile.avatarUrl) : null,
                  child: hasAvatar
                      ? null
                      : Text(
                          name.characters.first.toUpperCase(),
                          style: theme.textTheme.titleLarge,
                        ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (profile.email.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          profile.email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color:
                                theme.colorScheme.onSurface.withOpacity(0.7),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                TextButton(
                  onPressed: _editProfile,
                  child: const Text('Edit'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Edit profile'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _editProfile,
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: const Icon(Icons.online_prediction_outlined),
                title: const Text('Show online status'),
                subtitle: const Text('Let others see when you are active'),
                value: profile.showOnlineStatus,
                onChanged: _updatingSetting
                    ? null
                    : (value) => _updateSetting(showOnlineStatus: value),
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: const Icon(Icons.location_off_outlined),
                title: const Text('Hide approximate distance'),
                subtitle: const Text('Show “Nearby” instead of distance in km'),
                value: profile.hideApproximateDistance,
                onChanged: _updatingSetting
                    ? null
                    : (value) =>
                        _updateSetting(hideApproximateDistance: value),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.block_outlined),
            title: const Text('Blocked users'),
            subtitle: const Text('View and unblock people you blocked'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openBlockedUsers,
          ),
        ),
        const SizedBox(height: 24),
        OutlinedButton(
          onPressed: _logout,
          child: const Text('Log out'),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: _deleting ? null : _deleteAccount,
          style: TextButton.styleFrom(
            foregroundColor: theme.colorScheme.error,
          ),
          child: Text(_deleting ? 'Deleting account...' : 'Delete account'),
        ),
      ],
    );
  }
}
