import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/receiving/data/offline_evidence.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receiving_providers.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

const _limit = 50;

final disposalPhotoProvider = Provider<Future<XFile?> Function(ImageSource)>(
  (ref) =>
      (source) => ImagePicker().pickImage(
        source: source,
        maxWidth: 2400,
        imageQuality: 88,
      ),
);

final _count = FutureProvider.autoDispose.family<int?, StaffScope>((
  ref,
  scope,
) async {
  final repo = ref.watch(receivingProvider(scope));
  final timer = Timer(const Duration(minutes: 2), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return (await repo.expiredStock(offset: 0, limit: 1)).valueOrNull?.total;
});

class ExpiredStockTile extends ConsumerWidget {
  const ExpiredStockTile({
    required this.scope,
    required this.enabled,
    super.key,
  });
  final StaffScope scope;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.l10n;
    final count = ref.watch(_count(scope)).asData?.value;
    return StaffActionTile(
      icon: Icons.event_busy_outlined,
      iconTone: StaffPillTone.danger,
      title: s.expiredStock,
      subtitle: s.expiredHint,
      pillLabel: count != null && count > 0 ? count.toString() : null,
      pillTone: StaffPillTone.danger,
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: enabled
          ? () async {
              await Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => _ExpiredPage(scope)),
              );
              if (context.mounted) ref.invalidate(_count(scope));
            }
          : null,
    );
  }
}

class _ExpiredPage extends ConsumerStatefulWidget {
  const _ExpiredPage(this.scope);
  final StaffScope scope;
  @override
  ConsumerState<_ExpiredPage> createState() => _ExpiredPageState();
}

class _ExpiredPageState extends ConsumerState<_ExpiredPage> {
  ExpiredStockPage? page;
  Failure? failure;
  int offset = 0;
  bool loading = false;

  bool get authorized {
    if (!mounted) return false;
    final grant = ref.read(selectedGrantProvider);
    return grant?.role == StaffRole.receiver &&
        grant?.storeId == widget.scope.storeId &&
        ref.read(authControllerProvider).asData?.value?.id ==
            widget.scope.staffId;
  }

  @override
  void initState() {
    super.initState();
    unawaited(load(0));
  }

  Future<void> load(int start) async {
    if (!authorized || loading) return;
    setState(() {
      loading = true;
      failure = null;
    });
    final result = await ref
        .read(receivingProvider(widget.scope))
        .expiredStock(offset: start, limit: _limit);
    if (!authorized) return;
    setState(() {
      loading = false;
      failure = result.failureOrNull;
      page = result.valueOrNull;
      offset = start;
    });
    if (start > 0 && page?.items.isEmpty == true) await load(0);
  }

  Future<void> request(ExpiredStock row) async {
    if (!authorized || loading) return;
    final sent = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RequestDialog(
        row,
        ref.read(receivingProvider(widget.scope)),
        () => authorized,
        ref.read(disposalPhotoProvider),
      ),
    );
    if (!mounted || !authorized) return;
    if (sent == true) {
      ref.invalidate(_count(widget.scope));
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.expiredSent)));
    }
    await load(offset);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    ref.watch(receivingProvider(widget.scope));
    final grant = ref.watch(selectedGrantProvider);
    final staff = ref.watch(authControllerProvider).asData?.value?.id;
    if (grant?.role != StaffRole.receiver ||
        grant?.storeId != widget.scope.storeId ||
        staff != widget.scope.staffId) {
      return const Scaffold(body: BackButton());
    }
    final items = page?.items ?? const <ExpiredStock>[];
    final total = page?.total ?? 0;
    final labels = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.expiredStock),
        actions: [
          IconButton(
            tooltip: s.expiredRefresh,
            onPressed: loading ? null : () => load(0),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : failure != null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(failure!.localizedMessage(context)),
                    TextButton(onPressed: () => load(0), child: Text(s.retry)),
                  ],
                ),
              )
            : items.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(s.expiredEmpty, textAlign: TextAlign.center),
                ),
              )
            : ListView.separated(
                key: ValueKey(offset),
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final row = items[index];
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _Batch(row),
                          const SizedBox(height: 12),
                          FilledButton.tonal(
                            onPressed: () => request(row),
                            child: Text(
                              row.components.isEmpty
                                  ? s.expiredRequest
                                  : s.packReview,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
      bottomNavigationBar: total <= _limit
          ? null
          : SafeArea(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    tooltip: labels.previousPageTooltip,
                    onPressed: loading || offset == 0
                        ? null
                        : () => load(offset - _limit),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text(
                    labels.pageRowsInfoTitle(
                      offset + 1,
                      offset + items.length,
                      total,
                      false,
                    ),
                  ),
                  IconButton(
                    tooltip: labels.nextPageTooltip,
                    onPressed: loading || offset + items.length >= total
                        ? null
                        : () => load(offset + _limit),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
    );
  }
}

class _Batch extends StatelessWidget {
  const _Batch(this.row);
  final ExpiredStock row;
  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    final theme = Theme.of(context);
    final date = MaterialLocalizations.of(
      context,
    ).formatMediumDate(DateTime.parse(row.expiry));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(row.name, style: theme.textTheme.titleMedium),
        const SizedBox(height: 6),
        Text(
          '${s.expiredBatch} ${row.batch}  ·  ${s.expiredBin} ${row.binCode}',
        ),
        Text(
          '${s.expiredDate} $date  ·  ${s.staffQuantity} ${row.quantity}',
          style: TextStyle(color: theme.colorScheme.error),
        ),
      ],
    );
  }
}

