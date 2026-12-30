import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';
import 'package:white_cloud_staff/core/theme/app_theme.dart';

enum StaffPillTone { neutral, mint, amber, danger, indigo }

enum StaffNoticeTone { info, success, warning, danger }

class StaffPrimaryButton extends StatelessWidget {
  const StaffPrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon = Icons.arrow_forward_rounded,
    this.showIcon = true,
    this.isLoading = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData icon;
  final bool showIcon;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !isLoading;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: enabled ? StaffColors.gradient : null,
        color: enabled ? null : StaffColors.border,
        borderRadius: BorderRadius.circular(18),
        boxShadow: enabled
            ? const [
                BoxShadow(
                  color: Color(0x3a3d3498),
                  blurRadius: 16,
                  offset: Offset(0, 7),
                ),
              ]
            : null,
      ),
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          disabledForegroundColor: StaffColors.muted,
          shadowColor: Colors.transparent,
          minimumSize: const Size(double.infinity, 56),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        onPressed: enabled ? onPressed : null,
        child: isLoading
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: StaffColors.indigo,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15.5,
                      ),
                    ),
                  ),
                  if (showIcon) ...[
                    const SizedBox(width: 8),
                    Icon(icon, size: 18),
                  ],
                ],
              ),
      ),
    );
  }
}

class StaffIconBadge extends StatelessWidget {
  const StaffIconBadge(
    this.icon, {
    this.tone = StaffPillTone.indigo,
    this.size = 44,
    super.key,
  });

  final IconData icon;
  final StaffPillTone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      StaffPillTone.mint => (StaffColors.mint, StaffColors.mintInk),
      StaffPillTone.amber => (StaffColors.amber, StaffColors.amberInk),
      StaffPillTone.danger => (StaffColors.danger, StaffColors.dangerInk),
      StaffPillTone.indigo ||
      StaffPillTone.neutral => (StaffColors.lavender, StaffColors.indigo),
    };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: size * 0.46, color: fg),
    );
  }
}

class StaffStatusPill extends StatelessWidget {
  const StaffStatusPill(
    this.label, {
    this.tone = StaffPillTone.neutral,
    super.key,
  });

