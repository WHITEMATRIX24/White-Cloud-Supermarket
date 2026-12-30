import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

class AuroraBackdrop extends StatelessWidget {
  const AuroraBackdrop({required this.child, this.hero = false, super.key});
  final Widget child;
  final bool hero;

  @override
  Widget build(BuildContext context) {
    final artwork = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: hero
              ? const [Color(0xff3b1495), Color(0xff2b176f), Color(0xff8058e8)]
              : const [Color(0xff4f22ac), Color(0xff30216e), Color(0xff8c6de9)],
          stops: const [0, .52, 1],
        ),
      ),
      child: const CustomPaint(painter: _AuroraPainter()),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(hero ? 26 : 0),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: hero
                  ? artwork
                  : ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (bounds) => const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white,
                          Colors.white,
                          Colors.transparent,
                        ],
                        stops: [0, .59, 1],
                      ).createShader(bounds),
                      child: artwork,
                    ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _AuroraPainter extends CustomPainter {
  const _AuroraPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    void glow(Alignment alignment, double radius, Color color) {
      canvas.drawRect(
        r,
        Paint()
          ..shader = RadialGradient(
            center: alignment,
            radius: radius,
            colors: [color, color.withValues(alpha: 0)],
          ).createShader(r),
      );
    }

    glow(const Alignment(.8, .7), .9, const Color(0x9973d5ff));
    glow(const Alignment(-.9, -.8), .85, const Color(0xa4b557ff));
    glow(const Alignment(.55, -.8), .65, const Color(0x99f59ffc));
    final cloud = Paint()..color = Colors.white.withValues(alpha: .10);
    for (final (x, y, w) in [
      (0.88, .18, .16),
      (.97, .22, .23),
      (.08, .90, .16),
    ]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(size.width * x, size.height * y),
          width: size.width * w,
          height: size.width * w * .40,
        ),
        cloud,
      );
    }
    final spark = Paint()..color = const Color(0xbffff8c8);
    for (final (x, y) in [(.57, .12), (.92, .13), (.72, .83), (.11, .84)]) {
      final c = Offset(size.width * x, size.height * y);
      final p = Path()
        ..moveTo(c.dx, c.dy - 5)
        ..lineTo(c.dx + 1.7, c.dy - 1.7)
        ..lineTo(c.dx + 5, c.dy)
        ..lineTo(c.dx + 1.7, c.dy + 1.7)
        ..lineTo(c.dx, c.dy + 5)
        ..lineTo(c.dx - 1.7, c.dy + 1.7)
        ..lineTo(c.dx - 5, c.dy)
        ..lineTo(c.dx - 1.7, c.dy - 1.7)
        ..close();
      canvas.drawPath(p, spark);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class AuroraMascot extends StatefulWidget {
  const AuroraMascot({super.key});
  @override
  State<AuroraMascot> createState() => _AuroraMascotState();
}

class _AuroraMascotState extends State<AuroraMascot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.stop();
      _motion.value = 0;
    } else if (!_motion.isAnimating) {
      _motion.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: MediaQuery.disableAnimationsOf(context)
        ? null
        : () => _motion.forward(from: 0),
    excludeFromSemantics: true,
    child: AnimatedBuilder(
      animation: _motion,
      builder: (_, _) => AspectRatio(
        aspectRatio: .86,
        child: CustomPaint(
          painter: _MascotPainter(
            math.sin(_motion.value * math.pi * 6) *
                math.sin(_motion.value * math.pi) *
                .26,
          ),
        ),
      ),
    ),
  );
}

class _MascotPainter extends CustomPainter {
  const _MascotPainter(this.wave);
  final double wave;
  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.scale(size.width / 200, size.height / 232);
    final shadow = Paint()
      ..color = const Color(0x55251269)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    c.drawOval(const Rect.fromLTWH(28, 211, 148, 13), shadow);
    void oval(
      Rect r,
      List<Color> colors, {
      Alignment from = Alignment.topLeft,
      Alignment to = Alignment.bottomRight,
    }) {
      c.drawOval(
        r,
        Paint()
          ..shader = LinearGradient(
            begin: from,
            end: to,
            colors: colors,
          ).createShader(r),
      );
    }

