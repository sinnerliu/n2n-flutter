import 'package:flutter/material.dart';

/// 全局配色与视觉规范（对齐鸿蒙版 n2nbox）
class AppColors {
  const AppColors._();

  static const Color primaryBlue = Color(0xFF0A59F7);
  static const Color primaryBlueSoft = Color(0xFFE5EEFF);
  static const Color background = Color(0xFFF1F3F5);
  static const Color card = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFE4E7EC);
  static const Color danger = Color(0xFFE84026);
  static const Color dangerSoft = Color(0xFFFEE4E2);
  static const Color green = Color(0xFF12B76A);
  static const Color greenText = Color(0xFF027A48);
  static const Color greenSoft = Color(0xFFECFDF3);
  static const Color cyan = Color(0xFF06AED4);
  static const Color warningText = Color(0xFFB54708);
  static const Color warningSoft = Color(0xFFFEF0C7);
  static const Color textPrimary = Color(0xFF182431);
  static const Color textSecondary = Color(0xFF667085);
  static const Color terminalBg = Color(0xFF11151B);
  static const Color terminalText = Color(0xFFDCE4EE);
  static const Color supernodeCardStart = Color(0xFFEFF4FF);
  static const Color supernodeCardEnd = Color(0xFFF5F8FF);
}

class AppTheme {
  const AppTheme._();

  static ThemeData light() {
    final ColorScheme colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.primaryBlue,
      primary: AppColors.primaryBlue,
      error: AppColors.danger,
      surface: AppColors.card,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.background,
      cardTheme: const CardTheme(
        color: AppColors.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.primaryBlue, width: 1.5),
        ),
      ),
      dialogTheme: const DialogTheme(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(18)),
        ),
      ),
    );
  }
}
