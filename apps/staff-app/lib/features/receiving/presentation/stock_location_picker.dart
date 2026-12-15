import 'package:flutter/material.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receiving_selector.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

typedef SelectedLocation = ({
  String lot,
  String bin,
  String title,
  String binName,
});

Future<SelectedLocation?> chooseStockLocation(
  BuildContext context,
  ReceivingRepository repository,
  bool Function() authorized,
) async {
  final s = context.l10n;
  final lot = await showDialog<ReceivingChoice>(
    context: context,
    builder: (_) => ReceivingSelector(
      title: s.receiverSelectBatch,
      search: (q) async => (await repository.lots(search: q)).map(
        (lots) => [
          for (final item in lots)
            (
              id: item.id,
              label: '${item.name ?? s.staffBatch} · ${item.batch}',
              detail: '${item.pack ?? ""} · ${item.expiry ?? ""}',
            ),
        ],
      ),
    ),
  );
  if (lot == null || !context.mounted || !authorized()) return null;
  final bin = await showDialog<ReceivingChoice>(
    context: context,
    builder: (_) => ReceivingSelector(
      title: s.staffBin,
      binCards: true,
      search: (q) async => (await repository.lotBins(lot.id)).map(
        (bins) => bins
            .where((b) => b.label.toLowerCase().contains(q.toLowerCase()))
            .toList(),
      ),
    ),
  );
  if (bin == null || !context.mounted || !authorized()) return null;
  return (lot: lot.id, bin: bin.id, title: lot.label, binName: bin.label);
}