    const white = [Color(0xffffffff), Color(0xffecebff), Color(0xffaba2e4)];
    oval(const Rect.fromLTWH(64, 124, 81, 88), white);
    oval(const Rect.fromLTWH(65, 190, 34, 29), white);
    oval(const Rect.fromLTWH(111, 188, 33, 29), white);
    final cloud = Path()
      ..moveTo(26, 109)
      ..cubicTo(-2, 95, 9, 59, 37, 56)
      ..cubicTo(32, 31, 62, 12, 85, 25)
      ..cubicTo(99, -6, 145, 1, 155, 36)
      ..cubicTo(182, 28, 202, 52, 190, 76)
      ..cubicTo(214, 101, 190, 125, 163, 124)
      ..cubicTo(129, 137, 65, 135, 26, 109)
      ..close();
    c.drawPath(
      cloud,
      Paint()
        ..color = const Color(0x705019a0)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    c.drawPath(
      cloud,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white,
            Color(0xfffbfaff),
            Color(0xffd1c9ff),
            Color(0xffaaa0e6),
          ],
          stops: [0, .48, .80, 1],
        ).createShader(const Rect.fromLTWH(6, 0, 190, 140)),
    );
    oval(const Rect.fromLTWH(21, 52, 62, 54), [
      const Color(0x88ffffff),
      const Color(0x00ffffff),
    ]);
    oval(const Rect.fromLTWH(87, 15, 65, 60), [
      const Color(0xaaffffff),
      const Color(0x00ffffff),
    ]);
    final eye = Paint()
      ..color = const Color(0xff21134c)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    c.drawArc(
      const Rect.fromLTWH(61, 69, 21, 15),
      math.pi,
      math.pi,
      false,
      eye,
    );
    c.drawArc(
      const Rect.fromLTWH(118, 69, 21, 15),
      math.pi,
      math.pi,
      false,
      eye,
    );
    oval(const Rect.fromLTWH(43, 87, 23, 12), [
      const Color(0xfff4a0b6),
      const Color(0x00f4a0b6),
    ]);
    oval(const Rect.fromLTWH(137, 87, 23, 12), [
      const Color(0xfff4a0b6),
      const Color(0x00f4a0b6),
    ]);
    final smile = Path()
      ..moveTo(87, 88)
      ..quadraticBezierTo(100, 94, 114, 88)
      ..quadraticBezierTo(112, 113, 100, 112)
      ..quadraticBezierTo(88, 112, 87, 88)
      ..close();
    c.drawPath(smile, Paint()..color = const Color(0xff271334));
    oval(const Rect.fromLTWH(94, 103, 14, 8), [
      const Color(0xfff99aa7),
      const Color(0xffe65779),
    ]);
    // Groceries tucked into the kraft paper bag.
    for (final (x, y, angle) in [
      (60.0, 123.0, -.65),
      (76.0, 112.0, -.30),
      (85.0, 126.0, .05),
    ]) {
      c.save();
      c.translate(x, y);
      c.rotate(angle);
      oval(const Rect.fromLTWH(-10, -27, 20, 50), [
        const Color(0xffa8eb5c),
        const Color(0xff267a38),
      ]);
      c.restore();
    }
    final bottle = RRect.fromRectAndRadius(
      const Rect.fromLTWH(91, 113, 27, 51),
      const Radius.circular(8),
    );
    c.drawRRect(
      bottle,
      Paint()
        ..shader = const LinearGradient(
          colors: [Colors.white, Color(0xffd7e8f9)],
        ).createShader(bottle.outerRect),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(96, 106, 17, 10),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xff4864c8),
    );
    for (final (x, y, angle) in [(137.0, 138.0, .36), (155.0, 143.0, .52)]) {
      c.save();
      c.translate(x, y);
      c.rotate(angle);
      final carrot = Path()
        ..moveTo(-12, -19)
        ..quadraticBezierTo(0, -26, 12, -19)
        ..lineTo(0, 30)
        ..close();
      c.drawPath(
        carrot,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xffffce52), Color(0xffe57518)],
          ).createShader(const Rect.fromLTWH(-12, -25, 24, 55)),
      );
      oval(const Rect.fromLTWH(-4, -36, 8, 19), [
        const Color(0xffa5e957),
        const Color(0xff277d35),
      ]);
      c.restore();
    }
    oval(const Rect.fromLTWH(68, 139, 29, 29), [
      const Color(0xffff8065),
      const Color(0xffbd152a),
    ]);
    oval(const Rect.fromLTWH(74, 134, 12, 9), [
      const Color(0xff6cbe42),
      const Color(0xff277a34),
    ]);
    final bag = Path()
      ..moveTo(45, 150)
      ..lineTo(163, 150)
      ..lineTo(151, 215)
      ..quadraticBezierTo(100, 222, 57, 215)
      ..close();
    c.drawPath(
      bag,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xffffdb95), Color(0xffd89851), Color(0xffb97838)],
        ).createShader(const Rect.fromLTWH(45, 150, 118, 70)),
    );
    final side = Path()
      ..moveTo(145, 151)
      ..lineTo(163, 150)
      ..lineTo(151, 215)
      ..lineTo(140, 216)
      ..close();
    c.drawPath(side, Paint()..color = const Color(0x44864822));
    c.drawLine(
      const Offset(48, 153),
      const Offset(160, 153),
      Paint()
        ..color = const Color(0xffb47538)
        ..strokeWidth = 2,
    );
    final logo = Path()
      ..moveTo(90, 192)
      ..cubicTo(80, 191, 80, 178, 91, 177)
      ..cubicTo(93, 164, 111, 164, 115, 177)
      ..cubicTo(129, 175, 130, 192, 119, 192)
      ..close();
    c.drawPath(
      logo,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeJoin = StrokeJoin.round,
    );
    // The original mascot raises one hand to welcome the shopper.
    c.save();
    c.translate(48, 151);
    c.rotate(wave);
    oval(const Rect.fromLTWH(-29, -50, 27, 59), white);
    oval(const Rect.fromLTWH(-35, -55, 28, 29), white);
    c.restore();
    oval(const Rect.fromLTWH(148, 160, 27, 34), white);
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _MascotPainter oldDelegate) =>
      oldDelegate.wave != wave;
}

