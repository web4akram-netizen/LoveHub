import 'package:flutter/material.dart';

/// Category shown in the theme picker. Every theme is available to everyone
/// regardless of the signed-in user's gender.
enum LoveHubThemeCategory { men, women }

/// Icon pack used by a theme. Changing theme changes the navigation and
/// common action icon designs as well as colors and typography.
class LoveHubIcons {
  const LoveHubIcons({
    required this.discover,
    required this.discoverActive,
    required this.feed,
    required this.feedActive,
    required this.chats,
    required this.chatsActive,
    required this.profile,
    required this.profileActive,
    required this.heart,
    required this.heartOutline,
    required this.settings,
    required this.theme,
    required this.connections,
    required this.back,
    required this.more,
    required this.send,
    required this.mic,
    required this.image,
    required this.check,
    required this.checkAll,
    required this.play,
    required this.download,
    required this.close,
  });

  final IconData discover;
  final IconData discoverActive;
  final IconData feed;
  final IconData feedActive;
  final IconData chats;
  final IconData chatsActive;
  final IconData profile;
  final IconData profileActive;
  final IconData heart;
  final IconData heartOutline;
  final IconData settings;
  final IconData theme;
  final IconData connections;
  final IconData back;
  final IconData more;
  final IconData send;
  final IconData mic;
  final IconData image;
  final IconData check;
  final IconData checkAll;
  final IconData play;
  final IconData download;
  final IconData close;
}

abstract final class LoveHubIconPacks {
  static const rounded = LoveHubIcons(
    discover: Icons.explore_outlined,
    discoverActive: Icons.explore_rounded,
    feed: Icons.dynamic_feed_outlined,
    feedActive: Icons.dynamic_feed_rounded,
    chats: Icons.chat_bubble_outline_rounded,
    chatsActive: Icons.chat_bubble_rounded,
    profile: Icons.person_outline_rounded,
    profileActive: Icons.person_rounded,
    heart: Icons.favorite_rounded,
    heartOutline: Icons.favorite_border_rounded,
    settings: Icons.settings_rounded,
    theme: Icons.palette_rounded,
    connections: Icons.people_alt_rounded,
    back: Icons.arrow_back_ios_new_rounded,
    more: Icons.more_horiz_rounded,
    send: Icons.send_rounded,
    mic: Icons.mic_rounded,
    image: Icons.image_rounded,
    check: Icons.check_rounded,
    checkAll: Icons.done_all_rounded,
    play: Icons.play_arrow_rounded,
    download: Icons.download_rounded,
    close: Icons.close_rounded,
  );

  static const outlined = LoveHubIcons(
    discover: Icons.explore_outlined,
    discoverActive: Icons.travel_explore_outlined,
    feed: Icons.dynamic_feed_outlined,
    feedActive: Icons.article_outlined,
    chats: Icons.chat_bubble_outline_outlined,
    chatsActive: Icons.forum_outlined,
    profile: Icons.person_outline_outlined,
    profileActive: Icons.account_circle_outlined,
    heart: Icons.favorite_outline,
    heartOutline: Icons.favorite_border,
    settings: Icons.settings_outlined,
    theme: Icons.palette_outlined,
    connections: Icons.people_outline,
    back: Icons.arrow_back_outlined,
    more: Icons.more_horiz_outlined,
    send: Icons.send_outlined,
    mic: Icons.mic_none_outlined,
    image: Icons.image_outlined,
    check: Icons.check_outlined,
    checkAll: Icons.done_all_outlined,
    play: Icons.play_arrow_outlined,
    download: Icons.download_outlined,
    close: Icons.close_outlined,
  );

