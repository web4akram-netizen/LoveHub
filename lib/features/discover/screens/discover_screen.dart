import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/location/location_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../profile/screens/blocked_users_screen.dart';
import '../../profile/screens/user_profile_screen.dart';
import '../utils/discover_preferences.dart';
import '../utils/discover_repository.dart';
import '../widgets/discover_menu_sheet.dart';
import '../widgets/discover_skeleton.dart';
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
  DiscoverPreferences _prefs = const DiscoverPreferences();
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    _load();
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await DiscoverPreferences.load();
      if (!mounted) return;
      setState(() => _prefs = prefs);
    } catch (_) {
      // Defaults remain usable if local storage is unavailable.
    }
  }

  void _applyPreferences(DiscoverPreferences next) {
    setState(() => _prefs = next);
    unawaited(next.save());
  }

  void _clearDiscoveryFilters() {
    _applyPreferences(
      _prefs.copyWith(
        onlineOnly: false,
        gender: DiscoverGenderFilter.all,
        radiusKm: 50,
      ),
    );
  }

  List<NearbyUser> _filterUsers(List<NearbyUser> all) {
    final radius = _prefs.radiusKm;
    return all.where((user) {
      if (_prefs.onlineOnly && !user.isOnline) return false;
      if (_prefs.gender == DiscoverGenderFilter.men && user.gender != 'male') {
        return false;
      }
      if (_prefs.gender == DiscoverGenderFilter.women &&
          user.gender != 'female') {
        return false;
      }
      // Respect distance privacy: hidden-distance profiles are never
      // radius-filtered client-side.
      if (!user.hideApproximateDistance && radius < 50) {
        final km = user.distanceKm;
        if (km != null && km > radius) return false;
      }
      return true;
    }).toList();
  }

  Future<void> _refreshFromMenu() async {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Updating live location & nearby people…'),
          ),
        );
    }
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            _error == null
                ? 'Location & nearby people refreshed.'
                : 'Could not refresh nearby people. Pull to retry.',
          ),
        ),
      );
  }

  Future<void> _openBlockedUsers() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const BlockedUsersScreen()),
    );
    if (mounted) await _load();
  }

  Future<void> _openMenu() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.58),
      builder: (_) => DiscoverMenuSheet(
        initialPreferences: _prefs,
        onRefresh: () => unawaited(_refreshFromMenu()),
        onPreferencesChanged: _applyPreferences,
        onOpenBlockedUsers: () => unawaited(_openBlockedUsers()),
      ),
    );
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
    final allUsers = _users ?? const <NearbyUser>[];
    final users = _filterUsers(allUsers);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              BrandHeader(
                title: 'LoveHub',
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                actions: [
                  HeaderIconButton(
                    icon: Icons.tune_rounded,
                    onTap: _openMenu,
                    tooltip: 'Discover menu',
                  ),
                ],
              ),
              _DiscoverTabs(
                onlineOnly: _prefs.onlineOnly,
                onChanged: (value) {
                  if (_prefs.onlineOnly == value) return;
                  _applyPreferences(_prefs.copyWith(onlineOnly: value));
                },
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _load,
                  color: AppColors.primary,
                  backgroundColor: AppColors.surfaceHigh,
                  child: _buildBody(context, users, allUsers.isEmpty),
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
    List<NearbyUser> users,
    bool noUsersAtAll,
  ) {
    if (_loading && _users == null) {
      return const DiscoverSkeletonList();
    }

    if (_error != null && _users == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 90),
          EmptyState(
            icon: Icons.wifi_off_rounded,
            title: 'Connection hiccup',
            message: _error!,
            actionLabel: 'Retry',
            onAction: _load,
          ),
        ],
      );
    }

    if (users.isEmpty) {
      final hasNarrowFilters = _prefs.onlineOnly ||
          _prefs.gender != DiscoverGenderFilter.all ||
          _prefs.radiusKm < 50;
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 80),
          EmptyState(
            icon: _prefs.onlineOnly &&
                    _prefs.gender == DiscoverGenderFilter.all &&
                    _prefs.radiusKm >= 50
                ? Icons.dark_mode_outlined
                : Icons.explore_outlined,
            title: noUsersAtAll
                ? 'No nearby users yet'
                : 'No one matches your filters',
            message: noUsersAtAll
                ? 'New people will appear here as they join LoveHub.'
                : 'Try widening your radius or clearing filters to see everyone.',
            actionLabel:
                noUsersAtAll || !hasNarrowFilters ? null : 'Clear Filters',
            onAction: noUsersAtAll || !hasNarrowFilters
                ? null
                : _clearDiscoveryFilters,
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      itemCount: users.length,
      itemBuilder: (context, index) {
        final user = users[index];
        return NearbyUserCard(
          user: user,
          distanceMode: _prefs.distanceMode,
          onMessage: () => _onMessage(user),
          onTap: () => _openProfile(user),
        );
      },
    );
  }
}

class _DiscoverTabs extends StatelessWidget {
  const _DiscoverTabs({required this.onlineOnly, required this.onChanged});

  final bool onlineOnly;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.borderSoft.withOpacity(0.9)),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          _TabButton(
            label: 'All Nearby',
            selected: !onlineOnly,
            onTap: () => onChanged(false),
            theme: theme,
          ),
          const SizedBox(width: 26),
          _TabButton(
            label: 'Online Now',
            selected: onlineOnly,
            onTap: () => onChanged(true),
            theme: theme,
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.theme,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                label,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: 14.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? AppColors.primaryLight
                      : AppColors.textMuted,
                ),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 3,
              width: selected ? 62 : 0,
              decoration: BoxDecoration(
                gradient: AppGradients.primarySoft,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: AppColors.primary.withOpacity(0.4),
                          blurRadius: 10,
                          spreadRadius: -2,
                        ),
                      ]
                    : const [],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
