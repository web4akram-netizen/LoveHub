import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../utils/discover_preferences.dart';

enum _MenuView { main, filters, safety }

/// Translucent romantic Discover menu with filters, distance mode and safety.
class DiscoverMenuSheet extends StatefulWidget {
  const DiscoverMenuSheet({
    super.key,
    required this.initialPreferences,
    required this.onRefresh,
    required this.onPreferencesChanged,
    required this.onOpenBlockedUsers,
    required this.onOpenRequests,
    required this.onOpenConnections,
  });

  final DiscoverPreferences initialPreferences;
  final VoidCallback onRefresh;
  final ValueChanged<DiscoverPreferences> onPreferencesChanged;
  final VoidCallback onOpenBlockedUsers;
  final VoidCallback onOpenRequests;
  final VoidCallback onOpenConnections;

  @override
  State<DiscoverMenuSheet> createState() => _DiscoverMenuSheetState();
}

class _DiscoverMenuSheetState extends State<DiscoverMenuSheet> {
  static const _supportEmail = 'support@lovehub.app';

  late DiscoverPreferences _prefs = widget.initialPreferences;
  late double _draftRadius;
  late DiscoverGenderFilter _draftGender;
  late bool _draftOnlineOnly;
  String? _draftSmoking;
  String? _draftDrinking;
  int? _draftMinHeightCm;
  late final TextEditingController _draftHometownController;
  _MenuView _view = _MenuView.main;
  bool _emailCopied = false;

  @override
  void initState() {
    super.initState();
    _draftRadius = _prefs.radiusKm;
    _draftGender = _prefs.gender;
    _draftOnlineOnly = _prefs.onlineOnly;
    _draftSmoking = _prefs.smokingHabit;
    _draftDrinking = _prefs.drinkingHabit;
    _draftMinHeightCm = _prefs.minHeightCm;
    _draftHometownController =
        TextEditingController(text: _prefs.hometownQuery);
  }

  @override
  void dispose() {
    _draftHometownController.dispose();
    super.dispose();
  }

  void _updatePrefs(DiscoverPreferences next) {
    setState(() => _prefs = next);
    widget.onPreferencesChanged(next);
  }

  void _openFilters() {
    setState(() {
      _draftRadius = _prefs.radiusKm;
      _draftGender = _prefs.gender;
      _draftOnlineOnly = _prefs.onlineOnly;
      _draftSmoking = _prefs.smokingHabit;
      _draftDrinking = _prefs.drinkingHabit;
      _draftMinHeightCm = _prefs.minHeightCm;
      _draftHometownController.text = _prefs.hometownQuery;
      _view = _MenuView.filters;
    });
  }

  void _applyFilters() {
    final next = _prefs.copyWith(
      radiusKm: _draftRadius,
      gender: _draftGender,
      onlineOnly: _draftOnlineOnly,
      smokingHabit: _draftSmoking,
      drinkingHabit: _draftDrinking,
      minHeightCm: _draftMinHeightCm,
      hometownQuery: _draftHometownController.text.trim(),
    );
    setState(() {
      _prefs = next;
      _view = _MenuView.main;
    });
    widget.onPreferencesChanged(next);
    Navigator.of(context).pop();
  }

  void _resetFilters() {
    setState(() {
      _draftRadius = 50;
      _draftGender = DiscoverGenderFilter.all;
      _draftOnlineOnly = false;
      _draftSmoking = null;
      _draftDrinking = null;
      _draftMinHeightCm = null;
      _draftHometownController.clear();
    });
  }

