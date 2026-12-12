import 'package:flutter/material.dart';

/// Tokens from DESIGN.md.
class Tokens {
  const Tokens({required this.canvas, required this.card, required this.ink, required this.secondary,
      required this.hairline, required this.link, required this.error});
  final Color canvas, card, ink, secondary, hairline, link, error;

  static const accent = Color(0xFF0071E3), accentHover = Color(0xFF0077ED);
  static const light = Tokens(canvas: Color(0xFFF5F5F7), card: Color(0xFFFFFFFF), ink: Color(0xFF1D1D1F),
      secondary: Color(0xFF6E6E73), hairline: Color(0xFFD2D2D7), link: Color(0xFF0066CC), error: Color(0xFFE30000));
  static const dark = Tokens(canvas: Color(0xFF000000), card: Color(0xFF1D1D1F), ink: Color(0xFFF5F5F7),
      secondary: Color(0xFFA1A1A6), hairline: Color(0xFF424245), link: Color(0xFF2997FF), error: Color(0xFFFF6961));

  static Tokens of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

const fontFallback = ['Inter', 'Helvetica Neue', 'Arial'];

TextStyle body(Color color, {double size = 17, FontWeight weight = FontWeight.w400}) =>
    TextStyle(color: color, fontSize: size, fontWeight: weight, height: 1.47,
        letterSpacing: -0.2, fontFamilyFallback: fontFallback);

ThemeData buildTheme(Brightness brightness) {
  final t = brightness == Brightness.dark ? Tokens.dark : Tokens.light;
  const size = Size(44, 44);
  const padding = EdgeInsets.symmetric(horizontal: 22, vertical: 12);
  return ThemeData(
    brightness: brightness,
    scaffoldBackgroundColor: t.canvas,
    colorScheme: ColorScheme.fromSeed(seedColor: Tokens.accent, brightness: brightness)
        .copyWith(primary: Tokens.accent, onPrimary: Colors.white, surface: t.card, onSurface: t.ink, error: t.error),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
        backgroundColor: Tokens.accent, foregroundColor: Colors.white, minimumSize: size,
        padding: padding, shape: const StadiumBorder(), textStyle: body(Colors.white))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
        foregroundColor: t.link, side: const BorderSide(color: Tokens.accent),
        minimumSize: size, padding: padding, shape: const StadiumBorder())),
  );
}
