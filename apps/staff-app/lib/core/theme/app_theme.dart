import 'package:flutter/material.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';

abstract final class AppTheme {
  static ThemeData light() => WhiteCloudTheme.light();
  static ThemeData dark() => WhiteCloudTheme.dark();
}