  static const sharp = LoveHubIcons(
    discover: Icons.explore_sharp,
    discoverActive: Icons.explore_sharp,
    feed: Icons.dynamic_feed_sharp,
    feedActive: Icons.dynamic_feed_sharp,
    chats: Icons.chat_bubble_sharp,
    chatsActive: Icons.chat_bubble_sharp,
    profile: Icons.person_sharp,
    profileActive: Icons.person_sharp,
    heart: Icons.favorite_sharp,
    heartOutline: Icons.favorite_border_sharp,
    settings: Icons.settings_sharp,
    theme: Icons.palette_sharp,
    connections: Icons.people_alt_sharp,
    back: Icons.arrow_back_ios_new_sharp,
    more: Icons.more_horiz_sharp,
    send: Icons.send_sharp,
    mic: Icons.mic_sharp,
    image: Icons.image_sharp,
    check: Icons.check_sharp,
    checkAll: Icons.done_all_sharp,
    play: Icons.play_arrow_sharp,
    download: Icons.download_sharp,
    close: Icons.close_sharp,
  );
}

/// Full color palette for a theme. Widgets read the active palette through
/// [AppColors] so every screen recolors instantly when the theme changes.
class LoveHubPalette {
  const LoveHubPalette({
    required this.background,
    required this.backgroundDeep,
    required this.backgroundTop,
    required this.surface,
    required this.surfaceHigh,
    required this.surfaceGlass,
    required this.inputFill,
    required this.cardTop,
    required this.cardBottom,
    required this.cardElevatedTop,
    required this.cardElevatedBottom,
    required this.navTop,
    required this.navBottom,
    required this.primary,
    required this.primaryDeep,
    required this.primaryLight,
    required this.accent,
    required this.chipText,
    required this.buttonStart,
    required this.buttonEnd,
    required this.avatarRingStart,
    required this.avatarRingMid,
    required this.avatarRingEnd,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.border,
    required this.borderSoft,
    required this.success,
    required this.purple,
    required this.purpleDeep,
    required this.error,
    required this.warning,
  });

  final Color background;
  final Color backgroundDeep;
  final Color backgroundTop;
  final Color surface;
  final Color surfaceHigh;
  final Color surfaceGlass;
  final Color inputFill;
  final Color cardTop;
  final Color cardBottom;
  final Color cardElevatedTop;
  final Color cardElevatedBottom;
  final Color navTop;
  final Color navBottom;
  final Color primary;
  final Color primaryDeep;
  final Color primaryLight;
  final Color accent;
  final Color chipText;
  final Color buttonStart;
  final Color buttonEnd;
  final Color avatarRingStart;
  final Color avatarRingMid;
  final Color avatarRingEnd;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color border;
  final Color borderSoft;
  final Color success;
  final Color purple;
  final Color purpleDeep;
  final Color error;
  final Color warning;
}

class LoveHubThemeSpec {
  const LoveHubThemeSpec({
    required this.id,
    required this.name,
    required this.tagline,
    required this.category,
    required this.fontFamily,
    required this.headingFontFamily,
    required this.fontLabel,
    required this.icons,
    required this.chatBackground,
    required this.palette,
  });

  final String id;
  final String name;
  final String tagline;
  final LoveHubThemeCategory category;
  final String? fontFamily;
  final String? headingFontFamily;
  final String fontLabel;
  final LoveHubIcons icons;
  final String chatBackground;
  final LoveHubPalette palette;
}

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

