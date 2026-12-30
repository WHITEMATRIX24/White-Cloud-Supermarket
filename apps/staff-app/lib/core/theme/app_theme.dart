import 'package:flutter/material.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';

abstract final class StaffColors {
  static const canvas = Color(0xfff4f6fa);
  static const ink = Color(0xff171438);
  static const muted = Color(0xff565572);
  static const indigo = Color(0xff3d3498);
  static const violet = Color(0xff483db4);
  static const deep = Color(0xff26216a);
  static const lavender = Color(0xffedebfa);
  static const border = Color(0xffdfe3ee);
  static const teal = Color(0xff58ded0);
  static const mint = Color(0xffdcf3ef);
  static const mintInk = Color(0xff06695f);
  static const amber = Color(0xfffef3d1);
  static const amberInk = Color(0xff7f5600);
  static const danger = Color(0xfffde6e4);
  static const dangerInk = Color(0xff9a2520);
  static const scannerTop = Color(0xff141136);
  static const scannerBottom = Color(0xff1e194d);
  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [violet, deep],
  );
}

abstract final class AppTheme {
  static ThemeData light() {
    final base = WhiteCloudTheme.light();
    const chipLabel = TextStyle(
      color: StaffColors.ink,
      fontWeight: FontWeight.w600,
    );
    final text = base.textTheme.apply(
      bodyColor: StaffColors.ink,
      displayColor: StaffColors.ink,
    );
    final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: StaffColors.border),
    );
    return base.copyWith(
      scaffoldBackgroundColor: StaffColors.canvas,
      colorScheme: base.colorScheme.copyWith(
        primary: StaffColors.indigo,
        secondary: StaffColors.mintInk,
        onSecondary: Colors.white,
        surface: Colors.white,
        onSurface: StaffColors.ink,
        onSurfaceVariant: StaffColors.muted,
        surfaceContainerHighest: StaffColors.lavender,
        outlineVariant: StaffColors.border,
      ),
      textTheme: text.copyWith(
        headlineMedium: text.headlineMedium?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.9,
        ),
        headlineSmall: text.headlineSmall?.copyWith(
          fontSize: 25,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.7,
        ),
        titleLarge: text.titleLarge?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: StaffColors.canvas,
        foregroundColor: StaffColors.ink,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        elevation: 0,
        titleTextStyle: TextStyle(
          color: StaffColors.ink,
          fontSize: 21,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shadowColor: const Color(0x1626216a),
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: StaffColors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: field,
        enabledBorder: field,
        focusedBorder: field.copyWith(
          borderSide: const BorderSide(color: StaffColors.indigo, width: 1.6),
        ),
        hintStyle: const TextStyle(color: StaffColors.muted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: StaffColors.indigo,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: StaffColors.indigo,
          minimumSize: const Size(48, 50),
          side: const BorderSide(color: StaffColors.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: StaffColors.indigo,
          textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: Colors.white,
        selectedColor: StaffColors.lavender,
        side: const BorderSide(color: StaffColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: chipLabel,
        secondaryLabelStyle: chipLabel,
        checkmarkColor: StaffColors.indigo,
      ),
      dividerTheme: const DividerThemeData(
        color: StaffColors.border,
        space: 1,
        thickness: 1,
      ),
    );
  }

  static ThemeData dark() => light();
}
