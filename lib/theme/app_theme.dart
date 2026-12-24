import 'package:flutter/material.dart';

class AppTheme {
  // ── Easing curves ──────────────────────────────────────────────────────────
  // Emil's strong ease-out (also matches iOS spring feel)
  static const Cubic emilEaseOut = Cubic(0.23, 1.0, 0.32, 1.0);
  // iOS drawer / sheet curve (Ionic framework reference)
  static const Cubic iosDrawer = Cubic(0.32, 0.72, 0.0, 1.0);
  // General in-out for on-screen morphs
  static const Cubic emilEaseInOut = Cubic(0.77, 0.0, 0.175, 1.0);

  // ── Apple-calibrated durations ─────────────────────────────────────────────
  // Press feedback: 100ms (Apple HIG), exit slightly faster than enter
  static const Duration durationPress  = Duration(milliseconds: 100);
  static const Duration durationFast   = Duration(milliseconds: 160); // exit
  static const Duration durationNormal = Duration(milliseconds: 240); // enter
  static const Duration durationModal  = Duration(milliseconds: 300); // sheets

  // ── iOS System Color Palette ───────────────────────────────────────────────
  // Dark — OLED-tuned (systemBackground = #000000, secondarySystemBackground = #1C1C1E)
  static const Color darkBg              = Color(0xFF000000);
  static const Color darkSurface         = Color(0xFF1C1C1E);
  static const Color darkSurfaceElevated = Color(0xFF2C2C2E);
  static const Color darkSurfaceTertiary = Color(0xFF3A3A3C);
  static const Color darkBorder          = Color(0xFF38383A);
  static const Color darkSeparator       = Color(0xFF38383A);
  static const Color darkTextPrimary     = Color(0xFFFFFFFF);
  static const Color darkTextSecondary   = Color(0xFF8E8E93);
  static const Color darkTextTertiary    = Color(0xFF48484A);
  static const Color darkTextMuted       = Color(0xFF636366);

  // Light — iOS systemGroupedBackground
  static const Color lightBg              = Color(0xFFF2F2F7);
  static const Color lightSurface         = Color(0xFFFFFFFF);
  static const Color lightSurfaceElevated = Color(0xFFE5E5EA);
  static const Color lightSurfaceTertiary = Color(0xFFD1D1D6);
  static const Color lightBorder          = Color(0xFFC6C6C8);
  static const Color lightSeparator       = Color(0xFFC6C6C8);
  static const Color lightTextPrimary     = Color(0xFF000000);
  static const Color lightTextSecondary   = Color(0xFF3C3C43);
  static const Color lightTextTertiary    = Color(0xFF8E8E93);
  static const Color lightTextMuted       = Color(0xFFAEAEB2);

  // ── iOS System Blue / accents ──────────────────────────────────────────────
  static const Color primary         = Color(0xFF007AFF); // systemBlue
  static const Color primaryDark     = Color(0xFF0A84FF); // systemBlue dark
  static const Color accentIndigo    = Color(0xFF5856D6); // systemIndigo
  static const Color accentPurple    = Color(0xFFAF52DE); // systemPurple
  static const Color accentTeal      = Color(0xFF32ADE6); // systemTeal
  static const Color success         = Color(0xFF34C759); // systemGreen
  static const Color warning         = Color(0xFFFF9500); // systemOrange
  static const Color danger          = Color(0xFFFF3B30); // systemRed

  // ── Frosted glass material opacity ────────────────────────────────────────
  static const double frostOpacityDark  = 0.72;
  static const double frostOpacityLight = 0.78;

  // ── ThemeData ──────────────────────────────────────────────────────────────
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: darkBg,
      colorScheme: ColorScheme.dark(
        primary: primaryDark,
        secondary: accentIndigo,
        surface: darkSurface,
        onSurface: darkTextPrimary,
        error: danger,
        surfaceContainerHigh: darkSurfaceElevated,
      ),
      // SF Pro: system font on iOS/Android ≈ Roboto; closest feel
      fontFamily: null,
      appBarTheme: AppBarTheme(
        backgroundColor: darkBg.withValues(alpha: frostOpacityDark),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true, // Apple centers nav titles
        titleTextStyle: const TextStyle(
          color: darkTextPrimary,
          fontSize: 17,            // iOS nav bar title is 17pt semibold
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: EdgeInsets.zero,
      ),
      dividerTheme: const DividerThemeData(
        color: darkSeparator,
        thickness: 0.5,           // iOS hairline separator
        space: 0.5,
      ),
      listTileTheme: const ListTileThemeData(
        tileColor: Colors.transparent,
        contentPadding: EdgeInsets.symmetric(horizontal: 16),
      ),
    );
  }

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: lightBg,
      colorScheme: ColorScheme.light(
        primary: primary,
        secondary: accentIndigo,
        surface: lightSurface,
        onSurface: lightTextPrimary,
        error: danger,
        surfaceContainerHigh: lightSurfaceElevated,
      ),
      fontFamily: null,
      appBarTheme: AppBarTheme(
        backgroundColor: lightBg.withValues(alpha: frostOpacityLight),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: const TextStyle(
          color: lightTextPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: EdgeInsets.zero,
      ),
      dividerTheme: const DividerThemeData(
        color: lightSeparator,
        thickness: 0.5,
        space: 0.5,
      ),
      listTileTheme: const ListTileThemeData(
        tileColor: Colors.transparent,
        contentPadding: EdgeInsets.symmetric(horizontal: 16),
      ),
    );
  }

  // ── Typography helpers (SF Pro scale) ─────────────────────────────────────
  // Large Title: 34pt, weight 700, tracking −0.4
  static TextStyle largeTitle(bool isDark) => TextStyle(
        fontSize: 34,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.1,
        color: isDark ? darkTextPrimary : lightTextPrimary,
      );

  // Title 1: 28pt weight 700, tracking −0.3
  static TextStyle title1(bool isDark) => TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        height: 1.15,
        color: isDark ? darkTextPrimary : lightTextPrimary,
      );

  // Title 2: 22pt weight 700
  static TextStyle title2(bool isDark) => TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.26,
        height: 1.2,
        color: isDark ? darkTextPrimary : lightTextPrimary,
      );

  // Title 3: 20pt weight 600
  static TextStyle title3(bool isDark) => TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.25,
        color: isDark ? darkTextPrimary : lightTextPrimary,
      );

  // Headline: 17pt weight 600 (same size as body, but semibold)
  static TextStyle headline(bool isDark) => TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.3,
        color: isDark ? darkTextPrimary : lightTextPrimary,
      );

  // Body: 17pt weight 400, standard leading
  static TextStyle body(bool isDark) => TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.1,
        height: 1.4,
        color: isDark ? darkTextPrimary : lightTextPrimary,
      );

  // Subhead: 15pt weight 400
  static TextStyle subheadline(bool isDark) => TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.1,
        height: 1.35,
        color: isDark ? darkTextSecondary : lightTextSecondary,
      );

  // Footnote: 13pt weight 400
  static TextStyle footnote(bool isDark) => TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.0,
        height: 1.3,
        color: isDark ? darkTextSecondary : lightTextSecondary,
      );

  // Caption 1: 12pt weight 400
  static TextStyle caption1(bool isDark) => TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.0,
        height: 1.25,
        color: isDark ? darkTextTertiary : lightTextTertiary,
      );

  // Caption 2: 11pt weight 400 (smallest)
  static TextStyle caption2(bool isDark) => TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.06,  // small text gets slight positive tracking
        height: 1.25,
        color: isDark ? darkTextMuted : lightTextMuted,
      );
}