LoveHubPalette _palette({
  required int background,
  required int surface,
  required int surfaceHigh,
  required int primary,
  required int primaryDeep,
  required int primaryLight,
  required int accent,
  required int border,
  required int textSecondary,
  required int textMuted,
  int success = 0xFF39E58C,
  int purple = 0xFFA78BFA,
  int error = 0xFFFF4D6D,
  int warning = 0xFFFFB454,
  int? purpleDeep,
  int? textPrimary,
}) {
  final bg = Color(background);
  final surf = Color(surface);
  final surfHigh = Color(surfaceHigh);
  final primaryColor = Color(primary);
  final primaryDeepColor = Color(primaryDeep);
  final primaryLightColor = Color(primaryLight);
  final accentColor = Color(accent);
  final borderColor = Color(border);
  final purpleColor = Color(purple);
  final purpleDeepColor = Color(purpleDeep ?? purple);
  return LoveHubPalette(
    background: bg,
    backgroundDeep: _mix(bg, Colors.black, 0.42),
    backgroundTop: _mix(bg, primaryDeepColor, 0.14),
    surface: surf,
    surfaceHigh: surfHigh,
    surfaceGlass: _mix(surfHigh, primaryColor, 0.05),
    inputFill: _mix(surf, Colors.white, 0.035),
    cardTop: surfHigh,
    cardBottom: surf,
    cardElevatedTop: _mix(surfHigh, primaryColor, 0.07),
    cardElevatedBottom: _mix(surf, bg, 0.35),
    navTop: surfHigh,
    navBottom: _mix(bg, Colors.black, 0.18),
    primary: primaryColor,
    primaryDeep: primaryDeepColor,
    primaryLight: primaryLightColor,
    accent: accentColor,
    chipText: _mix(accentColor, Colors.white, 0.30),
    buttonStart: _mix(primaryLightColor, Colors.white, 0.10),
    buttonEnd: primaryDeepColor,
    avatarRingStart: accentColor,
    avatarRingMid: primaryColor,
    avatarRingEnd: purpleColor,
    textPrimary: Color(textPrimary ?? 0xFFFFF7F9),
    textSecondary: Color(textSecondary),
    textMuted: Color(textMuted),
    border: borderColor,
    borderSoft: _mix(borderColor, bg, 0.45),
    success: Color(success),
    purple: purpleColor,
    purpleDeep: purpleDeepColor,
    error: Color(error),
    warning: Color(warning),
  );
}

abstract final class LoveHubThemes {
  static const String defaultThemeId = 'rose_crimson';
  static const String roseBackground = 'assets/chat_backgrounds/rose.png';

