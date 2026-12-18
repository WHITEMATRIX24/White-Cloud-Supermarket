import 'package:flutter/material.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';

class CustomerPrimaryButton extends StatelessWidget {
  const CustomerPrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: onPressed == null ? null : CustomerColors.gradient,
      borderRadius: BorderRadius.circular(18),
      boxShadow: onPressed == null
          ? null
          : const [
              BoxShadow(
                color: Color(0x403d3498),
                blurRadius: 18,
                offset: Offset(0, 8),
              ),
            ],
    ),
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 56),
      ),
      onPressed: onPressed,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(label, textAlign: TextAlign.center)),
          if (icon != null) ...[const SizedBox(width: 8), Icon(icon, size: 18)],
        ],
      ),
    ),
  );
}

class CustomerBadge extends StatelessWidget {
  const CustomerBadge(
    this.icon, {
    this.mint = false,
    this.size = 44,
    super.key,
  });

  final IconData icon;
  final bool mint;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: mint ? context.wcMint : context.wcTint,
      borderRadius: BorderRadius.circular(size * .33),
    ),
    alignment: Alignment.center,
    child: Icon(
      icon,
      size: size * .45,
      color: mint ? context.wcMintInk : context.wcPrimary,
    ),
  );
}

class CustomerHero extends StatelessWidget {
  const CustomerHero({
    required this.child,
    this.color = CustomerColors.teal,
    super.key,
  });

  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(28),
    child: DecoratedBox(
      decoration: const BoxDecoration(gradient: CustomerColors.gradient),
      child: Stack(
        children: [
          PositionedDirectional(
            end: -44,
            bottom: -80,
            child: IgnorePointer(
              child: Container(
                height: 162,
                width: 162,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ),
          ),
          child,
        ],
      ),
    ),
  );
}

class CustomerBackButton extends StatelessWidget {
  const CustomerBackButton({this.onPressed, this.onDark = false, super.key});

  final VoidCallback? onPressed;
  final bool onDark;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: MaterialLocalizations.of(context).backButtonTooltip,
    onPressed: onPressed ?? () => Navigator.maybePop(context),
    style: IconButton.styleFrom(
      backgroundColor: onDark ? Colors.white24 : context.wcSurface,
      foregroundColor: onDark ? Colors.white : context.wcInk,
      side: BorderSide(color: onDark ? Colors.white24 : context.wcBorder),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
    ),
    icon: const Icon(Icons.chevron_left_rounded, size: 24),
  );
}
