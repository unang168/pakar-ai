import 'package:material_ui/material_ui.dart';

class PakarColors {
  // Pure black canvas & sleek surfaces matching modern ChatGPT dark mode
  static const Color darkBg = Color(0xFF000000);
  static const Color darkSurface = Color(0xFF141418);
  static const Color darkCard = Color(0xFF1C1C22);
  static const Color darkBorder = Color(0xFF262630);
  static const Color darkUserBubble = Color(0xFF0F2F3C);
  static const Color darkTextPrimary = Color(0xFFF3F4F6);
  static const Color darkTextSecondary = Color(0xFF9CA3AF);

  // Light palette
  static const Color lightBg = Color(0xFFFFFFFF);
  static const Color lightSurface = Color(0xFFF8F9FB);
  static const Color lightCard = Color(0xFFF1F3F7);
  static const Color lightBorder = Color(0xFFE4E7EE);
  static const Color lightUserBubble = Color(0xFFE6F1FA);
  static const Color lightTextPrimary = Color(0xFF111827);
  static const Color lightTextSecondary = Color(0xFF6B7280);

  // Brand & Chart Accents
  static const Color accent = Color(0xFF4A8FE7);
  static const Color accentSoft = Color(0xFF1D4ED8);
  static const Color chartBlue = Color(0xFF5B9BF8);
  static const Color chartGreen = Color(0xFF14B88A);
  static const Color emerald = Color(0xFF10B981);
  static const Color amber = Color(0xFFF59E0B);
  static const Color rose = Color(0xFFEF4444);
  static const Color violet = Color(0xFF8B5CF6);
}

class PakarTheme {
  static ThemeData dark({double fontScale = 1.0}) {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: PakarColors.darkBg,
      colorScheme: const ColorScheme.dark(
        primary: PakarColors.accent,
        secondary: PakarColors.emerald,
        surface: PakarColors.darkSurface,
        error: PakarColors.rose,
        onPrimary: Colors.white,
        onSurface: PakarColors.darkTextPrimary,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: PakarColors.darkBg,
        foregroundColor: PakarColors.darkTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: PakarColors.darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: PakarColors.darkBorder),
        ),
      ),
      dividerColor: PakarColors.darkBorder,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: PakarColors.darkCard,
        hintStyle: const TextStyle(color: PakarColors.darkTextSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: PakarColors.darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: PakarColors.darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: PakarColors.accent, width: 1.5),
        ),
      ),
      textTheme: base.textTheme.apply(
        bodyColor: PakarColors.darkTextPrimary,
        displayColor: PakarColors.darkTextPrimary,
        fontSizeFactor: fontScale,
      ),
    );
  }

  static ThemeData light({double fontScale = 1.0}) {
    final base = ThemeData.light(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: PakarColors.lightBg,
      colorScheme: const ColorScheme.light(
        primary: PakarColors.accent,
        secondary: PakarColors.emerald,
        surface: PakarColors.lightSurface,
        error: PakarColors.rose,
        onPrimary: Colors.white,
        onSurface: PakarColors.lightTextPrimary,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: PakarColors.lightBg,
        foregroundColor: PakarColors.lightTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: PakarColors.lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: PakarColors.lightBorder),
        ),
      ),
      dividerColor: PakarColors.lightBorder,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: PakarColors.lightCard,
        hintStyle: const TextStyle(color: PakarColors.lightTextSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: PakarColors.lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: PakarColors.lightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: PakarColors.accent, width: 1.5),
        ),
      ),
      textTheme: base.textTheme.apply(
        bodyColor: PakarColors.lightTextPrimary,
        displayColor: PakarColors.lightTextPrimary,
        fontSizeFactor: fontScale,
      ),
    );
  }
}