  static final List<LoveHubThemeSpec> all = <LoveHubThemeSpec>[
    // ---------------------------------------------------------------------
    // Men
    // ---------------------------------------------------------------------
    LoveHubThemeSpec(
      id: 'midnight_titan',
      name: 'Midnight Titan',
      tagline: 'Deep navy with electric blue light',
      category: LoveHubThemeCategory.men,
      fontFamily: 'Montserrat',
      headingFontFamily: 'Montserrat',
      fontLabel: 'Montserrat',
      icons: LoveHubIconPacks.sharp,
      chatBackground: 'assets/chat_backgrounds/ocean.png',
      palette: _palette(
        background: 0xFF07111F,
        surface: 0xFF0D1C30,
        surfaceHigh: 0xFF142944,
        primary: 0xFF2F7DFF,
        primaryDeep: 0xFF1D4ED8,
        primaryLight: 0xFF5FA8FF,
        accent: 0xFF38BDF8,
        border: 0xFF1E3A5F,
        textSecondary: 0xFFC9D9F0,
        textMuted: 0xFF89A5C7,
        purple: 0xFF818CF8,
      ),
    ),
    LoveHubThemeSpec(
      id: 'emerald_gentleman',
      name: 'Emerald Gentleman',
      tagline: 'Forest green with polished jade accents',
      category: LoveHubThemeCategory.men,
      fontFamily: 'PlayfairDisplay',
      headingFontFamily: 'PlayfairDisplay',
      fontLabel: 'Playfair Display',
      icons: LoveHubIconPacks.rounded,
      chatBackground: 'assets/chat_backgrounds/emerald.png',
      palette: _palette(
        background: 0xFF071B15,
        surface: 0xFF0D2A21,
        surfaceHigh: 0xFF143B2F,
        primary: 0xFF12B981,
        primaryDeep: 0xFF047857,
        primaryLight: 0xFF34D399,
        accent: 0xFF6EE7B7,
        border: 0xFF1F4A3C,
        textSecondary: 0xFFCFE9DF,
        textMuted: 0xFF89B2A3,
        purple: 0xFF5EEAD4,
      ),
    ),
    LoveHubThemeSpec(
      id: 'obsidian_gold',
      name: 'Obsidian Gold',
      tagline: 'Black velvet with warm gold detailing',
      category: LoveHubThemeCategory.men,
      fontFamily: 'Cinzel',
      headingFontFamily: 'Cinzel',
      fontLabel: 'Cinzel',
      icons: LoveHubIconPacks.outlined,
      chatBackground: 'assets/chat_backgrounds/gold.png',
      palette: _palette(
        background: 0xFF141006,
        surface: 0xFF20180A,
        surfaceHigh: 0xFF2D2110,
        primary: 0xFFE3AE4B,
        primaryDeep: 0xFFB7791F,
        primaryLight: 0xFFF6D086,
        accent: 0xFFFFD98A,
        border: 0xFF41321A,
        textSecondary: 0xFFEADFC8,
        textMuted: 0xFFB3A284,
        purple: 0xFFD8B4FE,
      ),
    ),
    LoveHubThemeSpec(
      id: 'crimson_knight',
      name: 'Crimson Knight',
      tagline: 'Charcoal armor with bold crimson',
      category: LoveHubThemeCategory.men,
      fontFamily: 'Montserrat',
      headingFontFamily: 'Montserrat',
      fontLabel: 'Montserrat',
      icons: LoveHubIconPacks.sharp,
      chatBackground: 'assets/chat_backgrounds/cherry.png',
      palette: _palette(
        background: 0xFF1C0A0E,
        surface: 0xFF2A1016,
        surfaceHigh: 0xFF391720,
        primary: 0xFFE0525E,
        primaryDeep: 0xFFB91C1C,
        primaryLight: 0xFFF87171,
        accent: 0xFFFCA5A5,
        border: 0xFF4A2029,
        textSecondary: 0xFFF0D4D7,
        textMuted: 0xFFBE9298,
        purple: 0xFFF0ABFC,
      ),
    ),
    LoveHubThemeSpec(
      id: 'royal_indigo',
      name: 'Royal Indigo',
      tagline: 'Midnight violet with regal indigo',
      category: LoveHubThemeCategory.men,
      fontFamily: 'Poppins',
      headingFontFamily: 'Poppins',
      fontLabel: 'Poppins',
      icons: LoveHubIconPacks.rounded,
      chatBackground: 'assets/chat_backgrounds/lavender.png',
      palette: _palette(
        background: 0xFF0D1029,
        surface: 0xFF161A3C,
        surfaceHigh: 0xFF212750,
        primary: 0xFF6366F1,
        primaryDeep: 0xFF4338CA,
        primaryLight: 0xFF818CF8,
        accent: 0xFFA5B4FC,
        border: 0xFF343B70,
        textSecondary: 0xFFD4D8F5,
        textMuted: 0xFF9AA2D0,
        purple: 0xFFC084FC,
      ),
    ),
    LoveHubThemeSpec(
      id: 'arctic_steel',
      name: 'Arctic Steel',
      tagline: 'Glacier blue on midnight steel',
      category: LoveHubThemeCategory.men,
      fontFamily: 'Quicksand',
      headingFontFamily: 'Quicksand',
      fontLabel: 'Quicksand',
      icons: LoveHubIconPacks.outlined,
      chatBackground: 'assets/chat_backgrounds/steel.png',
      palette: _palette(
        background: 0xFF0A1824,
        surface: 0xFF112436,
        surfaceHigh: 0xFF193248,
        primary: 0xFF38BDF8,
        primaryDeep: 0xFF0284C7,
        primaryLight: 0xFF7DD3FC,
        accent: 0xFFA5F3FC,
        border: 0xFF24465F,
        textSecondary: 0xFFD4E7F5,
        textMuted: 0xFF90AEC6,
        purple: 0xFFA78BFA,
      ),
    ),
    LoveHubThemeSpec(
      id: 'bronze_forge',
      name: 'Bronze Forge',
      tagline: 'Smoked amber and hammered bronze',
      category: LoveHubThemeCategory.men,
      fontFamily: 'CormorantGaramond',
      headingFontFamily: 'CormorantGaramond',
      fontLabel: 'Cormorant Garamond',
      icons: LoveHubIconPacks.rounded,
      chatBackground: 'assets/chat_backgrounds/bronze.png',
      palette: _palette(
        background: 0xFF1A110A,
        surface: 0xFF271A10,
        surfaceHigh: 0xFF362417,
        primary: 0xFFD97706,
        primaryDeep: 0xFF92400E,
        primaryLight: 0xFFF59E0B,
        accent: 0xFFFCD34D,
        border: 0xFF4A3120,
        textSecondary: 0xFFF0E0CF,
        textMuted: 0xFFB79E84,
        purple: 0xFFD8B4FE,
      ),
    ),

    // ---------------------------------------------------------------------
    // Women
    // ---------------------------------------------------------------------
    LoveHubThemeSpec(
      id: defaultThemeId,
      name: 'Rose Crimson',
      tagline: 'The classic LoveHub rose and crimson',
      category: LoveHubThemeCategory.women,
      fontFamily: null,
      headingFontFamily: null,
      fontLabel: 'Classic',
      icons: LoveHubIconPacks.rounded,
      chatBackground: roseBackground,
      palette: _palette(
        background: 0xFF0F0A0D,
        surface: 0xFF160F13,
        surfaceHigh: 0xFF1F151B,
        primary: 0xFFFF2A55,
        primaryDeep: 0xFFE91E63,
        primaryLight: 0xFFFF4081,
        accent: 0xFFFF7A99,
        border: 0xFF2D2027,
        textSecondary: 0xFFD9C7CD,
        textMuted: 0xFF9D8A91,
        purple: 0xFFA78BFA,
      ),
    ),
    LoveHubThemeSpec(
      id: 'rose_blush',
      name: 'Rose Blush',
      tagline: 'Soft blush petals with romantic serif',
      category: LoveHubThemeCategory.women,
      fontFamily: 'PlayfairDisplay',
      headingFontFamily: 'PlayfairDisplay',
      fontLabel: 'Playfair Display',
      icons: LoveHubIconPacks.rounded,
      chatBackground: 'assets/chat_backgrounds/peach.png',
      palette: _palette(
        background: 0xFF24101A,
        surface: 0xFF341726,
        surfaceHigh: 0xFF442035,
        primary: 0xFFFF5C95,
        primaryDeep: 0xFFDB2777,
        primaryLight: 0xFFFF8FB8,
        accent: 0xFFFFB3CE,
        border: 0xFF5A3048,
        textSecondary: 0xFFF3D7E3,
        textMuted: 0xFFC29BB0,
        purple: 0xFFE879F9,
      ),
    ),
    LoveHubThemeSpec(
      id: 'lavender_dream',
      name: 'Lavender Dream',
      tagline: 'Dreamy lilac and soft violet glow',
      category: LoveHubThemeCategory.women,
      fontFamily: 'Quicksand',
      headingFontFamily: 'Quicksand',
      fontLabel: 'Quicksand',
      icons: LoveHubIconPacks.outlined,
      chatBackground: 'assets/chat_backgrounds/lavender.png',
      palette: _palette(
        background: 0xFF17102B,
        surface: 0xFF22183D,
        surfaceHigh: 0xFF2E2252,
        primary: 0xFFA78BFA,
        primaryDeep: 0xFF7C3AED,
        primaryLight: 0xFFC4B5FD,
        accent: 0xFFDDD6FE,
        border: 0xFF453571,
        textSecondary: 0xFFE2DCF5,
        textMuted: 0xFFA99EC9,
        purple: 0xFFF0ABFC,
      ),
    ),
    LoveHubThemeSpec(
      id: 'cherry_blossom',
      name: 'Cherry Blossom',
      tagline: 'Spring cherry petals in vivid pink',
      category: LoveHubThemeCategory.women,
      fontFamily: 'Poppins',
      headingFontFamily: 'Poppins',
      fontLabel: 'Poppins',
      icons: LoveHubIconPacks.rounded,
      chatBackground: 'assets/chat_backgrounds/cherry.png',
      palette: _palette(
        background: 0xFF260D16,
        surface: 0xFF37131F,
        surfaceHigh: 0xFF481A29,
        primary: 0xFFF43F5E,
        primaryDeep: 0xFFBE123C,
        primaryLight: 0xFFFB7185,
        accent: 0xFFFDA4AF,
        border: 0xFF5E2A3A,
        textSecondary: 0xFFF5D8DE,
        textMuted: 0xFFC59AA8,
        purple: 0xFFD8B4FE,
      ),
    ),
    LoveHubThemeSpec(
      id: 'peach_glow',
      name: 'Peach Glow',
      tagline: 'Warm peach sunset with coral light',
      category: LoveHubThemeCategory.women,
      fontFamily: 'CormorantGaramond',
      headingFontFamily: 'CormorantGaramond',
      fontLabel: 'Cormorant Garamond',
      icons: LoveHubIconPacks.outlined,
      chatBackground: 'assets/chat_backgrounds/peach.png',
      palette: _palette(
        background: 0xFF2A1712,
        surface: 0xFF3B211A,
        surfaceHigh: 0xFF4C2C23,
        primary: 0xFFFF7F6A,
        primaryDeep: 0xFFE05A45,
        primaryLight: 0xFFFFA08F,
        accent: 0xFFFFC2B3,
        border: 0xFF633A2E,
        textSecondary: 0xFFF5DDD2,
        textMuted: 0xFFC7A194,
        purple: 0xFFF0ABFC,
      ),
    ),
    LoveHubThemeSpec(
      id: 'amethyst_night',
      name: 'Amethyst Night',
      tagline: 'Jewel violet with candlelit elegance',
      category: LoveHubThemeCategory.women,
      fontFamily: 'Cinzel',
      headingFontFamily: 'Cinzel',
      fontLabel: 'Cinzel',
      icons: LoveHubIconPacks.sharp,
      chatBackground: 'assets/chat_backgrounds/amethyst.png',
      palette: _palette(
        background: 0xFF1B0D2B,
        surface: 0xFF29143E,
        surfaceHigh: 0xFF371C52,
        primary: 0xFFC084FC,
        primaryDeep: 0xFF9333EA,
        primaryLight: 0xFFD8B4FE,
        accent: 0xFFE9D5FF,
        border: 0xFF523073,
        textSecondary: 0xFFE6D8F5,
        textMuted: 0xFFAD98C7,
        purple: 0xFFF472B6,
      ),
    ),
    LoveHubThemeSpec(
      id: 'golden_diva',
      name: 'Golden Diva',
      tagline: 'Champagne gold with vintage glamour',
      category: LoveHubThemeCategory.women,
      fontFamily: 'Cinzel',
      headingFontFamily: 'Cinzel',
      fontLabel: 'Cinzel',
      icons: LoveHubIconPacks.rounded,
      chatBackground: 'assets/chat_backgrounds/gold.png',
      palette: _palette(
        background: 0xFF231910,
        surface: 0xFF312317,
        surfaceHigh: 0xFF40301F,
        primary: 0xFFEAB308,
        primaryDeep: 0xFFCA8A04,
        primaryLight: 0xFFFDE047,
        accent: 0xFFFFE08A,
        border: 0xFF5A4329,
        textSecondary: 0xFFF2E4CC,
        textMuted: 0xFFBBA386,
        purple: 0xFFF0ABFC,
      ),
    ),
  ];