class AuroraHero extends StatelessWidget {
  const AuroraHero({required this.onPressed, this.firstName, super.key});
  final VoidCallback onPressed;
  final String? firstName;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final name = firstName?.trim();
    final dark = context.wcDark;
    final greeting = name == null || name.isEmpty
        ? l.auroraGreeting
        : l.auroraGreetingName(name);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xff28263f), Color(0xff403364), Color(0xff25424a)]
              : const [Color(0xfff6f1ff), Color(0xffe5ddff), Color(0xffd5f6ed)],
        ),
        border: Border.all(color: context.wcBorder),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                constraints.maxWidth < 255 ||
                MediaQuery.textScalerOf(context).scale(16) > 21;
            final copy = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  greeting,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: context.wcInk,
                    fontSize: 25,
                    height: 1.12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  l.welcomeMascotBack,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: context.wcPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  l.welcomeMascotPrompt,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: context.wcMuted,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: context.wcPrimary,
                    foregroundColor: context.wcOnPrimary,
                    minimumSize: const Size(48, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  onPressed: onPressed,
                  child: Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(l.welcomeMascotShop),
                      const Icon(Icons.arrow_forward_rounded, size: 16),
                    ],
                  ),
                ),
              ],
            );
            final art = ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: stacked ? 112 : 154,
                maxWidth: 160,
              ),
              child: const AuroraMascot(),
            );
            return stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Align(child: art),
                      const SizedBox(height: 8),
                      copy,
                    ],
                  )
                : Row(
                    children: [
                      Expanded(flex: 6, child: copy),
                      const SizedBox(width: 6),
                      Expanded(flex: 5, child: art),
                    ],
                  );
          },
        ),
      ),
    );
  }
}

class AuroraPromo extends StatelessWidget {
  const AuroraPromo({
    required this.title,
    required this.body,
    required this.art,
    required this.colors,
    required this.onTap,
    super.key,
  });
  final String title, body, art;
  final List<Color> colors;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    borderRadius: BorderRadius.circular(23),
    child: Ink(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: context.wcDark
              ? colors
                    .map((color) => Color.lerp(context.wcSurface, color, .16)!)
                    .toList()
              : colors,
        ),
        borderRadius: BorderRadius.circular(23),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(23),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(15, 13, 7, 13),
          child: Row(
            children: [
              Expanded(
                flex: 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      body,
                      style: const TextStyle(fontSize: 12, height: 1.3),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          context.l10n.homeShopNow,
                          style: const TextStyle(
                            fontFamily: CustomerType.heading,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(width: 5),
                        const Icon(Icons.arrow_forward_rounded, size: 15),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 5,
                child: Image.asset(
                  'assets/redesign/aurora-$art.webp',
                  height: 80,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class AuroraQuickActions extends StatelessWidget {
  const AuroraQuickActions({super.key});
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final actions = [
      (
        LucideIcons.receiptText,
        l.tabOrders,
        '/orders',
        const Color(0xffe2e6ff),
      ),
      (LucideIcons.shoppingCart, l.tabCart, '/cart', const Color(0xffffe2ee)),
      (
        LucideIcons.layoutGrid,
        l.tabCategories,
        '/categories',
        const Color(0xffe4f5da),
      ),
      (
        LucideIcons.userRound,
        l.tabAccount,
        '/account',
        const Color(0xffe9dcff),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.auroraQuickActions,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 10),
        Row(
          spacing: 8,
          children: [
            for (final (icon, label, path, color) in actions)
              Expanded(
                child: Material(
                  color: context.wcDark
                      ? Color.lerp(context.wcSurface, color, .16)
                      : color,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    onTap: () => context.go(path),
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 3,
                      ),
                      child: Column(
                        spacing: 6,
                        children: [
                          Icon(icon, color: context.wcPrimary, size: 25),
                          Text(
                            label,
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
