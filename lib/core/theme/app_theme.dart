import 'package:flutter/material.dart';

class AppTheme {
  AppTheme._();

  // Dark Obsidian Bento Palette (exact match to NotifySync design spec)
  static const Color canvas = Color(0xFF08090C);
  static const Color bg = Color(0xFF0E1015);
  static const Color card = Color(0xFF14171E);
  static const Color cardAlt = Color(0xFF181C24);
  static const Color cardHover = Color(0xFF1C212B);
  static const Color border = Color(0xFF242936);
  static const Color borderSoft = Color(0xFF1F2430);

  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF7C8596);
  static const Color dim = Color(0xFF4E5666);

  // Icy-White Contrast Card Tokens
  static const Color iceTop = Color(0xFFF1F6FC);
  static const Color iceBot = Color(0xFFD5E1EE);
  static const Color iceText = Color(0xFF0E1015);
  static const Color iceSub = Color(0xFF475569);

  // Neon Telemetry Accents
  static const Color pink = Color(0xFFFF4D7E);
  static const Color pinkSoft = Color(0xFFF43F8E);
  static const Color pinkGlow = Color(0xFFFF3B7F);
  static const Color blue = Color(0xFF3B82F6);
  static const Color blueBright = Color(0xFF60A5FA);
  static const Color purple = Color(0xFFA855F7);
  static const Color purpleSoft = Color(0xFF8B5CF6);
  static const Color cyan = Color(0xFF22D3EE);
  static const Color lime = Color(0xFFB8FF3B);
  static const Color green = Color(0xFF35E067);
  static const Color greenDark = Color(0xFF1CA84B);
  static const Color amber = Color(0xFFF59E0B);
  static const Color orange = Color(0xFFF97316);
  static const Color red = Color(0xFFEF4444);
  static const Color redSoft = Color(0xFFFF5A5F);

  // Backwards-compatible token aliases
  static const Color black = canvas;
  static const Color surface = bg;
  static const Color cardElevated = cardAlt;
  static const Color electricBlue = blue;
  static const Color neonYellow = amber;
  static const Color onlineGreen = green;
  static const Color errorRed = red;
  static const Color divider = border;

  static ThemeData get darkTheme {
    final colorScheme = const ColorScheme.dark(
      primary: blue,
      onPrimary: Colors.white,
      secondary: green,
      onSecondary: Color(0xFF07140B),
      tertiary: pink,
      onTertiary: Colors.white,
      surface: bg,
      onSurface: textPrimary,
      error: red,
      onError: Colors.white,
      surfaceContainerLowest: canvas,
      surfaceContainerLow: bg,
      surfaceContainer: card,
      surfaceContainerHigh: cardAlt,
      surfaceContainerHighest: cardHover,
      outline: border,
      outlineVariant: borderSoft,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: bg,
      primaryColor: blue,
      dividerColor: border,
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: border, width: 1),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        foregroundColor: textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        indicatorColor: blue.withValues(alpha: 0.18),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: blueBright, size: 22);
          }
          return const IconThemeData(color: textSecondary, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              color: textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            );
          }
          return const TextStyle(
            color: textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        hintStyle: const TextStyle(color: textSecondary, fontSize: 13),
        labelStyle: const TextStyle(color: textSecondary, fontSize: 13),
        prefixIconColor: textSecondary,
        suffixIconColor: textSecondary,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: blue, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: red),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: blue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          backgroundColor: cardAlt,
          side: const BorderSide(color: border),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: blueBright,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return blue.withValues(alpha: 0.22);
            }
            return card;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return textPrimary;
            }
            return textSecondary;
          }),
          side: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return BorderSide(color: blue.withValues(alpha: 0.7), width: 1);
            }
            return const BorderSide(color: border);
          }),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: card,
        selectedColor: blue.withValues(alpha: 0.2),
        disabledColor: bg,
        side: const BorderSide(color: border),
        labelStyle: const TextStyle(color: textPrimary, fontSize: 12),
        secondaryLabelStyle: const TextStyle(
          color: blueBright,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
        checkmarkColor: blueBright,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.white;
          }
          return const Color(0xFF5B6475);
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return blue;
          }
          return borderSoft;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return blueBright.withValues(alpha: 0.45);
          }
          return const Color(0xFF2E3545);
        }),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: border),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: cardAlt,
        contentTextStyle: const TextStyle(color: textPrimary, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: border),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: border,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: textSecondary,
        textColor: textPrimary,
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
    );
  }
}
