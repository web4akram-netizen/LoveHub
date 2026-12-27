import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/lovehub_themes.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../widgets/appearance_picker_chrome.dart';

/// Chat background image picker, independent from the active color theme.
class ChatBackgroundPickerScreen extends StatefulWidget {
  const ChatBackgroundPickerScreen({super.key});

  @override
  State<ChatBackgroundPickerScreen> createState() =>
      _ChatBackgroundPickerScreenState();
}

class _ChatBackgroundPickerScreenState
    extends State<ChatBackgroundPickerScreen> {
  Future<void> _select(LoveHubChatBackgroundSpec spec) async {
    final saved =
        await ThemeController.instance.selectChatBackground(spec.id);
    if (!mounted) return;
    setState(() {});
    showAppearanceSaveResult(
      context,
      saved: saved,
      successMessage: '${spec.name} chat background applied.',
    );
  }

  Future<void> _useThemePreset() async {
    final saved = await ThemeController.instance.useThemeChatBackground();
    if (!mounted) return;
    setState(() {});
    showAppearanceSaveResult(
      context,
      saved: saved,
      successMessage: 'Using the theme preset chat background.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = ThemeController.instance;
    final activeId = controller.chatBackgroundSpec.id;
    final presetBackground = LoveHubChatBackgrounds.forTheme(controller.theme);
    final followsTheme = controller.chatBackgroundFollowsTheme;
    final backgrounds = LoveHubChatBackgrounds.all;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              const AppearancePickerHeader(
                title: 'Chat Background',
                subtitle: 'Choose the image behind your chats',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: AppearancePresetNotice(
                  followsTheme: followsTheme,
                  title: followsTheme
                      ? 'Following theme preset: ${presetBackground.name}'
                      : 'Theme preset: ${presetBackground.name}',
                  actionLabel: followsTheme ? null : 'Use preset',
                  onAction: followsTheme ? null : _useThemePreset,
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.86,
                  ),
                  itemCount: backgrounds.length,
                  itemBuilder: (context, index) {
                    final spec = backgrounds[index];
                    return _BackgroundCard(
                      spec: spec,
                      selected: spec.id == activeId,
                      onTap: () => _select(spec),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BackgroundCard extends StatelessWidget {
  const _BackgroundCard({
    required this.spec,
    required this.selected,
    required this.onTap,
  });

  final LoveHubChatBackgroundSpec spec;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppearanceCardChrome(
      selected: selected,
      onTap: onTap,
      padding: EdgeInsets.zero,
      radius: 19,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  spec.asset,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => ColoredBox(
                    color: AppColors.surfaceHigh,
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        AppColors.background.withOpacity(0.45),
                      ],
                    ),
                  ),
                ),
                if (selected)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        gradient: AppGradients.primaryButton,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withOpacity(0.85),
                          width: 1.3,
                        ),
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  spec.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  spec.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.textMuted,
                    fontSize: 10,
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