class _RequestDialog extends StatefulWidget {
  const _RequestDialog(this.row, this.repo, this.authorized, this.pickPhoto);
  final Future<XFile?> Function(ImageSource) pickPhoto;
  final ExpiredStock row;
  final ReceivingRepository repo;
  final bool Function() authorized;
  @override
  State<_RequestDialog> createState() => _RequestDialogState();
}

class _RequestDialogState extends State<_RequestDialog> {
  late final quantity = TextEditingController(
    text: widget.row.quantity.toString(),
  );
  Uint8List? bytes;
  late final selected = {
    for (final part in widget.row.components)
      if (part.eligible) part.lot,
  };
  late bool dismantling = selected.isNotEmpty;
  String? evidence;
  String? error;
  bool busy = false;
  bool changed = false;
  bool retryOnly = false;
  int get count => int.tryParse(quantity.text) ?? 0;
  bool get valid => count > 0 && count <= widget.row.quantity;
  bool get active => mounted && widget.authorized();

  @override
  void dispose() {
    quantity.dispose();
    super.dispose();
  }

  Future<void> capture(ImageSource source) async {
    if (!active || busy) return;
    final message = context.l10n.expiredPhotoError;
    setState(() {
      busy = true;
      error = null;
    });
    XFile? file;
    try {
      file = await widget.pickPhoto(source);
      if (file == null || !active) return;
      if (await file.length() > OfflineEvidence.maxBytes) {
        throw const FormatException();
      }
      final photo = await file.readAsBytes();
      if (photo.length < 8 ||
          !(photo[0] == 0xff && photo[1] == 0xd8 ||
              photo[0] == 0x89 && photo[1] == 0x50)) {
        throw const FormatException();
      }
      if (active) {
        bytes = photo;
        evidence = null;
      }
    } on Exception {
      error = message;
    } finally {
      if (mounted) setState(() => busy = false);
      if (file != null &&
          source == ImageSource.camera &&
          offlineEvidenceSupported) {
        try {
          await clearCameraTemporaryFile(file.path);
        } on Exception {
          // The platform may already have removed the temporary capture.
        }
      }
    }
  }

