import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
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
