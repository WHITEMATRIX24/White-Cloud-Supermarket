import 'package:flutter/widgets.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

enum BrandMarkVariant { full, horizontal, symbol }

class BrandMark extends StatelessWidget {
  const BrandMark({
    this.variant = BrandMarkVariant.full,
    this.width,
    this.height,
    this.decorative = false,
    super.key,
  });

  final BrandMarkVariant variant;
  final double? width;
  final double? height;
  final bool decorative;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/brand/${variant.name}.png',
    width: width,
    height: height,
    fit: BoxFit.contain,
    semanticLabel: decorative ? null : context.l10n.appTitle,
    excludeFromSemantics: decorative,
  );
}
