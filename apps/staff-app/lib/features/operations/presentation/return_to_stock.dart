import 'package:flutter/material.dart';
import 'package:white_cloud_staff/features/home/presentation/barcode_camera.dart';
import 'package:white_cloud_staff/features/home/presentation/operation_dialog.dart';
import 'package:white_cloud_staff/features/operations/domain/work.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

typedef ReturnDecision = ({bool damaged, List<String> labels});

class ReturnToStockPage extends StatefulWidget {
  const ReturnToStockPage({required this.work, super.key});
  final UnpickWork work;

  @override
  State<ReturnToStockPage> createState() => _ReturnToStockPageState();
}

class _ReturnToStockPageState extends State<ReturnToStockPage> {
  final _verified = <String>{};
  bool? _damaged;
  bool _physical = false;
  bool _scanning = false;
  String? _error;

  bool get _bagsVerified => widget.work.bagLabels.every(_verified.contains);
  bool get _ready =>
      _bagsVerified && _damaged != null && _physical && !_scanning;

  Future<void> _verify({required bool camera}) async {
    if (_scanning) return;
    setState(() {
      _scanning = true;
      _error = null;
    });
    try {
      final String? label;
      if (camera) {
        label = await scanBarcode(context);
      } else {
        final values = await requestFields(
          context,
          context.l10n.staffReturnScanBag,
          [field(context.l10n.staffBagCode)],
        );
        label = values?.first;
      }
      if (!mounted || label == null) return;
      final value = label.trim();
      setState(() {
        if (widget.work.bagLabels.contains(value)) {
          _verified.add(value);
        } else {
          _error = context.l10n.staffReturnWrongBag;
          _physical = false;
        }
      });
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Widget _section(BuildContext context, String title, List<Widget> children) =>
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    final work = widget.work;
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(s.staffUnpick)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.secondaryContainer,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Icon(Icons.undo_rounded, color: colors.onSecondaryContainer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      work.reason == 'CANCELLATION'
                          ? s.staffReturnReasonCancel
                          : s.staffReturnReasonSafety,
                      style: text.titleMedium?.copyWith(
                        color: colors.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (work.image case final uri?)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(
                              uri.toString(),
                              width: 72,
                              height: 90,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const SizedBox(
                                width: 72,
                                height: 90,
                                child: Icon(Icons.inventory_2_outlined),
                              ),
                            ),
                          )
                        else
                          const SizedBox(
                            width: 56,
                            height: 72,
                            child: Icon(Icons.inventory_2_outlined, size: 36),
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(work.productName, style: text.titleLarge),
                              Text('${s.staffReturnBatch}: ${work.batch}'),
                              Text(work.skuCode, style: text.bodySmall),
                              const SizedBox(height: 8),
                              Text(
                                '${s.staffReturnQuantity}: ${work.quantity}',
                                style: text.titleMedium,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 28),
                    Text(s.staffReturnShelf, style: text.bodySmall),
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            color: colors.onPrimaryContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              work.binCode,
                              style: text.titleLarge?.copyWith(
                                color: colors.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            _section(context, s.staffReturnVerifyBag, [
              if (work.bagLabels.isEmpty)
                Text(s.staffReturnNoBag)
              else ...[
                for (final (index, label) in work.bagLabels.indexed)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      _verified.contains(label)
                          ? Icons.check_circle_outline
                          : Icons.qr_code_2_rounded,
                      color: _verified.contains(label)
                          ? colors.primary
                          : colors.onSurfaceVariant,
                    ),
                    title: Text('${s.staffBagCode} ${index + 1}'),
                    subtitle: Text(
                      '…${label.length > 8 ? label.substring(label.length - 8) : label}',
                    ),
                  ),
                if (_bagsVerified)
                  Text(
                    s.staffReturnAllBags,
                    style: TextStyle(
                      color: colors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else ...[
                  if (barcodeCameraSupported)
                    FilledButton.icon(
                      onPressed: _scanning ? null : () => _verify(camera: true),
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      label: Text(s.staffReturnScanBag),
                    ),
                  OutlinedButton.icon(
                    onPressed: _scanning ? null : () => _verify(camera: false),
                    icon: const Icon(Icons.keyboard_outlined),
                    label: Text(s.staffManualEntry),
                  ),
                ],
                if (_error case final error?)
                  Text(error, style: TextStyle(color: colors.error)),
              ],
            ]),
            const SizedBox(height: 10),
            _section(context, s.staffReturnInspect, [
              for (final damaged in [false, true])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OutlinedButton.icon(
                    onPressed: !_bagsVerified || _scanning
                        ? null
                        : () => setState(() {
                            _damaged = damaged;
                            _physical = false;
                          }),
                    icon: Icon(
                      _damaged == damaged
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                    ),
                    label: Text(
                      damaged ? s.staffReturnDamaged : s.staffReturnIntact,
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: _damaged == damaged
                          ? colors.primaryContainer
                          : null,
                      foregroundColor: _damaged == damaged
                          ? colors.onPrimaryContainer
                          : null,
                    ),
                  ),
                ),
              if (_damaged != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _damaged!
                        ? colors.errorContainer
                        : colors.secondaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _damaged!
                        ? s.staffReturnDamagedNote
                        : s.staffReturnIntactNote,
                    style: TextStyle(
                      color: _damaged!
                          ? colors.onErrorContainer
                          : colors.onSecondaryContainer,
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 10),
            _section(context, s.staffReturnPhysical, [
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _physical,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(s.staffReturnPhysicalCheck),
                onChanged: !_bagsVerified || _damaged == null
                    ? null
                    : (value) => setState(() => _physical = value ?? false),
              ),
            ]),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          onPressed: _ready
              ? () => Navigator.of(context).pop<ReturnDecision>((
                  damaged: _damaged!,
                  labels: _verified.toList()..sort(),
                ))
              : null,
          icon: const Icon(Icons.check_rounded),
          label: Text(s.staffReturnSubmit),
        ),
      ),
    );
  }
}
