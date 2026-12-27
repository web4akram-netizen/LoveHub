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
  Future<bool> select(String themeId) async {
    final next = LoveHubThemes.byId(themeId);
    if (next.id == _theme.id) return true;
    _theme = next;
    _applyPalette(next);
    notifyListeners();
    return _write((prefs) => prefs.setString(_themeKey, next.id));
  }

  Future<bool> selectFont(String fontId) async {
    final next = LoveHubFonts.byId(fontId);
    if (_fontOverrideId == next.id) return true;
    _fontOverrideId = next.id;
    notifyListeners();
    return _write((prefs) => prefs.setString(_fontKey, next.id));
  }

  Future<bool> useThemeFont() async {
    if (_fontOverrideId == null) return true;
    _fontOverrideId = null;
    notifyListeners();
    return _write((prefs) => prefs.remove(_fontKey));
  }

  Future<bool> selectChatBackground(String backgroundId) async {
    final next = LoveHubChatBackgrounds.byId(backgroundId);
    if (_chatBackgroundOverrideId == next.id) return true;
    _chatBackgroundOverrideId = next.id;
    notifyListeners();
    return _write((prefs) => prefs.setString(_chatBackgroundKey, next.id));
  }

  Future<bool> useThemeChatBackground() async {
    if (_chatBackgroundOverrideId == null) return true;
    _chatBackgroundOverrideId = null;
    notifyListeners();
    return _write((prefs) => prefs.remove(_chatBackgroundKey));
  }

  Future<bool> selectIconPack(String packId) async {
    final next = LoveHubIconPackCatalog.byId(packId);
    if (_iconPackOverrideId == next.id) return true;
    _iconPackOverrideId = next.id;
    notifyListeners();
    return _write((prefs) => prefs.setString(_taskbarIconsKey, next.id));
  }

  Future<bool> useThemeIconPack() async {
    if (_iconPackOverrideId == null) return true;
    _iconPackOverrideId = null;
    notifyListeners();
    return _write((prefs) => prefs.remove(_taskbarIconsKey));
  }

  /// Test-only reset that reloads state from the mocked preference store.
  @visibleForTesting
  Future<void> reloadForTesting() async {
    _loaded = false;
    _theme = LoveHubThemes.defaultTheme;
    _fontOverrideId = null;
    _chatBackgroundOverrideId = null;
    _iconPackOverrideId = null;
    _applyPalette(_theme);
    await load();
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
    AppColors.activatePalette(spec.palette);
  }

  Future<bool> _write(
    Future<bool> Function(SharedPreferences prefs) action,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await action(prefs);
    } catch (_) {
      // The appearance still applies for this session if storage is unavailable.
      return false;
    }
  }
}