  final String label;
  final StaffPillTone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      StaffPillTone.mint => (StaffColors.mint, StaffColors.mintInk),
      StaffPillTone.amber => (StaffColors.amber, StaffColors.amberInk),
      StaffPillTone.danger => (StaffColors.danger, StaffColors.dangerInk),
      StaffPillTone.indigo => (StaffColors.indigo, Colors.white),
      StaffPillTone.neutral => (StaffColors.lavender, StaffColors.indigo),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class StaffWorkspaceHeader extends StatelessWidget {
  const StaffWorkspaceHeader({
    required this.roleLabel,
    required this.storeLabel,
    this.onSwitchStore,
    this.compactReceiver = false,
    this.compactOperations = false,
    this.onNotifications,
    super.key,
  });

  final String roleLabel;
  final String storeLabel;
  final VoidCallback? onSwitchStore;
  final bool compactReceiver;
  final bool compactOperations;
  final VoidCallback? onNotifications;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: compactReceiver ? const Color(0xff3a3987) : null,
        gradient: compactReceiver ? null : StaffColors.gradient,
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(
            compactReceiver || compactOperations ? 14 : 22,
          ),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            compactReceiver || compactOperations ? 8 : 12,
            18,
            compactReceiver || compactOperations ? 9 : 15,
          ),
          child: Row(
            children: [
              BrandMark(
                variant: BrandMarkVariant.horizontal,
                transparent: !compactReceiver,
                width: compactReceiver || compactOperations ? 108 : null,
                height: compactReceiver || compactOperations ? 25 : 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: InkWell(
                  onTap: onSwitchStore,
                  borderRadius: BorderRadius.circular(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        roleLabel.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: StaffColors.teal,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              storeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          if (onSwitchStore != null) ...[
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.swap_horiz_rounded,
                              size: 14,
                              color: Colors.white70,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (onNotifications != null)
                IconButton(
                  tooltip: 'Notifications',
                  onPressed: onNotifications,
                  icon: const Icon(
                    Icons.notifications_none_rounded,
                    color: Colors.white,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class StaffHeroCard extends StatelessWidget {
  const StaffHeroCard({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.ctaLabel,
    required this.onPressed,
    required this.heroIcon,
    super.key,
  });

  final String eyebrow;
  final String title;
  final String subtitle;
  final String ctaLabel;
  final VoidCallback? onPressed;
  final IconData heroIcon;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(28),
    child: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: StaffColors.gradient,
        boxShadow: [
          BoxShadow(
            color: Color(0x2826216a),
            blurRadius: 20,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            end: -46,
            bottom: -66,
            child: IgnorePointer(
              child: Container(
                width: 176,
                height: 176,
                decoration: const BoxDecoration(
                  color: Color(0xff2fb39f),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          PositionedDirectional(
            end: 18,
            bottom: 22,
            child: IgnorePointer(
              child: Icon(heroIcon, size: 54, color: Colors.white),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 108, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eyebrow.toUpperCase(),
                  style: const TextStyle(
                    color: StaffColors.teal,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    height: 1.12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Color(0xffdad7f5),
                    fontSize: 13.5,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: StaffColors.teal,
                    foregroundColor: StaffColors.ink,
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: onPressed,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          ctaLabel,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.arrow_forward_rounded, size: 16),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class StaffStatCard extends StatelessWidget {
  const StaffStatCard({
    required this.value,
    required this.label,
    this.onTap,
    super.key,
  });

  final String value;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: const TextStyle(
                color: StaffColors.ink,
                fontSize: 28,
                fontWeight: FontWeight.w800,
                height: 1.05,
                letterSpacing: -0.8,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(
                color: StaffColors.muted,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class StaffSubPageHeader extends StatelessWidget {
  const StaffSubPageHeader({
    required this.backLabel,
    required this.onBack,
    required this.title,
    this.subtitle,
    this.stepIndex,
    this.stepCount,
    this.stepLabel,
    super.key,
  });

  final String backLabel;
  final VoidCallback onBack;
  final String title;
  final String? subtitle;
  final int? stepIndex;
  final int? stepCount;
  final String? stepLabel;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      InkWell(
        onTap: onBack,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.chevron_left_rounded,
                size: 20,
                color: StaffColors.muted,
              ),
              const SizedBox(width: 4),
              Text(
                backLabel,
                style: const TextStyle(
                  color: StaffColors.muted,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
      if (stepIndex != null && stepCount != null) ...[
        const SizedBox(height: 10),
        Row(
          children: [
            for (var i = 0; i < stepCount!; i++) ...[
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= stepIndex!
                        ? StaffColors.indigo
                        : StaffColors.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              if (i < stepCount! - 1) const SizedBox(width: 6),
            ],
          ],
        ),
        if (stepLabel != null) ...[
          const SizedBox(height: 8),
          Text(
            stepLabel!.toUpperCase(),
            style: const TextStyle(
              color: StaffColors.muted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
            ),
          ),
        ],
      ],
      const SizedBox(height: 8),
      Text(
        title,
        style: const TextStyle(
          color: StaffColors.ink,
          fontSize: 27,
          height: 1.12,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.8,
        ),
      ),
      if (subtitle != null && subtitle!.isNotEmpty) ...[
        const SizedBox(height: 5),
        Text(
          subtitle!,
          style: const TextStyle(
            color: StaffColors.muted,
            fontSize: 14,
            height: 1.35,
          ),
        ),
      ],
    ],
  );
}

class StaffBackButton extends StatelessWidget {
  const StaffBackButton({this.onPressed, super.key});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 44,
    height: 44,
    child: IconButton(
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      onPressed: onPressed ?? () => Navigator.maybePop(context),
      style: IconButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: StaffColors.ink,
        side: const BorderSide(color: StaffColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
      icon: const Icon(Icons.chevron_left_rounded, size: 22),
    ),
  );
}

class StaffNoticeBanner extends StatelessWidget {
  const StaffNoticeBanner({
    required this.icon,
    required this.title,
    this.body,
    this.tone = StaffNoticeTone.info,
    this.onTap,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? body;
  final StaffNoticeTone tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      StaffNoticeTone.success => (StaffColors.mint, StaffColors.mintInk),
      StaffNoticeTone.warning => (StaffColors.amber, StaffColors.amberInk),
      StaffNoticeTone.danger => (StaffColors.danger, StaffColors.dangerInk),
      StaffNoticeTone.info => (StaffColors.lavender, StaffColors.ink),
    };
    final iconColor = switch (tone) {
      StaffNoticeTone.info => StaffColors.indigo,
      _ => fg,
    };
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(icon, size: 20, color: iconColor),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: fg,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (body != null && body!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        body!,
                        style: TextStyle(
                          color: fg,
                          fontSize: 12.8,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StaffKeyValueCard extends StatelessWidget {
  const StaffKeyValueCard({required this.rows, super.key});

  final List<({String label, String value})> rows;

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      children: [
        for (final (index, row) in rows.indexed) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    row.label,
                    style: const TextStyle(
                      color: StaffColors.muted,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    row.value,
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      color: StaffColors.ink,
                      fontSize: 13.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (index < rows.length - 1) const Divider(indent: 18, endIndent: 18),
        ],
      ],
    ),
  );
}

class StaffRadioOptionCard<T> extends StatelessWidget {
  const StaffRadioOptionCard({
    required this.options,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final List<({T value, String title, String subtitle})> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      children: [
        for (final (index, option) in options.indexed) ...[
          InkWell(
            onTap: () => onChanged(option.value),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
              child: Row(
                children: [
                  _RadioIndicator(selected: option.value == selected),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          option.title,
                          style: const TextStyle(
                            color: StaffColors.ink,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (option.subtitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            option.subtitle,
                            style: const TextStyle(
                              color: StaffColors.muted,
                              fontSize: 12.8,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (index < options.length - 1)
            const Divider(indent: 18, endIndent: 18),
        ],
      ],
    ),
  );
}

class _RadioIndicator extends StatelessWidget {
  const _RadioIndicator({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 140),
    width: 24,
    height: 24,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: selected ? StaffColors.indigo : Colors.transparent,
      border: Border.all(
        color: selected ? StaffColors.indigo : const Color(0xffc9c6de),
        width: selected ? 6.5 : 1.8,
      ),
    ),
    child: selected
        ? Center(
            child: Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
          )
        : null,
  );
}

class StaffActionTile extends StatelessWidget {
  const StaffActionTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.pillLabel,
    this.pillTone = StaffPillTone.neutral,
    this.iconTone = StaffPillTone.indigo,
    this.trailing,
    this.selected = false,
    this.onTap,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? pillLabel;
  final StaffPillTone pillTone;
  final StaffPillTone iconTone;
  final Widget? trailing;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(
        color: selected ? StaffColors.indigo : Colors.transparent,
        width: selected ? 1.8 : 0,
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1426216a),
          blurRadius: 16,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          child: Row(
            children: [
              StaffIconBadge(icon, tone: iconTone),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: StaffColors.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: const TextStyle(
                          color: StaffColors.muted,
                          fontSize: 13,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (pillLabel != null) ...[
                const SizedBox(width: 10),
                StaffStatusPill(pillLabel!, tone: pillTone),
              ],
              if (trailing != null) ...[const SizedBox(width: 10), trailing!],
            ],
          ),
        ),
      ),
    ),
  );
}

class StaffScannerCard extends StatelessWidget {
  const StaffScannerCard({
    required this.topLabel,
    required this.bottomLabel,
    required this.onTap,
    super.key,
  });

  final String topLabel;
  final String bottomLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    borderRadius: BorderRadius.circular(24),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 214),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [StaffColors.scannerTop, StaffColors.scannerBottom],
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              topLabel,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(
              width: 224,
              height: 112,
              child: CustomPaint(
                painter: _ScannerGraphicPainter(),
                child: Center(
                  child: Icon(
                    Icons.qr_code_scanner_rounded,
                    size: 56,
                    color: StaffColors.ink,
                  ),
                ),
              ),
            ),
            Text(
              bottomLabel,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xffd0cef0),
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ScannerGraphicPainter extends CustomPainter {
  const _ScannerGraphicPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cardRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(w / 2, h / 2), width: 158, height: 84),
      const Radius.circular(14),
    );
    canvas.save();
    canvas.translate(w / 2, h / 2);
    canvas.rotate(-0.045);
    canvas.translate(-w / 2, -h / 2);
    canvas.drawRRect(cardRect, Paint()..color = const Color(0xfffff9e8));
    canvas.drawRRect(
      cardRect,
      Paint()
        ..color = StaffColors.teal
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    canvas.restore();

    final cornerPaint = Paint()
      ..color = StaffColors.teal
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    const c = 18.0;
    // Four corner brackets
    canvas.drawPath(
      Path()
        ..moveTo(0, c)
        ..lineTo(0, 6)
        ..quadraticBezierTo(0, 0, 6, 0)
        ..lineTo(c, 0),
      cornerPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w - c, 0)
        ..lineTo(w - 6, 0)
        ..quadraticBezierTo(w, 0, w, 6)
        ..lineTo(w, c),
      cornerPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, h - c)
        ..lineTo(0, h - 6)
        ..quadraticBezierTo(0, h, 6, h)
        ..lineTo(c, h),
      cornerPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w - c, h)
        ..lineTo(w - 6, h)
        ..quadraticBezierTo(w, h, w, h - 6)
        ..lineTo(w, h - c),
      cornerPaint,
    );

    canvas.drawLine(
      Offset(18, h / 2),
      Offset(w - 18, h / 2),
      Paint()
        ..color = StaffColors.teal
        ..strokeWidth = 2.2,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class StaffProgressBar extends StatelessWidget {
  const StaffProgressBar({required this.value, super.key});

  final double value;

  @override
  Widget build(BuildContext context) {
    final clamped = value.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: 7,
        color: StaffColors.lavender,
        alignment: AlignmentDirectional.centerStart,
        child: FractionallySizedBox(
          widthFactor: clamped,
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [StaffColors.indigo, StaffColors.teal],
              ),
              borderRadius: BorderRadius.all(Radius.circular(999)),
            ),
          ),
        ),
      ),
    );
  }
}

class StaffFilterPills<T> extends StatelessWidget {
  const StaffFilterPills({
    required this.options,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<({T value, String label})> options;
  final T? selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final item in options)
        InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => onSelected(item.value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(
              color: item.value == selected ? StaffColors.indigo : Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: item.value == selected
                    ? StaffColors.indigo
                    : StaffColors.border,
              ),
            ),
            child: Text(
              item.label,
              style: TextStyle(
                color: item.value == selected ? Colors.white : StaffColors.ink,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
    ],
  );
}

class StaffBottomNavBar extends StatelessWidget {
  const StaffBottomNavBar({
    required this.items,
    required this.currentIndex,
    required this.onTap,
    super.key,
  });

  final List<({IconData icon, String label})> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: StaffColors.border)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (final (index, item) in items.indexed)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: index == currentIndex,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => onTap(index),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 4,
                      ),
                      decoration: BoxDecoration(
                        color: index == currentIndex
                            ? StaffColors.lavender
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            item.icon,
                            size: 21,
                            color: index == currentIndex
                                ? StaffColors.indigo
                                : StaffColors.muted,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: index == currentIndex
                                  ? StaffColors.indigo
                                  : StaffColors.muted,
                              fontSize: 11.5,
                              fontWeight: index == currentIndex
                                  ? FontWeight.w700
                                  : FontWeight.w500,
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
      ),
    ),
  );
}
