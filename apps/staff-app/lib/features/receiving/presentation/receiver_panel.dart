import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/theme/app_spacing.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/home/presentation/barcode_camera.dart';
import 'package:white_cloud_staff/features/home/presentation/operation_dialog.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receiving_providers.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

class ReceiverPanel extends ConsumerStatefulWidget {
  const ReceiverPanel(this.scope, {super.key});
  final StaffScope scope;

  @override
  ConsumerState<ReceiverPanel> createState() => _ReceiverPanelState();
}

class _ReceiverPanelState extends ConsumerState<ReceiverPanel> {
  final _barcode = TextEditingController();
  final _draftRef = TextEditingController();
  final _barcodeForm = GlobalKey<FormState>();
  BarcodeScheme _scheme = BarcodeScheme.gtin;
  BarcodeQuery? _searched;
  Lookup? _lookup;
  DraftComparison? _comparison;
  List<SavedDraft> _saved = [];
  List<StockLot>? _lots;
  Failure? _failure;
  String? _receipt;
  String? _uploadedEvidence;
  String? _ocrStatus;
  bool _busy = false;
  bool _loaded = false;

  ReceivingRepository get _repository =>
      ref.read(receivingProvider(widget.scope));

  bool get _authorized {
    if (!mounted) return false;
    final grant = ref.read(selectedGrantProvider);
    final scope = widget.scope;
    return grant?.role == StaffRole.receiver &&
        grant?.storeId == scope.storeId &&
        ref.read(authControllerProvider).asData?.value?.id == scope.staffId;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _run(_restore);
    });
  }

  @override
  void dispose() {
    _barcode.dispose();
    _draftRef.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy || !_authorized) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _apply<T>(Result<T> result, ValueChanged<T> apply) {
    if (!_authorized) return;
    setState(
      () => result.when(ok: apply, err: (failure) => _failure = failure),
    );
  }

  Future<void> _restore() async {
    final loaded = await ref
        .read(offlineDraftStoreProvider(widget.scope))
        .read();
    _apply(loaded, (items) {
      _saved = items;
      _loaded = true;
    });
  }

  BarcodeQuery get _query => (scheme: _scheme, barcode: _barcode.text.trim());

  Future<void> _lookupBarcode() => _run(() async {
    if (_barcodeForm.currentState?.validate() != true) return;
    final query = _query;
    if (query == _searched && _lookup != null) return;
    _apply(await _repository.lookup(query), (lookup) {
      _searched = query;
      _lookup = lookup;
    });
  });

  Future<bool> _record(List<SavedDraft> items) async {
    final outcome = await ref
        .read(offlineDraftStoreProvider(widget.scope))
        .save(items);
    _apply(outcome, (_) => _saved = items);
    return outcome.isOk;
  }

  Future<void> _saveOffline() => _run(() async {
    if (_barcodeForm.currentState?.validate() != true) return;
    if (!_loaded) await _restore();
    final query = _query;
    if (!_loaded ||
        !_authorized ||
        _saved.any(
          (draft) =>
              draft.query == query && draft.state != DraftSyncState.accepted,
        )) {
      return;
    }
    await _record([
      ..._saved,
      (
        key: newDraftKey(),
        query: query,
        lookupId: query == _searched ? _lookup?.id : null,
        state: DraftSyncState.local,
        server: null,
        attempts: 0,
      ),
    ]);
  });

  List<SavedDraft> _replace(
    SavedDraft current,
    DraftSyncState state, {
    IntakeDraft? result,
    bool sending = false,
  }) => [
    for (final item in _saved)
      if (item.key == current.key)
        (
          key: current.key,
          query: current.query,
          lookupId: current.lookupId,
          state: state,
          server: result ?? current.server,
          attempts: current.attempts + (sending ? 1 : 0),
        )
      else
        item,
  ];

  Future<void> _sync() => _run(() async {
    if (!_loaded) await _restore();
    for (final draft in _saved) {
      if (!_authorized) return;
      if (!const {
        DraftSyncState.local,
        DraftSyncState.pending,
        DraftSyncState.failed,
      }.contains(draft.state)) {
        continue;
      }
      if (!await _record(
            _replace(draft, DraftSyncState.pending, sending: true),
          ) ||
          !_authorized) {
        return;
      }
      final current = _saved.firstWhere((item) => item.key == draft.key);
      final result = await _repository.sync(current);
      if (!_authorized) return;
      final failure = result.failureOrNull;
      final state = switch (failure) {
        null => DraftSyncState.accepted,
        ServerFailure(statusCode: 409) => DraftSyncState.conflict,
        ServerFailure(statusCode: 403 || 404 || 422) => DraftSyncState.review,
        _ => DraftSyncState.failed,
      };
      if (!await _record(
        _replace(current, state, result: result.valueOrNull),
      )) {
        return;
      }
      if (failure is NetworkFailure ||
          failure is ServerFailure && failure.statusCode == 401) {
        _apply(result, (_) {});
        return;
      }
    }
  });

  Future<void> _open(String id) async => _apply(
    await _repository.comparison(id),
    (comparison) => _comparison = comparison,
  );

  Future<void> _edit(IntakeDraft draft) async {
    final strings = context.l10n;
    final values = await requestFields(context, strings.staffResumeDraft, [
      field(
        strings.staffSupplier,
        initial: draft.supplierId,
        error: identifier(context, optional: true),
      ),
      field(
        strings.staffPurchase,
        initial: draft.purchaseRef,
        error: (_) => '',
      ),
      field(strings.staffProductName, error: (_) => ''),
      field(strings.staffProductBrand, error: (_) => ''),
    ]);
    if (values == null || !_authorized) return;
    await _run(() async {
      final result = await _repository.edit(
        draft,
        supplier: optionalText(values[0]),
        purchase: optionalText(values[1]),
        fields: {
          if (values[2].isNotEmpty) 'name': values[2],
          if (values[3].isNotEmpty) 'brand': values[3],
        },
      );
      await _afterDraftWrite(result);
    });
  }

  Future<void> _afterDraftWrite(Result<IntakeDraft> result) async {
    _apply(result, (_) {});
    if (result.valueOrNull case final updated? when _authorized) {
      await _open(updated.id);
    }
  }

  Future<void> _confirmField(IntakeDraft draft, DraftObservation entry) async {
    final strings = context.l10n;
    final values = await requestFields(context, strings.staffConfirmField, [
      field(
        strings.staffApprovedEvidenceId,
        initial: entry.evidenceId,
        error: identifier(context),
      ),
      field(strings.staffReason),
    ]);
    if (values == null || !_authorized) return;
    await _run(
      () async => _afterDraftWrite(
        await _repository.confirm(draft, entry, values[0], values[1]),
      ),
    );
  }

  Future<void> _attachEvidence(IntakeDraft draft) async {
    final values =
        await requestFields(context, context.l10n.staffAttachEvidence, [
          field(
            context.l10n.staffApprovedEvidenceId,
            initial: _uploadedEvidence,
            error: identifier(context),
          ),
        ]);
    if (values == null || !_authorized) return;
    await _run(
      () async => _afterDraftWrite(await _repository.attach(draft, values[0])),
    );
  }

  Future<void> _upload(IntakeDraft draft) => _run(() async {
    try {
      final photo = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (photo == null || !_authorized) return;
      final size = await photo.length();
      final file = photo.name.toLowerCase();
      final type = switch (file) {
        _ when file.endsWith('.png') => 'image/png',
        _ when file.endsWith('.jpg') || file.endsWith('.jpeg') => 'image/jpeg',
        _ => null,
      };
      if (!_authorized) return;
      if (type == null || size > 8 * 1024 * 1024 || size == 0) {
        setState(
          () => _failure = const ServerFailure(code: 'LABEL_FILE_INVALID'),
        );
        return;
      }
      final bytes = await photo.readAsBytes();
      if (!_authorized) return;
      final uploaded = await _repository.upload(bytes, type, 'LABEL');
      _apply(uploaded, (id) => _uploadedEvidence = id);
      if (uploaded.valueOrNull case final id? when _authorized) {
        await _afterDraftWrite(await _repository.attach(draft, id));
      }
    } on PlatformException {
      if (_authorized) setState(() => _failure = const CacheFailure());
    }
  });

  Future<void> _extract(IntakeDraft draft, String evidence) => _run(() async {
    final result = await _repository.extract(draft, evidence);
    _apply(result, (state) => _ocrStatus = state);
    if (_authorized && result.isOk) await _open(draft.id);
  });

  Future<void> _receive() async {
    final strings = context.l10n;
    final values = await requestFields(context, strings.staffReceipt, [
      field(strings.staffSupplier, error: identifier(context)),
      field(strings.staffVersion, error: identifier(context)),
      field(strings.staffBatch),
      field(strings.staffBin, error: identifier(context)),
      field(strings.staffQuantity, error: units(context), numeric: true),
      field(
        strings.staffPrintedMrp,
        error: units(context, minimum: 0),
        numeric: true,
      ),
      field(strings.staffPurchase, error: (_) => ''),
      field(strings.staffManufactured, error: (_) => ''),
      field(strings.staffExpiry, error: (_) => ''),
    ]);
    if (values == null || !mounted || !_authorized) return;
    if (!await showConfirmDialog(
          context,
          title: strings.staffReceipt,
          message: strings.staffReceiptBlocked,
          confirmLabel: strings.staffConfirm,
          cancelLabel: strings.cancel,
        ) ||
        !_authorized) {
      return;
    }
    await _run(
      () async => _apply(
        await _repository.receive(
          supplier: values[0],
          version: values[1],
          batch: values[2],
          bin: values[3],
          quantity: int.parse(values[4]),
          mrp: int.parse(values[5]),
          purchase: optionalText(values[6]),
          manufactured: optionalText(values[7]),
          expires: optionalText(values[8]),
        ),
        (receipt) => _receipt = receipt,
      ),
    );
  }

  String _draftState(DraftSyncState state) => switch (state) {
    DraftSyncState.local => context.l10n.staffLocalDraft,
    DraftSyncState.pending =>
      _busy ? context.l10n.staffSyncing : context.l10n.staffPendingUpload,
    DraftSyncState.accepted => context.l10n.staffAccepted,
    DraftSyncState.conflict => context.l10n.staffConflict,
    DraftSyncState.failed => context.l10n.staffSyncFailed,
    DraftSyncState.review => context.l10n.staffReviewRequired,
  };

  @override
  Widget build(BuildContext context) {
    ref.watch(receivingProvider(widget.scope));
    ref.watch(offlineDraftStoreProvider(widget.scope));
    final strings = context.l10n;
    final draft = _comparison?.draft;
    final canEdit =
        draft != null && const {'CAPTURE', 'CORRECTION'}.contains(draft.state);
    final checkId = identifier(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_busy)
          LinearProgressIndicator(semanticsLabel: strings.staffSyncing),
        if (_failure case final error?)
          Semantics(
            liveRegion: true,
            child: Text(switch (error) {
              ServerFailure(code: 'LABEL_FILE_INVALID') =>
                strings.staffEvidenceTooLarge,
              _ => error.localizedMessage(context),
            }),
          ),
        AppCard(
          child: Form(
            key: _barcodeForm,
            child: Column(
              children: [
                DropdownButtonFormField<BarcodeScheme>(
                  initialValue: _scheme,
                  decoration: InputDecoration(
                    labelText: strings.staffBarcodeScheme,
                  ),
                  items: [
                    for (final value in BarcodeScheme.values)
                      DropdownMenuItem(value: value, child: Text(value.code)),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _scheme = value!),
                ),
                const Gap(AppSpacing.sm),
                AppTextField(
                  label: strings.staffEnterBarcode,
                  controller: _barcode,
                  enabled: !_busy,
                  validator: (_) => _scheme.accepts(_query.barcode)
                      ? null
                      : strings.staffInvalidBarcode,
                ),
                Wrap(
                  spacing: AppSpacing.sm,
                  children: [
                    if (barcodeCameraSupported)
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () async {
                                final barcode = await scanBarcode(context);
                                if (barcode != null && _authorized) {
                                  _barcode.text = barcode;
                                  await _lookupBarcode();
                                }
                              },
                        child: Text(strings.staffUseCamera),
                      ),
                    TextButton(
                      onPressed: _busy ? null : _lookupBarcode,
                      child: Text(strings.staffLookup),
                    ),
                    TextButton(
                      onPressed: _busy ? null : _saveOffline,
                      child: Text(strings.staffSaveDraft),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (_lookup case final lookup?) ...[
          BrandStatus(
            '${strings.staffTrustTier} ${lookup.tier}',
            tone: BrandStatusTone.info,
          ),
          for (final reason in lookup.reasons) Text(reason),
          if (lookup.candidates.every(
            (candidate) => candidate.status != 'MATCH',
          ))
            Text(strings.staffNoMatch),
          for (final candidate in lookup.candidates)
            ListTile(
              title: Text('${candidate.source} · ${candidate.status}'),
              subtitle: Text(
                [
                  candidate.provider,
                  ?candidate.skuId,
                  ?candidate.versionId,
                ].join('\n'),
              ),
              onTap: _busy || candidate.draftId == null
                  ? null
                  : () => _run(() => _open(candidate.draftId!)),
            ),
        ],
        SectionHeader(title: strings.staffSavedDrafts),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            TextButton(
              onPressed: _busy ? null : () => _run(_restore),
              child: Text(strings.staffReload),
            ),
            TextButton(
              onPressed: _busy ? null : _sync,
              child: Text(strings.staffSync),
            ),
          ],
        ),
        for (final item in _saved)
          ListTile(
            title: Text(item.query.barcode),
            subtitle: Text(_draftState(item.state)),
            onTap: _busy || item.server == null
                ? null
                : () => _run(() => _open(item.server!.id)),
          ),
        AppTextField(
          label: strings.staffDraftReference,
          controller: _draftRef,
          enabled: !_busy,
        ),
        TextButton(
          onPressed: _busy
              ? null
              : () {
                  final id = _draftRef.text.trim();
                  if (checkId(id).isNotEmpty) return;
                  _run(() => _open(id));
                },
          child: Text(strings.staffResumeDraft),
        ),
        if (draft != null) ...[
          SelectableText(draft.id),
          BrandStatus(
            '${draft.state} · ${strings.staffTrustTier} ${draft.tier}',
          ),
          for (final conflict in _comparison!.conflicts) Text(conflict),
          if (_uploadedEvidence case final uploaded?) SelectableText(uploaded),
          if (_ocrStatus case final status?) Text(status),
          for (final evidence in _comparison!.evidence)
            ListTile(
              title: Text(evidence),
              trailing: TextButton(
                onPressed: _busy || !canEdit
                    ? null
                    : () => _extract(draft, evidence),
                child: Text(strings.staffExtract),
              ),
            ),
          for (final observation in _comparison!.observations)
            ListTile(
              title: Text('${observation.field}: ${observation.value ?? '—'}'),
              subtitle: Text(observation.source),
              trailing: observation.confirmed ? const Icon(Icons.check) : null,
              onTap: canEdit && !_busy && !observation.confirmed
                  ? () => _confirmField(draft, observation)
                  : null,
            ),
          if (canEdit)
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                TextButton(
                  onPressed: _busy ? null : () => _edit(draft),
                  child: Text(strings.staffEditDraft),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _attachEvidence(draft),
                  child: Text(strings.staffAttachEvidence),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _upload(draft),
                  child: Text(strings.staffUploadLabel),
                ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          final accepted = await showConfirmDialog(
                            context,
                            title: strings.staffSubmitDraft,
                            message: strings.staffReviewRequired,
                            confirmLabel: strings.staffConfirm,
                            cancelLabel: strings.cancel,
                          );
                          if (accepted && _authorized) {
                            await _run(
                              () async => _afterDraftWrite(
                                await _repository.submit(draft),
                              ),
                            );
                          }
                        },
                  child: Text(strings.staffSubmitDraft),
                ),
              ],
            ),
        ],
        const Gap(AppSpacing.md),
        AppButton(
          label: strings.staffReceipt,
          onPressed: _busy ? null : _receive,
        ),
        if (_receipt case final receipt?) SelectableText(receipt),
        TextButton(
          onPressed: _busy
              ? null
              : () => _run(
                  () async => _apply(
                    await _repository.lots(),
                    (items) => _lots = items,
                  ),
                ),
          child: Text(strings.staffLots),
        ),
        if (_lots case final lots?)
          for (final lot in lots)
            ListTile(
              title: Text(lot.batch),
              subtitle: Text(
                [lot.sku, lot.bin, ?lot.expiry, lot.status].join('\n'),
              ),
              trailing: Text('${lot.available} / ${lot.blocked}'),
            ),
      ],
    );
  }
}
