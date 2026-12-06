import 'package:flutter/material.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';

abstract final class AppTheme {
  static ThemeData light() {
    final colors = ColorScheme.fromSeed(seedColor: BrandColors.primary)
        .copyWith(
          primary: BrandColors.primary,
          onPrimary: BrandColors.white,
          secondary: BrandColors.accent,
          onSecondary: BrandColors.deepIndigo,
          surface: BrandColors.white,
          onSurface: BrandColors.textPrimary,
          onSurfaceVariant: BrandColors.textOnTint,
          surfaceContainerHighest: BrandColors.lavender,
          outlineVariant: BrandColors.border,
          error: BrandColors.error,
        );
    final controls = BorderRadius.circular(BrandMetrics.radiusControl);
    return ThemeData(
      colorScheme: colors,
      scaffoldBackgroundColor: BrandColors.background,
      appBarTheme: const AppBarTheme(
        backgroundColor: BrandColors.background,
        foregroundColor: BrandColors.textPrimary,
        surfaceTintColor: Colors.transparent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, BrandMetrics.touchTarget),
          shape: RoundedRectangleBorder(borderRadius: controls),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: BrandColors.white,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: BrandColors.border),
          borderRadius: BorderRadius.circular(BrandMetrics.radiusCard),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: BrandColors.white,
        border: OutlineInputBorder(borderRadius: controls),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: BrandColors.white,
        indicatorColor: BrandColors.lavender,
      ),
    );
  }
}
