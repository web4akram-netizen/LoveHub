import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';
import 'lovehub_themes.dart';

/// Persists the selected theme plus independent font, chat background and
/// taskbar icon choices locally. Each appearance aspect has its own override;
/// when an aspect is not overridden it follows the active theme preset.
class ThemeController extends ChangeNotifier {
  ThemeController._();

  static final ThemeController instance = ThemeController._();
  static const String _themeKey = 'lovehub_theme_id';
  static const String _fontKey = 'lovehub_font_id';
  static const String _chatBackgroundKey = 'lovehub_chat_background_id';
  static const String _taskbarIconsKey = 'lovehub_taskbar_icons_id';

  LoveHubThemeSpec _theme = LoveHubThemes.defaultTheme;
  String? _fontOverrideId;
  String? _chatBackgroundOverrideId;
  String? _iconPackOverrideId;
  bool _loaded = false;

  LoveHubThemeSpec get theme => _theme;
  bool get loaded => _loaded;

  LoveHubFontSpec get font => _fontOverrideId == null
      ? LoveHubFonts.forTheme(_theme)
      : LoveHubFonts.byId(_fontOverrideId);
  bool get fontFollowsTheme => _fontOverrideId == null;

  LoveHubChatBackgroundSpec get chatBackgroundSpec =>
      _chatBackgroundOverrideId == null
          ? LoveHubChatBackgrounds.forTheme(_theme)
          : LoveHubChatBackgrounds.byId(_chatBackgroundOverrideId);
  String get chatBackground => chatBackgroundSpec.asset;
  bool get chatBackgroundFollowsTheme => _chatBackgroundOverrideId == null;

  LoveHubIconPackSpec get iconPack => _iconPackOverrideId == null
      ? LoveHubIconPackCatalog.forTheme(_theme)
      : LoveHubIconPackCatalog.byId(_iconPackOverrideId);
  LoveHubIcons get icons => iconPack.icons;
  bool get iconPackFollowsTheme => _iconPackOverrideId == null;

  Future<void> load() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _theme = LoveHubThemes.byId(prefs.getString(_themeKey));
      _fontOverrideId = _validFontId(prefs.getString(_fontKey));
      _chatBackgroundOverrideId =
          _validBackgroundId(prefs.getString(_chatBackgroundKey));
      _iconPackOverrideId = _validIconPackId(prefs.getString(_taskbarIconsKey));
    } catch (_) {
      _theme = LoveHubThemes.defaultTheme;
      _fontOverrideId = null;
      _chatBackgroundOverrideId = null;
      _iconPackOverrideId = null;
    }
    _applyPalette(_theme);
    _loaded = true;
  }

  /// Applies a color theme. Already chosen font, chat background and taskbar
  /// icon overrides are kept; aspects without an override follow the new
  /// theme preset.
  Future<void> select(String themeId) async {
    final next = LoveHubThemes.byId(themeId);
    if (next.id == _theme.id) return;
    _theme = next;
    _applyPalette(next);
    notifyListeners();
    await _write((prefs) => prefs.setString(_themeKey, next.id));
  }

  Future<void> selectFont(String fontId) async {
    final next = LoveHubFonts.byId(fontId);
    if (font.id == next.id) return;
    _fontOverrideId = next.id;
    notifyListeners();
    await _write((prefs) => prefs.setString(_fontKey, next.id));
  }

  Future<void> useThemeFont() async {
    if (_fontOverrideId == null) return;
    _fontOverrideId = null;
    notifyListeners();
    await _write((prefs) => prefs.remove(_fontKey));
  }

  Future<void> selectChatBackground(String backgroundId) async {
    final next = LoveHubChatBackgrounds.byId(backgroundId);
    if (chatBackgroundSpec.id == next.id) return;
    _chatBackgroundOverrideId = next.id;
    notifyListeners();
    await _write((prefs) => prefs.setString(_chatBackgroundKey, next.id));
  }

  Future<void> useThemeChatBackground() async {
    if (_chatBackgroundOverrideId == null) return;
    _chatBackgroundOverrideId = null;
    notifyListeners();
    await _write((prefs) => prefs.remove(_chatBackgroundKey));
  }

  Future<void> selectIconPack(String packId) async {
    final next = LoveHubIconPackCatalog.byId(packId);
    if (iconPack.id == next.id) return;
    _iconPackOverrideId = next.id;
    notifyListeners();
    await _write((prefs) => prefs.setString(_taskbarIconsKey, next.id));
  }

  Future<void> useThemeIconPack() async {
    if (_iconPackOverrideId == null) return;
    _iconPackOverrideId = null;
    notifyListeners();
    await _write((prefs) => prefs.remove(_taskbarIconsKey));
  }

  static String? _validFontId(String? id) {
    if (id == null) return null;
    return LoveHubFonts.all.any((font) => font.id == id) ? id : null;
  }

  static String? _validBackgroundId(String? id) {
    if (id == null) return null;
    return LoveHubChatBackgrounds.all.any((bg) => bg.id == id) ? id : null;
  }

  static String? _validIconPackId(String? id) {
    if (id == null) return null;
    return LoveHubIconPackCatalog.all.any((pack) => pack.id == id) ? id : null;
  }

  void _applyPalette(LoveHubThemeSpec spec) {
    ThemeControllerData.activeId = spec.id;
    AppColors.activatePalette(spec.palette);
  }

  Future<void> _write(
    Future<void> Function(SharedPreferences prefs) action,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await action(prefs);
    } catch (_) {
      // The appearance still applies for this session if storage is unavailable.
    }
  }
}
