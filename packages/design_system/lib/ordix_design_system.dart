import 'package:flutter/material.dart';

export 'src/signal_panel.dart';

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
      primaryContainer: dark ? const Color(0xFF343E27) : const Color(0xFFE6EDCF),
      onPrimaryContainer: dark ? const Color(0xFFD5ED85) : lightPrimary,
      surface: dark ? darkSurface : lightSurface,
      onSurface: dark ? darkText : lightText,
      onSurfaceVariant: dark ? const Color(0xFFAEB7AA) : const Color(0xFF62695F),
      outlineVariant: dark ? const Color(0xFF3C463C) : const Color(0xFFD8DCD3),
      outline: dark ? const Color(0xFF82907F) : const Color(0xFF777E72),
      error: dark ? const Color(0xFFFF9696) : const Color(0xFFA63235),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: dark ? darkBackground : lightBackground,
      dividerColor: scheme.outlineVariant,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
      extensions: [
        SignalNavigation(
          background: dark ? const Color(0xFF101512) : const Color(0xFF252B27),
          foreground: dark ? const Color(0xFFE0E5D9) : const Color(0xFFF1F3E9),
          selected: dark ? const Color(0xFF343F2C) : const Color(0xFF3D492E),
        ),
      ],
    );
  }
}

@immutable
class SignalNavigation extends ThemeExtension<SignalNavigation> {
  const SignalNavigation({
    required this.background,
    required this.foreground,
    required this.selected,
  });

  final Color background;
  final Color foreground;
  final Color selected;

  @override
  SignalNavigation copyWith({Color? background, Color? foreground, Color? selected}) =>
      SignalNavigation(
        background: background ?? this.background,
        foreground: foreground ?? this.foreground,
        selected: selected ?? this.selected,
      );

  @override
  SignalNavigation lerp(covariant SignalNavigation? other, double t) {
    if (other == null) return this;
    return SignalNavigation(
      background: Color.lerp(background, other.background, t)!,
      foreground: Color.lerp(foreground, other.foreground, t)!,
      selected: Color.lerp(selected, other.selected, t)!,
    );
  }
}

abstract final class OrdixBreakpoints {
  static const compact = 600.0;
  static const expanded = 840.0;
  static const large = 1200.0;
}