  Future<void> _copySupportEmail() async {
    await Clipboard.setData(const ClipboardData(text: _supportEmail));
    if (!mounted) return;
    setState(() => _emailCopied = true);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final maxHeight = MediaQuery.of(context).size.height * 0.82;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xF2261920), Color(0xF2120B0F)],
            ),
            border: Border.all(color: AppColors.primary.withOpacity(0.20)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.45),
                blurRadius: 28,
                offset: const Offset(0, -8),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(18, 10, 18, 18 + bottomInset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.textMuted.withOpacity(0.35),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxHeight),
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) {
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0.04, 0),
                                end: Offset.zero,
                              ).animate(animation),
                              child: child,
                            ),
                          );
                        },
                        child: switch (_view) {
                          _MenuView.main => _buildMain(context),
                          _MenuView.filters => _buildFilters(context),
                          _MenuView.safety => _buildSafety(context),
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMain(BuildContext context) {
    final theme = Theme.of(context);
    final exactKm = _prefs.showsExactKm;
    return Column(
      key: const ValueKey('discover-menu-main'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const GlowHeartMark(size: 40),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Discover Menu',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Refresh, filter & stay safe',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.textMuted,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            _SheetIconButton(
              icon: Icons.close_rounded,
              tooltip: 'Close',
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _MenuTile(
          icon: Icons.my_location_rounded,
          title: 'Refresh Distance & People',
          subtitle: 'Update live location and reload nearby people',
          onTap: () {
            Navigator.of(context).pop();
            widget.onRefresh();
          },
          trailing: const Icon(
            Icons.refresh_rounded,
            size: 20,
            color: AppColors.primaryLight,
          ),
        ),
        _MenuTile(
          icon: Icons.tune_rounded,
          title: 'Filter Preferences',
          subtitle: _prefs.summary,
          onTap: _openFilters,
        ),
        _MenuTile(
          icon: Icons.person_add_rounded,
          title: 'Connection Requests',
          subtitle: 'Accept or decline incoming connect requests',
          onTap: () {
            Navigator.of(context).pop();
            widget.onOpenRequests();
          },
        ),
        _MenuTile(
          icon: Icons.people_alt_rounded,
          title: 'Connections',
          subtitle: 'View connected people, chat or unfriend',
          onTap: () {
            Navigator.of(context).pop();
            widget.onOpenConnections();
          },
        ),
        _MenuTile(
          icon: Icons.security_rounded,
          title: 'Safety & Rules',
          subtitle: 'Anti-harassment, blocking guidelines & support',
          onTap: () => setState(() => _view = _MenuView.safety),
        ),
        _MenuTile(
          icon: Icons.straighten_rounded,
          title: 'Distance Measurement',
          subtitle: exactKm
              ? 'Exact KM • show real distance'
              : 'Nearby approx • hide exact distance',
          onTap: () => _updatePrefs(
            _prefs.copyWith(
              distanceMode: exactKm
                  ? DiscoverDistanceMode.nearby
                  : DiscoverDistanceMode.kilometers,
            ),
          ),
          trailing: Switch(
            value: exactKm,
            onChanged: (value) => _updatePrefs(
              _prefs.copyWith(
                distanceMode: value
                    ? DiscoverDistanceMode.kilometers
                    : DiscoverDistanceMode.nearby,
              ),
            ),
          ),
        ),
        _MenuTile(
          icon: Icons.block_rounded,
          title: 'Blocked Users List',
          subtitle: 'Review and unblock people you blocked',
          onTap: () {
            Navigator.of(context).pop();
            widget.onOpenBlockedUsers();
          },
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.lock_outline_rounded,
              size: 13,
              color: AppColors.textMuted,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'Filters apply on this device • Privacy rules stay enforced',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.textMuted.withOpacity(0.9),
                  fontSize: 10.5,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFilters(BuildContext context) {
    final theme = Theme.of(context);
    final radiusLabel =
        _draftRadius >= 50 ? '50+ km' : '${_draftRadius.round()} km';

    return Column(
      key: const ValueKey('discover-menu-filters'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SheetHeader(
          title: 'Filter Preferences',
          subtitle: 'Tune who appears in Discover',
          onBack: () => setState(() => _view = _MenuView.main),
        ),
        const SizedBox(height: 16),
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.explore_rounded,
                    size: 19,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Search Radius',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: AppColors.primary.withOpacity(0.32),
                      ),
                    ),
                    child: Text(
                      radiusLabel,
                      style: const TextStyle(
                        color: Color(0xFFFFB0C2),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: AppColors.primary,
                  inactiveTrackColor: AppColors.surfaceHigh,
                  thumbColor: Colors.white,
                  overlayColor: AppColors.primary.withOpacity(0.18),
                  trackHeight: 4,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 8,
                  ),
                ),
                child: Slider(
                  value: _draftRadius.clamp(1.0, 50.0).toDouble(),
                  min: 1,
                  max: 50,
                  divisions: 49,
                  onChanged: (value) =>
                      setState(() => _draftRadius = value.roundToDouble()),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    Text(
                      '1 km',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '50+ km',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'People who hide their distance stay visible to protect their privacy.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.textMuted,
                  fontSize: 11,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.group_rounded,
                    size: 19,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Show Me',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _GenderChoice(
                      label: 'All',
                      icon: Icons.groups_rounded,
                      selected: _draftGender == DiscoverGenderFilter.all,
                      onTap: () => setState(
                        () => _draftGender = DiscoverGenderFilter.all,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _GenderChoice(
                      label: 'Men',
                      icon: Icons.male_rounded,
                      selected: _draftGender == DiscoverGenderFilter.men,
                      onTap: () => setState(
                        () => _draftGender = DiscoverGenderFilter.men,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _GenderChoice(
                      label: 'Women',
                      icon: Icons.female_rounded,
                      selected: _draftGender == DiscoverGenderFilter.women,
                      onTap: () => setState(
                        () => _draftGender = DiscoverGenderFilter.women,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Panel(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.primary.withOpacity(0.26),
                  ),
                ),
                child: const Icon(
                  Icons.bolt_rounded,
                  size: 20,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Online Only',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Show people active right now',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _draftOnlineOnly,
                onChanged: (value) =>
                    setState(() => _draftOnlineOnly = value),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.spa_outlined,
                    size: 19,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Lifestyle',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Smoking',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  _FilterPill(
                    label: 'Any',
                    selected: _draftSmoking == null,
                    onTap: () => setState(() => _draftSmoking = null),
                  ),
                  for (final option in const {
                    'never': 'Never',
                    'sometimes': 'Sometimes',
                    'regularly': 'Regularly',
                  }.entries)
                    _FilterPill(
                      label: option.value,
                      selected: _draftSmoking == option.key,
                      onTap: () =>
                          setState(() => _draftSmoking = option.key),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Drinking',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  _FilterPill(
                    label: 'Any',
                    selected: _draftDrinking == null,
                    onTap: () => setState(() => _draftDrinking = null),
                  ),
                  for (final option in const {
                    'never': 'Never',
                    'socially': 'Socially',
                    'regularly': 'Regularly',
                  }.entries)
                    _FilterPill(
                      label: option.value,
                      selected: _draftDrinking == option.key,
                      onTap: () =>
                          setState(() => _draftDrinking = option.key),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.height_rounded,
                    size: 19,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Height & Hometown',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Minimum height',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  _FilterPill(
                    label: 'Any',
                    selected: _draftMinHeightCm == null,
                    onTap: () => setState(() => _draftMinHeightCm = null),
                  ),
                  for (final height in const [150, 160, 170, 180])
                    _FilterPill(
                      label: '$height+ cm',
                      selected: _draftMinHeightCm == height,
                      onTap: () =>
                          setState(() => _draftMinHeightCm = height),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Hometown contains',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 7),
              TextField(
                controller: _draftHometownController,
                textCapitalization: TextCapitalization.words,
                style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13.5),
                decoration: const InputDecoration(
                  hintText: 'e.g., Pune',
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Profiles that keep a detail private appear only when its filter is set to Any.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.textMuted,
                  fontSize: 11,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const InfoTile(
          icon: Icons.lock_outline_rounded,
          text:
              'Filtering happens on your device. Blocked users, hidden income/weight and hidden distances remain protected by LoveHub.',
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            OutlinedButton(
              onPressed: _resetFilters,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(96, 50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button),
                ),
              ),
              child: const Text('Reset'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GradientButton(
                label: 'Apply Filters',
                icon: Icons.check_rounded,
                onPressed: _applyFilters,
                height: 50,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSafety(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('discover-menu-safety'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SheetHeader(
          title: 'Safety & Rules',
          subtitle: 'A respectful space for everyone',
          onBack: () => setState(() => _view = _MenuView.main),
        ),
        const SizedBox(height: 16),
        const _RuleCard(
          icon: Icons.favorite_rounded,
          title: 'Anti-harassment',
          body:
              'Harassment, hate speech, threats, scams, impersonation and unsolicited explicit content are not allowed. Treat everyone with respect.',
        ),
        const SizedBox(height: 10),
        const _RuleCard(
          icon: Icons.block_rounded,
          title: 'Blocking guidelines',
          body:
              'Block anyone from their profile or chat. Blocked people disappear from Discover, Feed and Chat and cannot message you. They are not notified.',
        ),
        const SizedBox(height: 10),
        const _RuleCard(
          icon: Icons.flag_rounded,
          title: 'Reporting',
          body:
              'Report profiles or messages that break the rules. Reports are reviewed and repeated violations can lead to removal.',
        ),
        const SizedBox(height: 10),
        const _RuleCard(
          icon: Icons.lock_rounded,
          title: 'Privacy',
          body:
              'Your exact location is never shown. You can hide approximate distance from Profile Settings, and blocked users never see you.',
        ),
        const SizedBox(height: 10),
        const _RuleCard(
          icon: Icons.link_rounded,
          title: 'Connections & unlimited chat',
          body:
              'Accepting a connection unlocks unlimited messages between you two. Declining, unfriending or disconnecting returns the chat to the 5-message reply limit until you reconnect.',
        ),
        const SizedBox(height: 14),
        _Panel(
          padding: const EdgeInsets.all(14),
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
                      color: AppColors.primary.withOpacity(0.32),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.mail_outline_rounded,
                  size: 20,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Need help?',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    SelectableText(
                      _supportEmail,
                      style: const TextStyle(
                        color: AppColors.accent,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _emailCopied ? null : _copySupportEmail,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  foregroundColor: AppColors.primaryLight,
                  backgroundColor: AppColors.primary.withOpacity(0.07),
                  side: BorderSide(
                    color: AppColors.primary.withOpacity(0.45),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(_emailCopied ? 'Copied' : 'Copy'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'LoveHub is an 18+ community. Never share verification codes, passwords or financial details.',
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppColors.textMuted,
            fontSize: 10.5,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({
    required this.title,
    required this.subtitle,
    required this.onBack,
  });

  final String title;
  final String subtitle;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        _SheetIconButton(
          icon: Icons.arrow_back_ios_new_rounded,
          tooltip: 'Back',
          onTap: onBack,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.textMuted,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SheetIconButton extends StatelessWidget {
  const _SheetIconButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withOpacity(0.85),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Icon(icon, size: 19, color: AppColors.textSecondary),
        ),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withOpacity(0.55),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border.withOpacity(0.9)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          splashColor: AppColors.primary.withOpacity(0.10),
          highlightColor: AppColors.primary.withOpacity(0.04),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    gradient: AppGradients.cardElevated,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.primary.withOpacity(0.24),
                    ),
                  ),
                  child: Icon(icon, size: 20, color: AppColors.accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.textMuted,
                          fontSize: 11.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing!,
                ] else
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: AppColors.textMuted,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withOpacity(0.52),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border.withOpacity(0.9)),
      ),
      child: child,
    );
  }
}

class _GenderChoice extends StatelessWidget {
  const _GenderChoice({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
        decoration: BoxDecoration(
          gradient: selected ? AppGradients.primarySoft : null,
          color: selected ? null : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? Colors.transparent
                : AppColors.border,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: AppColors.primary.withOpacity(0.30),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                    spreadRadius: -3,
                  ),
                ]
              : const [],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? Colors.white : AppColors.textMuted,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : AppColors.textSecondary,
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          gradient: selected ? AppGradients.primarySoft : null,
          color: selected ? null : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: selected ? Colors.transparent : AppColors.border,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: AppColors.primary.withOpacity(0.28),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : const [],
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : AppColors.textSecondary,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            height: 1.15,
          ),
        ),
      ),
    );
  }
}

class _RuleCard extends StatelessWidget {
  const _RuleCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Panel(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.primary.withOpacity(0.26),
              ),
            ),
            child: Icon(icon, size: 17, color: AppColors.accent),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary.withOpacity(0.88),
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
