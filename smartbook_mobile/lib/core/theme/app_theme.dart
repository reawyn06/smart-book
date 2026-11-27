import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Bảng màu động theo Theme (Light / Dark)
class AppThemeColors {
  final bool isDark;
  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color textMain;
  final Color textMuted;
  final Color border;
  final Color primary;
  final Color secondary;
  final Color pillIndicatorBackground;

  const AppThemeColors({
    required this.isDark,
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.textMain,
    required this.textMuted,
    required this.border,
    required this.primary,
    required this.secondary,
    required this.pillIndicatorBackground,
  });

  Color get textPrimary => textMain;
  Color get textSecondary => textMuted;
  Color get accent => primary;
  Color get cardBackground => surface;

  static const AppThemeColors light = AppThemeColors(
    isDark: false,
    background: AppColors.warmPaper,
    surface: AppColors.white,
    surfaceElevated: Color(0xFFF0EBE0),
    textMain: AppColors.inkCharcoal,
    textMuted: AppColors.textHint,
    border: AppColors.hairline,
    primary: AppColors.brandMain,
    secondary: AppColors.darkBlue,
    pillIndicatorBackground: Color(0xFFDFEBE1),
  );

  static const AppThemeColors dark = AppThemeColors(
    isDark: true,
    background: Color(0xFF111715),
    surface: Color(0xFF19211D),
    surfaceElevated: Color(0xFF222D26),
    textMain: AppColors.darkInk,          // Platinum Silver (0xFFF3F4F6)
    textMuted: Color(0xFF9CA3AF),         // Muted Silver
    border: Color(0xFF344138),
    primary: Color(0xFFACD9BC),
    secondary: Color(0xFFCCE9D5),
    pillIndicatorBackground: Color(0xFF2E493A),
  );
}

/// Bộ định nghĩa ThemeData chuẩn Material 3 cho SmartBook
class AppTheme {
  static AppThemeColors colorsOf(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? AppThemeColors.dark : AppThemeColors.light;
  }

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.warmPaper,
      cardColor: AppColors.white,
      dividerColor: AppColors.hairline,
      colorScheme: const ColorScheme.light(
        primary: AppColors.brandMain,
        surface: AppColors.white,
        onSurface: AppColors.inkCharcoal,
        outline: AppColors.hairline,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.warmPaper,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        iconTheme: IconThemeData(color: AppColors.darkBlue),
        titleTextStyle: TextStyle(
          color: AppColors.darkBlue,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.white,
        selectedItemColor: AppColors.brandMain,
        unselectedItemColor: AppColors.textHint,
        elevation: 0,
      ),
    );
  }

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppThemeColors.dark.background,
      cardColor: AppThemeColors.dark.surface,
      dividerColor: AppThemeColors.dark.border,
      colorScheme: ColorScheme.dark(
        primary: AppThemeColors.dark.primary,
        surface: AppThemeColors.dark.surface,
        onSurface: AppColors.darkInk,
        outline: AppThemeColors.dark.border,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppThemeColors.dark.background,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        iconTheme: const IconThemeData(color: AppColors.darkInk),
        titleTextStyle: const TextStyle(
          color: AppColors.darkInk,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: Colors.transparent,
        selectedItemColor: AppThemeColors.dark.primary,
        unselectedItemColor: Color(0xFF9CA3AF),
        elevation: 0,
      ),
    );
  }
}