  Future<void> submit() async {
    final photo = bytes;
    if (!active ||
        busy ||
        !valid ||
        photo == null ||
        changed ||
        (dismantling && selected.isEmpty)) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (evidence == null) {
        final result = await widget.repo.upload(
          photo,
          photo.first == 0xff ? 'image/jpeg' : 'image/png',
          'LOT',
        );
        if (!mounted || !active) return;
        evidence = result.valueOrNull;
        if (result.isErr) {
          error = result.failureOrNull!.localizedMessage(context);
          return;
        }
      }
      final result = await widget.repo.requestExpiryDisposal(
        widget.row,
        count,
        evidence!,
        recover: dismantling ? selected.toList() : const [],
      );
      if (!mounted || !active) return;
      if (result.isOk) {
        Navigator.pop(context, true);
        return;
      }
      final failure = result.failureOrNull!;
      changed = failure is ServerFailure && failure.statusCode == 409;
      retryOnly =
          !changed &&
          (failure is! ServerFailure ||
              (failure.statusCode ?? 500) >= 500 ||
              failure.statusCode == 429);
      error = changed
          ? context.l10n.expiredChanged
          : failure.localizedMessage(context);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    final editable = !busy && !changed && !retryOnly;
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(
          widget.row.components.isEmpty ? s.expiredRequest : s.packReview,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Batch(widget.row),
            const SizedBox(height: 18),
            TextField(
              controller: quantity,
              textAlign: TextAlign.center,
              enabled: editable,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: s.staffQuantity,
                helperText: s.expiredCount,
                errorText: valid ? null : s.expiredInvalid,
                errorMaxLines: 3,
                prefixIcon: IconButton(
                  tooltip: '${s.staffQuantity} -1',
                  onPressed: editable && valid && count > 1
                      ? () => setState(
                          () => quantity.text = (count - 1).toString(),
                        )
                      : null,
                  icon: const Icon(Icons.remove),
                ),
                suffixIcon: IconButton(
                  tooltip: '${s.staffQuantity} +1',
                  onPressed: editable && count < widget.row.quantity
                      ? () => setState(
                          () => quantity.text = (count + 1).toString(),
                        )
                      : null,
                  icon: const Icon(Icons.add),
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (widget.row.components.isNotEmpty) ...[
              if (widget.row.components.any((part) => part.eligible))
                DropdownButtonFormField<bool>(
                  initialValue: dismantling,
                  isExpanded: true,
                  items: [
                    DropdownMenuItem(value: true, child: Text(s.packDismantle)),
                    DropdownMenuItem(value: false, child: Text(s.packWhole)),
                  ],
                  onChanged: editable
                      ? (value) => setState(() => dismantling = value ?? false)
                      : null,
                ),
              const SizedBox(height: 10),
              Text(dismantling ? s.packHint : s.packWholeHint),
              for (final part in widget.row.components)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: dismantling && selected.contains(part.lot),
                  onChanged: editable && dismantling && part.eligible
                      ? (value) => setState(() {
                          if (value == true) {
                            selected.add(part.lot);
                          } else {
                            selected.remove(part.lot);
                          }
                        })
                      : null,
                  title: Text(
                    '${part.name} × ${valid ? part.units * count : 0}',
                  ),
                  subtitle: Text(
                    [
                      '${s.expiredBatch} ${part.batch}',
                      if (part.expiry != null) part.expiry!,
                      if (dismantling && selected.contains(part.lot))
                        '${s.packRecover} · ${s.expiredBin} ${part.bin}'
                      else
                        s.packDiscard,
                    ].join(' · '),
                  ),
                ),
              if (dismantling && selected.isEmpty) Text(s.packChoose),
              const SizedBox(height: 12),
            ],
            Text(s.expiredPhoto),
            const SizedBox(height: 8),
            if (bytes != null)
              Image.memory(
                bytes!,
                height: 120,
                cacheWidth: 480,
                errorBuilder: (_, _, _) => Text(s.expiredPhotoError),
              ),
            if (offlineEvidenceSupported)
              OutlinedButton.icon(
                onPressed: editable ? () => capture(ImageSource.camera) : null,
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(s.receiverNewPhoto),
              ),
            TextButton.icon(
              onPressed: editable ? () => capture(ImageSource.gallery) : null,
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(s.receiverGalleryPhoto),
            ),
            if (busy) const LinearProgressIndicator(),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context, false),
            child: Text(changed ? s.expiredRefresh : s.cancel),
          ),
          if (!changed)
            FilledButton(
              onPressed:
                  busy ||
                      !valid ||
                      (dismantling && selected.isEmpty) ||
                      bytes == null
                  ? null
                  : submit,
              child: Text(retryOnly ? s.retry : s.expiredSubmit),
            ),
        ],
      ),
    );
  }
}