  static LoveHubThemeSpec get defaultTheme => all.firstWhere(
        (theme) => theme.id == defaultThemeId,
        orElse: () => all.first,
      );

  static LoveHubThemeSpec byId(String? id) {
    if (id == null) return defaultTheme;
    for (final theme in all) {
      if (theme.id == id) return theme;
    }
    return defaultTheme;
  }

  static List<LoveHubThemeSpec> forCategory(LoveHubThemeCategory category) =>
      [for (final theme in all) if (theme.category == category) theme];
}
/// Selectable app-wide font family. Every user can pick any font
/// independently from the active color theme.
class LoveHubFontSpec {
  const LoveHubFontSpec({
    required this.id,
    required this.name,
    required this.description,
    required this.fontFamily,
    required this.headingFontFamily,
  });

  final String id;
  final String name;
  final String description;
  final String? fontFamily;
  final String? headingFontFamily;
}

abstract final class LoveHubFonts {
  static const String defaultFontId = 'classic';

  static const List<LoveHubFontSpec> all = <LoveHubFontSpec>[
    LoveHubFontSpec(
      id: defaultFontId,
      name: 'Classic',
      description: 'Clean system font',
      fontFamily: null,
      headingFontFamily: null,
    ),
    LoveHubFontSpec(
      id: 'poppins',
      name: 'Poppins',
      description: 'Modern geometric sans',
      fontFamily: 'Poppins',
      headingFontFamily: 'Poppins',
    ),
    LoveHubFontSpec(
      id: 'montserrat',
      name: 'Montserrat',
      description: 'Bold urban sans',
      fontFamily: 'Montserrat',
      headingFontFamily: 'Montserrat',
    ),
    LoveHubFontSpec(
      id: 'playfair',
      name: 'Playfair Display',
      description: 'Elegant editorial serif',
      fontFamily: 'PlayfairDisplay',
      headingFontFamily: 'PlayfairDisplay',
    ),
    LoveHubFontSpec(
      id: 'cinzel',
      name: 'Cinzel',
      description: 'Engraved Roman capitals',
      fontFamily: 'Cinzel',
      headingFontFamily: 'Cinzel',
    ),
    LoveHubFontSpec(
      id: 'quicksand',
      name: 'Quicksand',
      description: 'Soft rounded sans',
      fontFamily: 'Quicksand',
      headingFontFamily: 'Quicksand',
    ),
    LoveHubFontSpec(
      id: 'cormorant',
      name: 'Cormorant Garamond',
      description: 'Refined literary serif',
      fontFamily: 'CormorantGaramond',
      headingFontFamily: 'CormorantGaramond',
    ),
  ];

