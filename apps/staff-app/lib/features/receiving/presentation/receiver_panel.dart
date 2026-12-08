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
import 'package:white_cloud_staff/features/receiving/data/offline_evidence.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receiving_providers.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receiving_selector.dart';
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
  List<DraftHistoryItem>? _draftHistory;
  List<ReceiptHistoryItem>? _receiptHistory;
  Failure? _failure;
  String? _receipt;
  String? _returnReceipt;
  String? _uploadedEvidence;
  String? _ocrStatus;
  bool _busy = false;
  bool _loaded = false;
  int _pendingPhotos = 0;

  ReceivingRepository get _repository =>
      ref.read(receivingProvider(widget.scope));
  OfflineEvidence get _photos =>
      ref.read(offlineEvidenceProvider(widget.scope));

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
    if (_authorized && offlineEvidenceSupported) {
      _apply(await _photos.pending(), (count) => _pendingPhotos = count);
    }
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
    if (_authorized && offlineEvidenceSupported) {
      final photos = await _photos.synchronize(_repository, {
        for (final item in _saved) item.key: ?item.server,
      }, () => _authorized);
      _apply(photos, (_) {});
      if (!_authorized) return;
      _apply(await _photos.pending(), (count) => _pendingPhotos = count);
      if (_comparison case final current? when _authorized && photos.isOk) {
        await _open(current.draft.id);
      }
    }
  });

  Future<void> _open(String id) async => _apply(
    await _repository.comparison(id),
    (comparison) => _comparison = comparison,
  );

  Future<void> _edit(IntakeDraft draft) async {
    final strings = context.l10n;
    final quantity = RegExp(r'^\d{1,8}(\.\d{1,4})?$');
    final amountError = units(context, minimum: 0);
    final values = await requestFields(context, strings.staffResumeDraft, [
      field(
        strings.staffPurchase,
        initial: draft.purchaseRef,
        error: (_) => '',
      ),
      field(strings.staffProductName, error: (_) => ''),
      field(strings.staffProductBrand, error: (_) => ''),
      field(strings.staffVariant, error: (_) => ''),
      field(
        strings.staffNetQuantity,
        error: (value) =>
            value.isEmpty || quantity.hasMatch(value) && double.parse(value) > 0
            ? ''
            : strings.staffInvalidInput,
      ),
      field(strings.staffQuantityUnit, error: (_) => ''),
      field(
        strings.staffPrintedMrp,
        error: (value) => value.isEmpty ? '' : amountError(value),
        numeric: true,
      ),
      field(strings.staffBatch, error: (_) => ''),
      field(strings.staffManufactured, error: (_) => ''),
      field(strings.staffExpiry, error: (_) => ''),
    ]);
    if (values == null || !_authorized) return;
    if (values[4].isEmpty != values[5].isEmpty) {
      setState(() => _failure = const ServerFailure(statusCode: 422));
      return;
    }
    await _run(() async {
      final result = await _repository.edit(
        draft,
        purchase: optionalText(values[0]),
        fields: {
          if (values[1].isNotEmpty) 'name': values[1],
          if (values[2].isNotEmpty) 'brand': values[2],
          if (values[3].isNotEmpty) 'variant': values[3],
          if (values[4].isNotEmpty) 'net_quantity': values[4],
          if (values[5].isNotEmpty) 'quantity_unit': values[5],
          if (values[6].isNotEmpty) 'mrp_paise': int.parse(values[6]),
          if (values[7].isNotEmpty) 'batch_no': values[7],
          if (values[8].isNotEmpty) 'manufactured_printed': values[8],
          if (values[9].isNotEmpty) 'expiry_printed': values[9],
        },
      );
      await _afterDraftWrite(result);
    });
  }

  Future<String?> _chooseLabelValue(
    String title,
    List<(String, String)> values,
  ) => showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(title),
      children: [
        for (final (key, label) in values)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, key),
            child: Text(label),
          ),
      ],
    ),
  );

  Future<void> _declaration(IntakeDraft draft) async {
    final s = context.l10n;
    final fields = {
      'is_packaged_food': s.staffPackagedFood,
      'manufacturer': s.staffManufacturer,
      'importer': s.staffImporter,
      'country_of_origin': s.staffOrigin,
      'storage_instructions': s.staffStorageInstructions,
      'consumer_care': s.staffConsumerCare,
      'ingredients': s.staffIngredients,
      'nutrition': s.staffNutrition,
      'nutrition_basis': s.staffNutritionBasis,
      'serving_size': s.staffServingSize,
      'allergens': s.staffAllergens,
      'may_contain': s.staffMayContain,
      'veg_non_veg': s.staffVegDeclaration,
      'fssai': 'FSSAI',
    };
    final key = await _chooseLabelValue(
      s.staffLabelDeclarations,
      fields.entries.map((item) => (item.key, item.value)).toList(),
    );
    if (key == null || !mounted || !_authorized) return;
    final label = fields[key]!;
    if (key == 'is_packaged_food') {
      final food = await _chooseLabelValue(label, [
        ('true', s.staffYes),
        ('false', s.staffNo),
      ]);
      if (food == null || !_authorized) return;
      await _run(
        () async => _afterDraftWrite(
          await _repository.edit(draft, fields: {key: food == 'true'}),
        ),
      );
      return;
    }
    final declaration = await _chooseLabelValue(label, [
      ('CAPTURED', s.staffDeclared),
      ('NOT_DECLARED', s.staffNotDeclared),
      ('NOT_APPLICABLE', s.staffNotApplicable),
      ('UNCAPTURED', s.staffUncaptured),
    ]);
    if (declaration == null || !mounted || !_authorized) return;
    Object? value;
    if (declaration == 'CAPTURED') {
      final list = const {
        'ingredients',
        'allergens',
        'may_contain',
      }.contains(key);
      final values = await requestFields(context, label, [
        field(
          key == 'nutrition'
              ? s.staffNutritionEntries
              : list
              ? s.staffListEntries
              : label,
        ),
      ]);
      if (values == null || !_authorized) return;
      final text = values.single;
      if (key == 'nutrition') {
        final entries = text
            .split(';')
            .map(
              (entry) => entry.split('|').map((value) => value.trim()).toList(),
            )
            .toList();
        if (entries.length > 100 ||
            entries.any(
              (entry) =>
                  entry.length < 3 ||
                  entry.length > 4 ||
                  entry.any((value) => value.isEmpty),
            )) {
          setState(() => _failure = const ServerFailure(statusCode: 422));
          return;
        }
        value = [
          for (final entry in entries)
            {
              'name': entry[0],
              'value': entry[1],
              'unit': entry[2],
              if (entry.length == 4) 'percent_rda': entry[3],
            },
        ];
      } else if (list) {
        value = text
            .split(';')
            .map((item) => item.trim())
            .where((item) => item.isNotEmpty)
            .toList();
      } else {
        value = text;
      }
    }
    await _run(
      () async => _afterDraftWrite(
        await _repository.edit(
          draft,
          fields: {
            key: {'state': declaration, 'value': ?value},
          },
        ),
      ),
    );
  }

  Future<void> _afterDraftWrite(Result<IntakeDraft> result) async {
    _apply(result, (_) {});
    if (result.valueOrNull case final updated? when _authorized) {
      await _open(updated.id);
    }
  }

  Future<void> _confirmField(IntakeDraft draft, DraftObservation entry) async {
    final strings = context.l10n;
    final evidence = _comparison?.evidence ?? const <String>[];
    if (evidence.isEmpty) {
      setState(
        () => _failure = const ServerFailure(code: 'LABEL_EVIDENCE_REQUIRED'),
      );
      return;
    }
    final selected = evidence.contains(entry.evidenceId)
        ? entry.evidenceId
        : evidence.length == 1
        ? evidence.single
        : await _chooseLabelValue(
            strings.staffApprovedEvidenceId,
            evidence.map((id) => (id, id)).toList(growable: false),
          );
    if (selected == null || !_authorized || !mounted) return;
    final values = await requestFields(context, strings.staffConfirmField, [
      field(strings.staffReason),
    ]);
    if (values == null || !_authorized) return;
    await _run(
      () async => _afterDraftWrite(
        await _repository.confirm(draft, entry, selected, values.single),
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
      final s = context.l10n;
      final category = await _chooseLabelValue(s.staffUploadLabel, [
        ('LABEL', s.staffUploadLabel),
        ('PRODUCT_IMAGE', s.staffProductImage),
        ('LOT', s.staffLot),
        ('EXPIRY', s.staffExpiry),
        ('PRINTED_MRP', s.staffPrintedMrp),
      ]);
      if (category == null || !_authorized) return;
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
      final uploaded = await _repository.upload(bytes, type, category);
      _apply(uploaded, (id) => _uploadedEvidence = id);
      if (uploaded.valueOrNull case final id? when _authorized) {
        await _afterDraftWrite(await _repository.attach(draft, id));
      }
    } on PlatformException {
      if (_authorized) setState(() => _failure = const CacheFailure());
    }
  });

  Future<void> _capture(String id, {required bool local, int? revision}) =>
      _run(() async {
        XFile? photo;
        try {
          photo = await ImagePicker().pickImage(
            source: ImageSource.camera,
            maxWidth: 2400,
          );
          if (photo == null || !_authorized) return;
          final size = await photo.length();
          final name = photo.name.toLowerCase();
          final mime = switch (name) {
            _ when name.endsWith('.png') => 'image/png',
            _ when name.endsWith('.jpg') || name.endsWith('.jpeg') =>
              'image/jpeg',
            _ => null,
          };
          if (!_authorized) return;
          if (mime == null || size <= 0 || size > OfflineEvidence.maxBytes) {
            setState(
              () => _failure = const ServerFailure(code: 'LABEL_FILE_INVALID'),
            );
            return;
          }
          final bytes = await photo.readAsBytes();
          if (!_authorized) return;
          _apply(
            await _photos.capture(
              bytes,
              mime,
              id,
              local: local,
              revision: revision,
            ),
            (_) {},
          );
          if (_authorized) {
            _apply(await _photos.pending(), (count) => _pendingPhotos = count);
          }
        } on Exception {
          if (_authorized) setState(() => _failure = const CacheFailure());
        } finally {
          if (photo != null) {
            try {
              await clearCameraTemporaryFile(photo.path);
            } on Exception {
              if (_authorized) setState(() => _failure = const CacheFailure());
            }
          }
        }
      });

  Future<void> _extract(IntakeDraft draft, String evidence) => _run(() async {
    final result = await _repository.extract(draft, evidence);
    _apply(result, (state) => _ocrStatus = state);
    if (_authorized && result.isOk) await _open(draft.id);
  });

  Future<ReceivingChoice?> _choose(ReceivingOption kind, String title) =>
      showDialog<ReceivingChoice>(
        context: context,
        builder: (_) => ReceivingSelector(
          title: title,
          search: (query) => _repository.choices(kind, query),
        ),
      );

  Future<void> _classify(IntakeDraft draft) async {
    final s = context.l10n;
    final field = await _chooseLabelValue(s.staffDraftClassification, [
      ('supplier', s.staffSupplier),
      ('category_id', s.staffProductCategory),
      ('tax_classification_id', s.staffTaxClassification),
    ]);
    if (field == null || !_authorized) return;
    final (kind, title) = switch (field) {
      'supplier' => (ReceivingOption.suppliers, s.staffSupplier),
      'category_id' => (ReceivingOption.categories, s.staffProductCategory),
      _ => (ReceivingOption.tax, s.staffTaxClassification),
    };
    final choice = await _choose(kind, title);
    if (choice == null || !_authorized) return;
    await _run(
      () async => _afterDraftWrite(
        await _repository.edit(
          draft,
          supplier: field == 'supplier' ? choice.id : null,
          fields: {if (field != 'supplier') field: choice.id},
        ),
      ),
    );
  }

  Future<void> _receive() async {
    final strings = context.l10n;
    final supplier = await _choose(
      ReceivingOption.suppliers,
      strings.staffSupplier,
    );
    if (supplier == null || !_authorized) return;
    final version = await _choose(
      ReceivingOption.versions,
      strings.staffVersion,
    );
    if (version == null || !_authorized) return;
    final bin = await _choose(ReceivingOption.bins, strings.staffBin);
    if (bin == null || !_authorized || !mounted) return;
    String date(String value) {
      if (value.isEmpty) return '';
      final parsed = DateTime.tryParse(value);
      return value.length == 10 &&
              parsed?.toIso8601String().split('T').first == value
          ? ''
          : strings.staffInvalidInput;
    }

    final values = await requestFields(context, strings.staffReceipt, [
      field(strings.staffBatch),
      field(
        strings.staffQuantity,
        error: units(context, maximum: 1000000),
        numeric: true,
      ),
      field(
        strings.staffPrintedMrp,
        error: units(context, minimum: 0, maximum: 1000000000000),
        numeric: true,
      ),
      field(strings.staffPurchase, error: (_) => ''),
      field(strings.staffManufactured, error: date),
      field(strings.staffExpiry, error: date),
    ]);
    if (values == null || !mounted || !_authorized) return;
    if (!await showConfirmDialog(
          context,
          title: strings.staffReceipt,
          message: [
            supplier.label,
            '${version.label} · ${version.detail}',
            '${bin.label} · ${values[0]} · ${strings.staffQuantity} ${values[1]}',
            '${strings.staffPrintedMrp} · ${values[2]}',
            if (values[5].isNotEmpty) '${strings.staffExpires} · ${values[5]}',
            strings.staffReceiptBlocked,
          ].join('\n'),
          confirmLabel: strings.staffConfirm,
          cancelLabel: strings.cancel,
        ) ||
        !_authorized) {
      return;
    }
    await _run(
      () async => _apply(
        await _repository.receive(
          supplier: supplier.id,
          version: version.id,
          batch: values[0],
          bin: bin.id,
          quantity: int.parse(values[1]),
          mrp: int.parse(values[2]),
          purchase: optionalText(values[3]),
          manufactured: optionalText(values[4]),
          expires: optionalText(values[5]),
        ),
        (receipt) => _receipt = receipt,
      ),
    );
  }

  Future<void> _receiveReturn() async {
    final strings = context.l10n;
    final labelPattern = RegExp(r'^[A-Z0-9-]{6,48}$');
    final label = await requestFields(context, strings.staffReturnHandoff, [
      field(
        strings.staffBagCode,
        error: (value) =>
            labelPattern.hasMatch(value) ? '' : strings.staffInvalidInput,
      ),
    ]);
    if (label == null || !_authorized) return;
    ReturnBag? bag;
    await _run(
      () async => _apply(
        await _repository.returnBag(label.single),
        (value) => bag = value,
      ),
    );
    if (bag case final work? when mounted && _authorized) {
      final bin = await _choose(ReceivingOption.bins, strings.staffBin);
      if (bin == null || !mounted || !_authorized) return;
      final counts = await requestFields(context, strings.staffReturnHandoff, [
        for (final line in work.lines)
          field(
            '${strings.staffLot} ${line.lot} · ${strings.staffQuantity} ≤ ${line.expected}',
            numeric: true,
            error: units(context, minimum: 0, maximum: line.expected),
          ),
      ]);
      if (counts == null || !mounted || !_authorized) return;
      final confirm = await showConfirmDialog(
        context,
        title: strings.staffReturnHandoff,
        message: '${work.label} · ${bin.label}\n${strings.staffReceiptBlocked}',
        confirmLabel: strings.staffConfirm,
        cancelLabel: strings.cancel,
      );
      if (!confirm || !_authorized) return;
      await _run(
        () async => _apply(
          await _repository.receiveReturn(
            work,
            bin.id,
            counts.map(int.parse).toList(growable: false),
          ),
          (receipt) => _returnReceipt = receipt,
        ),
      );
    }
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
    if (offlineEvidenceSupported) {
      ref.watch(offlineEvidenceProvider(widget.scope));
    }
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
        if (barcodeCameraSupported) ...[
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(64),
            ),
            onPressed: _busy
                ? null
                : () async {
                    final barcode = await scanBarcode(context);
                    if (barcode != null && _authorized) {
                      _barcode.text = barcode;
                      await _lookupBarcode();
                    }
                  },
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: Text(strings.staffUseCamera),
          ),
          const Gap(AppSpacing.md),
        ],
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
        if (offlineEvidenceSupported && _pendingPhotos > 0)
          Text(strings.staffPendingPhotos(_pendingPhotos)),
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
            trailing:
                offlineEvidenceSupported &&
                    item.server == null &&
                    item.state != DraftSyncState.conflict &&
                    item.state != DraftSyncState.review
                ? IconButton(
                    tooltip: strings.staffCaptureOfflineLabel,
                    onPressed: _busy
                        ? null
                        : () => _capture(item.key, local: true),
                    icon: const Icon(Icons.add_a_photo_outlined),
                  )
                : null,
            onTap: _busy || item.server == null
                ? null
                : () => _run(() => _open(item.server!.id)),
          ),
        TextButton(
          onPressed: _busy
              ? null
              : () => _run(() async {
                  _apply(
                    await _repository.draftHistory(),
                    (items) => _draftHistory = items,
                  );
                }),
          child: Text(strings.staffDraftHistory),
        ),
        if (_draftHistory case final history?)
          for (final entry in history)
            ListTile(
              title: Text(entry.draft.barcode),
              subtitle: Text([entry.draft.state, ?entry.outcome].join(' · ')),
              onTap: _busy ? null : () => _run(() => _open(entry.draft.id)),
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
                  onPressed: _busy ? null : () => _declaration(draft),
                  child: Text(strings.staffLabelDeclarations),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _classify(draft),
                  child: Text(strings.staffDraftClassification),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _attachEvidence(draft),
                  child: Text(strings.staffAttachEvidence),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _upload(draft),
                  child: Text(strings.staffUploadLabel),
                ),
                if (offlineEvidenceSupported)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _capture(
                            draft.id,
                            local: false,
                            revision: draft.revision,
                          ),
                    child: Text(strings.staffCaptureOfflineLabel),
                  ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          final reason = await requestFields(
                            context,
                            strings.staffRequestDraftReview,
                            [field(strings.staffReason)],
                          );
                          if (reason == null || !_authorized) return;
                          await _run(
                            () async => _afterDraftWrite(
                              await _repository.requestReview(
                                draft,
                                reason.single,
                              ),
                            ),
                          );
                        },
                  child: Text(strings.staffRequestDraftReview),
                ),
              ],
            ),
          if (draft.state == 'REVIEW')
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
                      if (!accepted || !_authorized) return;
                      await _run(
                        () async =>
                            _afterDraftWrite(await _repository.submit(draft)),
                      );
                    },
              child: Text(strings.staffSubmitDraft),
            ),
        ],
        const Gap(AppSpacing.md),
        AppButton(
          label: strings.staffReceipt,
          onPressed: _busy ? null : _receive,
        ),
        if (_receipt case final receipt?) SelectableText(receipt),
        TextButton(
          onPressed: _busy ? null : _receiveReturn,
          child: Text(strings.staffReturnHandoff),
        ),
        if (_returnReceipt case final receipt?) SelectableText(receipt),
        TextButton(
          onPressed: _busy
              ? null
              : () => _run(() async {
                  _apply(
                    await _repository.receiptHistory(),
                    (items) => _receiptHistory = items,
                  );
                }),
          child: Text(strings.staffReceiptHistory),
        ),
        if (_receiptHistory case final history?)
          for (final entry in history)
            ListTile(
              title: Text(entry.reference ?? entry.id),
              subtitle: Text(
                MaterialLocalizations.of(
                  context,
                ).formatMediumDate(entry.date.toLocal()),
              ),
              trailing: Text(
                strings.staffReceiptCustody(entry.lots, entry.blocked),
              ),
            ),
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
