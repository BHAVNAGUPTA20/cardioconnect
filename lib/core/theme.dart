// Visual design: warm ivory, navy primary, teal secondary, restrained saffron.

import 'package:flutter/material.dart';

import '../domain/inr_engine.dart';

class CC {
  static const navy = Color(0xFF15305B);
  static const navyDeep = Color(0xFF0D1F3C);
  static const teal = Color(0xFF0E7C7B);
  static const tealSoft = Color(0xFFD7EFEE);
  static const saffron = Color(0xFFE8892B);
  static const saffronSoft = Color(0xFFFCEBD9);
  static const ivory = Color(0xFFFBF7EF);
  static const card = Colors.white;
  static const ink = Color(0xFF1C2433);
  static const muted = Color(0xFF5D6677);
  static const okGreen = Color(0xFF1E7B4A);
  static const okSoft = Color(0xFFDDF2E6);
  static const amber = Color(0xFFB86E00);
  static const amberSoft = Color(0xFFFFF0D4);
  static const red = Color(0xFFB3261E);
  static const redSoft = Color(0xFFFDE3E1);
  static const grey = Color(0xFF6B7280);
  static const greySoft = Color(0xFFECEEF2);

  static (Color fg, Color bg, IconData icon) forAlert(AlertLevel a) {
    switch (a) {
      case AlertLevel.ok:
        return (okGreen, okSoft, Icons.check_circle_rounded);
      case AlertLevel.contactToday:
        return (amber, amberSoft, Icons.phone_in_talk_rounded);
      case AlertLevel.urgent:
        return (red, redSoft, Icons.warning_rounded);
      case AlertLevel.info:
        return (grey, greySoft, Icons.hourglass_top_rounded);
    }
  }

  static AlertLevel alertForClassification(String c) {
    switch (c) {
      case 'withinRange':
        return AlertLevel.ok;
      case 'belowRange':
      case 'aboveRange':
        return AlertLevel.contactToday;
      case 'criticalHigh':
      case 'criticalLow':
        return AlertLevel.urgent;
      default:
        return AlertLevel.info;
    }
  }
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: CC.navy,
    primary: CC.navy,
    secondary: CC.teal,
    tertiary: CC.saffron,
    surface: CC.ivory,
    brightness: Brightness.light,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  return base.copyWith(
    scaffoldBackgroundColor: CC.ivory,
    textTheme: base.textTheme
        .apply(bodyColor: CC.ink, displayColor: CC.ink)
        .copyWith(
          bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 18, height: 1.4),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 16, height: 1.4),
          titleLarge: base.textTheme.titleLarge
              ?.copyWith(fontSize: 22, fontWeight: FontWeight.w700),
          titleMedium: base.textTheme.titleMedium
              ?.copyWith(fontSize: 18, fontWeight: FontWeight.w600),
        ),
    appBarTheme: const AppBarTheme(
      backgroundColor: CC.ivory,
      foregroundColor: CC.navy,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
          fontSize: 22, fontWeight: FontWeight.w700, color: CC.navy),
    ),
    cardTheme: CardThemeData(
      color: CC.card,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFEDE6D8)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: CC.tealSoft,
      height: 72,
      labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
    ),
  );
}
