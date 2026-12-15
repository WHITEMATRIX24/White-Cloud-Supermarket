import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart'
    show BrandShowcase, WhiteCloudTheme;
import 'package:white_cloud_customer/l10n/l10n.dart';

/// Shared visual design tokens and reusable chrome for customer auth and
/// launch screens, matching the White Cloud Supermarket showcase palette.
abstract final class AuthShowcasePalette {
  static const cardBackground = Color(0xfffafaff);
  static const cardShadow = Color(0x66161152);
  static const fieldFill = Color(0xfff5f6fc);
  static const fieldBorder = Color(0xffdfe3f2);
  static const fieldFocusBorder = Color(0xff463cb0);
  static const iconBadgeBackground = Color(0xffe1f7f7);
  static const iconForeground = Color(0xff1e1959);
  static const labelInk = Color(0xff373266);
  static const hintText = Color(0xff777a96);
  static const bodyInk = Color(0xff4d4a74);
  static const linkIndigo = Color(0xff2d22b5);
  static const dividerLine = Color(0xffd7dae8);
  static const cyanBright = Color(0xff5ef2e4);
  static const cyanDeep = Color(0xff23d3d0);
  static const cyanGlow = Color(0x5223d3d0);
  static const buttonInk = Color(0xff17134b);
  static const badgeTint = Color(0xff84f6ee);
  static const cloudIcon = Color(0xff2ad6d4);
}

/// Full-bleed atmospheric showcase scaffold shared across the launch, welcome,
/// and sign-in screens.
class CustomerShowcaseScaffold extends StatelessWidget {
  const CustomerShowcaseScaffold({
    required this.topContent,
    required this.bottomContent,
    super.key,
  });

  final Widget topContent;
  final Widget bottomContent;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: const Color(0xff262068),
      body: BrandShowcase(
        immersive: true,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewport) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (viewport.maxHeight - 26).clamp(
                      0,
                      double.infinity,
                    ),
                    maxWidth: 460,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      topContent,
                      Padding(
                        padding: const EdgeInsets.only(top: 18),
                        child: bottomContent,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The 3D shopping cart illustration accented with the White Cloud W emblem on
/// the front plaque and glowing cyan motion sparkles.
class CustomerCartArtwork extends StatelessWidget {
  const CustomerCartArtwork({required this.width, super.key});

  final double width;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: 976 / 1000,
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            final h = box.maxHeight;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        stops: [0.0, 0.55, 1.0],
                        colors: [
                          Color(0x324aece2),
                          Color(0x144aece2),
                          Color(0x004aece2),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Image.asset(
                    'assets/editorial/grocery-cart.webp',
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                  ),
                ),
                Positioned(
                  left: w * 0.02,
                  top: h * 0.06,
                  width: w * 0.16,
                  height: h * 0.18,
                  child: const CustomPaint(painter: _CartSparklesPainter()),
                ),
                Positioned(
                  left: w * 0.185,
                  top: h * 0.505,
                  width: w * 0.165,
                  height: h * 0.12,
                  child: Transform.rotate(
                    angle: 0.13,
                    child: const CustomPaint(painter: _CartLogoMarkPainter()),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _CartSparklesPainter extends CustomPainter {
  const _CartSparklesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xff42ece3)
      ..strokeWidth = (size.width * 0.13).clamp(1.8, 3.2)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas.drawLine(
      Offset(size.width * 0.36, size.height * 0.08),
      Offset(size.width * 0.52, size.height * 0.44),
      paint,
    );
    canvas.drawLine(
      Offset(size.width * 0.08, size.height * 0.32),
      Offset(size.width * 0.34, size.height * 0.58),
      paint,
    );
    canvas.drawLine(
      Offset(size.width * 0.04, size.height * 0.72),
      Offset(size.width * 0.32, size.height * 0.76),
      paint,
    );
  }

  @override
  bool shouldRepaint(_CartSparklesPainter oldDelegate) => false;
}

class _CartLogoMarkPainter extends CustomPainter {
  const _CartLogoMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = const Color(0xff23cdd3)
      ..strokeWidth = (w * 0.145).clamp(2.0, 3.6)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final leftLoop = Path()
      ..moveTo(w * 0.06, h * 0.24)
      ..lineTo(w * 0.27, h * 0.24)
      ..lineTo(w * 0.48, h * 0.84)
      ..lineTo(w * 0.67, h * 0.32)
      ..cubicTo(w * 0.73, h * 0.10, w * 0.50, h * 0.06, w * 0.52, h * 0.32);
    canvas.drawPath(leftLoop, paint);

    final rightArm = Path()
      ..moveTo(w * 0.68, h * 0.84)
      ..lineTo(w * 0.92, h * 0.22);
    canvas.drawPath(rightArm, paint);
  }

  @override
  bool shouldRepaint(_CartLogoMarkPainter oldDelegate) => false;
}

/// Curved cyan accent underline painted beneath hero brand headings.
class CyanUnderlineSwoosh extends StatelessWidget {
  const CyanUnderlineSwoosh({this.width = 112, super.key});

  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: 10,
    child: const CustomPaint(painter: _SwooshPainter()),
  );
}

class _SwooshPainter extends CustomPainter {
  const _SwooshPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(1.5, size.height * 0.72)
      ..quadraticBezierTo(
        size.width * 0.45,
        size.height * 0.08,
        size.width - 1.5,
        size.height * 0.58,
      );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0x4d4eead9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xff4eead9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_SwooshPainter oldDelegate) => false;
}

