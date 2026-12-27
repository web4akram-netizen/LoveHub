import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/lovehub_themes.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../widgets/appearance_picker_chrome.dart';

/// Bottom taskbar / navigation icon style picker.
class TaskbarIconsPickerScreen extends StatefulWidget {
  const TaskbarIconsPickerScreen({super.key});

  @override
  State<TaskbarIconsPickerScreen> createState() =>
      _TaskbarIconsPickerScreenState();
}

class _TaskbarIconsPickerScreenState extends State<TaskbarIconsPickerScreen> {
  Future<void> _select(LoveHubIconPackSpec spec) async {
    final saved = await ThemeController.instance.selectIconPack(spec.id);
    if (!mounted) return;
    setState(() {});
    showAppearanceSaveResult(
      context,
      saved: saved,
      successMessage: '${spec.name} taskbar icons applied.',
    );
  }

  Future<void> _useThemePreset() async {
    final saved = await ThemeController.instance.useThemeIconPack();
    if (!mounted) return;
    setState(() {});
    showAppearanceSaveResult(
      context,
      saved: saved,
      successMessage: 'Using the theme preset taskbar icons.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = ThemeController.instance;
    final activeId = controller.iconPack.id;
    final presetPack = LoveHubIconPackCatalog.forTheme(controller.theme);
    final followsTheme = controller.iconPackFollowsTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              const AppearancePickerHeader(
                title: 'Taskbar Icons',
                subtitle: 'Choose the bottom navigation icon style',
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: [
                    AppearancePresetNotice(
                      followsTheme: followsTheme,
                      title: followsTheme
                          ? 'Following theme preset: ${presetPack.name}'
                          : 'Theme preset: ${presetPack.name}',
                      actionLabel: followsTheme ? null : 'Use preset',
                      onAction: followsTheme ? null : _useThemePreset,
                    ),
                    const SizedBox(height: 12),
                    for (final spec in LoveHubIconPackCatalog.all) ...[
                      _IconPackCard(
                        spec: spec,
                        selected: spec.id == activeId,
                        selectedByPreset: spec.id == activeId && followsTheme,
                        onTap: () => _select(spec),
                      ),
                      const SizedBox(height: 12),
                    ],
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

class _IconPackCard extends StatelessWidget {
  const _IconPackCard({
    required this.spec,
    required this.selected,
    required this.selectedByPreset,
    required this.onTap,
  });

  final LoveHubIconPackSpec spec;
  final bool selected;
  final bool selectedByPreset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppearanceCardChrome(
      selected: selected,
      onTap: onTap,
      radius: 19,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            spec.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (selectedByPreset) ...[
                          const SizedBox(width: 6),
                          const AppearancePresetBadge(),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      spec.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AppearanceSelectionMark(selected: selected),
            ],
          ),
          const SizedBox(height: 10),
          _TaskbarPreview(icons: spec.icons, selected: selected),
        ],
      ),
    );
  }
}

class _TaskbarPreview extends StatelessWidget {
  const _TaskbarPreview({required this.icons, required this.selected});

  final LoveHubIcons icons;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = <({IconData icon, String label})>[
      (icon: icons.discoverActive, label: 'Discover'),
      (icon: icons.feed, label: 'Feed'),
      (icon: icons.chats, label: 'Chats'),
      (icon: icons.profile, label: 'Profile'),
    ];
    return Container(
      height: 70,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      decoration: BoxDecoration(
        gradient: AppGradients.navBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color:
              selected ? AppColors.primary.withOpacity(0.45) : AppColors.border,
        ),
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 34,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: i == 0
                        ? BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                AppColors.primary.withOpacity(0.34),
                                AppColors.primaryDeep.withOpacity(0.26),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: AppColors.accent.withOpacity(0.40),
                            ),
                          )
                        : null,
                    child: Icon(
                      items[i].icon,
                      size: 19,
                      color: i == 0 ? Colors.white : AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    items[i].label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: i == 0 ? Colors.white : AppColors.textMuted,
                      fontSize: 8.5,
                      fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w500,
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
