import 'package:flutter/material.dart';
import 'package:white_cloud_brand/src/brand_tokens.dart';

abstract final class WhiteCloudTheme {
  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final colors =
        ColorScheme.fromSeed(
          seedColor: BrandColors.primary,
          brightness: brightness,
        ).copyWith(
          primary: dark ? BrandColors.darkPrimary : BrandColors.primary,
          onPrimary: dark ? BrandColors.deepIndigo : BrandColors.white,
          secondary: BrandColors.accent,
          onSecondary: BrandColors.deepIndigo,
          surface: dark ? BrandColors.darkSurface : BrandColors.white,
          onSurface: dark ? BrandColors.darkText : BrandColors.textPrimary,
          onSurfaceVariant: dark
              ? BrandColors.darkMuted
              : BrandColors.textOnTint,
          surfaceContainerHighest: dark
              ? BrandColors.darkTint
              : BrandColors.lavender,
          outlineVariant: dark ? BrandColors.darkBorder : BrandColors.border,
          error: dark ? BrandColors.darkError : BrandColors.error,
        );
    final background = dark
        ? BrandColors.darkBackground
        : BrandColors.background;
    final controls = BorderRadius.circular(BrandMetrics.radiusControl);
    const buttonSize = Size(64, BrandMetrics.touchTarget);
    final text = ThemeData(brightness: brightness).textTheme.apply(
      bodyColor: colors.onSurface,
      displayColor: colors.onSurface,
    );
    return ThemeData(
      colorScheme: colors,
      scaffoldBackgroundColor: background,
      textTheme: text.copyWith(
        headlineSmall: text.headlineSmall?.copyWith(
          fontSize: BrandType.heading,
          fontWeight: BrandType.strong,
        ),
        titleMedium: text.titleMedium?.copyWith(
          fontSize: BrandType.body,
          fontWeight: BrandType.strong,
        ),
        bodyMedium: text.bodyMedium?.copyWith(fontSize: BrandType.supporting),
        bodyLarge: text.bodyLarge?.copyWith(
          fontSize: BrandType.body,
          fontWeight: BrandType.normal,
        ),
        labelLarge: text.labelLarge?.copyWith(
          fontSize: BrandType.supporting,
          fontWeight: BrandType.strong,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: colors.onSurface,
        surfaceTintColor: Colors.transparent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonSize,
          shape: RoundedRectangleBorder(borderRadius: controls),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonSize,
          shape: RoundedRectangleBorder(borderRadius: controls),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: colors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colors.outlineVariant),
          borderRadius: BorderRadius.circular(BrandMetrics.radiusCard),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BrandMetrics.radiusCard),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        border: OutlineInputBorder(borderRadius: controls),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surface,
        indicatorColor: colors.surfaceContainerHighest,
      ),
    );
  }
}
