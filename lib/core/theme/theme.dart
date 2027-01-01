import 'package:flutter/material.dart';

const ink = Color(0xff000000),
    teal = Color(0xff0D9488),
    deep = Color(0xff08766D),
    mint = Color(0xffD1F6ED),
    canvas = Color(0xffF6F7F9),
    muted = Color(0xff000000),
    line = Color(0xffE7E9ED),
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
        primary: ink,
        onPrimary: ink,
        primaryContainer: mint,
        onPrimaryContainer: ink,
        onSurfaceVariant: ink,
        onSecondaryContainer: ink,
        onSecondary: ink,
        onTertiary: ink,
        onError: ink,
        onErrorContainer: ink,
        secondaryContainer: mint,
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
    textTheme: ThemeData.light().textTheme.apply(
      fontFamily: 'Manrope',
      bodyColor: ink,
      displayColor: ink,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: ink),
    ),
    chipTheme: const ChipThemeData(
      labelStyle: tileTitle,
      selectedColor: mint,
      checkmarkColor: ink,
    ),
    datePickerTheme: const DatePickerThemeData(
      dayForegroundColor: WidgetStatePropertyAll(ink),
      yearForegroundColor: WidgetStatePropertyAll(ink),
      headerForegroundColor: ink,
      headerBackgroundColor: mint,
    ),
    timePickerTheme: const TimePickerThemeData(
      dialHandColor: teal,
      dialTextColor: ink,
      hourMinuteTextColor: ink,
      dayPeriodTextColor: ink,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      labelStyle: subtle,
      hintStyle: subtle,
      floatingLabelStyle: label,
      errorStyle: label,
      border: outline,
      enabledBorder: outline,
      focusedBorder: outline.copyWith(
        borderSide: const BorderSide(color: teal, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xff61DFC2),
        disabledForegroundColor: ink,
        foregroundColor: ink,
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
        (s) => label.copyWith(color: ink, fontSize: 11),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: mint,
      contentTextStyle: tileTitle,
    ),
  );
}
