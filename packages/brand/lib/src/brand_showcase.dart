import 'package:flutter/material.dart';
import 'package:white_cloud_brand/src/brand_mark.dart';

class BrandShowcase extends StatelessWidget {
  const BrandShowcase({required this.child, this.immersive = false, super.key});

  final Widget child;
  final bool immersive;
  static const ink = Color(0xff211953);
  static const teal = Color(0xff60efe2);
  static const paper = Color(0xfff7f6ff);

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: immersive ? const [0.0, 0.36, 0.72, 1.0] : null,
        colors: immersive
            ? const [
                Color(0xff423493),
                Color(0xff251f66),
                Color(0xff2f2679),
                Color(0xff4b3ea7),
              ]
            : const [Color(0xff42378e), Color(0xff242461), Color(0xff4f43a5)],
      ),
    ),
    child: CustomPaint(
      painter: immersive ? const _ImmersivePainter() : const _RibbonPainter(),
      child: child,
    ),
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
          transparent: true,
          decorative: true,
        ),
        const SizedBox(height: 5),
        const Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'CLOUD ',
                style: TextStyle(fontWeight: FontWeight.w400),
              ),
              TextSpan(
                text: 'SUPERMARKET',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          style: TextStyle(
            color: Colors.white,
            fontSize: 11,
            letterSpacing: 2.3,
          ),
        ),
      ],
    ),
  );
}

class _ImmersivePainter extends CustomPainter {
  const _ImmersivePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fullRect = Offset.zero & size;

    // Top-left soft curved atmospheric highlight.
    final topHighlight = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.44, 0)
      ..quadraticBezierTo(w * 0.16, h * 0.16, 0, h * 0.25)
      ..close();
    canvas.drawPath(
      topHighlight,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x38786be8), Color(0x0a6c5fe0)],
        ).createShader(Rect.fromLTWH(0, 0, w * 0.45, h * 0.26)),
    );

    // Subtle soft radial halo behind the right hero illustration.
    canvas.drawCircle(
      Offset(w * 0.78, h * 0.26),
      w * 0.34,
      Paint()
        ..shader =
            const RadialGradient(
              colors: [Color(0x285649d1), Color(0x005649d1)],
            ).createShader(
              Rect.fromCircle(
                center: Offset(w * 0.78, h * 0.26),
                radius: w * 0.34,
              ),
            ),
    );

    // Diagonal sweeping horizon behind the card and under the cart.
    final ridgePath = Path()
      ..moveTo(0, h * 0.43)
      ..cubicTo(w * 0.30, h * 0.40, w * 0.62, h * 0.31, w, h * 0.19);

    final diagonalBody = Path.from(ridgePath)
      ..lineTo(w, h * 0.68)
      ..lineTo(0, h * 0.76)
      ..close();
    canvas.drawPath(
      diagonalBody,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x661d1857), Color(0x22382f8c), Color(0x00382f8c)],
        ).createShader(fullRect),
    );

    // Luminous cyan-blue glow along the diagonal horizon curve.
    canvas.drawPath(
      ridgePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18)
        ..shader = const LinearGradient(
          colors: [
            Color(0x004a5be2),
            Color(0x6640e5de),
            Color(0x8842e9e2),
            Color(0x224c68eb),
          ],
          stops: [0.0, 0.42, 0.78, 1.0],
        ).createShader(fullRect),
    );
    canvas.drawPath(
      ridgePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..shader = const LinearGradient(
          colors: [
            Color(0x004a5be2),
            Color(0x8856f0e6),
            Color(0xb852f0e6),
            Color(0x224c68eb),
          ],
          stops: [0.0, 0.44, 0.76, 1.0],
        ).createShader(fullRect),
    );

    // Bottom-left gentle glowing wave sitting below the footer tagline.
    final leftWaveCurve = Path()
      ..moveTo(0, h * 0.91)
      ..quadraticBezierTo(w * 0.28, h * 0.94, w * 0.62, h);
    final leftWaveBody = Path.from(leftWaveCurve)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      leftWaveBody,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x3a48d7e0), Color(0x183c368f)],
        ).createShader(Rect.fromLTWH(0, h * 0.90, w * 0.64, h * 0.10)),
    );
    canvas.drawPath(
      leftWaveCurve,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7)
        ..shader = const LinearGradient(
          colors: [Color(0x4d46e8e0), Color(0x0046e8e0)],
        ).createShader(Rect.fromLTWH(0, h * 0.90, w * 0.64, h * 0.10)),
    );

    // Bottom-right sweeping wave with cyan horizon highlight.
    final rightWaveCurve = Path()
      ..moveTo(w * 0.34, h)
      ..cubicTo(w * 0.58, h * 0.965, w * 0.82, h * 0.935, w, h * 0.945);
    final rightWaveBody = Path.from(rightWaveCurve)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      rightWaveBody,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x4a4564c8), Color(0x88241d67)],
        ).createShader(Rect.fromLTWH(w * 0.32, h * 0.93, w * 0.68, h * 0.07)),
    );
    canvas.drawPath(
      rightWaveCurve,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8)
        ..shader = const LinearGradient(
          colors: [Color(0x0044e6df), Color(0x8848ede4), Color(0x7056a2f5)],
          stops: [0.0, 0.58, 1.0],
        ).createShader(Rect.fromLTWH(w * 0.32, h * 0.93, w * 0.68, h * 0.07)),
    );
    canvas.drawPath(
      rightWaveCurve,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..shader = const LinearGradient(
          colors: [Color(0x0044e6df), Color(0xb87ff8ef), Color(0x446faaf5)],
          stops: [0.0, 0.58, 1.0],
        ).createShader(Rect.fromLTWH(w * 0.32, h * 0.93, w * 0.68, h * 0.07)),
    );
  }

  @override
  bool shouldRepaint(_ImmersivePainter oldDelegate) => false;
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
