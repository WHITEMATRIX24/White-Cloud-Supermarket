import 'package:flutter/material.dart';
import 'package:white_cloud_brand/src/brand_tokens.dart';

enum BrandStatusTone { neutral, success, warning, error, info }

class BrandStatus extends StatelessWidget {
  const BrandStatus(
    this.label, {
    this.tone = BrandStatusTone.neutral,
    super.key,
  });

  final String label;
  final BrandStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final (icon, color) = switch (tone) {
      BrandStatusTone.neutral => (Icons.circle, colors.onSurfaceVariant),
      BrandStatusTone.success => (
        Icons.check_circle_outline,
        dark ? BrandColors.darkSuccess : BrandColors.success,
      ),
      BrandStatusTone.warning => (
        Icons.warning_amber_rounded,
        dark ? BrandColors.darkWarning : BrandColors.warningForeground,
      ),
      BrandStatusTone.error => (
        Icons.error_outline,
        dark ? BrandColors.darkError : BrandColors.errorForeground,
      ),
      BrandStatusTone.info => (
        Icons.info_outline,
        dark ? BrandColors.darkInfo : BrandColors.info,
      ),
    };
    return Chip(
      avatar: ExcludeSemantics(child: Icon(icon, color: color, size: 16)),
      label: Text(label),
      backgroundColor: colors.surfaceContainerHighest,
      side: BorderSide.none,
    );
  }
}
