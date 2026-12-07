import 'package:barcode/barcode.dart';
import 'package:flutter/material.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';
import 'package:white_cloud_staff/core/theme/app_spacing.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

Future<void> showBagLabel(BuildContext context, String label) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.staffBagCode),
        scrollable: true,
        content: ColoredBox(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BrandMark(
                  variant: BrandMarkVariant.horizontal,
                  width: 150,
                  decorative: true,
                ),
                const SizedBox(height: AppSpacing.sm),
                Semantics(
                  image: true,
                  label: '${context.l10n.staffBagCode} $label',
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: CustomPaint(painter: _LabelCode(label)),
                  ),
                ),
                SelectableText(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: BrandColors.deepIndigo,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.staffConfirm),
          ),
        ],
      ),
    );

class _LabelCode extends CustomPainter {
  const _LabelCode(this.label);
  final String label;

  @override
  void paint(Canvas canvas, Size size) {
    const margin = 20.0;
    final side = size.shortestSide - margin * 2;
    if (side <= 0) return;
    final ink = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    final code = Barcode.qrCode().make(label, width: side, height: side);
    for (final bar in code.whereType<BarcodeBar>().where((bar) => bar.black)) {
      canvas.drawRect(
        Rect.fromLTWH(
          bar.left + margin,
          bar.top + margin,
          bar.width,
          bar.height,
        ),
        ink,
      );
    }
  }

  @override
  bool shouldRepaint(_LabelCode oldDelegate) => label != oldDelegate.label;
}
