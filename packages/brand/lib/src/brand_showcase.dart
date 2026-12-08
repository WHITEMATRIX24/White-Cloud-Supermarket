import 'package:flutter/material.dart';
import 'package:white_cloud_brand/src/brand_mark.dart';

class BrandShowcase extends StatelessWidget {
  const BrandShowcase({required this.child, super.key});

  final Widget child;
  static const ink = Color(0xff211953);
  static const teal = Color(0xff60efe2);
  static const paper = Color(0xfff7f6ff);

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xff42378e), Color(0xff242461), Color(0xff4f43a5)],
      ),
    ),
    child: CustomPaint(painter: const _RibbonPainter(), child: child),
  );
}

class BrandShowcaseMark extends StatelessWidget {
  const BrandShowcaseMark({this.width = 190, super.key});

  final double width;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'White Cloud Supermarket',
    excludeSemantics: true,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BrandMark(
          width: width,
          variant: BrandMarkVariant.horizontal,
          decorative: true,
        ),
        const SizedBox(height: 5),
        const Text(
          'CLOUD SUPERMARKET',
          style: TextStyle(
            color: Colors.white,
            fontSize: 11,
            letterSpacing: 2.3,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _RibbonPainter extends CustomPainter {
  const _RibbonPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final ribbon = Path()
      ..moveTo(0, h * .72)
      ..cubicTo(w * .29, h * .78, w * .59, h * .48, w, h * .34)
      ..lineTo(w, h * .46)
      ..cubicTo(w * .62, h * .55, w * .36, h * .86, 0, h * .81)
      ..close();
    canvas.drawPath(
      ribbon,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xff6350c2), Color(0xff4264b1), Color(0xff22d7d2)],
        ).createShader(Offset.zero & size),
    );
    final highlight = Path()
      ..lineTo(w * .37, 0)
      ..quadraticBezierTo(w * .17, h * .20, 0, h * .27)
      ..close();
    canvas.drawPath(highlight, Paint()..color = const Color(0x286f70e1));
  }

  @override
  bool shouldRepaint(_RibbonPainter oldDelegate) => false;
}
