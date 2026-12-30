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

abstract final class CustomerType {
  static const body = 'DM Sans';
  static const heading = 'Plus Jakarta Sans';
  static const price = TextStyle(
    fontFamily: heading,
    fontWeight: FontWeight.w800,
    fontFeatures: [FontFeature.tabularFigures()],
    letterSpacing: -.4,
  );
  static const badge = TextStyle(
    fontFamily: heading,
    fontWeight: FontWeight.w700,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}

abstract final class AppTheme {
  static ThemeData light() => _build(false);
  static ThemeData dark() => _build(true);

  static ThemeData _build(bool dark) {
    final base = dark ? WhiteCloudTheme.dark() : WhiteCloudTheme.light();
    final canvas = dark ? const Color(0xff18182d) : CustomerColors.canvas;
    final ink = dark ? const Color(0xfff3f1fc) : CustomerColors.ink;
    final muted = dark ? const Color(0xffc3bfd9) : CustomerColors.muted;
    final primary = dark ? const Color(0xffc2baff) : CustomerColors.indigo;
    final onPrimary = dark ? CustomerColors.deep : Colors.white;
    final surface = dark ? const Color(0xff24243a) : Colors.white;
    final lavender = dark ? const Color(0xff3a345f) : CustomerColors.lavender;
    final border = dark ? const Color(0xff45425e) : CustomerColors.border;
    final mint = dark ? const Color(0xff174d48) : CustomerColors.mint;
    final text = base.textTheme.apply(
      fontFamily: CustomerType.body,
      bodyColor: ink,
      displayColor: ink,
    );
    final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: border),
    );
    return base.copyWith(
      scaffoldBackgroundColor: canvas,
      colorScheme: base.colorScheme.copyWith(
        primary: primary,
        onPrimary: onPrimary,
        secondaryContainer: lavender,
        onSecondaryContainer: primary,
        surface: surface,
        surfaceContainer: dark ? surface : base.colorScheme.surfaceContainer,
        surfaceContainerLow: dark
            ? surface
            : base.colorScheme.surfaceContainerLow,
        surfaceContainerHigh: dark
            ? lavender
            : base.colorScheme.surfaceContainerHigh,
        onSurface: ink,
        onSurfaceVariant: muted,
        surfaceContainerHighest: lavender,
        outlineVariant: border,
      ),
      primaryTextTheme: base.primaryTextTheme.apply(
        fontFamily: CustomerType.body,
      ),
      textTheme: text.copyWith(
        displayLarge: text.displayLarge?.copyWith(
          fontFamily: CustomerType.heading,
          fontWeight: FontWeight.w800,
        ),
        displayMedium: text.displayMedium?.copyWith(
          fontFamily: CustomerType.heading,
          fontWeight: FontWeight.w800,
        ),
        displaySmall: text.displaySmall?.copyWith(
          fontFamily: CustomerType.heading,
          fontWeight: FontWeight.w800,
        ),
        headlineLarge: text.headlineLarge?.copyWith(
          fontFamily: CustomerType.heading,
          fontWeight: FontWeight.w700,
        ),
        headlineMedium: text.headlineMedium?.copyWith(
          fontFamily: CustomerType.heading,
          fontWeight: FontWeight.w800,
          letterSpacing: -1,
        ),
        headlineSmall: text.headlineSmall?.copyWith(
          fontFamily: CustomerType.heading,
          fontSize: 25,
          fontWeight: FontWeight.w800,
          letterSpacing: -.7,
        ),
        titleLarge: text.titleLarge?.copyWith(
          fontFamily: CustomerType.heading,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -.4,
        ),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        labelLarge: text.labelLarge?.copyWith(
          fontFamily: CustomerType.heading,
          fontWeight: FontWeight.w700,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        elevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: CustomerType.heading,
          color: ink,
          fontSize: 21,
          fontWeight: FontWeight.w800,
          letterSpacing: -.5,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shadowColor: const Color(0x1926216a),
        color: surface,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        border: field,
        enabledBorder: field,
        focusedBorder: field.copyWith(
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
        hintStyle: TextStyle(fontFamily: CustomerType.body, color: muted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          minimumSize: const Size(48, 54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: surface,
          minimumSize: const Size(48, 52),
          side: BorderSide(color: border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        color: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? mint : lavender,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: CustomerType.body,
          color: ink,
          fontWeight: FontWeight.w700,
        ),
        backgroundColor: surface,
        selectedColor: lavender,
        side: BorderSide(color: border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: TextStyle(
          fontFamily: CustomerType.body,
          color: ink,
          fontWeight: FontWeight.w600,
        ),
      ),
      dividerTheme: DividerThemeData(color: border, space: 1),
    );
  }
}

extension CustomerThemeContext on BuildContext {
  bool get wcDark => Theme.of(this).brightness == Brightness.dark;
  Color get wcCanvas => Theme.of(this).scaffoldBackgroundColor;
  Color get wcSurface => Theme.of(this).colorScheme.surface;
  Color get wcInk => wcDark ? const Color(0xfff3f1fc) : CustomerColors.ink;
  Color get wcMuted => wcDark ? const Color(0xffc3bfd9) : CustomerColors.muted;
  Color get wcPrimary =>
      wcDark ? const Color(0xffc2baff) : CustomerColors.indigo;
  Color get wcOnPrimary => wcDark ? CustomerColors.deep : Colors.white;
  Color get wcTint =>
      wcDark ? const Color(0xff3a345f) : CustomerColors.lavender;
  Color get wcBorder =>
      wcDark ? const Color(0xff45425e) : CustomerColors.border;
  Color get wcMint => wcDark ? const Color(0xff174d48) : CustomerColors.mint;
  Color get wcMintInk =>
      wcDark ? const Color(0xffb7f4e5) : CustomerColors.mintInk;
}
