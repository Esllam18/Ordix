import 'package:flutter/material.dart';

abstract final class SignalTheme {
  static const lightBackground = Color(0xFFEFF0EB);
  static const lightSurface = Color(0xFFFAFBF7);
  static const lightText = Color(0xFF252B28);
  static const lightPrimary = Color(0xFF3B5126);
  static const darkBackground = Color(0xFF181C1A);
  static const darkSurface = Color(0xFF222724);
  static const darkText = Color(0xFFEDF0E6);
  static const darkPrimary = Color(0xFFD0E87A);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final primary = dark ? darkPrimary : lightPrimary;
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: brightness,
    ).copyWith(
      primary: primary,
      onPrimary: dark ? const Color(0xFF202719) : Colors.white,
      surface: dark ? darkSurface : lightSurface,
      onSurface: dark ? darkText : lightText,
      onSurfaceVariant: dark
          ? const Color(0xFFAEB7AA)
          : const Color(0xFF62695F),
      outlineVariant: dark
          ? const Color(0xFF3C463C)
          : const Color(0xFFD8DCD3),
      error: dark ? const Color(0xFFFF9696) : const Color(0xFFA63235),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: dark ? darkBackground : lightBackground,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
          ),
        ),
      ),
    );
  }
}

abstract final class OrdixBreakpoints {
  static const compact = 600.0;
  static const expanded = 840.0;
  static const large = 1200.0;
}
