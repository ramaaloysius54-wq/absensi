import 'package:flutter/material.dart';

const ink = Color(0xff0F172A),
    teal = Color(0xff0D9488),
    deep = Color(0xff08766D),
    mint = Color(0xffDDF7F0),
    canvas = Color(0xffF5F7F9),
    muted = Color(0xff5C697C),
    line = Color(0xffE2E8EE),
    amber = Color(0xffB4570B),
    rose = Color(0xffBE404D),
    blue = Color(0xff345BC0);
const label = TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w700,
  letterSpacing: .15,
  color: muted,
);
const titleStyle = TextStyle(
  fontSize: 18,
  fontWeight: FontWeight.w800,
  letterSpacing: -.55,
  color: ink,
);
const heading = TextStyle(
  fontSize: 29,
  fontWeight: FontWeight.w800,
  letterSpacing: -1.2,
  height: 1.18,
  color: ink,
);
const tileTitle = TextStyle(
  fontWeight: FontWeight.w700,
  fontSize: 14,
  color: ink,
);
const subtle = TextStyle(color: muted, fontSize: 13, height: 1.5);
BorderRadius radius([double r = 16]) => BorderRadius.circular(r);
ThemeData get appTheme {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: teal,
        brightness: Brightness.light,
      ).copyWith(
        primary: deep,
        secondary: teal,
        surface: Colors.white,
        onSurface: ink,
        outlineVariant: line,
      );
  final outline = OutlineInputBorder(
    borderSide: const BorderSide(color: line),
    borderRadius: radius(12),
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Manrope',
    colorScheme: scheme,
    scaffoldBackgroundColor: canvas,
    dividerColor: line,
    dividerTheme: const DividerThemeData(color: line, thickness: 1, space: 24),
    appBarTheme: const AppBarTheme(
      backgroundColor: canvas,
      foregroundColor: ink,
      centerTitle: false,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'Manrope',
        color: ink,
        fontSize: 18,
        fontWeight: FontWeight.w800,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      labelStyle: subtle,
      border: outline,
      enabledBorder: outline,
      focusedBorder: outline.copyWith(
        borderSide: const BorderSide(color: teal, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: deep,
        foregroundColor: Colors.white,
        minimumSize: const Size(44, 50),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        textStyle: const TextStyle(
          fontFamily: 'Manrope',
          fontWeight: FontWeight.w800,
          fontSize: 14,
        ),
        shape: RoundedRectangleBorder(borderRadius: radius(13)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: line),
        foregroundColor: ink,
        minimumSize: const Size(44, 48),
        shape: RoundedRectangleBorder(borderRadius: radius(13)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: mint,
      height: 72,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => label.copyWith(
          color: s.contains(WidgetState.selected) ? deep : muted,
          fontSize: 11,
        ),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ink,
    ),
  );
}
