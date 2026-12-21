import 'package:flutter/material.dart';

/// Central brand constants for the ChakoraHub Employee App.
class AppColors {
  AppColors._();

  static const Color primary = Color(0xFF0078D7);
  static const Color secondary = Color(0xFF6C5CE7);
  static const Color textColor = Color(0xFF333333);

  static const Color gradientPrimaryStart = Color(0xFF667EEA);
  static const Color gradientPrimaryEnd = Color(0xFF764BA2);

  static const Color gradientSecondaryStart = Color(0xFF0078D7);
  static const Color gradientSecondaryEnd = Color(0xFF42A5F5);

  static const LinearGradient gradientPrimary = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [gradientPrimaryStart, gradientPrimaryEnd],
  );

  static const LinearGradient gradientSecondary = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [gradientSecondaryStart, gradientSecondaryEnd],
  );
}

class AppTheme {
  AppTheme._();

  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      primaryColor: AppColors.primary,
      scaffoldBackgroundColor: Colors.white,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.secondary,
      ),
      fontFamily: 'Segoe UI',
      textTheme: const TextTheme(
        bodyMedium: TextStyle(color: AppColors.textColor),
      ),
    );
  }
}
