import 'package:flutter/material.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';

abstract final class CustomerColors {
  static const canvas = Color(0xfff5f3fa);
  static const ink = Color(0xff171438);
  static const muted = Color(0xff565572);
  static const indigo = Color(0xff3d3498);
  static const violet = Color(0xff483db4);
  static const deep = Color(0xff26216a);
  static const lavender = Color(0xffedebfa);
  static const border = Color(0xffe4e0f1);
  static const teal = Color(0xff58ded0);
  static const mint = Color(0xffdcf3ef);
  static const mintInk = Color(0xff087a71);
  static const gradient = LinearGradient(colors: [violet, deep]);
}

abstract final class AppTheme {
  static ThemeData light() {
    final base = WhiteCloudTheme.light();
    final text = base.textTheme.apply(
      bodyColor: CustomerColors.ink,
      displayColor: CustomerColors.ink,
    );
    final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: CustomerColors.border),
    );
    return base.copyWith(
      scaffoldBackgroundColor: CustomerColors.canvas,
      colorScheme: base.colorScheme.copyWith(
        primary: CustomerColors.indigo,
        secondaryContainer: CustomerColors.lavender,
        onSecondaryContainer: CustomerColors.indigo,
        surface: Colors.white,
        onSurface: CustomerColors.ink,
        onSurfaceVariant: CustomerColors.muted,
        surfaceContainerHighest: CustomerColors.lavender,
        outlineVariant: CustomerColors.border,
      ),
      textTheme: text.copyWith(
        headlineMedium: text.headlineMedium?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -1,
        ),
        headlineSmall: text.headlineSmall?.copyWith(
          fontSize: 25,
          fontWeight: FontWeight.w800,
          letterSpacing: -.7,
        ),
        titleLarge: text.titleLarge?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -.4,
        ),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: CustomerColors.canvas,
        foregroundColor: CustomerColors.ink,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        elevation: 0,
        titleTextStyle: TextStyle(
          color: CustomerColors.ink,
          fontSize: 21,
          fontWeight: FontWeight.w800,
          letterSpacing: -.5,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shadowColor: const Color(0x1926216a),
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: CustomerColors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: field,
        enabledBorder: field,
        focusedBorder: field.copyWith(
          borderSide: const BorderSide(
            color: CustomerColors.indigo,
            width: 1.5,
          ),
        ),
        hintStyle: const TextStyle(color: CustomerColors.muted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: CustomerColors.indigo,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          minimumSize: const Size(48, 52),
          side: const BorderSide(color: CustomerColors.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        color: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? CustomerColors.mint
              : CustomerColors.lavender,
        ),
        secondaryLabelStyle: const TextStyle(
          color: CustomerColors.ink,
          fontWeight: FontWeight.w700,
        ),
        backgroundColor: Colors.white,
        selectedColor: CustomerColors.lavender,
        side: const BorderSide(color: CustomerColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: const TextStyle(
          color: CustomerColors.ink,
          fontWeight: FontWeight.w600,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: CustomerColors.border,
        space: 1,
      ),
    );
  }
}
