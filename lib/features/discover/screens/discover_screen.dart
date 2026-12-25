import 'package:flutter/material.dart';

import '../../../core/location/location_service.dart';
import '../../profile/screens/user_profile_screen.dart';
import '../utils/discover_repository.dart';
import '../widgets/nearby_user_card.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key, this.onMessageUser});

  /// Called when the Message CTA is tapped. When null, a placeholder
  /// snackbar is shown (used until Chat wiring is provided by the shell).
  final ValueChanged<NearbyUser>? onMessageUser;

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _repo = DiscoverRepository();
  List<NearbyUser>? _users;
  bool _loading = true;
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
      await LocationService.syncCurrentLocation();
      final users = await _repo.load();
      if (!mounted) return;
      setState(() => _users = users);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not load nearby people. Pull to retry.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openProfile(NearbyUser user) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => UserProfileScreen(
          userId: user.id,
          initialName: user.fullName,
          initialAvatarUrl: user.avatarUrl,
        ),
      ),
    );
    if (changed == true && mounted) await _load();
  }

  void _onMessage(NearbyUser user) {
    final handler = widget.onMessageUser;
    if (handler != null) {
      handler(user);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Could not open chat with ${user.fullName}.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final users = _users ?? const <NearbyUser>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Discover')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _buildBody(context, users),
      ),
    );
  }

  Widget _buildBody(BuildContext context, List<NearbyUser> users) {
    final theme = Theme.of(context);

    if (_loading && _users == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _users == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
            ),
          ),
        ],
      );
    }

    if (users.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 100),
          Icon(
            Icons.explore_outlined,
            size: 56,
            color: theme.colorScheme.onSurface.withOpacity(0.4),
          ),
          const SizedBox(height: 16),
          Text(
            'No nearby users',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'New people will appear here as they join LoveHub.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface.withOpacity(0.7),
            ),
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: users.length,
      itemBuilder: (context, index) {
        final user = users[index];
        return NearbyUserCard(
          user: user,
          onMessage: () => _onMessage(user),
          onTap: () => _openProfile(user),
        );
      },
    );
  }
}
