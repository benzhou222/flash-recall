import 'package:flutter/material.dart';

class AppTheme {
  /// Default primary color (purple). Use [primaryColor] for dynamic color.
  static const Color defaultPrimaryColor = Color(0xFF6C63FF);

  /// Current primary color - reads from a provided color or falls back to default.
  static Color primaryColor = defaultPrimaryColor;

  // Light theme colors
  static const Color lightBackgroundColor = Color(0xFFF5F5F5);
  static const Color lightCardBackgroundColor = Color(0xFFFFFFFF);
  static const Color lightTextPrimaryColor = Color(0xFF212121);
  static const Color lightTextSecondaryColor = Color(0xFF757575);

  // Dark theme colors
  static const Color darkBackgroundColor = Color(0xFF121212);
  static const Color darkCardBackgroundColor = Color(0xFF1E1E1E);
  static const Color darkTextPrimaryColor = Color(0xFFE0E0E0);
  static const Color darkTextSecondaryColor = Color(0xFFB0B0B0);

  // Backward-compatible aliases (light theme defaults)
  static const Color backgroundColor = lightBackgroundColor;
  static const Color cardBackgroundColor = lightCardBackgroundColor;
  static const Color textPrimaryColor = lightTextPrimaryColor;
  static const Color textSecondaryColor = lightTextSecondaryColor;

  static const Color successColor = Color(0xFF4CAF50);
  static const Color warningColor = Color(0xFFFF9800);
  static const Color dangerColor = Color(0xFFF44336);

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorSchemeSeed: primaryColor,
      scaffoldBackgroundColor: lightBackgroundColor,
      cardColor: lightCardBackgroundColor,
      appBarTheme: AppBarTheme(
        elevation: 0,
        centerTitle: true,
        backgroundColor: lightCardBackgroundColor,
        foregroundColor: lightTextPrimaryColor,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 4,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: lightCardBackgroundColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: DesignTokens.spaceMd,
          vertical: 12,
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        type: BottomNavigationBarType.fixed,
        elevation: 8,
        selectedItemColor: primaryColor,
        unselectedItemColor: lightTextSecondaryColor,
        backgroundColor: lightCardBackgroundColor,
      ),
      textTheme: TextTheme(
        bodyLarge: const TextStyle(color: lightTextPrimaryColor),
        bodyMedium: const TextStyle(color: lightTextPrimaryColor),
        bodySmall: const TextStyle(color: lightTextSecondaryColor),
        titleLarge: const TextStyle(color: lightTextPrimaryColor),
        titleMedium: const TextStyle(color: lightTextPrimaryColor),
      ),
    );
  }

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorSchemeSeed: primaryColor,
      scaffoldBackgroundColor: darkBackgroundColor,
      cardColor: darkCardBackgroundColor,
      appBarTheme: AppBarTheme(
        elevation: 0,
        centerTitle: true,
        backgroundColor: darkCardBackgroundColor,
        foregroundColor: darkTextPrimaryColor,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 4,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkCardBackgroundColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: DesignTokens.spaceMd,
          vertical: 12,
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        type: BottomNavigationBarType.fixed,
        elevation: 8,
        selectedItemColor: primaryColor,
        unselectedItemColor: darkTextSecondaryColor,
        backgroundColor: darkCardBackgroundColor,
      ),
      textTheme: TextTheme(
        bodyLarge: const TextStyle(color: darkTextPrimaryColor),
        bodyMedium: const TextStyle(color: darkTextPrimaryColor),
        bodySmall: const TextStyle(color: darkTextSecondaryColor),
        titleLarge: const TextStyle(color: darkTextPrimaryColor),
        titleMedium: const TextStyle(color: darkTextPrimaryColor),
      ),
    );
  }

  /// Quality rating colors (from red to green)
  /// Index 0-4 maps to quality 1-5
  static List<Color> get qualityColors => [
        dangerColor, // quality 1 - Completely forgotten
        const Color(0xFFE91E63), // quality 2 - Very vague
        const Color(0xFFFF5722), // quality 3 - Partially remembered
        warningColor, // quality 4 - Remembered relatively easily
        successColor, // quality 5 - Completely remembered
      ];

  static List<String> get qualityLabels => const [
        '完全忘记',
        '很模糊',
        '部分记得',
        '较容易',
        '完全记住',
      ];
}

class DesignTokens {
  DesignTokens._();

  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusXl = 24;

  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 16;
  static const double spaceLg = 20;
  static const double spaceXl = 24;

  static const Duration durFast = Duration(milliseconds: 200);
  static const Duration durMed = Duration(milliseconds: 300);
  static const Duration durSlow = Duration(milliseconds: 500);
  static const Curve curveStandard = Curves.easeInOut;

  static List<BoxShadow> cardShadow(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return const [
        BoxShadow(
          color: Color(0x2E000000),
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ];
    }
    return [
      BoxShadow(
        color: AppTheme.primaryColor.withValues(alpha: 0.10),
        blurRadius: 12,
        offset: const Offset(0, 4),
      ),
    ];
  }

  static List<BoxShadow> fabShadow(Brightness brightness) {
    final alpha = brightness == Brightness.dark ? 0.22 : 0.35;
    return [
      BoxShadow(
        color: AppTheme.primaryColor.withValues(alpha: alpha),
        blurRadius: 16,
        offset: const Offset(0, 6),
      ),
    ];
  }
}
