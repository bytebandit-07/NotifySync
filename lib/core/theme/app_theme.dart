import 'package:flutter/material.dart';

class AppTheme {
  // Batman Palette
  static const Color black = Color(0xFF000000);
  static const Color darkGrey = Color(0xFF121212);
  static const Color electricBlue = Color(0xFF2979FF);
  static const Color neonYellow = Color(0xFFFFD600);
  static const Color errorRed = Color(0xFFCF6679);

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: black,
      primaryColor: electricBlue,
      
      // Card Style
      cardTheme: CardThemeData(
        color: darkGrey,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.1), // Fixed deprecated opacity
          ),
        ),
      ),

      // AppBar Style
      appBarTheme: const AppBarTheme(
        backgroundColor: black,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
      
      // Text Style
      colorScheme: const ColorScheme.dark(
        primary: electricBlue,
        secondary: neonYellow,
        surface: darkGrey,
        // background: black, // Removed deprecated property
      ),
    );
  }
}