  static LoveHubFontSpec get defaultFont =>
      all.firstWhere((font) => font.id == defaultFontId);

  static LoveHubFontSpec byId(String? id) {
    if (id != null) {
      for (final font in all) {
        if (font.id == id) return font;
      }
    }
    return defaultFont;
  }

  static LoveHubFontSpec forTheme(LoveHubThemeSpec theme) {
    final family = theme.fontFamily;
    if (family == null) return defaultFont;
    for (final font in all) {
      if (font.fontFamily == family) return font;
    }
    return defaultFont;
  }
}

/// Selectable image used behind the chat conversation.
class LoveHubChatBackgroundSpec {
  const LoveHubChatBackgroundSpec({
    required this.id,
    required this.name,
    required this.description,
    required this.asset,
  });

  final String id;
  final String name;
  final String description;
  final String asset;
}

abstract final class LoveHubChatBackgrounds {
  static const String defaultBackgroundId = 'rose';

  static const List<LoveHubChatBackgroundSpec> all =
      <LoveHubChatBackgroundSpec>[
    LoveHubChatBackgroundSpec(
      id: defaultBackgroundId,
      name: 'Rose',
      description: 'Soft crimson petals',
      asset: 'assets/chat_backgrounds/rose.png',
    ),
    LoveHubChatBackgroundSpec(
      id: 'ocean',
      name: 'Ocean',
      description: 'Deep blue waves',
      asset: 'assets/chat_backgrounds/ocean.png',
    ),
    LoveHubChatBackgroundSpec(
      id: 'emerald',
      name: 'Emerald',
      description: 'Quiet forest glow',
      asset: 'assets/chat_backgrounds/emerald.png',
    ),
    LoveHubChatBackgroundSpec(
      id: 'gold',
      name: 'Gold',
      description: 'Warm gilded light',
      asset: 'assets/chat_backgrounds/gold.png',
    ),
    LoveHubChatBackgroundSpec(
      id: 'lavender',
      name: 'Lavender',
      description: 'Dreamy violet mist',
      asset: 'assets/chat_backgrounds/lavender.png',
    ),
    LoveHubChatBackgroundSpec(
      id: 'cherry',
      name: 'Cherry',
      description: 'Spring blossom pink',
      asset: 'assets/chat_backgrounds/cherry.png',
    ),
    LoveHubChatBackgroundSpec(
      id: 'peach',
      name: 'Peach',
      description: 'Warm coral sunset',
      asset: 'assets/chat_backgrounds/peach.png',
    ),
    LoveHubChatBackgroundSpec(
      id: 'steel',
      name: 'Steel',
      description: 'Cool arctic blue',
      asset: 'assets/chat_backgrounds/steel.png',
    ),
    LoveHubChatBackgroundSpec(
      id: 'amethyst',
      name: 'Amethyst',
      description: 'Jewel violet night',
      asset: 'assets/chat_backgrounds/amethyst.png',
    ),
    LoveHubChatBackgroundSpec(
      id: 'bronze',
      name: 'Bronze',
      description: 'Smoked amber metal',
      asset: 'assets/chat_backgrounds/bronze.png',
    ),
  ];

