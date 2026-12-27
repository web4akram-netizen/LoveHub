import 'package:flutter/material.dart';

import 'lovehub_themes.dart';

/// LoveHub's active color palette, provided by the selected theme. Every
/// widget reads colors through these getters so changing the theme recolors
/// the whole app without touching individual screens.
abstract final class AppColors {
  static LoveHubPalette _palette = LoveHubThemes.defaultTheme.palette;

  static void activatePalette(LoveHubPalette palette) {
    _palette = palette;
  }

  static Color get background => _palette.background;
  static Color get backgroundDeep => _palette.backgroundDeep;
  static Color get backgroundTop => _palette.backgroundTop;
  static Color get surface => _palette.surface;
  static Color get surfaceHigh => _palette.surfaceHigh;
  static Color get surfaceGlass => _palette.surfaceGlass;
  static Color get inputFill => _palette.inputFill;
  static Color get primary => _palette.primary;
  static Color get primaryDeep => _palette.primaryDeep;
  static Color get primaryLight => _palette.primaryLight;
  static Color get accent => _palette.accent;
  static Color get chipText => _palette.chipText;
  static Color get textPrimary => _palette.textPrimary;
  static Color get textSecondary => _palette.textSecondary;
  static Color get textMuted => _palette.textMuted;
  static Color get border => _palette.border;
  static Color get borderSoft => _palette.borderSoft;
  static Color get success => _palette.success;
  static Color get purple => _palette.purple;
  static Color get error => _palette.error;
  static Color get warning => _palette.warning;

  // Backwards compatible alias used by older widgets.
  static Color get secondary => _palette.primaryDeep;
}

abstract final class AppGradients {
  static LoveHubPalette get _p => AppColors._palette;

  static LinearGradient get primaryButton => LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [_p.buttonStart, _p.primary, _p.buttonEnd],
      );

  static LinearGradient get primarySoft => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_p.primaryLight, _p.primary],
      );

  static LinearGradient get card => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_p.cardTop, _p.cardBottom],
      );

  static LinearGradient get cardElevated => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_p.cardElevatedTop, _p.cardElevatedBottom],
      );

  static LinearGradient get avatarRing => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_p.avatarRingStart, _p.avatarRingMid, _p.avatarRingEnd],
      );

  static LinearGradient get heart => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_p.avatarRingStart, _p.primary, _p.primaryDeep],
      );

  static LinearGradient get purplePill => LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          _p.purpleDeep,
          Color.lerp(_p.purpleDeep, _p.backgroundDeep, 0.42)!,
        ],
      );

  static LinearGradient get navBackground => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_p.navTop, _p.navBottom],
      );

  static LinearGradient get background => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_p.backgroundTop, _p.background, _p.backgroundDeep],
        stops: const [0, 0.48, 1],
      );
}

abstract final class AppRadius {
  static const card = 22.0;
  static const cardSmall = 16.0;
  static const input = 16.0;
  static const button = 16.0;
  static const pill = 999.0;
}

abstract final class AppTheme {
  /// Kept for existing callers; reflects the currently selected theme.
  static ThemeData get dark => forSpec(LoveHubThemes.byId(
        ThemeControllerData.activeId,
      ));

  static ThemeData forSpec(
    LoveHubThemeSpec spec, {
    LoveHubFontSpec? font,
  }) {
    AppColors.activatePalette(spec.palette);
    final p = spec.palette;
    final activeFont = font ?? LoveHubFonts.forTheme(spec);
    final bodyFont = activeFont.fontFamily;
    final headingFont = activeFont.headingFontFamily ?? activeFont.fontFamily;

    TextStyle? heading(TextStyle? style) => headingFont == null
        ? style
        : style?.copyWith(fontFamily: headingFont);

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: bodyFont,
      colorScheme: ColorScheme.fromSeed(
        seedColor: p.primary,
        brightness: Brightness.dark,
      ).copyWith(
        primary: p.primary,
        onPrimary: Colors.white,
        secondary: p.primaryLight,
        onSecondary: Colors.white,
        tertiary: p.success,
        onTertiary: const Color(0xFF04160D),
        surface: p.surface,
        onSurface: p.textPrimary,
        error: p.error,
        onError: Colors.white,
        outline: p.border,
        outlineVariant: p.borderSoft,
      ),
    );

