import 'package:flutter/widgets.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';

/// Design tokens for spacing. Use these instead of magic numbers so padding
/// and gaps stay consistent across the app.
abstract final class AppSpacing {
  static const double xs = BrandMetrics.spacingXs;
  static const double sm = BrandMetrics.spacingSm;
  static const double md = BrandMetrics.spacingMd;
  static const double lg = BrandMetrics.spacingLg;
  static const double xl = BrandMetrics.spacingXl;
  static const double xxl = BrandMetrics.touchTarget;

  /// Common page padding.
  static const EdgeInsets page = EdgeInsets.all(md);
}

/// Design tokens for corner radii.
abstract final class AppRadius {
  static const double sm = BrandMetrics.spacingSm;
  static const double md = BrandMetrics.radiusControl;
  static const double lg = BrandMetrics.radiusCard;
  static const double pill = 999;

  static const BorderRadius mdAll = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgAll = BorderRadius.all(Radius.circular(lg));
}
