import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/lovehub_themes.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../widgets/appearance_picker_chrome.dart';

/// Font selection independent from the active color theme.
class FontPickerScreen extends StatefulWidget {
  const FontPickerScreen({super.key});

  @override
  State<FontPickerScreen> createState() => _FontPickerScreenState();
}

class _FontPickerScreenState extends State<FontPickerScreen> {
  Future<void> _select(LoveHubFontSpec spec) async {
    final saved = await ThemeController.instance.selectFont(spec.id);
    if (!mounted) return;
    setState(() {});
    showAppearanceSaveResult(
      context,
      saved: saved,
      successMessage: '${spec.name} font applied.',
    );
  }

  Future<void> _useThemePreset() async {
    final saved = await ThemeController.instance.useThemeFont();
    if (!mounted) return;
    setState(() {});
    showAppearanceSaveResult(
      context,
      saved: saved,
      successMessage: 'Using the theme preset font.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = ThemeController.instance;
    final activeId = controller.font.id;
    final presetFont = LoveHubFonts.forTheme(controller.theme);
    final followsTheme = controller.fontFollowsTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              const AppearancePickerHeader(
                title: 'Font',
                subtitle: 'Choose the font used across LoveHub',
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: [
                    AppearancePresetNotice(
                      followsTheme: followsTheme,
                      title: followsTheme
                          ? 'Following theme preset: ${presetFont.name}'
                          : 'Theme preset: ${presetFont.name}',
                      actionLabel: followsTheme ? null : 'Use preset',
                      onAction: followsTheme ? null : _useThemePreset,
                    ),
                    const SizedBox(height: 12),
                    for (final spec in LoveHubFonts.all) ...[
                      _FontCard(
                        spec: spec,
                        selected: spec.id == activeId,
                        selectedByPreset: spec.id == activeId && followsTheme,
                        onTap: () => _select(spec),
                      ),
                      const SizedBox(height: 10),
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

class _FontCard extends StatelessWidget {
  const _FontCard({
    required this.spec,
    required this.selected,
    required this.selectedByPreset,
    required this.onTap,
  });

  final LoveHubFontSpec spec;
  final bool selected;
  final bool selectedByPreset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final previewFont = spec.headingFontFamily ?? spec.fontFamily;
    return AppearanceCardChrome(
      selected: selected,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: AppGradients.cardElevated,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              'Aa',
              style: TextStyle(
                fontFamily: spec.fontFamily,
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: AppColors.primaryLight,
                height: 1,
              ),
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
                        spec.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontFamily: previewFont,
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
                const SizedBox(height: 5),
                Text(
                  'LoveHub · Nice to meet you',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: previewFont,
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AppearanceSelectionMark(selected: selected),
        ],
      ),
    );
  }
}
