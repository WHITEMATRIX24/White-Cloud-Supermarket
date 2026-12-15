import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:white_cloud_staff/core/theme/app_spacing.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

bool get barcodeCameraSupported =>
    !kIsWeb &&
    const {
      TargetPlatform.android,
      TargetPlatform.iOS,
    }.contains(defaultTargetPlatform);

Future<String?> scanBarcode(BuildContext context) => Navigator.of(
  context,
).push<String>(MaterialPageRoute(builder: (_) => const _BarcodeCamera()));

class _BarcodeCamera extends StatefulWidget {
  const _BarcodeCamera();

  @override
  State<_BarcodeCamera> createState() => _BarcodeCameraState();
}

class _BarcodeCameraState extends State<_BarcodeCamera> {
  bool _finished = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.l10n.staffUseCamera)),
    body: MobileScanner(
      overlayBuilder: (context, constraints) => Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: Align(
              alignment: const Alignment(0, -0.12),
              child: FractionallySizedBox(
                widthFactor: 0.78,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Container(
                    height: (constraints.maxHeight * 0.26).clamp(0, 140),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 3),
                      borderRadius: AppRadius.lgAll,
                      boxShadow: const [
                        BoxShadow(color: Colors.black45, blurRadius: 4),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              minimum: const EdgeInsets.all(AppSpacing.md),
              child: FilledButton.tonalIcon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.keyboard_outlined),
                label: Text(context.l10n.staffManualEntry),
              ),
            ),
          ),
        ],
      ),
      onDetect: (capture) {
        if (_finished || !mounted) return;
        final value = capture.barcodes
            .map((entry) => entry.rawValue)
            .whereType<String>()
            .where((entry) => entry.trim().isNotEmpty)
            .firstOrNull;
        if (value == null) return;
        _finished = true;
        Navigator.pop(context, value.trim());
      },
      errorBuilder: (context, _) => EmptyView(
        message: context.l10n.staffCameraUnavailable,
        actionLabel: context.l10n.staffManualEntry,
        onAction: () => Navigator.pop(context),
      ),
    ),
  );
}
