import 'package:flutter/widgets.dart';

enum BrandMarkVariant { full, horizontal, symbol }

class BrandMark extends StatelessWidget {
  const BrandMark({
    this.variant = BrandMarkVariant.full,
    this.width,
    this.height,
    this.decorative = false,
    this.transparent = false,
    this.label = 'White Cloud Supermarket',
    super.key,
  });

  final BrandMarkVariant variant;
  final double? width;
  final double? height;
  final bool decorative;
  final bool transparent;
  final String label;

  String get _assetPath {
    if (transparent && variant != BrandMarkVariant.full) {
      return 'derived/${variant.name}-transparent.png';
    }
    return 'derived/${variant.name}.png';
  }

  @override
  Widget build(BuildContext context) => Image.asset(
    _assetPath,
    package: 'white_cloud_brand',
    width: width,
    height: height,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.high,
    semanticLabel: decorative ? null : label,
    excludeFromSemantics: decorative,
  );
}
