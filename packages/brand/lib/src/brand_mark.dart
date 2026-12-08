import 'package:flutter/widgets.dart';

enum BrandMarkVariant { full, horizontal, symbol }

class BrandMark extends StatelessWidget {
  const BrandMark({
    this.variant = BrandMarkVariant.full,
    this.width,
    this.height,
    this.decorative = false,
    this.label = 'White Cloud Supermarket',
    super.key,
  });

  final BrandMarkVariant variant;
  final double? width;
  final double? height;
  final bool decorative;
  final String label;

  @override
  Widget build(BuildContext context) => Image.asset(
    'derived/${variant.name}.png',
    package: 'white_cloud_brand',
    width: width,
    height: height,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.high,
    semanticLabel: decorative ? null : label,
    excludeFromSemantics: decorative,
  );
}
