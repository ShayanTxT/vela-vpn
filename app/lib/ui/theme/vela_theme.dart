import 'package:flutter/material.dart';

class VelaColors {
  static const bg = Color(0xFF070B12);
  static const surface = Color(0xFF0E1420);
  static const surfaceElevated = Color(0xFF151E2E);
  static const surfaceHover = Color(0xFF1B273B);
  static const border = Color(0xFF1F2B40);
  static const hairline = Color(0x14FFFFFF);

  static const primary = Color(0xFF00E5B8);
  static const secondary = Color(0xFF38BDF8);
  static const warning = Color(0xFFF59E0B);
  static const danger = Color(0xFFFB7185);

  static const textPrimary = Color(0xFFF8FAFC);
  static const textSecondary = Color(0xFFCBD5E1);
  static const textMuted = Color(0xFF7D8DA6);
}

ThemeData buildVelaTheme() {
  const colorScheme = ColorScheme.dark(
    primary: VelaColors.primary,
    secondary: VelaColors.secondary,
    surface: VelaColors.surface,
    error: VelaColors.danger,
    onPrimary: Color(0xFF031A14),
    onSecondary: Color(0xFF041C2B),
    onSurface: VelaColors.textPrimary,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: 'Vazirmatn',
    colorScheme: colorScheme,
    scaffoldBackgroundColor: VelaColors.bg,
    cardTheme: CardThemeData(
      color: VelaColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: VelaColors.hairline, width: 1),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: VelaColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: VelaColors.hairline),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF0A0F18),
      hintStyle: const TextStyle(color: VelaColors.textMuted, fontSize: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: VelaColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: VelaColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: VelaColors.primary, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        textStyle: const TextStyle(
          fontFamily: 'Vazirmatn',
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: VelaColors.textPrimary,
        side: const BorderSide(color: VelaColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        textStyle: const TextStyle(
          fontFamily: 'Vazirmatn',
          fontWeight: FontWeight.w500,
          fontSize: 13,
        ),
      ),
    ),
    dividerColor: VelaColors.hairline,
    snackBarTheme: SnackBarThemeData(
      backgroundColor: VelaColors.surfaceElevated,
      contentTextStyle: const TextStyle(
        fontFamily: 'Vazirmatn',
        color: VelaColors.textPrimary,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
