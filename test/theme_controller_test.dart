import 'package:flutter_test/flutter_test.dart';
import 'package:lovehub/core/theme/lovehub_themes.dart';
import 'package:lovehub/core/theme/theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final controller = ThemeController.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await controller.reloadForTesting();
  });

  test('defaults follow the default theme without overrides', () {
    expect(controller.theme.id, LoveHubThemes.defaultThemeId);
    expect(controller.fontFollowsTheme, isTrue);
    expect(controller.chatBackgroundFollowsTheme, isTrue);
    expect(controller.iconPackFollowsTheme, isTrue);
    final presetFont = LoveHubFonts.forTheme(controller.theme);
    expect(controller.font.id, presetFont.id);
    expect(
      controller.chatBackgroundSpec.id,
      LoveHubChatBackgrounds.forTheme(controller.theme).id,
    );
    expect(
      controller.iconPack.id,
      LoveHubIconPackCatalog.forTheme(controller.theme).id,
    );
  });

  test('independent overrides persist across theme changes and reload',
      () async {
    expect(await controller.selectFont('poppins'), isTrue);
    expect(await controller.selectChatBackground('ocean'), isTrue);
    expect(await controller.selectIconPack('outlined'), isTrue);
    expect(controller.fontFollowsTheme, isFalse);
    expect(controller.chatBackgroundFollowsTheme, isFalse);
    expect(controller.iconPackFollowsTheme, isFalse);

    expect(await controller.select('midnight_titan'), isTrue);
    expect(controller.theme.id, 'midnight_titan');
    expect(controller.font.id, 'poppins');
    expect(controller.chatBackgroundSpec.id, 'ocean');
    expect(controller.iconPack.id, 'outlined');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('lovehub_theme_id'), 'midnight_titan');
    expect(prefs.getString('lovehub_font_id'), 'poppins');
    expect(prefs.getString('lovehub_chat_background_id'), 'ocean');
    expect(prefs.getString('lovehub_taskbar_icons_id'), 'outlined');

    // Simulate a fresh launch: reload reads the persisted values back.
    await controller.reloadForTesting();
    expect(controller.theme.id, 'midnight_titan');
    expect(controller.font.id, 'poppins');
    expect(controller.chatBackgroundSpec.id, 'ocean');
    expect(controller.iconPack.id, 'outlined');
  });

  test('tapping the preset option while following theme stores an override',
      () async {
    await controller.select('midnight_titan');
    final presetFont = LoveHubFonts.forTheme(controller.theme);
    final presetBg = LoveHubChatBackgrounds.forTheme(controller.theme);
    final presetIcons = LoveHubIconPackCatalog.forTheme(controller.theme);

    expect(controller.fontFollowsTheme, isTrue);
    expect(controller.chatBackgroundFollowsTheme, isTrue);
    expect(controller.iconPackFollowsTheme, isTrue);

    expect(await controller.selectFont(presetFont.id), isTrue);
    expect(await controller.selectChatBackground(presetBg.id), isTrue);
    expect(await controller.selectIconPack(presetIcons.id), isTrue);
    expect(controller.fontFollowsTheme, isFalse);
    expect(controller.chatBackgroundFollowsTheme, isFalse);
    expect(controller.iconPackFollowsTheme, isFalse);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('lovehub_font_id'), presetFont.id);
    expect(prefs.getString('lovehub_chat_background_id'), presetBg.id);
    expect(prefs.getString('lovehub_taskbar_icons_id'), presetIcons.id);

    // The explicit choice survives switching to a different theme.
    await controller.select('rose_crimson');
    expect(controller.font.id, presetFont.id);
    expect(controller.chatBackgroundSpec.id, presetBg.id);
    expect(controller.iconPack.id, presetIcons.id);
  });

  test('use preset actions clear only their own overrides', () async {
    await controller.selectFont('poppins');
    await controller.selectChatBackground('ocean');
    await controller.selectIconPack('sharp');

    expect(await controller.useThemeFont(), isTrue);
    expect(controller.fontFollowsTheme, isTrue);
    expect(controller.chatBackgroundFollowsTheme, isFalse);
    expect(controller.iconPackFollowsTheme, isFalse);

    expect(await controller.useThemeChatBackground(), isTrue);
    expect(controller.chatBackgroundFollowsTheme, isTrue);
    expect(controller.iconPackFollowsTheme, isFalse);

    expect(await controller.useThemeIconPack(), isTrue);
    expect(controller.iconPackFollowsTheme, isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('lovehub_font_id'), isNull);
    expect(prefs.getString('lovehub_chat_background_id'), isNull);
    expect(prefs.getString('lovehub_taskbar_icons_id'), isNull);
  });

  test('stored unknown IDs fall back to defaults safely', () async {
    SharedPreferences.setMockInitialValues({
      'lovehub_theme_id': 'does-not-exist',
      'lovehub_font_id': 'ghost-font',
      'lovehub_chat_background_id': 'ghost-bg',
      'lovehub_taskbar_icons_id': 'ghost-pack',
    });
    await controller.reloadForTesting();
    expect(controller.theme.id, LoveHubThemes.defaultThemeId);
    expect(controller.fontFollowsTheme, isTrue);
    expect(controller.chatBackgroundFollowsTheme, isTrue);
    expect(controller.iconPackFollowsTheme, isTrue);
  });
}
