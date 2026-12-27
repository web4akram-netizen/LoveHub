import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';
import 'lovehub_themes.dart';

/// Persists the selected theme locally and updates the active palette used
/// by every app widget.
class ThemeController extends ChangeNotifier {
  ThemeController._();

  static final ThemeController instance = ThemeController._();
  static const String _prefsKey = 'lovehub_theme_id';

  LoveHubThemeSpec _theme = LoveHubThemes.defaultTheme;
  bool _loaded = false;

  LoveHubThemeSpec get theme => _theme;
  bool get loaded => _loaded;

  Future<void> load() async {
    if (_loaded) return;
    String? storedId;
    try {
      final prefs = await SharedPreferences.getInstance();
      storedId = prefs.getString(_prefsKey);
    } catch (_) {
      storedId = null;
    }
    _apply(LoveHubThemes.byId(storedId));
    _loaded = true;
  }

  Future<void> select(String themeId) async {
    final next = LoveHubThemes.byId(themeId);
    if (next.id == _theme.id) return;
    _apply(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, next.id);
    } catch (_) {
      // The theme still applies for this session if storage is unavailable.
    }
    notifyListeners();
  }

  void _apply(LoveHubThemeSpec spec) {
    _theme = spec;
    ThemeControllerData.activeId = spec.id;
    AppColors.activatePalette(spec.palette);
  }
}
