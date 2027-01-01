import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppleTheme {
  // Apple System Colors
  static const Color appleBlue = Color(0xFF007AFF);
  static const Color appleGreen = Color(0xFF34C759);
  static const Color appleIndigo = Color(0xFF5856D6);
  static const Color appleOrange = Color(0xFFFF9500);
  static const Color applePink = Color(0xFFFF2D55);
  static const Color applePurple = Color(0xFFAF52DE);
  static const Color appleRed = Color(0xFFFF3B30);
  static const Color appleTeal = Color(0xFF5AC8FA);
  static const Color appleYellow = Color(0xFFFFCC00);

  // Dark Palette (Apple macOS Sonoma / Sequoia OLED Dark)
  static const Color darkBackground = Color(0xFF0D0E12);
  static const Color darkSidebar = Color(0xFF13141B);
  static const Color darkCard = Color(0xFF1A1C24);
  static const Color darkCardHover = Color(0xFF222530);
  static const Color darkBorder = Color(0x1AFFFFFF);
  static const Color darkBorderStrong = Color(0x33FFFFFF);
  static const Color darkTextPrimary = Color(0xFFF5F5F7);
  static const Color darkTextSecondary = Color(0xFF8E8E93);
  static const Color darkTextTertiary = Color(0xFF636366);

  // Light Palette (Apple Clean Frosted White)
  static const Color lightBackground = Color(0xFFF4F5F8);
  static const Color lightSidebar = Color(0xFFFFFFFF);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightCardHover = Color(0xFFF9F9FB);
  static const Color lightBorder = Color(0x14000000);
  static const Color lightBorderStrong = Color(0x26000000);
  static const Color lightTextPrimary = Color(0xFF1D1D1F);
  static const Color lightTextSecondary = Color(0xFF6E6E73);
  static const Color lightTextTertiary = Color(0xFF86868B);

  static ThemeData dark() {
    final textTheme = GoogleFonts.interTextTheme(ThemeData.dark().textTheme);
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: darkBackground,
      colorScheme: const ColorScheme.dark(
        primary: appleBlue,
        secondary: appleIndigo,
        surface: darkCard,
        error: appleRed,
        onPrimary: Colors.white,
        onSurface: darkTextPrimary,
      ),
      textTheme: textTheme.apply(
        bodyColor: darkTextPrimary,
        displayColor: darkTextPrimary,
      ),
      cardTheme: CardThemeData(
        color: darkCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: darkBorder, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF14151C),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: appleBlue, width: 1.5),
        ),
        hintStyle: const TextStyle(color: darkTextTertiary, fontSize: 13),
      ),
      dividerTheme: const DividerThemeData(
        color: darkBorder,
        thickness: 1,
        space: 1,
      ),
    );
  }

  static ThemeData light() {
    final textTheme = GoogleFonts.interTextTheme(ThemeData.light().textTheme);
    return ThemeData(
      brightness: Brightness.light,
      scaffoldBackgroundColor: lightBackground,
      colorScheme: const ColorScheme.light(
        primary: appleBlue,
        secondary: appleIndigo,
        surface: lightCard,
        error: appleRed,
        onPrimary: Colors.white,
        onSurface: lightTextPrimary,
      ),
      textTheme: textTheme.apply(
        bodyColor: lightTextPrimary,
        displayColor: lightTextPrimary,
      ),
      cardTheme: CardThemeData(
        color: lightCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: lightBorder, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF9F9FB),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: lightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: appleBlue, width: 1.5),
        ),
        hintStyle: const TextStyle(color: lightTextTertiary, fontSize: 13),
      ),
      dividerTheme: const DividerThemeData(
        color: lightBorder,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
