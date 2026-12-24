import 'package:flutter/material.dart';

/// KeyShift v2 palette, tuned for the 10-foot Android TV layout.
class TvColors {
  static const bg = Color(0xFF0B0B0C);
  static const surface = Color(0xFF17171A);
  static const surfaceElevated = Color(0xFF24242A);
  static const segmentSelected = Color(0xFF2C2C32);
  static const olive = Color(0xFF26301A);
  static const border = Color(0xFF2B2B30);
  static const chipBorder = Color(0xFF34343A);
  static const divider = Color(0xFF26262B);
  static const lime = Color(0xFFC6F94A);
  static const limeBright = Color(0xFFD4FF63);
  static const orange = Color(0xFFFF5B22);
  static const orangeSoft = Color(0xFFB8431A);
  static const recordingBg = Color(0xFF2B160E);
  static const white = Colors.white;
  static const offWhite = Color(0xFFE7E7EC);
  static const muted = Color(0xFF8E8E93);
  static const mutedLight = Color(0xFFB7B7BE);
  static const mutedDark = Color(0xFF6C6C74);
  static const switchOffThumb = Color(0xFF7C7C84);
  static const switchOffBorder = Color(0xFF55555C);
}

ThemeData buildTvTheme() {
  const scheme = ColorScheme.dark(
    primary: TvColors.lime,
    onPrimary: TvColors.bg,
    secondary: TvColors.orange,
    onSecondary: TvColors.white,
    surface: TvColors.surface,
    onSurface: TvColors.white,
    error: TvColors.orange,
    onError: TvColors.white,
    outline: TvColors.chipBorder,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: TvColors.bg,
    colorScheme: scheme,
  );

  return base.copyWith(
    canvasColor: TvColors.surface,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: TvColors.lime,
      selectionColor: Color(0x66C6F94A),
      selectionHandleColor: TvColors.lime,
    ),
    dividerTheme: const DividerThemeData(
      color: TvColors.divider,
      thickness: 1,
      space: 1,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: TvColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: TvColors.chipBorder),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: TvColors.surfaceElevated,
      hintStyle: const TextStyle(color: TvColors.muted, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: TvColors.chipBorder, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: TvColors.lime, width: 2.2),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: TvColors.chipBorder, width: 1.2),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: TvColors.surfaceElevated,
      contentTextStyle: const TextStyle(
        color: TvColors.offWhite,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: TvColors.chipBorder),
      ),
      elevation: 0,
    ),
    textTheme: base.textTheme.apply(
      bodyColor: TvColors.offWhite,
      displayColor: TvColors.white,
    ),
  );
}