/// Rounded white card container with soft indigo elevation shadow.
class ShowcaseCard extends StatelessWidget {
  const ShowcaseCard({
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(18, 20, 18, 18),
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Theme(
    data: WhiteCloudTheme.light(),
    child: Material(
      color: AuthShowcasePalette.cardBackground,
      elevation: 14,
      shadowColor: AuthShowcasePalette.cardShadow,
      borderRadius: BorderRadius.circular(28),
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// Rounded container housing a pastel mint icon badge, compact top label, and
/// embedded [TextFormField].
class ShowcaseFieldContainer extends StatelessWidget {
  const ShowcaseFieldContainer({
    required this.icon,
    required this.label,
    required this.child,
    this.focused = false,
    this.trailing,
    super.key,
  });

  final IconData icon;
  final String label;
  final Widget child;
  final bool focused;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 160),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: AuthShowcasePalette.fieldFill,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: focused
            ? AuthShowcasePalette.fieldFocusBorder
            : AuthShowcasePalette.fieldBorder,
        width: focused ? 1.5 : 1.15,
      ),
    ),
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AuthShowcasePalette.iconBadgeBackground,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            color: AuthShowcasePalette.iconForeground,
            size: 22,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: AuthShowcasePalette.labelInk,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              child,
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Full-width cyan gradient pill CTA button with trailing forward arrow.
class GradientPillButton extends StatelessWidget {
  const GradientPillButton({
    required this.label,
    required this.onPressed,
    this.icon = Icons.arrow_forward_rounded,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.6,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              colors: [
                AuthShowcasePalette.cyanBright,
                AuthShowcasePalette.cyanDeep,
              ],
            ),
            boxShadow: enabled
                ? const [
                    BoxShadow(
                      color: AuthShowcasePalette.cyanGlow,
                      blurRadius: 18,
                      offset: Offset(0, 8),
                    ),
                  ]
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(28),
            child: InkWell(
              borderRadius: BorderRadius.circular(28),
              onTap: onPressed,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AuthShowcasePalette.buttonInk,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        icon,
                        size: 20,
                        color: AuthShowcasePalette.buttonInk,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Divider row displaying a centered "or" caption between thin lines.
class AuthOrDivider extends StatelessWidget {
  const AuthOrDivider({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Expanded(
        child: Divider(
          color: AuthShowcasePalette.dividerLine,
          thickness: 1,
          height: 1,
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Text(
          label,
          style: const TextStyle(
            color: AuthShowcasePalette.hintText,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      const Expanded(
        child: Divider(
          color: AuthShowcasePalette.dividerLine,
          thickness: 1,
          height: 1,
        ),
      ),
    ],
  );
}

/// Underlined "Continue as Guest" storefront action link.
class GuestAccessButton extends StatelessWidget {
  const GuestAccessButton({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Center(
    child: TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: AuthShowcasePalette.linkIndigo,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        minimumSize: const Size(0, 36),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: onPressed,
      icon: const Icon(Icons.storefront_outlined, size: 20),
      label: Text(
        label,
        style: const TextStyle(
          color: AuthShowcasePalette.linkIndigo,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
          decoration: TextDecoration.underline,
          decorationColor: AuthShowcasePalette.linkIndigo,
        ),
      ),
    ),
  );
}

/// Bottom value proposition tiles and cloud tagline shared by the launch and
/// sign-in screens.
class CustomerFooterHighlights extends StatelessWidget {
  const CustomerFooterHighlights({this.showFeatures = true, super.key});

  final bool showFeatures;

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showFeatures) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _FeatureTile(
                  icon: Icons.local_shipping_outlined,
                  label: strings.featureFastDelivery,
                ),
              ),
              const _FeatureDivider(),
              Expanded(
                child: _FeatureTile(
                  icon: Icons.sell_outlined,
                  label: strings.featureBestPrices,
                ),
              ),
              const _FeatureDivider(),
              Expanded(
                child: _FeatureTile(
                  icon: Icons.workspace_premium_outlined,
                  label: strings.featureWideSelection,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
        ],
        const CustomerBrandFooter(),
      ],
    );
  }
}

class _FeatureDivider extends StatelessWidget {
  const _FeatureDivider();

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 6),
    width: 1,
    height: 36,
    color: const Color(0x38ffffff),
  );
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(13),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x2effffff), Color(0x14ffffff)],
          ),
          border: Border.all(color: const Color(0x38ffffff)),
        ),
        child: Icon(icon, color: AuthShowcasePalette.badgeTint, size: 22),
      ),
      const SizedBox(height: 8),
      Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
        ),
      ),
    ],
  );
}

/// Centered bottom cloud icon and White Cloud tagline.
class CustomerBrandFooter extends StatelessWidget {
  const CustomerBrandFooter({super.key});

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 4,
    children: [
      const Icon(
        Icons.cloud_outlined,
        color: AuthShowcasePalette.cloudIcon,
        size: 19,
      ),
      Text(
        context.l10n.brandFooterTagline,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12.5,
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w500,
        ),
      ),
    ],
  );
}