  static LoveHubChatBackgroundSpec get defaultBackground => all.firstWhere(
        (background) => background.id == defaultBackgroundId,
      );

  static LoveHubChatBackgroundSpec byId(String? id) {
    if (id != null) {
      for (final background in all) {
        if (background.id == id) return background;
      }
    }
    return defaultBackground;
  }

  static LoveHubChatBackgroundSpec forTheme(LoveHubThemeSpec theme) {
    for (final background in all) {
      if (background.asset == theme.chatBackground) return background;
    }
    return defaultBackground;
  }
}

/// Selectable bottom taskbar / navigation icon style.
class LoveHubIconPackSpec {
  const LoveHubIconPackSpec({
    required this.id,
    required this.name,
    required this.description,
    required this.icons,
  });

  final String id;
  final String name;
  final String description;
  final LoveHubIcons icons;
}

abstract final class LoveHubIconPackCatalog {
  static const String defaultPackId = 'rounded';

  static const List<LoveHubIconPackSpec> all = <LoveHubIconPackSpec>[
    LoveHubIconPackSpec(
      id: defaultPackId,
      name: 'Rounded',
      description: 'Soft friendly curves',
      icons: LoveHubIconPacks.rounded,
    ),
    LoveHubIconPackSpec(
      id: 'outlined',
      name: 'Outlined',
      description: 'Light airy line icons',
      icons: LoveHubIconPacks.outlined,
    ),
    LoveHubIconPackSpec(
      id: 'sharp',
      name: 'Sharp',
      description: 'Crisp angular edges',
      icons: LoveHubIconPacks.sharp,
    ),
  ];

  static LoveHubIconPackSpec get defaultPack =>
      all.firstWhere((pack) => pack.id == defaultPackId);

  static LoveHubIconPackSpec byId(String? id) {
    if (id != null) {
      for (final pack in all) {
        if (pack.id == id) return pack;
      }
    }
    return defaultPack;
  }

  static LoveHubIconPackSpec forTheme(LoveHubThemeSpec theme) {
    for (final pack in all) {
      if (identical(pack.icons, theme.icons)) return pack;
    }
    return defaultPack;
  }
}