    final textTheme = base.textTheme
        .apply(
          bodyColor: p.textPrimary,
          displayColor: p.textPrimary,
        )
        .copyWith(
          headlineLarge: heading(base.textTheme.headlineLarge?.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 30,
            height: 1.12,
            letterSpacing: -0.8,
          )),
          headlineMedium: heading(base.textTheme.headlineMedium?.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 27,
            height: 1.15,
            letterSpacing: -0.6,
          )),
          headlineSmall: heading(base.textTheme.headlineSmall?.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 23,
            height: 1.18,
            letterSpacing: -0.4,
          )),
          titleLarge: heading(base.textTheme.titleLarge?.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 20,
            height: 1.2,
          )),
          titleMedium: heading(base.textTheme.titleMedium?.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w600,
            fontSize: 16,
            height: 1.25,
          )),
          titleSmall: heading(base.textTheme.titleSmall?.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w600,
            fontSize: 14,
            height: 1.3,
          )),
          bodyLarge: base.textTheme.bodyLarge?.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w400,
            fontSize: 15,
            height: 1.5,
          ),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w400,
            fontSize: 14,
            height: 1.5,
          ),
          bodySmall: base.textTheme.bodySmall?.copyWith(
            color: p.textSecondary,
            fontWeight: FontWeight.w400,
            fontSize: 12,
            height: 1.4,
          ),
          labelLarge: base.textTheme.labelLarge?.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
          labelMedium: base.textTheme.labelMedium?.copyWith(
            color: p.textSecondary,
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
          labelSmall: base.textTheme.labelSmall?.copyWith(
            color: p.textMuted,
            fontWeight: FontWeight.w500,
            fontSize: 11,
            letterSpacing: 0.3,
          ),
        );

    OutlineInputBorder outline(
      Color color, {
      double width = 1.0,
      double radius = AppRadius.input,
    }) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: color, width: width),
        );

    const buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadius.button)),
    );

    return base.copyWith(
      textTheme: textTheme,
      scaffoldBackgroundColor: p.background,
      canvasColor: p.background,
      splashColor: p.primary.withOpacity(0.12),
      highlightColor: p.primary.withOpacity(0.06),
      dividerColor: p.borderSoft,
      iconTheme: IconThemeData(color: p.textSecondary, size: 22),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        foregroundColor: p.textPrimary,
        iconTheme: IconThemeData(color: p.textPrimary, size: 23),
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 18,
        ),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(AppRadius.card)),
          side: BorderSide(color: p.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.inputFill,
        isDense: false,
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: p.textMuted.withOpacity(0.75),
        ),
        labelStyle: textTheme.bodyMedium?.copyWith(
          color: p.textSecondary,
        ),
        floatingLabelStyle: textTheme.bodySmall?.copyWith(
          color: p.primaryLight,
          fontWeight: FontWeight.w600,
        ),
        prefixIconColor: p.accent.withOpacity(0.9),
        suffixIconColor: p.textMuted,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: outline(p.border),
        enabledBorder: outline(p.border),
        focusedBorder: outline(p.primary, width: 1.4),
        errorBorder: outline(p.error),
        focusedErrorBorder: outline(p.error, width: 1.4),
        disabledBorder: outline(p.borderSoft),
        helperStyle: textTheme.bodySmall?.copyWith(color: p.textMuted),
        errorStyle: textTheme.bodySmall?.copyWith(
          color: const Color(0xFFFF8FA6),
          fontWeight: FontWeight.w500,
        ),
        counterStyle: textTheme.bodySmall?.copyWith(color: p.textMuted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: p.primary.withOpacity(0.28),
          disabledForegroundColor: Colors.white60,
          minimumSize: const Size(64, 50),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: buttonShape,
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(64, 50),
          shape: buttonShape,
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.textPrimary,
          disabledForegroundColor: p.textMuted,
          minimumSize: const Size(64, 50),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          side: BorderSide(color: p.border, width: 1.1),
          shape: buttonShape,
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.primaryLight,
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadius.pill)),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surfaceHigh,
        selectedColor: p.primary,
        disabledColor: p.surface,
        side: BorderSide(color: p.border),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.pill)),
        ),
        labelStyle: textTheme.bodySmall?.copyWith(
          color: p.textSecondary,
          fontWeight: FontWeight.w600,
          fontSize: 12.5,
        ),
        secondaryLabelStyle: textTheme.bodySmall?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 12.5,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        showCheckmark: false,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : p.textMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? p.primary
              : p.surfaceHigh,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? p.primary
              : p.border,
        ),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        side: BorderSide(color: p.border, width: 1.6),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? p.primary
              : Colors.transparent,
        ),
        checkColor: const WidgetStatePropertyAll(Colors.white),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      dividerTheme: DividerThemeData(
        color: p.borderSoft,
        thickness: 1,
        space: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: p.border),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: p.textSecondary,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        modalBackgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: p.border,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.surfaceHigh,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: p.textPrimary,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: p.border),
        ),
        elevation: 0,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.primary,
        linearTrackColor: p.surfaceHigh,
        circularTrackColor: p.surfaceHigh,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.primary,
        selectionColor: p.primary.withOpacity(0.3),
        selectionHandleColor: p.primary,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: p.surfaceHigh,
        headerForegroundColor: p.textPrimary,
        dividerColor: p.borderSoft,
        cancelButtonStyle: TextButton.styleFrom(
          foregroundColor: p.textSecondary,
        ),
        confirmButtonStyle: TextButton.styleFrom(
          foregroundColor: p.primaryLight,
        ),
      ),
    );
  }
}

/// Small bridge so [AppTheme.dark] can read the active theme id without
/// importing the controller (which imports this file).
abstract final class ThemeControllerData {
  static String activeId = LoveHubThemes.defaultThemeId;
}
