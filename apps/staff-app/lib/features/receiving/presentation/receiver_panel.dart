import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/providers/core_providers.dart';
import 'package:white_cloud_staff/core/theme/app_theme.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/home/presentation/barcode_camera.dart';
import 'package:white_cloud_staff/features/home/presentation/operation_dialog.dart';
import 'package:white_cloud_staff/features/operations/presentation/customer_returns_page.dart';
import 'package:white_cloud_staff/features/receiving/data/offline_evidence.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/features/receiving/presentation/count_panel.dart';
import 'package:white_cloud_staff/features/receiving/presentation/declaration_editor.dart';
import 'package:white_cloud_staff/features/receiving/presentation/expired_stock.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receipt_form.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receiving_providers.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receiving_selector.dart';
import 'package:white_cloud_staff/features/receiving/presentation/smart_consumer_link.dart';
import 'package:white_cloud_staff/features/receiving/presentation/verification_photo.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

enum _ScanStage { scanner, result, draft }

enum _ActivitySection { products, receipts, count, damage, queue, inventory }

class ReceiverPanel extends ConsumerStatefulWidget {
  const ReceiverPanel(
    this.scope, {
    this.activeTab = 0,
    this.onTabSelected,
    this.onPendingChanged,
    this.syncRequest = 0,
    super.key,
  });

  final StaffScope scope;
  final int activeTab;
  final ValueChanged<int>? onTabSelected;
  final ValueChanged<int>? onPendingChanged;
  final int syncRequest;

  @override
  ConsumerState<ReceiverPanel> createState() => _ReceiverPanelState();
}

class _ReceiverPanelState extends ConsumerState<ReceiverPanel>
    with WidgetsBindingObserver {
  final _barcode = TextEditingController();
  final _barcodeFocus = FocusNode();
  final _barcodeForm = GlobalKey<FormState>();

  BarcodeScheme _scheme = BarcodeScheme.gtin;
  bool _schemeExplicit = false;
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
  final Set<String> _checkedObservations = {};
  final Map<String, String> _chosenEvidence = {};
  final Map<String, Uint8List> _photoPreviews = {};
  String? _extractingPhoto;
  bool _reviewAttested = false;
  String? _focusedReviewField;
  final Map<String, String> _reviewCandidates = {};
  bool _busy = false;
  bool _loaded = false;
  int _pendingPhotos = 0;
  int _pendingCounts = 0;

  _ScanStage _stage = _ScanStage.scanner;
  _ActivitySection _activitySection = _ActivitySection.products;
  ReceivingChoice? _sessionSupplier;
  String? _sessionPurchase;
  final Set<String> _sessionReceipts = {};
  bool _countLoaded = false;
  bool _starting = false;
  bool _sessionRestored = false;
  int _registrationStep = 0;
  String _inventorySearch = '';
  int _inventoryFilter = 0;
  Timer? _syncTimer;
  String get _sessionKey =>
      'white-cloud.staff.receiving.${sha256.convert(utf8.encode(jsonEncode([ref.read(staffApiProvider).dio.options.baseUrl, widget.scope.staffId, widget.scope.storeId])))}';

  Future<void> _restoreSession() async {
    if (_sessionRestored || !_authorized) return;
    try {
      final raw = await ref.read(secureStoreProvider).read(_sessionKey);
      if (!_authorized) return;
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        final supplier = (
          id: data['supplier'] as String,
          label: data['label'] as String,
          detail: '',
        );
        final receipts = (data['receipts'] as List).cast<String>();
        final purchase = data['purchase'] as String?;
        setState(() {
          _sessionSupplier = supplier;
          _sessionPurchase = purchase;
          _sessionReceipts.addAll(receipts);
        });
      }
    } on Exception {
      if (_authorized) setState(() => _failure = const CacheFailure());
    } finally {
      if (_authorized) setState(() => _sessionRestored = true);
    }
  }

  Future<void> _saveSession() async {
    if (!_authorized) return;
    try {
      final store = ref.read(secureStoreProvider);
      final key = _sessionKey;
      final supplier = _sessionSupplier;
      if (supplier == null) {
        await store.delete(key);
      } else {
        await store.write(
          key,
          jsonEncode({
            'supplier': supplier.id,
            'label': supplier.label,
            'purchase': _sessionPurchase,
            'receipts': _sessionReceipts.toList(),
          }),
        );
      }
    } on Exception {
      if (_authorized) setState(() => _failure = const CacheFailure());
    }
  }

  void _maybeAutoSync() {
    if (!_authorized ||
        !_loaded ||
        _busy ||
        _starting ||
        widget.activeTab != 0 ||
        ModalRoute.of(context)?.isCurrent != true ||
        (_pendingDraftCount + _pendingPhotos == 0)) {
      return;
    }
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _maybeAutoSync();
  }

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

  int get _pendingDraftCount => _saved
      .where(
        (d) => const {
          DraftSyncState.local,
          DraftSyncState.pending,
          DraftSyncState.failed,
        }.contains(d.state),
      )
      .length;

  int get _totalPendingSync =>
      _pendingDraftCount + _pendingCounts + _pendingPhotos;

  void _emitPending() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_authorized) widget.onPendingChanged?.call(_totalPendingSync);
    });
  }

  @override
  void didUpdateWidget(covariant ReceiverPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.syncRequest != widget.syncRequest) {
      _activitySection = _ActivitySection.queue;
    }
    if ((oldWidget.activeTab != widget.activeTab ||
            oldWidget.syncRequest != widget.syncRequest) &&
        widget.activeTab == 2) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_authorized && widget.activeTab == 2) _loadActivity();
      });
    }
  }

  Future<void> _loadActivity() => _run(() async {
    switch (_activitySection) {
      case _ActivitySection.products:
        _apply(
          await _repository.draftHistory(),
          (items) => _draftHistory = items,
        );
      case _ActivitySection.receipts:
        _apply(
          await _repository.receiptHistory(),
          (items) => _receiptHistory = items,
        );
      case _ActivitySection.inventory:
        _apply(
          await _repository.lots(search: _inventorySearch),
          (items) => _lots = items,
        );
      case _ActivitySection.queue:
        await _restore();
      case _ActivitySection.count:
      case _ActivitySection.damage:
        break;
    }
  });

  void _selectActivity(_ActivitySection section) {
    if (_busy || !_authorized) return;
    setState(() => _activitySection = section);
    if (widget.activeTab == 2) {
      _loadActivity();
    } else {
      widget.onTabSelected?.call(2);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncTimer = Timer.periodic(
      const Duration(seconds: 45),
      (_) => _maybeAutoSync(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _run(() async {
          await _restoreSession();
          if (_authorized) await _restore();
        });
      }
    });
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _clearPhotoPreviews();
    WidgetsBinding.instance.removeObserver(this);
    _barcode.dispose();
    _barcodeFocus.dispose();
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
      _emitPending();
    });
    if (_authorized) {
      final count = await ref.read(countStoreProvider(widget.scope)).read();
      _apply(count, (value) {
        _countLoaded = true;
        _pendingCounts =
            const {
              DraftSyncState.local,
              DraftSyncState.pending,
              DraftSyncState.failed,
            }.contains(value?.state)
            ? 1
            : 0;
        _emitPending();
      });
    }
    if (_authorized && offlineEvidenceSupported) {
      _apply(await _photos.pending(), (count) {
        _pendingPhotos = count;
        _emitPending();
      });
    }
  }

  BarcodeQuery get _query => (scheme: _scheme, barcode: _barcode.text.trim());

  void _detectScheme() {
    if (_schemeExplicit) return;
    final code = _barcode.text.trim();
    // An invalid numeric GTIN is not silently accepted as an internal code.
    setState(
      () => _scheme = RegExp(r'^\d+$').hasMatch(code)
          ? BarcodeScheme.gtin
          : BarcodeScheme.internal,
    );
  }

  Future<void> _lookupBarcode() => _run(() async {
    _detectScheme();
    if (_barcodeForm.currentState?.validate() != true) return;
    final query = _query;
    _apply(await _repository.lookup(query), (lookup) {
      _receipt = null;
      _searched = query;
      _lookup = lookup;
      _stage = _ScanStage.result;
    });
  });

  Future<bool> _record(List<SavedDraft> items) async {
    final outcome = await ref
        .read(offlineDraftStoreProvider(widget.scope))
        .save(items);
    _apply(outcome, (_) {
      _saved = items;
      _emitPending();
    });
    return outcome.isOk;
  }

  Future<void> _saveOffline({
    BarcodeQuery? lookedUpQuery,
    bool andSyncAndOpen = false,
  }) => _run(() async {
    if (lookedUpQuery == null) _detectScheme();
    if (lookedUpQuery == null &&
        _barcodeForm.currentState?.validate() != true) {
      return;
    }
    final query = lookedUpQuery ?? _query;
    if (!_loaded) await _restore();
    final existing = _saved
        .where(
          (draft) =>
              draft.query == query && draft.state != DraftSyncState.accepted,
        )
        .toList(growable: false);
    if (!_loaded || !_authorized) return;
    final key = existing.isEmpty ? newDraftKey() : existing.last.key;
    if (existing.isEmpty) {
      final saved = await _record([
        ..._saved,
        (
          key: key,
          query: query,
          lookupId: query == _searched ? _lookup?.id : null,
          state: DraftSyncState.local,
          server: null,
          attempts: 0,
        ),
      ]);
      if (!saved) return;
    }
    if (andSyncAndOpen && _authorized) {
      await _syncQueueBody();
      final synced = _saved.where((d) => d.key == key && d.server != null);
      if (synced.isNotEmpty && _authorized) {
        await _open(synced.single.server!.id);
        final current = _comparison?.draft;
        final supplier = _sessionSupplier;
        if (_authorized &&
            _failure == null &&
            current != null &&
            supplier != null &&
            current.supplierId == null &&
            current.purchaseRef == null &&
            const {'CAPTURE', 'CORRECTION'}.contains(current.state)) {
          await _afterDraftWrite(
            await _repository.edit(
              current,
              supplier: supplier.id,
              purchase: _sessionPurchase,
              fields: {},
            ),
          );
        }
      }
    }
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

  Future<void> _syncQueueBody() async {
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
      _apply(await _photos.pending(), (count) {
        _pendingPhotos = count;
        _emitPending();
      });
      if (_comparison case final current? when _authorized && photos.isOk) {
        await _open(current.draft.id);
      }
    }
  }

  Future<void> _sync() => _run(_syncQueueBody);

  void _clearPhotoPreviews() {
    for (final bytes in _photoPreviews.values) {
      unawaited(MemoryImage(bytes).evict());
    }
    _photoPreviews.clear();
  }

  void _rememberPreview(String id, Uint8List bytes) {
    if (_photoPreviews.length >= 4 && !_photoPreviews.containsKey(id)) {
      final old = _photoPreviews.remove(_photoPreviews.keys.first);
      if (old != null) unawaited(MemoryImage(old).evict());
    }
    _photoPreviews[id] = bytes;
  }

  Future<void> _previewEvidence(String id) => _run(() async {
    if (_comparison?.evidence.contains(id) != true) return;
    final local = _photoPreviews[id];
    final result = local == null
        ? await _repository.readEvidenceImage(id)
        : Result<List<int>>.ok(local);
    if (!_authorized) return;
    _apply(result, (_) {});
    final bytes = result.valueOrNull;
    if (bytes == null || !mounted) return;
    final image = MemoryImage(
      bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
    );
    final title = _photoLabel(id);
    final close = context.l10n.cancel;
    try {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 450,
            height: 380,
            child: InteractiveViewer(
              child: Image(image: image, fit: BoxFit.contain),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(close),
            ),
          ],
        ),
      );
    } finally {
      await image.evict();
    }
  });

  Future<void> _open(String id) async =>
      _apply(await _repository.comparison(id), (comparison) {
        if (_comparison?.draft.id != comparison.draft.id) {
          _registrationStep = comparison.draft.state == 'CORRECTION' ? 1 : 0;
          _focusedReviewField = null;
          _reviewCandidates.clear();
          _uploadedEvidence = null;
          _checkedObservations.clear();
          _chosenEvidence.clear();
          _clearPhotoPreviews();
          _reviewAttested = false;
        }
        _comparison = comparison;
        _checkedObservations.removeWhere(
          (id) => !comparison.observations.any(
            (o) => o.id == id && !o.confirmed && !o.conflicting,
          ),
        );
        if (comparison.draft.state == 'REVIEW') _registrationStep = 3;
        _stage = _ScanStage.draft;
      });

  Future<void> _edit(IntakeDraft draft, {String? product, String? brand}) async {
    final strings = context.l10n;
    final compatibleSupplier =
        _sessionSupplier != null &&
        (draft.supplierId == null ||
            draft.supplierId == _sessionSupplier!.id) &&
        (draft.purchaseRef == null || draft.purchaseRef == _sessionPurchase);
    final quantity = RegExp(r'^\d{1,8}(\.\d{1,4})?$');
    int? paise(String value) {
      if (!RegExp(r'^\d{1,10}(?:\.\d{1,2})?$').hasMatch(value)) return null;
      final parts = value.split('.');
      final result =
          int.parse(parts.first) * 100 +
          (parts.length == 2 ? int.parse(parts.last.padRight(2, '0')) : 0);
      return result <= 2147483647 ? result : null;
    }

    final values = await requestFields(context, strings.staffResumeDraft, [
      field(
        strings.staffPurchase,
        initial:
            draft.purchaseRef ?? (compatibleSupplier ? _sessionPurchase : null),
        error: (_) => '',
      ),
      field(
        strings.staffProductName,
        initial: _productText('name') ?? product,
        error: (_) => '',
      ),
      field(
        strings.staffProductBrand,
        initial: _productText('brand') ?? brand,
        error: (_) => '',
      ),
      field(
        strings.staffVariant,
        initial: _productText('variant'),
        error: (_) => '',
      ),
      field(
        strings.staffNetQuantity,
        initial: _productText('net_quantity'),
        error: (value) =>
            value.isEmpty || quantity.hasMatch(value) && double.parse(value) > 0
            ? ''
            : strings.staffInvalidInput,
      ),
      field(
        strings.staffQuantityUnit,
        initial: _productText('quantity_unit'),
        error: (_) => '',
      ),
      field(
        strings.receiverMrpRupees,
        initial: _productField('mrp_paise')?.value is int
            ? ((_productField('mrp_paise')!.value as int) / 100)
                  .toStringAsFixed(2)
            : null,
        error: (value) => value.isEmpty || paise(value) != null
            ? ''
            : strings.staffInvalidInput,
      ),
      field(
        strings.staffBatch,
        initial: _productText('batch_no'),
        error: (_) => '',
      ),
      field(
        '${strings.staffManufactured} — ${strings.receiver3PrintedDate}',
        initial: _productText('manufactured_printed'),
        error: (_) => '',
      ),
      field(
        '${strings.staffExpiry} — ${strings.receiver3PrintedDate}',
        initial: _productText('expiry_printed'),
        error: (_) => '',
      ),
    ]);
    if (values == null || !_authorized) return;
    if (values[4].isEmpty != values[5].isEmpty) {
      setState(() => _failure = const ServerFailure(statusCode: 422));
      return;
    }
    bool changed(String key, Object value) =>
        _productField(key)?.value != value;
    await _run(() async {
      final result = await _repository.edit(
        draft,
        supplier: compatibleSupplier && draft.supplierId == null
            ? _sessionSupplier?.id
            : null,
        purchase: optionalText(values[0]),
        fields: {
          if (values[1].isNotEmpty && changed('name', values[1]))
            'name': values[1],
          if (values[2].isNotEmpty && changed('brand', values[2]))
            'brand': values[2],
          if (values[3].isNotEmpty && changed('variant', values[3]))
            'variant': values[3],
          if (values[4].isNotEmpty && changed('net_quantity', values[4]))
            'net_quantity': values[4],
          if (values[5].isNotEmpty && changed('quantity_unit', values[5]))
            'quantity_unit': values[5],
          if (values[6].isNotEmpty && changed('mrp_paise', paise(values[6])!))
            'mrp_paise': paise(values[6])!,
          if (values[7].isNotEmpty && changed('batch_no', values[7]))
            'batch_no': values[7],
          if (values[8].isNotEmpty &&
              changed('manufactured_printed', values[8]))
            'manufactured_printed': values[8],
          if (values[9].isNotEmpty && changed('expiry_printed', values[9]))
            'expiry_printed': values[9],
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

  Future<void> _declaration(IntakeDraft draft, {String? selectedKey}) async {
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
    final key =
        selectedKey ??
        await _chooseLabelValue(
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
    if (!mounted || !_authorized) return;
    final declaration = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => DeclarationEditor(
        title: label,
        field: key,
        current: _productField(key)?.value,
      ),
    );
    if (declaration == null || !_authorized) return;
    await _run(
      () async => _afterDraftWrite(
        await _repository.edit(draft, fields: {key: declaration}),
      ),
    );
  }

  Future<void> _afterDraftWrite(Result<IntakeDraft> result) async {
    _apply(result, (_) {});
    if (result.valueOrNull case final updated? when _authorized) {
      await _open(updated.id);
    }
  }

  Future<void> _confirmField(
    IntakeDraft draft,
    DraftObservation entry,
    String evidence,
  ) async {
    if (!_authorized || _busy || _comparison?.draft.id != draft.id) return;
    final current = _comparison!;
    final fresh = current.observations
        .where((o) => o.id == entry.id)
        .firstOrNull;
    if (fresh == null ||
        !(current.eligibleEvidence[entry.field] ?? const <String>[]).contains(
          evidence,
        ) ||
        current.conflicts.contains(entry.field) != entry.conflicting ||
        (const {'category_id', 'tax_classification_id'}.contains(entry.field) &&
            !current.classificationLabels.containsKey(
              entry.value.toString(),
            ))) {
      setState(
        () =>
            _failure = const ServerFailure(code: 'HUMAN_CONFIRMATION_REQUIRED'),
      );
      return;
    }
    final reason = entry.conflicting
        ? context.l10n.receiverVerifyConflictReason
        : context.l10n.receiver3AuditReason;
    setState(() {
      _checkedObservations.clear();
      _reviewAttested = false;
    });
    await _run(() async {
      final result = await _repository.confirm(
        current.draft,
        fresh,
        evidence,
        reason,
      );
      await _afterDraftWrite(result);
      if (_authorized && result.isOk && _failure == null) {
        setState(() {
          _focusedReviewField = null;
          _reviewCandidates.remove(entry.field);
        });
      }
    });
  }

  Future<void> _attachEvidence(IntakeDraft draft, String evidence) => _run(
    () async => _afterDraftWrite(await _repository.attach(draft, evidence)),
  );

  Future<void> _upload(
    IntakeDraft draft, {
    String? photoCategory,
  }) => _run(() async {
    try {
      final s = context.l10n;
      final category =
          photoCategory ??
          await _chooseLabelValue(s.staffUploadLabel, [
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
        final attached = await _repository.attach(draft, id);
        await _afterDraftWrite(attached);
        if (attached.isOk && _authorized && _comparison?.draft.id == draft.id) {
          setState(() => _rememberPreview(id, bytes));
        }
      }
    } on PlatformException {
      if (_authorized) setState(() => _failure = const CacheFailure());
    }
  });

  Future<void> _capture(
    String id, {
    required bool local,
    int? revision,
    bool synchronize = false,
    String category = 'LABEL',
  }) => _run(() async {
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
        _ when name.endsWith('.jpg') || name.endsWith('.jpeg') => 'image/jpeg',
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
          category: category,
        ),
        (_) {},
      );
      if (_authorized) {
        _apply(await _photos.pending(), (count) {
          _pendingPhotos = count;
          _emitPending();
        });
        if (synchronize && _failure == null && _authorized) {
          final previous = _comparison?.evidence.toSet() ?? <String>{};
          await _syncQueueBody();
          if (_authorized && _comparison?.draft.id == id) {
            final added = _comparison!.evidence
                .where((e) => !previous.contains(e))
                .toList();
            if (added.length == 1) {
              setState(() => _rememberPreview(added.single, bytes));
            }
          }
        }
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

  Future<void> _extractPhotos(String draftId, List<String> evidence) =>
      _run(() async {
        for (final id in evidence) {
          if (!_authorized || _comparison?.draft.id != draftId) return;
          final current = _comparison!;
          if (!const {'CAPTURE', 'CORRECTION'}.contains(current.draft.state)) {
            return;
          }
          if (!current.evidence.contains(id)) continue;
          setState(() => _extractingPhoto = id);
          try {
            final result = await _repository.extract(current.draft, id);
            _apply(result, (_) {});
            if (!_authorized || !result.isOk) return;
            await _open(draftId);
            if (!_authorized || _failure != null) return;
            if (result.valueOrNull == 'DISABLED') return;
          } finally {
            if (mounted) setState(() => _extractingPhoto = null);
          }
        }
      });

  Future<ReceivingChoice?> _choose(ReceivingOption kind, String title) =>
      showDialog<ReceivingChoice>(
        context: context,
        builder: (_) => ReceivingSelector(
          title: title,
          search: (query) => _repository.choices(kind, query),
          supplierRepository: kind == ReceivingOption.suppliers
              ? _repository
              : null,
          categoryRepository: kind == ReceivingOption.categories
              ? _repository
              : null,
          productName: _productField('name')?.value?.toString(),
          binCards: kind == ReceivingOption.bins,
        ),
      );

  Future<void> _classify(IntakeDraft draft, {String? selectedKey}) async {
    final s = context.l10n;
    final selected =
        selectedKey ??
        await _chooseLabelValue(s.staffDraftClassification, [
          ('supplier', s.staffSupplier),
          ('category_id', s.staffProductCategory),
          ('tax_classification_id', s.staffTaxClassification),
        ]);
    if (selected == null || !_authorized) return;
    if (selected == 'supplier' && _sessionSupplier != null) {
      if (draft.supplierId != null &&
              draft.supplierId != _sessionSupplier!.id ||
          draft.purchaseRef != null && draft.purchaseRef != _sessionPurchase) {
        setState(
          () => _failure = const ServerFailure(
            code: 'PURCHASE_REFERENCE_MISMATCH',
          ),
        );
        return;
      }
      if (draft.supplierId == null ||
          (draft.purchaseRef == null && _sessionPurchase != null)) {
        await _run(
          () async => _afterDraftWrite(
            await _repository.edit(
              draft,
              supplier: _sessionSupplier!.id,
              purchase: _sessionPurchase,
              fields: {},
            ),
          ),
        );
      }
      return;
    }
    final (kind, title) = switch (selected) {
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
          supplier: selected == 'supplier' ? choice.id : null,
          fields: {if (selected != 'supplier') selected: choice.id},
        ),
      ),
    );
  }

  Future<void> _startReceiving() async {
    if (!_authorized || _busy || _starting || !_sessionRestored) return;
    if (_sessionSupplier != null) {
      widget.onTabSelected?.call(1);
      return;
    }
    setState(() => _starting = true);
    try {
      final strings = context.l10n;
      final supplier = await _choose(
        ReceivingOption.suppliers,
        strings.staffSupplier,
      );
      if (supplier == null || !mounted || !_authorized) return;
      final values = await requestFields(
        context,
        strings.receiverStartDelivery,
        [field(strings.staffPurchase, error: (_) => '')],
        submitLabel: strings.receiverStartDelivery,
      );
      if (values == null || !_authorized) return;
      setState(() {
        _sessionSupplier = supplier;
        _failure = null;
        _sessionPurchase = optionalText(values.single);
        _sessionReceipts.clear();
        _receipt = null;
        _resetScanner();
      });
      await _saveSession();
      if (_authorized) widget.onTabSelected?.call(1);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _resetScanner() {
    _barcode.clear();
    _scheme = BarcodeScheme.gtin;
    _schemeExplicit = false;
    _searched = null;
    _lookup = null;
    _comparison = null;
    _registrationStep = 0;
    _focusedReviewField = null;
    _reviewCandidates.clear();
    _uploadedEvidence = null;
    _checkedObservations.clear();
    _chosenEvidence.clear();
    _clearPhotoPreviews();
    _reviewAttested = false;
    _stage = _ScanStage.scanner;
  }

  Future<void> _finishReceiving() async {
    if (!_authorized || _busy || _starting || _sessionSupplier == null) return;
    final strings = context.l10n;
    final finished = await showConfirmDialog(
      context,
      title: strings.receiverFinishDelivery,
      message:
          '${strings.receiverReceiptsRecorded}: ${_sessionReceipts.length}\n${strings.receiverSavedWorkRemains}',
      confirmLabel: strings.receiverFinishDelivery,
      cancelLabel: strings.cancel,
    );
    if (!finished || !_authorized) return;
    setState(() {
      _sessionSupplier = null;
      _sessionPurchase = null;
      _sessionReceipts.clear();
      _receipt = null;
      _resetScanner();
    });
    await _run(_saveSession);
    if (_authorized) widget.onTabSelected?.call(0);
  }

  Future<void> _addPhoto(IntakeDraft draft, String category) async {
    final strings = context.l10n;
    final previous = _comparison?.evidence.toSet() ?? <String>{};
    final action = await _chooseLabelValue(strings.receiver3ImageSource, [
      if (offlineEvidenceSupported) ('camera', strings.receiverCameraLabel),
      ('gallery', strings.receiverGalleryOnline),
    ]);
    if (!_authorized || !mounted) return;
    if (action == 'camera') {
      await _capture(
        draft.id,
        local: false,
        revision: draft.revision,
        synchronize: true,
        category: category,
      );
    } else if (action == 'gallery') {
      await _upload(draft, photoCategory: category);
    } else {
      return;
    }
    if (!_authorized || _failure != null || _comparison?.draft.id != draft.id) {
      return;
    }
    final added = _comparison!.evidence
        .where((id) => !previous.contains(id))
        .toList();
    if (added.isNotEmpty) await _extractPhotos(draft.id, added);
  }

  DraftObservation? _productField(String fieldName) {
    final values = _comparison?.observations
        .where((item) => item.field == fieldName)
        .toList();
    if (values == null || values.isEmpty) return null;
    return values.reversed.where((item) => item.confirmed).firstOrNull ??
        values.last;
  }

  String? _productText(String fieldName) =>
      _productField(fieldName)?.value?.toString();

  List<String> _reviewMissing(DraftComparison comparison) {
    final missing = <String>{...comparison.conflicts};
    bool confirmed(String field) => comparison.observations.any(
      (item) => item.field == field && item.confirmed && !item.conflicting,
    );
    for (final field in const ['name', 'is_packaged_food']) {
      if (!confirmed(field)) missing.add(field);
    }
    if (!comparison.evidenceCategories.values.any(
      (category) => const {'LABEL', 'BACK'}.contains(category),
    )) {
      missing.add('label_photo');
    }
    if (comparison.trustReasons.contains('PURCHASE_REFERENCE_MISMATCH')) {
      missing.add('purchase_ref');
    }
    if (comparison.draft.submittedVersionId == null &&
        confirmed('net_quantity') != confirmed('quantity_unit') &&
        !comparison.observations.any(
          (o) => o.source == 'APPROVED' || o.source == 'PENDING',
        )) {
      missing.addAll(['net_quantity', 'quantity_unit']);
    }
    return missing.toList();
  }

  Future<bool?> _confirmProductSubmission(
    IntakeDraft draft,
    String title,
    String message,
  ) async {
    final strings = context.l10n;
    final details = _comparison;
    if (details == null || details.draft.id != draft.id) return null;
    if (!details.newProduct) {
      final agreed = await showConfirmDialog(
        context,
        title: title,
        message: message,
        confirmLabel: title,
        cancelLabel: strings.cancel,
      );
      return agreed ? false : null;
    }
    var pack = false;
    return showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_productText('name') ?? draft.barcode),
              const SizedBox(height: 12),
              DropdownButtonFormField<bool>(
                initialValue: false,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: strings.receiverProductType,
                ),
                items: [
                  DropdownMenuItem(
                    value: false,
                    child: Text(strings.receiverStandardProduct),
                  ),
                  DropdownMenuItem(
                    value: true,
                    child: Text(strings.receiverManufacturerPack),
                  ),
                ],
                onChanged: (value) => update(() => pack = value ?? false),
              ),
              const SizedBox(height: 8),
              Text(
                pack
                    ? strings.receiverPackInstructions
                    : strings.receiverPackHint,
              ),
              const SizedBox(height: 12),
              Text(message),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: Text(strings.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, pack),
              child: Text(title),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _requestDraftReview(IntakeDraft draft) async {
    if (!_authorized || _busy) return;
    final strings = context.l10n;
    final comparison = _comparison;
    if (comparison == null ||
        comparison.draft.id != draft.id ||
        _reviewMissing(comparison).isNotEmpty) {
      setState(() => _registrationStep = 2);
      return;
    }
    final pack = await _confirmProductSubmission(
      draft,
      strings.receiver3Submit,
      '${strings.receiver3ReviewReason}\n${strings.receiverSubmissionWarning}',
    );
    if (pack == null || !_authorized) return;
    await _run(() async {
      final review = await _repository.requestReview(
        draft,
        strings.receiver3ReviewReason,
      );
      await _afterDraftWrite(review);
      if (!_authorized || !review.isOk || _failure != null) return;
      final current = _comparison?.draft;
      if (current != null &&
          current.id == draft.id &&
          current.state == 'REVIEW') {
        await _afterDraftWrite(
          await _repository.submit(current, manufacturerPack: pack),
        );
      }
    });
  }

  Future<void> _submitDraft(IntakeDraft draft) async {
    if (!_authorized || _busy || draft.state != 'REVIEW') return;
    final strings = context.l10n;
    final pack = await _confirmProductSubmission(
      draft,
      strings.staffSubmitDraft,
      strings.receiverSubmissionWarning,
    );
    if (pack == null || !_authorized) return;
    await _run(
      () async => _afterDraftWrite(
        await _repository.submit(draft, manufacturerPack: pack),
      ),
    );
  }

  Future<void> _receive({
    ReceivingChoice? matchedVersion,
    String? purchaseReference,
    String? draftSupplierId,
  }) async {
    if (!_authorized || _busy) return;
    if (_sessionSupplier != null &&
        ((draftSupplierId != null && draftSupplierId != _sessionSupplier!.id) ||
            (purchaseReference != null &&
                purchaseReference != _sessionPurchase))) {
      setState(
        () =>
            _failure = const ServerFailure(code: 'PURCHASE_REFERENCE_MISMATCH'),
      );
      return;
    }
    final receipt = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ReceiptForm(
        repository: _repository,
        isAuthorized: () => _authorized,
        version: matchedVersion,
        supplier:
            _sessionSupplier ??
            (draftSupplierId == null
                ? null
                : (
                    id: draftSupplierId,
                    label:
                        _comparison?.classificationLabels[draftSupplierId] ??
                        context.l10n.staffSupplier,
                    detail: '',
                  )),
        purchaseReference: _sessionSupplier != null
            ? _sessionPurchase
            : purchaseReference,
        lockPurchaseReference: _sessionSupplier != null,
      ),
    );
    if (receipt == null || !_authorized) return;
    setState(() {
      _receipt = receipt;
      if (_sessionSupplier != null) _sessionReceipts.add(receipt);
      _failure = null;
      _receiptHistory = null;
      _resetScanner();
    });
    await _run(_saveSession);
    if (_authorized) widget.onTabSelected?.call(1);
  }

  Future<void> _receiveReturn() async {
    final strings = context.l10n;
    final labelPattern = RegExp(r'^[A-Z0-9-]{6,48}$');
    final label = await requestFields(context, strings.staffReturnHandoff, [
      field(
        strings.staffBagCode,
        scan: true,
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
            '${line.name ?? strings.staffProductName} · ${line.batch ?? strings.staffBatch} · ${strings.staffQuantity} (0–${line.expected})',
            numeric: true,
            error: units(context, minimum: 0, maximum: line.expected),
          ),
      ]);
      if (counts == null || !mounted || !_authorized) return;
      final confirm = await showConfirmDialog(
        context,
        title: strings.staffReturnHandoff,
        message:
            '${work.label} · ${bin.label}\n${[for (final (index, line) in work.lines.indexed) '${line.name ?? strings.staffProductName} · ${line.batch ?? strings.staffBatch}: ${counts[index]}/${line.expected}'].join('\n')}\n${strings.staffReceiptBlocked}',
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
    DraftSyncState.accepted => context.l10n.receiverSynced,
    DraftSyncState.conflict => context.l10n.staffConflict,
    DraftSyncState.failed => context.l10n.staffSyncFailed,
    DraftSyncState.review => context.l10n.staffReviewRequired,
  };

  StaffPillTone _draftTone(DraftSyncState state) => switch (state) {
    DraftSyncState.accepted => StaffPillTone.mint,
    DraftSyncState.conflict || DraftSyncState.failed => StaffPillTone.danger,
    _ => StaffPillTone.amber,
  };

  @override
  Widget build(BuildContext context) {
    ref.watch(receivingProvider(widget.scope));
    ref.watch(offlineDraftStoreProvider(widget.scope));
    if (offlineEvidenceSupported) {
      ref.watch(offlineEvidenceProvider(widget.scope));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_busy)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: LinearProgressIndicator(
              semanticsLabel: context.l10n.staffSyncing,
            ),
          ),
        if (_failure case final error?) ...[
          Semantics(
            liveRegion: true,
            child: StaffNoticeBanner(
              icon: Icons.error_outline_rounded,
              title: switch (error) {
                ServerFailure(code: 'LABEL_FILE_INVALID') =>
                  context.l10n.staffEvidenceTooLarge,
                ServerFailure(code: 'HUMAN_CONFIRMATION_REQUIRED') =>
                  context.l10n.receiverConfirmBeforeReview,
                _ => error.localizedMessage(context),
              },
              tone: StaffNoticeTone.danger,
            ),
          ),
          const SizedBox(height: 12),
        ],
        switch (widget.activeTab) {
          0 => _buildHomeTab(context),
          1 => _buildScanTab(context),
          _ => _buildActivityTab(context),
        },
      ],
    );
  }

  Widget _buildHomeTab(BuildContext context) {
    final s = context.l10n;
    final enabled = !_busy && !_starting && _authorized;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StaffHeroCard(
          eyebrow: s.staffProductIntake,
          title: s.receiverReceiveProducts,
          subtitle: s.receiverReceiveHint,
          ctaLabel: _sessionSupplier == null
              ? s.receiverStartDelivery
              : s.receiverContinueDelivery,
          heroIcon: Icons.qr_code_scanner_rounded,
          onPressed: enabled ? _startReceiving : null,
        ),
        const SizedBox(height: 18),
        SectionHeader(title: s.receiverReturnsSection),
        _receiverGridPair(
          _ReceiverGridTile(
            icon: Icons.assignment_return_outlined,
            title: s.receiverFailedDeliveryReturns,
            subtitle: s.receiverFailedDeliveryReturnsHint,
            tint: StaffColors.amber,
            accent: StaffColors.amberInk,
            highlighted: true,
            onTap: enabled ? _receiveReturn : null,
          ),
          _ReceiverGridTile(
            icon: Icons.inventory_2_outlined,
            title: s.receiverCustomerProductReturns,
            subtitle: s.receiverCustomerProductReturnsHint,
            tint: StaffColors.lavender,
            accent: StaffColors.indigo,
            highlighted: true,
            onTap: enabled
                ? () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => CustomerReturnsPage(widget.scope),
                    ),
                  )
                : null,
          ),
        ),
        if (_returnReceipt != null) ...[
          const SizedBox(height: 10),
          StaffNoticeBanner(
            icon: Icons.check_circle_outline_rounded,
            title: s.receiverFailedDeliveryReturns,
            body: s.staffReceiptBlocked,
            tone: StaffNoticeTone.success,
          ),
        ],
        const SizedBox(height: 18),
        SectionHeader(title: s.staffYourOperations),
        _receiverGridPair(
          _ReceiverGridTile(
            icon: Icons.fact_check_outlined,
            title: s.staffCount,
            subtitle: s.staffCountByBin,
            tint: StaffColors.mint,
            accent: StaffColors.mintInk,
            onTap: enabled
                ? () => _selectActivity(_ActivitySection.count)
                : null,
          ),
          _ReceiverGridTile(
            icon: Icons.report_problem_outlined,
            title: s.staffDamage,
            subtitle: s.receiverGridDamageHint,
            tint: StaffColors.danger,
            accent: StaffColors.dangerInk,
            onTap: enabled
                ? () => _selectActivity(_ActivitySection.damage)
                : null,
          ),
        ),
        const SizedBox(height: 10),
        ExpiredStockTile(scope: widget.scope, enabled: enabled),
        const SizedBox(height: 10),
        StaffActionTile(
          icon: Icons.inventory_2_outlined,
          title: s.receiverInventory,
          subtitle: s.receiverInventoryHint,
          trailing: const Icon(
            Icons.chevron_right_rounded,
            color: StaffColors.muted,
          ),
          onTap: enabled
              ? () => _selectActivity(_ActivitySection.inventory)
              : null,
        ),
        const SizedBox(height: 18),
        SectionHeader(title: s.staffContinueWorking),
        _receiverGridPair(
          _ReceiverGridTile(
            icon: Icons.description_outlined,
            title: s.receiverMySubmissions,
            subtitle: s.receiverGridSubmissionsHint,
            tint: StaffColors.lavender,
            accent: StaffColors.indigo,
            onTap: enabled
                ? () => _selectActivity(_ActivitySection.products)
                : null,
          ),
          _ReceiverGridTile(
            icon: Icons.sync_rounded,
            title: s.receiverSync,
            subtitle: s.staffItemsAwaitingSync(_totalPendingSync),
            tint: StaffColors.lavender,
            accent: StaffColors.indigo,
            onTap: enabled
                ? () => _selectActivity(_ActivitySection.queue)
                : null,
          ),
        ),
      ],
    );
  }

  Widget _receiverGridPair(Widget first, Widget second) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 290 ||
          MediaQuery.textScalerOf(context).scale(14) > 19) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 10), second],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: first),
            const SizedBox(width: 10),
            Expanded(child: second),
          ],
        ),
      );
    },
  );

  Widget _buildScanTab(BuildContext context) {
    final s = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_sessionSupplier case final supplier?) ...[
          StaffKeyValueCard(
            rows: [
              (label: s.staffSupplier, value: supplier.label),
              if (_sessionPurchase case final reference?)
                (label: s.staffPurchase, value: reference),
              (
                label: s.receiverReceiptsRecorded,
                value: '${_sessionReceipts.length}',
              ),
            ],
          ),
          TextButton(
            onPressed: _busy || _starting ? null : _finishReceiving,
            child: Text(s.receiverFinishDelivery),
          ),
        ] else if (_stage == _ScanStage.scanner) ...[
          OutlinedButton.icon(
            onPressed: _busy || _starting ? null : _startReceiving,
            icon: const Icon(Icons.local_shipping_outlined),
            label: Text(s.receiverStartDelivery),
          ),
          const SizedBox(height: 10),
        ],
        if (_receipt != null && _stage == _ScanStage.scanner) ...[
          StaffNoticeBanner(
            icon: Icons.check_circle_outline_rounded,
            title: s.receiverReceiptSuccess,
            body: s.staffReceiptBlocked,
            tone: StaffNoticeTone.success,
          ),
          const SizedBox(height: 12),
        ],
        switch (_stage) {
          _ScanStage.scanner => _buildScannerStage(context),
          _ScanStage.result => _buildResultStage(context),
          _ScanStage.draft => _buildDraftStage(context),
        },
      ],
    );
  }

  Widget _buildScannerStage(BuildContext context) {
    final s = context.l10n;
    return Form(
      key: _barcodeForm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StaffSubPageHeader(
            backLabel: s.staffReceiver,
            onBack: () => widget.onTabSelected?.call(0),
            title: s.staffIdentifyProduct,
            subtitle: s.staffIdentifySubtitle,
          ),
          const SizedBox(height: 14),
          StaffScannerCard(
            topLabel: s.staffScanProductBarcode,
            bottomLabel: s.staffCenterCodeHint,
            onTap: _busy
                ? null
                : () async {
                    if (barcodeCameraSupported) {
                      final code = await scanBarcode(context);
                      if (code != null && _authorized) {
                        _barcode.text = code;
                        if (!_schemeExplicit &&
                            BarcodeScheme.gtin.accepts(code)) {
                          setState(() => _scheme = BarcodeScheme.gtin);
                        }
                        await _lookupBarcode();
                      }
                    } else {
                      _barcodeFocus.requestFocus();
                    }
                  },
          ),
          const SizedBox(height: 18),
          Text(
            s.staffManualBarcode,
            style: const TextStyle(
              color: StaffColors.muted,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _barcode,
            focusNode: _barcodeFocus,
            enabled: !_busy,
            textInputAction: TextInputAction.search,
            onFieldSubmitted: (_) => _lookupBarcode(),
            decoration: InputDecoration(
              hintText: s.staffEnterBarcode,
              suffixIcon: const Icon(
                Icons.qr_code_2_rounded,
                color: StaffColors.muted,
              ),
            ),
            validator: (_) =>
                _scheme.accepts(_query.barcode) ? null : s.staffInvalidBarcode,
          ),
          const SizedBox(height: 14),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(s.receiverBarcodeOptions),
            children: [
              StaffFilterPills<BarcodeScheme>(
                options: [
                  (
                    value: BarcodeScheme.gtin,
                    label: s.receiverManufacturerCode,
                  ),
                  (value: BarcodeScheme.internal, label: s.receiverStoreCode),
                ],
                selected: _scheme,
                onSelected: (value) {
                  if (!_busy) {
                    setState(() {
                      _scheme = value;
                      _schemeExplicit = true;
                    });
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 20),
          StaffPrimaryButton(
            label: s.staffLookup,
            isLoading: _busy,
            onPressed: _busy ? null : _lookupBarcode,
          ),
          const SizedBox(height: 10),
          Center(
            child: TextButton(
              onPressed: _busy ? null : () => _saveOffline(),
              child: Text(s.staffSaveDraft),
            ),
          ),
          TextButton(
            onPressed: _busy ? null : () => _receive(),
            child: Text(s.receiverFindProduct),
          ),
        ],
      ),
    );
  }

  Widget _buildResultStage(BuildContext context) {
    final s = context.l10n;
    final lookup = _lookup;
    final query = _searched;
    if (lookup == null || query == null) return _buildScannerStage(context);
    final approved = lookup.candidates
        .where(
          (candidate) =>
              candidate.source == 'APPROVED' &&
              candidate.status == 'MATCH' &&
              candidate.versionId != null,
        )
        .toList(growable: false);
    final match = lookup.tier == 1 && approved.length == 1
        ? approved.single
        : null;
    final draftId = lookup.candidates
        .map((candidate) => candidate.draftId)
        .whereType<String>()
        .firstOrNull;
    final draftLabel = draftId == null
        ? s.staffNewProductDraft
        : s.staffResumeDraft;

    Future<void> openDraft() => draftId == null
        ? _saveOffline(lookedUpQuery: query, andSyncAndOpen: true)
        : _run(() => _open(draftId));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StaffSubPageHeader(
          backLabel: s.staffIdentifyProduct,
          onBack: () {
            if (!_busy) {
              setState(_resetScanner);
            }
          },
          title: match?.productName ?? s.staffLookupResultTitle,
          subtitle: match != null
              ? s.staffConfirmProductMatch
              : s.staffReviewRequired,
        ),
        const SizedBox(height: 14),
        StaffActionTile(
          icon: Icons.inventory_2_outlined,
          iconTone: match != null ? StaffPillTone.mint : StaffPillTone.amber,
          title: lookup.barcode,
          subtitle: match != null ? s.staffApprovedVersions : draftLabel,
        ),
        const SizedBox(height: 12),
        SmartConsumerCard(query: query, scope: widget.scope),
        if (match != null) ...[
          StaffPrimaryButton(
            label: s.receiverMatchAndReceive,
            isLoading: _busy,
            onPressed: _busy
                ? null
                : () => _receive(
                    matchedVersion: (
                      id: match.versionId!,
                      label: match.productName ?? lookup.barcode,
                      detail: '',
                    ),
                  ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy ? null : openDraft,
            child: Text(draftId == null ? s.staffChangedLabel : draftLabel),
          ),
        ] else ...[
          StaffPrimaryButton(
            label: draftLabel,
            isLoading: _busy,
            onPressed: _busy ? null : openDraft,
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy ? null : () => _saveOffline(lookedUpQuery: query),
            child: Text(s.staffSaveDraft),
          ),
        ],
      ],
    );
  }

  static const _foodFields = {
    'ingredients',
    'nutrition',
    'nutrition_basis',
    'serving_size',
    'allergens',
    'may_contain',
    'veg_non_veg',
    'fssai',
  };
  static const _declarationFields = {
    ..._foodFields,
    'manufacturer',
    'importer',
    'country_of_origin',
    'storage_instructions',
    'consumer_care',
  };
  static const _basicFields = [
    'name',
    'brand',
    'variant',
    'net_quantity',
    'quantity_unit',
    'mrp_paise',
    'batch_no',
    'manufactured_printed',
    'expiry_printed',
    'pack_mrp_paise',
  ];

  String _displayValue(DraftObservation entry) {
    final s = context.l10n;
    final value = entry.value;
    if (value == null) return s.receiver3NoValue;
    if (entry.field == 'category_id' ||
        entry.field == 'tax_classification_id') {
      return _comparison?.classificationLabels[value.toString()] ??
          s.staffNeedsValue;
    }
    if (value is bool) return value ? s.receiver3Food : s.receiver3NonFood;
    if (const {'mrp_paise', 'pack_mrp_paise'}.contains(entry.field) &&
        value is num) {
      return '₹${(value / 100).toStringAsFixed(2)}';
    }
    if (value is Map<Object?, Object?>) {
      switch (value['state']) {
        case 'NOT_DECLARED':
          return s.staffNotDeclared;
        case 'NOT_APPLICABLE':
          return s.staffNotApplicable;
        case 'UNCAPTURED':
          return s.staffUncaptured;
      }
      final content = value['value'];
      if (content is List) {
        return content
            .map(
              (item) => item is Map
                  ? '${item['name'] ?? ''}: ${item['value'] ?? ''} ${item['unit'] ?? ''}${item['percent_rda'] == null ? '' : ' (${item['percent_rda']}% RDA)'}'
                  : item.toString(),
            )
            .join('\n');
      }
      return content?.toString() ?? s.receiver3NoValue;
    }
    return value.toString();
  }

  String _photoType(String? category) {
    final s = context.l10n;
    return switch (category) {
      'FRONT' || 'PRODUCT_IMAGE' => s.receiver3Front,
      'BACK' || 'LABEL' => s.receiver3Back,
      'LOT' || 'BATCH_MANUFACTURE' => s.receiver3LotPhoto,
      'PRINTED_MRP' => s.receiverMrpRupees,
      'EXPIRY' => s.staffExpiry,
      'INGREDIENTS' => s.staffIngredients,
      'NUTRITION' => s.staffNutrition,
      'ALLERGEN' => s.staffAllergens,
      _ => s.receiver3OtherPhoto,
    };
  }

  String _photoLabel(String id) {
    final s = context.l10n;
    final comparison = _comparison;
    final index = comparison?.evidence.indexOf(id) ?? -1;
    return '${s.staffLabelPhoto(index + 1)} · ${_photoType(comparison?.evidenceCategories[id])}';
  }

  String _photoStatus(DraftComparison comparison, String id) {
    final s = context.l10n;
    if (_extractingPhoto == id) return s.receiver3Processing;
    return switch (comparison.extractionStatuses[id]) {
      'SUCCEEDED' =>
        comparison.observations.any((o) => o.evidenceId == id)
            ? s.receiver3PhotoSuccess
            : s.receiver3PhotoEmpty,
      'FAILED' => s.receiver3PhotoFailed,
      'TIMEOUT' => s.receiver3PhotoTimeout,
      'DISABLED' => s.receiver3PhotoDisabled,
      _ => s.receiver3PhotoAttached,
    };
  }

  List<DraftObservation> _reviewRows(DraftComparison comparison) {
    final grouped = <String, List<DraftObservation>>{};
    for (final observation in comparison.observations) {
      grouped.putIfAbsent(observation.field, () => []).add(observation);
    }
    final keys = {
      'name',
      'is_packaged_food',
      ..._basicFields.where((k) => k != 'name'),
      'manufacturer',
      'country_of_origin',
      'importer',
      'storage_instructions',
      'consumer_care',
      ..._foodFields,
      'category_id',
      'tax_classification_id',
      ...grouped.keys,
    };
    final result = <DraftObservation>[];
    for (final key in keys) {
      final items = grouped[key];
      if (items == null) continue;
      if (comparison.conflicts.contains(key)) {
        result.addAll(_distinctValues(items));
      } else {
        final confirmed = items.reversed.where((o) => o.confirmed).firstOrNull;
        final supported = items.reversed
            .where(
              (o) => (comparison.eligibleEvidence[key] ?? const <String>[])
                  .contains(o.evidenceId),
            )
            .firstOrNull;
        result.add(confirmed ?? supported ?? items.last);
      }
    }
    return result;
  }

  List<DraftObservation> _distinctValues(List<DraftObservation> items) {
    final seen = <String>{};
    return items.reversed
        .where((item) => seen.add(jsonEncode(item.value)))
        .toList();
  }

  String? _evidenceFor(DraftComparison comparison, DraftObservation entry) {
    final eligible =
        comparison.eligibleEvidence[entry.field] ?? const <String>[];
    final selected = _chosenEvidence[entry.id];
    if (eligible.contains(selected)) return selected;
    if (eligible.contains(entry.evidenceId)) return entry.evidenceId;
    if (eligible.length == 1) return eligible.single;
    return null;
  }

  bool _canCheck(DraftComparison comparison, DraftObservation entry) =>
      !entry.confirmed &&
      !entry.conflicting &&
      _evidenceFor(comparison, entry) != null &&
      (!const {'category_id', 'tax_classification_id'}.contains(entry.field) ||
          comparison.classificationLabels.containsKey(entry.value.toString()));

  Future<void> _setPackagedFood(IntakeDraft draft, bool food) async {
    if (!_authorized ||
        _busy ||
        _productField('is_packaged_food')?.value == food) {
      return;
    }
    setState(() {
      _checkedObservations.clear();
      _reviewAttested = false;
    });
    await _run(
      () async => _afterDraftWrite(
        await _repository.edit(draft, fields: {'is_packaged_food': food}),
      ),
    );
  }

  Future<void> _editObservation(IntakeDraft draft, String key) async {
    if (!_authorized || _busy) return;
    setState(() {
      _checkedObservations.clear();
      _reviewAttested = false;
    });
    if (key == 'category_id' || key == 'tax_classification_id') {
      await _classify(draft, selectedKey: key);
      return;
    }
    if (key == 'is_packaged_food') {
      final s = context.l10n;
      final value = await _chooseLabelValue(s.receiver3Classify, [
        ('true', s.receiver3Food),
        ('false', s.receiver3NonFood),
      ]);
      if (value != null && _authorized) {
        await _setPackagedFood(draft, value == 'true');
      }
      return;
    }
    if (_declarationFields.contains(key)) {
      await _declaration(draft, selectedKey: key);
      return;
    }
    final s = context.l10n;
    final old = _productField(key);
    final label = _observationLabel(s, key);
    final isMoney = const {'mrp_paise', 'pack_mrp_paise'}.contains(key);
    final isQuantity = key == 'net_quantity';
    final initial = old == null
        ? ''
        : isMoney && old.value is num
        ? ((old.value! as num) / 100).toStringAsFixed(2)
        : old.value?.toString() ?? '';
    String? next;
    if (key == 'quantity_unit') {
      next = await _chooseLabelValue(s.receiver3ChooseUnit, [
        for (final unit in {
          'g',
          'kg',
          'ml',
          'l',
          'pcs',
          'pack',
          if (initial.isNotEmpty) initial,
        })
          (unit, unit),
      ]);
    } else if (_basicFields.contains(key)) {
      final values = await requestFields(context, s.receiver3Correction, [
        field(
          label,
          initial: initial,
          numeric: isMoney || isQuantity,
          error: (text) {
            if (text.isEmpty) return s.staffInvalidInput;
            if (isMoney && !RegExp(r'^\d{1,8}(?:\.\d{1,2})?$').hasMatch(text)) {
              return s.staffInvalidInput;
            }
            if (isQuantity &&
                (!RegExp(r'^\d{1,8}(?:\.\d{1,4})?$').hasMatch(text) ||
                    (double.tryParse(text) ?? 0) <= 0)) {
              return s.staffInvalidInput;
            }
            return '';
          },
        ),
      ], summary: Text(s.receiver3ManualConflict));
      next = values?.single;
    }
    if (next == null || next == initial || !_authorized) return;
    Object value = next;
    if (isMoney) {
      final parts = next.split('.');
      final paise =
          int.parse(parts.first) * 100 +
          (parts.length == 2 ? int.parse(parts.last.padRight(2, '0')) : 0);
      if (paise > 2147483647) {
        setState(() => _failure = const ServerFailure(statusCode: 422));
        return;
      }
      value = paise;
    }
    await _run(
      () async =>
          _afterDraftWrite(await _repository.edit(draft, fields: {key: value})),
    );
  }

  Future<void> _confirmSelected(DraftComparison comparison) async {
    if (!_authorized || _busy || !_reviewAttested) return;
    final packaged = _productField('is_packaged_food')?.value;
    final selections = [
      for (final entry in _reviewRows(comparison))
        if ((packaged != false ||
                !_foodFields.contains(entry.field) ||
                comparison.requiredLabelFields.containsKey(entry.field)) &&
            _checkedObservations.contains(entry.id) &&
            _canCheck(comparison, entry))
          (entry: entry, evidence: _evidenceFor(comparison, entry)!),
    ];
    if (selections.isEmpty) return;
    final reason = context.l10n.receiver3AuditReason;
    await _run(() async {
      for (final selection in selections) {
        if (!_authorized || _comparison?.draft.id != comparison.draft.id) {
          return;
        }
        final current = _comparison!;
        final entry = current.observations
            .where((item) => item.id == selection.entry.id)
            .firstOrNull;
        if (entry == null ||
            entry.conflicting ||
            !_canCheck(current, entry) ||
            _evidenceFor(current, entry) != selection.evidence) {
          setState(
            () => _failure = const ServerFailure(
              code: 'HUMAN_CONFIRMATION_REQUIRED',
            ),
          );
          return;
        }
        final result = await _repository.confirm(
          current.draft,
          entry,
          selection.evidence,
          reason,
        );
        await _afterDraftWrite(result);
        if (!_authorized || !result.isOk || _failure != null) return;
        setState(() => _checkedObservations.remove(entry.id));
      }
    });
    if (mounted) setState(() => _reviewAttested = false);
  }

  Widget _photoTile(
    IntakeDraft draft,
    String category,
    String label,
    IconData icon,
  ) => OutlinedButton(
    onPressed: _busy ? null : () => _addPhoto(draft, category),
    style: OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
    ),
    child: Column(
      children: [
        Icon(icon, size: 26),
        const SizedBox(height: 7),
        Text(label, textAlign: TextAlign.center),
      ],
    ),
  );

  Widget _photoSection(DraftComparison comparison) {
    final s = context.l10n;
    final draft = comparison.draft;
    final pending = comparison.evidence
        .where((id) => comparison.extractionStatuses[id] != 'SUCCEEDED')
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: s.receiver3Photos),
        Text(s.staffPackagePhotoHelp),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _photoTile(
                draft,
                'FRONT',
                s.receiver3Front,
                Icons.inventory_2_outlined,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _photoTile(
                draft,
                'LABEL',
                s.receiver3Back,
                Icons.description_outlined,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _photoTile(
                draft,
                'LOT',
                s.receiver3LotPhoto,
                Icons.calendar_month_outlined,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _photoTile(
                draft,
                'PRINTED_MRP',
                s.receiverMrpRupees,
                Icons.currency_rupee,
              ),
            ),
          ],
        ),
        if (_extractingPhoto != null) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
          Text(s.receiver3Processing),
        ],
        if (_uploadedEvidence case final uploaded?
            when !comparison.evidence.contains(uploaded))
          OutlinedButton(
            onPressed: _busy
                ? null
                : () async {
                    await _attachEvidence(draft, uploaded);
                    if (_authorized &&
                        _failure == null &&
                        _comparison?.evidence.contains(uploaded) == true) {
                      await _extractPhotos(draft.id, [uploaded]);
                    }
                  },
            child: Text(s.staffAttachEvidence),
          ),
        for (final id in comparison.evidence)
          Card(
            child: ListTile(
              leading: _photoPreviews[id] == null
                  ? const Icon(Icons.photo_outlined)
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.memory(
                        _photoPreviews[id]!,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                      ),
                    ),
              title: Text(_photoLabel(id)),
              subtitle: Text(_photoStatus(comparison, id)),
              onTap: _busy ? null : () => _previewEvidence(id),
              trailing: IconButton(
                tooltip: s.retry,
                icon: const Icon(Icons.refresh),
                onPressed: _busy ? null : () => _extractPhotos(draft.id, [id]),
              ),
            ),
          ),
        if (pending.isNotEmpty)
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _extractPhotos(draft.id, pending),
            icon: const Icon(Icons.document_scanner_outlined),
            label: Text(s.receiver3ExtractAll),
          ),
        if (comparison.evidence.isNotEmpty)
          Text(
            s.receiver3PhotoRetention,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        if (_pendingPhotos > 0) Text(s.receiver3PendingUpload),
      ],
    );
  }

  Widget _classificationTile(
    IntakeDraft draft,
    String key,
    String title,
    IconData icon,
  ) {
    final value = key == 'supplier'
        ? draft.supplierId
        : _productField(key)?.value?.toString();
    final label =
        _comparison?.classificationLabels[value] ??
        (key == 'supplier' && value == _sessionSupplier?.id
            ? _sessionSupplier?.label
            : null);
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(label ?? context.l10n.staffNeedsValue),
        trailing: const Icon(Icons.chevron_right),
        onTap: _busy ? null : () => _classify(draft, selectedKey: key),
      ),
    );
  }

  Widget _detailSection(DraftComparison comparison) {
    final s = context.l10n;
    final draft = comparison.draft;
    final packaged = _productField('is_packaged_food')?.value;
    final rows = _reviewRows(comparison);
    final fields = {
      ..._basicFields, 'manufacturer', 'country_of_origin',
      'importer', 'storage_instructions', 'consumer_care',
      if (packaged != false) ..._foodFields,
      ...comparison.requiredLabelFields.keys,
      // Existing conflicting food fields must still be resolved, even for non-food.
      ...comparison.conflicts.where((key) => _foodFields.contains(key)),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: s.receiver3Classify),
        for (final (value, label, hint, icon) in [
          (
            true,
            s.receiver3Food,
            s.receiver3FoodHint,
            Icons.restaurant_outlined,
          ),
          (
            false,
            s.receiver3NonFood,
            s.receiver3NonFoodHint,
            Icons.cleaning_services_outlined,
          ),
        ])
          Card(
            child: ListTile(
              selected: packaged == value,
              leading: Icon(icon),
              title: Text(label),
              subtitle: Text(hint),
              trailing: Icon(
                packaged == value
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
              ),
              onTap: _busy ? null : () => _setPackagedFood(draft, value),
            ),
          ),
        const SizedBox(height: 12),
        SectionHeader(title: s.receiver3Review),
        if (comparison.requiredLabelFields.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Required label information',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const Text(
                    'Based on the selected category and product type. Missing information will block product approval.',
                  ),
                  for (final entry in comparison.requiredLabelFields.entries)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(_observationLabel(s, entry.key)),
                      subtitle: Text(
                        rows.any(
                              (o) =>
                                  o.field == entry.key &&
                                  o.confirmed &&
                                  o.value is Map &&
                                  entry.value.contains(
                                    (o.value as Map)['state'],
                                  ),
                            )
                            ? 'Confirmed'
                            : 'Check / record from packaging',
                      ),
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: _busy
                          ? null
                          : () => _editObservation(draft, entry.key),
                    ),
                ],
              ),
            ),
          ),

        Text(s.receiver3ReviewHint),
        for (final key in fields)
          if (rows.where((item) => item.field == key).firstOrNull
              case final observation?)
            Card(
              child: ListTile(
                title: Text(_observationLabel(s, key)),
                subtitle: Text(_displayValue(observation)),
                leading: Icon(
                  observation.conflicting
                      ? Icons.warning_amber
                      : observation.confirmed
                      ? Icons.check_circle_outline
                      : Icons.edit_note_outlined,
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: _busy ? null : () => _editObservation(draft, key),
              ),
            )
          else if (key == 'name' ||
              key == 'brand' ||
              key == 'net_quantity' ||
              key == 'quantity_unit' ||
              key == 'mrp_paise')
            ListTile(
              title: Text(_observationLabel(s, key)),
              subtitle: Text(s.staffNeedsValue),
              trailing: const Icon(Icons.add_circle_outline),
              onTap: _busy ? null : () => _editObservation(draft, key),
            ),
        ExpansionTile(
          title: Text(s.receiver3Optional),
          children: [
            for (final key in fields.where(
              (key) =>
                  key != 'name' &&
                  key != 'brand' &&
                  key != 'net_quantity' &&
                  key != 'quantity_unit' &&
                  key != 'mrp_paise' &&
                  !rows.any((o) => o.field == key),
            ))
              ListTile(
                title: Text(_observationLabel(s, key)),
                trailing: const Icon(Icons.add_circle_outline),
                onTap: _busy ? null : () => _editObservation(draft, key),
              ),
          ],
        ),
        if (packaged == false)
          Text('${s.receiver3FoodOnly}: ${s.receiver3NotApplicable}'),
        const SizedBox(height: 12),
        SectionHeader(title: s.staffDraftClassification),
        _classificationTile(
          draft,
          'supplier',
          s.staffSupplier,
          Icons.local_shipping_outlined,
        ),
        _classificationTile(
          draft,
          'category_id',
          s.staffProductCategory,
          Icons.category_outlined,
        ),
        _classificationTile(
          draft,
          'tax_classification_id',
          s.staffTaxClassification,
          Icons.receipt_long_outlined,
        ),
        if (_sessionSupplier case final supplier? when draft.supplierId == null)
          OutlinedButton(
            onPressed: _busy
                ? null
                : () => _run(
                    () async => _afterDraftWrite(
                      await _repository.edit(
                        draft,
                        supplier: supplier.id,
                        purchase: _sessionPurchase,
                        fields: {},
                      ),
                    ),
                  ),
            child: Text('${s.staffSupplier}: ${supplier.label}'),
          ),
        ListTile(
          title: Text(s.staffPurchase),
          subtitle: Text(
            draft.purchaseRef ?? _sessionPurchase ?? s.staffNeedsValue,
          ),
          trailing: const Icon(Icons.edit_outlined),
          onTap: _busy ? null : () => _edit(draft),
        ),
      ],
    );
  }

  Future<void> _reviewBatch(
    DraftComparison comparison,
    List<DraftObservation> entries,
  ) async {
    if (!_authorized || _busy || entries.isEmpty) return;
    setState(() {
      _checkedObservations
        ..clear()
        ..addAll(entries.map((o) => o.id));
      _reviewAttested = true;
    });
    await _confirmSelected(comparison);
    if (mounted) {
      setState(() {
        _checkedObservations.clear();
        _reviewAttested = false;
        _focusedReviewField = null;
      });
    }
  }

  Widget _verificationPhoto(DraftComparison comparison, String id) =>
      VerificationPhoto(
        key: ValueKey('verify:${comparison.draft.id}:$id'),
        title: _photoLabel(id),
        initialBytes: _photoPreviews[id],
        load: () async {
          if (!_authorized ||
              _comparison?.draft.id != comparison.draft.id ||
              !_comparison!.evidence.contains(id)) {
            return null;
          }
          final result = await _repository.readEvidenceImage(id);
          if (!_authorized || _comparison?.draft.id != comparison.draft.id) {
            return null;
          }
          final bytes = result.valueOrNull;
          return bytes == null ? null : Uint8List.fromList(bytes);
        },
        onZoom: _busy ? null : () => _previewEvidence(id),
      );

  Widget _missingReviewField(DraftComparison comparison, String key) {
    final s = context.l10n;
    final title = _observationLabel(s, key);
    final isPhoto = key == 'label_photo';
    final isPurchase = key == 'purchase_ref';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              isPhoto
                  ? s.receiver3EvidenceMissing
                  : isPurchase
                  ? s.receiverVerifyPurchaseHint
                  : s.receiverVerifyMissingHint,
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () {
                      if (isPhoto) {
                        setState(() => _registrationStep = 0);
                      } else if (isPurchase) {
                        _edit(comparison.draft);
                      } else {
                        _editObservation(comparison.draft, key);
                      }
                    },
              icon: Icon(
                isPhoto ? Icons.photo_camera_outlined : Icons.edit_outlined,
              ),
              label: Text(isPhoto ? s.receiverStepPhotos : s.receiver3Manual),
            ),
          ],
        ),
      ),
    );
  }

  Widget _reviewFieldCard(
    DraftComparison comparison,
    String key,
    List<DraftObservation> candidates,
    List<DraftObservation> visible,
  ) {
    final s = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final conflict = comparison.conflicts.contains(key);
    final selected = conflict
        ? candidates.where((o) => o.id == _reviewCandidates[key]).firstOrNull
        : candidates.firstOrNull;
    final eligible = comparison.eligibleEvidence[key] ?? const <String>[];
    final photo = selected == null ? null : _evidenceFor(comparison, selected);
    final validClassification =
        selected != null &&
        (!const {'category_id', 'tax_classification_id'}.contains(key) ||
            comparison.classificationLabels.containsKey(
              selected.value.toString(),
            ));
    final canConfirm =
        selected != null &&
        photo != null &&
        validClassification &&
        (conflict || _canCheck(comparison, selected));
    final batch = photo == null || conflict
        ? <DraftObservation>[]
        : visible
              .where(
                (o) =>
                    _canCheck(comparison, o) &&
                    _evidenceFor(comparison, o) == photo &&
                    !comparison.conflicts.contains(o.field),
              )
              .toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: conflict
                        ? colors.errorContainer
                        : colors.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    conflict
                        ? Icons.compare_arrows_rounded
                        : Icons.fact_check_outlined,
                    color: conflict
                        ? colors.onErrorContainer
                        : colors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _observationLabel(s, key),
                        style: theme.textTheme.titleLarge,
                      ),
                      Text(
                        conflict
                            ? s.receiverVerifyChooseValue
                            : s.receiverVerifyCompareHint,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (conflict)
              for (final o in candidates)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: selected?.id == o.id
                        ? colors.primaryContainer
                        : colors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: selected?.id == o.id
                            ? colors.primary
                            : colors.outlineVariant,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: _busy
                          ? null
                          : () => setState(() {
                              _reviewCandidates[key] = o.id;
                            }),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              selected?.id == o.id
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _displayValue(o),
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  Text(
                                    o.evidenceId != null
                                        ? _photoLabel(o.evidenceId!)
                                        : s.receiverVerifyEnteredValue,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
            else if (selected != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _displayValue(selected),
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _busy
                    ? null
                    : () => _editObservation(comparison.draft, key),
                icon: const Icon(Icons.edit_outlined),
                label: Text(s.receiverVerifyEditValue),
              ),
            ),
            if (selected != null) ...[
              const Divider(),
              Text(s.receiverVerifyProof, style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              if (eligible.isEmpty) ...[
                Text(s.receiver3EvidenceMissing),
                TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () => setState(() => _registrationStep = 0),
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: Text(s.receiverStepPhotos),
                ),
              ] else ...[
                if (eligible.length > 1)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final id in eligible)
                        ChoiceChip(
                          label: Text(_photoLabel(id)),
                          selected: photo == id,
                          onSelected: _busy
                              ? null
                              : (_) => setState(() {
                                  _chosenEvidence[selected.id] = id;
                                }),
                        ),
                    ],
                  )
                else
                  Text(
                    _photoLabel(eligible.single),
                    style: theme.textTheme.bodySmall,
                  ),
                if (photo != null) ...[
                  const SizedBox(height: 8),
                  _verificationPhoto(comparison, photo),
                ] else
                  Text(s.receiver3PickEvidence),
              ],
              if (!validClassification)
                Text(
                  s.receiverVerifyClassificationHint,
                  style: TextStyle(color: colors.error),
                ),
              const SizedBox(height: 12),
              Text(
                s.receiverVerifyConfirmHint,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _busy || !canConfirm
                    ? null
                    : () => _confirmField(comparison.draft, selected, photo),
                icon: const Icon(Icons.check_circle_outline),
                label: Text(s.receiverVerifyConfirmMatch),
              ),
              if (batch.length > 1) ...[
                const SizedBox(height: 8),
                ExpansionTile(
                  key: ValueKey('same-photo:$photo:$key'),
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.fact_check_outlined),
                  title: Text(s.receiverVerifyBatchTitle),
                  subtitle: Text('${batch.length} ${s.receiverVerifyFields}'),
                  children: [
                    Text(s.receiverVerifyBatchHint),
                    for (final o in batch)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(_observationLabel(s, o.field)),
                        subtitle: Text(_displayValue(o)),
                        trailing: IconButton(
                          tooltip: s.receiverVerifyEditValue,
                          onPressed: _busy
                              ? null
                              : () =>
                                    _editObservation(comparison.draft, o.field),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                      ),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _reviewBatch(comparison, batch),
                        icon: const Icon(Icons.done_all_rounded),
                        label: Text(s.receiverVerifyConfirmBatch),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _verifySection(DraftComparison comparison) {
    final s = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final packaged = _productField('is_packaged_food')?.value;
    final visible = _reviewRows(comparison)
        .where(
          (o) =>
              packaged != false ||
              !_foodFields.contains(o.field) ||
              comparison.requiredLabelFields.containsKey(o.field) ||
              o.conflicting ||
              comparison.conflicts.contains(o.field),
        )
        .toList();
    final groups = <String, List<DraftObservation>>{};
    for (final o in visible) {
      groups.putIfAbsent(o.field, () => []).add(o);
    }
    final missing = _reviewMissing(comparison);
    final confirmed = groups.entries
        .where(
          (g) =>
              !comparison.conflicts.contains(g.key) &&
              g.value.any((o) => o.confirmed && !o.conflicting),
        )
        .map((g) => g.key)
        .toSet();
    final required = missing
        .toSet()
        .where((key) => !confirmed.contains(key))
        .toList();
    final optional = groups.keys
        .where((key) => !confirmed.contains(key) && !required.contains(key))
        .toList();
    final pending = [...required, ...optional];
    final focused = pending.contains(_focusedReviewField)
        ? _focusedReviewField
        : pending.firstOrNull;
    final total = {...groups.keys, ...required}.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          s.receiverVerifyTitle,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(s.receiverVerifyIntro, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.receiverVerifyProgress,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ),
                  Text(
                    '${confirmed.length}/$total',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: colors.onPrimaryContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: LinearProgressIndicator(
                  value: total == 0 ? 0 : confirmed.length / total,
                  minHeight: 7,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                required.isEmpty
                    ? s.receiverVerifyReady
                    : '${required.length} ${s.receiverVerifyRequiredRemaining}',
                style: TextStyle(
                  color: colors.onPrimaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (optional.isNotEmpty)
                Text(
                  '${optional.length} ${s.receiverVerifyOptionalRemaining}',
                  style: TextStyle(color: colors.onPrimaryContainer),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (required.isNotEmpty)
          StaffNoticeBanner(
            icon: Icons.info_outline,
            title: s.receiverVerifyPriority,
            body: s.receiverVerifyPriorityHint,
            tone: StaffNoticeTone.warning,
          ),
        if (focused != null) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  required.contains(focused)
                      ? s.receiverVerifyRequired
                      : s.receiverVerifyAdditional,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              Text(
                '${pending.indexOf(focused) + 1}/${pending.length}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (pending.length > 1)
            ExpansionTile(
              key: const ValueKey('review-field-list'),
              tilePadding: EdgeInsets.zero,
              leading: const Icon(Icons.list_alt_rounded),
              title: Text(s.receiverVerifyChooseField),
              subtitle: Text(_observationLabel(s, focused)),
              children: [
                for (final key in pending)
                  ListTile(
                    dense: true,
                    selected: focused == key,
                    leading: Icon(
                      required.contains(key)
                          ? Icons.priority_high_rounded
                          : Icons.radio_button_unchecked,
                    ),
                    title: Text(_observationLabel(s, key)),
                    trailing: focused == key ? const Icon(Icons.check) : null,
                    onTap: _busy
                        ? null
                        : () => setState(() => _focusedReviewField = key),
                  ),
              ],
            ),
          if (groups[focused] case final candidates? when candidates.isNotEmpty)
            _reviewFieldCard(comparison, focused, candidates, visible)
          else
            _missingReviewField(comparison, focused),
          if (pending.length > 1)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy || pending.indexOf(focused) == 0
                        ? null
                        : () => setState(
                            () => _focusedReviewField =
                                pending[pending.indexOf(focused) - 1],
                          ),
                    icon: const Icon(Icons.chevron_left),
                    label: Text(s.receiverBack),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed:
                        _busy || pending.indexOf(focused) == pending.length - 1
                        ? null
                        : () => setState(
                            () => _focusedReviewField =
                                pending[pending.indexOf(focused) + 1],
                          ),
                    icon: const Icon(Icons.chevron_right),
                    label: Text(s.receiverVerifyNextField),
                  ),
                ),
              ],
            ),
        ] else
          StaffNoticeBanner(
            icon: Icons.check_circle_outline,
            title: s.receiverVerifyReady,
            body: s.receiverVerifyReadyHint,
          ),
        if (confirmed.isNotEmpty)
          ExpansionTile(
            title: Text('${s.receiverVerifyCompleted} (${confirmed.length})'),
            leading: const Icon(Icons.check_circle_outline),
            children: [
              for (final key in confirmed)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.check),
                  title: Text(_observationLabel(s, key)),
                  subtitle: Text(
                    _displayValue(
                      groups[key]!.firstWhere(
                        (o) => o.confirmed && !o.conflicting,
                      ),
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    tooltip: s.receiverVerifyEditValue,
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: _busy
                        ? null
                        : () => _editObservation(comparison.draft, key),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildDraftStage(BuildContext context) {
    final s = context.l10n;
    final comparison = _comparison;
    if (comparison == null) return _buildScannerStage(context);
    final draft = comparison.draft;
    final canEdit = const {'CAPTURE', 'CORRECTION'}.contains(draft.state);
    final name = _productText('name');
    final missing = _reviewMissing(comparison);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StaffSubPageHeader(
          backLabel: s.staffIdentifyProduct,
          onBack: () {
            if (!_busy) {
              setState(_resetScanner);
            }
          },
          title: name ?? s.receiverRegisterProduct,
          subtitle: draft.barcode,
        ),
        const SizedBox(height: 12),
        if (draft.scheme case final scheme?)
          SmartConsumerCard(
            query: (scheme: scheme, barcode: draft.barcode),
            scope: widget.scope,
            onUse: canEdit && !_busy
                ? (product, brand) => _edit(draft, product: product, brand: brand)
                : null,
          ),
        if (draft.state == 'CORRECTION') ...[
          StaffNoticeBanner(
            icon: Icons.edit_note,
            title: s.receiverNeedsChanges,
            body:
                comparison.correctionReason ??
                'Admin requested corrections. Review the original details and update the required information.',
          ),
          const SizedBox(height: 12),
        ],
        if (comparison.correctionStockReceived) ...[
          const StaffNoticeBanner(
            icon: Icons.inventory_2_outlined,
            title: 'Stock already received',
            body:
                'This is a product information correction, not a new delivery. Do not receive the same physical stock again. Ask the Admin to resolve the original blocked batch after approval.',
          ),
          const SizedBox(height: 12),
        ],
        if (canEdit) ...[
          Row(
            children: [
              for (final (i, label) in [
                s.receiverStepPhotos,
                s.receiverStepDetails,
                s.receiverStepVerify,
                s.receiverStepSubmit,
              ].indexed)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(
                      children: [
                        LinearProgressIndicator(
                          value: i <= _registrationStep ? 1 : 0,
                        ),
                        const SizedBox(height: 5),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: KeyedSubtree(
              key: ValueKey(_registrationStep),
              child: switch (_registrationStep) {
                0 => _photoSection(comparison),
                1 => _detailSection(comparison),
                2 => _verifySection(comparison),
                _ => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionHeader(title: s.receiver3Submit),
                    Text(s.receiverSubmissionWarning),
                    const SizedBox(height: 12),
                    StaffKeyValueCard(
                      rows: [
                        (
                          label: s.staffProductName,
                          value: name ?? s.staffNeedsValue,
                        ),
                        (
                          label: s.staffSupplier,
                          value:
                              comparison.classificationLabels[draft
                                  .supplierId] ??
                              s.staffNeedsValue,
                        ),
                        (
                          label: s.staffPurchase,
                          value: draft.purchaseRef ?? s.staffNeedsValue,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    StaffPrimaryButton(
                      label: s.receiver3Submit,
                      isLoading: _busy,
                      onPressed: _busy || missing.isNotEmpty
                          ? null
                          : () => _requestDraftReview(draft),
                    ),
                  ],
                ),
              },
            ),
          ),
          const SizedBox(height: 12),
          if (_registrationStep == 2 && missing.isNotEmpty)
            Text(s.receiver3FinishReview),
          Row(
            children: [
              if (_registrationStep > 0)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _registrationStep--;
                          _reviewAttested = false;
                          _checkedObservations.clear();
                        }),
                  child: Text(s.receiverBack),
                ),
              if (_registrationStep < 3)
                Expanded(
                  child: StaffPrimaryButton(
                    label: _registrationStep == 2
                        ? s.receiver3ContinueReview
                        : s.receiverContinue,
                    onPressed:
                        _busy ||
                            (_registrationStep == 2 &&
                                (missing.isNotEmpty ||
                                    _checkedObservations.isNotEmpty))
                        ? null
                        : () => setState(() {
                            _registrationStep++;
                            _reviewAttested = false;
                          }),
                  ),
                ),
            ],
          ),
        ],
        if (draft.state == 'REVIEW') ...[
          SectionHeader(title: s.receiver3Submit),
          Text(s.receiverSubmissionWarning),
          StaffPrimaryButton(
            label: s.receiver3Submit,
            isLoading: _busy,
            onPressed: _busy ? null : () => _submitDraft(draft),
          ),
        ],
        if (draft.submittedVersionId case final versionId?) ...[
          StaffNoticeBanner(
            icon: Icons.info_outline,
            title: s.receiverSubmitted,
            body: s.receiverSubmittedHint,
          ),
          const SizedBox(height: 12),
          if (!comparison.correctionStockReceived)
            StaffPrimaryButton(
              label: s.receiverReceiveOnHold,
              isLoading: _busy,
              onPressed: _busy
                  ? null
                  : () => _receive(
                      purchaseReference: draft.purchaseRef,
                      draftSupplierId: draft.supplierId,
                      matchedVersion: (
                        id: versionId,
                        label: name ?? draft.barcode,
                        detail: '',
                      ),
                    ),
            ),
        ],
        TextButton(
          onPressed: _busy ? null : () => setState(_resetScanner),
          child: Text(s.receiverScanNext),
        ),
      ],
    );
  }

  String _observationLabel(AppLocalizations s, String field) => switch (field) {
    'name' => s.staffProductName,
    'brand' => s.staffProductBrand,
    'variant' => s.staffVariant,
    'net_quantity' => s.staffNetQuantity,
    'quantity_unit' => s.staffQuantityUnit,
    'mrp_paise' => s.receiverMrpRupees,
    'pack_mrp_paise' => s.receiver3PackMrp,
    'is_packaged_food' => s.staffPackagedFood,
    'manufacturer' => s.staffManufacturer,
    'importer' => s.staffImporter,
    'country_of_origin' => s.staffOrigin,
    'storage_instructions' => s.staffStorageInstructions,
    'consumer_care' => s.staffConsumerCare,
    'ingredients' => s.staffIngredients,
    'nutrition' => s.staffNutrition,
    'nutrition_basis' => s.staffNutritionBasis,
    'serving_size' => s.staffServingSize,
    'allergens' => s.staffAllergens,
    'may_contain' => s.staffMayContain,
    'veg_non_veg' => s.staffVegDeclaration,
    'fssai' => 'FSSAI',
    'batch_no' => s.staffBatch,
    'manufactured_printed' =>
      '${s.staffManufactured.split(' (').first} · ${s.receiver3PrintedDate}',
    'expiry_printed' =>
      '${s.staffExpiry.split(' (').first} · ${s.receiver3PrintedDate}',
    'category_id' => s.staffProductCategory,
    'tax_classification_id' => s.staffTaxClassification,
    'label_photo' => s.receiver3Back,
    'purchase_ref' => s.staffPurchase,
    _ => field.replaceAll('_', ' '),
  };

  Widget _buildActivityTab(BuildContext context) {
    final s = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: s.staffNavActivity),
        StaffFilterPills<_ActivitySection>(
          options: [
            (value: _ActivitySection.products, label: s.receiverMySubmissions),
            (value: _ActivitySection.receipts, label: s.staffReceiptHistory),
            (value: _ActivitySection.count, label: s.staffCount),
            (value: _ActivitySection.damage, label: s.staffDamage),
            (value: _ActivitySection.queue, label: s.receiverSync),
            (value: _ActivitySection.inventory, label: s.receiverInventory),
          ],
          selected: _activitySection,
          onSelected: _selectActivity,
        ),
        const SizedBox(height: 16),
        switch (_activitySection) {
          _ActivitySection.queue => _buildQueueSection(context),
          _ActivitySection.damage => CountPanel(
            widget.scope,
            key: const ValueKey('damage'),
            damageOnly: true,
          ),
          _ActivitySection.count => CountPanel(
            widget.scope,
            key: const ValueKey('count'),
            onPendingChanged: (count) {
              if (_authorized && (_pendingCounts != count || !_countLoaded)) {
                setState(() {
                  _countLoaded = true;
                  _pendingCounts = count;
                  _emitPending();
                });
              }
            },
          ),
          _ => _buildHistorySection(context),
        },
      ],
    );
  }

  Widget _buildQueueSection(BuildContext context) {
    final s = context.l10n;
    final pendingTotal = _totalPendingSync;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StaffSubPageHeader(
          backLabel: s.staffOfflineQueue,
          onBack: () => widget.onTabSelected?.call(0),
          title: s.receiverSync,
          subtitle: s.staffSavedSecurelyHint,
        ),
        const SizedBox(height: 14),
        if (pendingTotal > 0) ...[
          StaffNoticeBanner(
            icon: Icons.wifi_off_rounded,
            title: s.staffItemsAwaitingSync(pendingTotal),
            body: s.staffSavedSecurelyHint,
            tone: StaffNoticeTone.warning,
          ),
          const SizedBox(height: 12),
        ],
        if (offlineEvidenceSupported && _pendingPhotos > 0) ...[
          Text(
            s.staffPendingPhotos(_pendingPhotos),
            style: const TextStyle(color: StaffColors.muted),
          ),
          const SizedBox(height: 8),
        ],
        if (_loaded &&
            _countLoaded &&
            pendingTotal == 0 &&
            _failure == null &&
            !_saved.any(
              (d) =>
                  d.state == DraftSyncState.conflict ||
                  d.state == DraftSyncState.review,
            ))
          StaffNoticeBanner(
            icon: Icons.cloud_done_outlined,
            title: s.receiverNoPendingUploads,
            tone: StaffNoticeTone.success,
          ),
        for (final accepted in [false, true]) ...[
          if (_saved.any(
            (item) => (item.state == DraftSyncState.accepted) == accepted,
          ))
            SectionHeader(
              title: accepted
                  ? s.receiverRecentUploads
                  : s.receiverNeedsAttention,
            ),
          for (final item in _saved.where(
            (item) => (item.state == DraftSyncState.accepted) == accepted,
          )) ...[
            StaffActionTile(
              icon: Icons.description_outlined,
              iconTone: _draftTone(item.state),
              title: item.query.barcode,
              subtitle: _draftState(item.state),
              pillTone: _draftTone(item.state),
              trailing:
                  offlineEvidenceSupported &&
                      item.server == null &&
                      item.state != DraftSyncState.conflict &&
                      item.state != DraftSyncState.review
                  ? IconButton(
                      tooltip: s.staffCaptureOfflineLabel,
                      onPressed: _busy
                          ? null
                          : () => _capture(item.key, local: true),
                      icon: const Icon(Icons.add_a_photo_outlined),
                    )
                  : null,
              onTap: _busy || item.server == null
                  ? null
                  : () => _run(() async {
                      await _open(item.server!.id);
                      if (_authorized &&
                          _failure == null &&
                          _comparison?.draft.id == item.server!.id) {
                        widget.onTabSelected?.call(1);
                      }
                    }),
            ),
            const SizedBox(height: 10),
          ],
        ],
        const SizedBox(height: 8),
        StaffNoticeBanner(
          icon: Icons.lock_outline_rounded,
          title: s.staffProtectedQueueTitle,
          body: s.receiverSyncCaution,
        ),
        const SizedBox(height: 14),
        StaffPrimaryButton(
          label: s.staffTrySyncNow,
          showIcon: false,
          isLoading: _busy,
          onPressed: _busy ? null : _sync,
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _run(_restore),
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: Text(s.staffReload),
        ),
        if (_pendingCounts > 0)
          TextButton(
            onPressed: _busy
                ? null
                : () => _selectActivity(_ActivitySection.count),
            child: Text(s.staffCount),
          ),
      ],
    );
  }

  String _submissionStatus(AppLocalizations s, DraftHistoryItem item) {
    return switch (item.draft.state) {
      'CAPTURE' => s.receiverUnfinished,
      'CORRECTION' => s.receiverNeedsChanges,
      'REVIEW' => s.receiverReadyToSubmit,
      'SUBMITTED' => switch (item.outcome) {
        'APPROVED' => s.receiverApproved,
        'REJECTED' => s.receiverRejected,
        'CORRECTION_REQUESTED' => 'Original submission - correction requested',
        _ => s.receiverSubmitted,
      },
      'ABANDONED' => s.receiverClosedDraft,
      _ => s.staffReviewRequired,
    };
  }

  Future<void> _showBins(StockLot lot) async {
    final strings = context.l10n;
    List<ReceivingChoice>? locations;
    await _run(
      () async => _apply(
        await _repository.lotBins(lot.id),
        (items) => locations = items,
      ),
    );
    if (!mounted || !_authorized || locations == null) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.receiverViewBins),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final bin in locations!)
                ListTile(title: Text(bin.label), subtitle: Text(bin.detail)),
              if (locations!.isEmpty) Text(strings.staffNoWork),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(strings.cancel),
          ),
        ],
      ),
    );
  }

  bool _canDeleteEntry(DraftHistoryItem entry) =>
      const {'CAPTURE', 'REVIEW', 'CORRECTION'}.contains(entry.draft.state) ||
      (entry.draft.state == 'SUBMITTED' && entry.outcome == null);

  Future<void> _deleteEntry(DraftHistoryItem entry) async {
    if (!_authorized || _busy || !_canDeleteEntry(entry)) return;
    final strings = context.l10n;
    if (_pendingPhotos > 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(strings.receiverDeleteSyncFirst)));
      return;
    }
    final confirmed = await showConfirmDialog(
      context,
      title: strings.receiverDeleteEntry,
      message: strings.receiverDeleteEntryConfirm(
        entry.name ?? entry.draft.barcode,
      ),
      confirmLabel: strings.receiverDeleteEntry,
      cancelLabel: strings.cancel,
    );
    if (confirmed != true || !mounted || !_authorized) return;
    await _run(() async {
      final result = await _repository.abandon(entry.draft);
      _apply(result, (_) {
        _draftHistory = _draftHistory
            ?.where((item) => item.draft.id != entry.draft.id)
            .toList();
        if (_comparison?.draft.id == entry.draft.id) _resetScanner();
      });
      if (!_authorized || !result.isOk) return;
      if (_saved.any((item) => item.server?.id == entry.draft.id)) {
        await _record(
          _saved.where((item) => item.server?.id != entry.draft.id).toList(),
        );
      }
      if (!_authorized) return;
      _apply(
        await _repository.draftHistory(),
        (items) => _draftHistory = items,
      );
      if (mounted && _authorized) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(strings.receiverEntryDeleted)));
      }
    });
  }

  Widget _buildHistorySection(BuildContext context) {
    final s = context.l10n;
    final products = _activitySection == _ActivitySection.products;
    final receipts = _activitySection == _ActivitySection.receipts;
    final activeDrafts = _draftHistory
        ?.where((entry) => entry.draft.state != 'ABANDONED')
        .toList();
    final isEmpty = products
        ? activeDrafts?.isEmpty
        : receipts
        ? _receiptHistory?.isEmpty
        : _lots?.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SectionHeader(
                title: products
                    ? s.receiverMySubmissions
                    : receipts
                    ? s.staffReceiptHistory
                    : s.receiverInventory,
              ),
            ),
            IconButton(
              tooltip: s.staffReload,
              onPressed: _busy ? null : _loadActivity,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        if (isEmpty == true) EmptyView(message: s.staffNoWork),
        if (products) ...[
          for (final entry in activeDrafts ?? <DraftHistoryItem>[]) ...[
            StaffActionTile(
              icon: Icons.description_outlined,
              title: entry.name ?? entry.draft.barcode,
              subtitle: [
                if (entry.name != null) entry.draft.barcode,
                _submissionStatus(s, entry),
              ].join(' · '),
              onTap: _busy
                  ? null
                  : () => _run(() async {
                      await _open(entry.draft.id);
                      if (_authorized &&
                          _failure == null &&
                          _comparison?.draft.id == entry.draft.id) {
                        widget.onTabSelected?.call(1);
                      }
                    }),
            ),
            if (_canDeleteEntry(entry))
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _busy ? null : () => _deleteEntry(entry),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: Text(s.receiverDeleteEntry),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            const SizedBox(height: 8),
          ],
        ] else if (receipts) ...[
          for (final entry in _receiptHistory ?? <ReceiptHistoryItem>[]) ...[
            StaffActionTile(
              icon: Icons.receipt_long_outlined,
              title: entry.supplierName ?? entry.reference ?? s.staffReceipt,
              subtitle: [
                if (entry.supplierName != null && entry.reference != null)
                  entry.reference!,
                MaterialLocalizations.of(
                  context,
                ).formatMediumDate(entry.date.toLocal()),
              ].join(' · '),
              pillLabel: s.staffReceiptCustody(entry.lots, entry.blocked),
              pillTone: entry.blocked > 0
                  ? StaffPillTone.amber
                  : StaffPillTone.mint,
            ),
            const SizedBox(height: 8),
          ],
        ] else ...[
          Text(s.receiverInventoryLimited),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: _inventorySearch,
            textInputAction: TextInputAction.search,
            maxLength: 100,
            decoration: InputDecoration(
              labelText: s.receiverSearchInventory,
              prefixIcon: const Icon(Icons.search),
            ),
            onChanged: (value) => _inventorySearch = value,
            onFieldSubmitted: (_) => _loadActivity(),
          ),
          TextButton.icon(
            onPressed: _busy ? null : _loadActivity,
            icon: const Icon(Icons.search),
            label: Text(s.receiverSearchInventory),
          ),
          StaffFilterPills<int>(
            options: [
              (value: 0, label: s.receiverAllBatches),
              (value: 1, label: s.receiverHeldBatches),
              (value: 2, label: s.receiverExpiryBatches),
            ],
            selected: _inventoryFilter,
            onSelected: (value) => setState(() => _inventoryFilter = value),
          ),
          const SizedBox(height: 12),
          for (final lot in (_lots ?? <StockLot>[]).where(
            (lot) =>
                _inventoryFilter == 0 ||
                (_inventoryFilter == 1 && (lot.held || lot.blocked > 0)) ||
                (_inventoryFilter == 2 && lot.expiry != null),
          )) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (lot.imageUrl != null)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.network(
                              lot.imageUrl!,
                              width: 64,
                              height: 64,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const StaffIconBadge(
                                Icons.inventory_2_outlined,
                              ),
                            ),
                          )
                        else
                          const StaffIconBadge(Icons.inventory_2_outlined),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                lot.name ?? '${s.staffBatch}: ${lot.batch}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                [
                                  if (lot.pack != null) lot.pack!,
                                  '${s.staffBatch}: ${lot.batch}',
                                ].join(' · '),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    StaffStatusPill(
                      lot.held
                          ? s.receiverHeld
                          : switch (lot.status) {
                              'LIVE' => s.receiverLive,
                              'EXPIRED' => s.receiverExpired,
                              'REJECTED' => s.receiverRejectedLot,
                              'HELD' => s.receiverOnHold,
                              _ => s.receiverPending,
                            },
                      tone: lot.held || lot.blocked > 0
                          ? StaffPillTone.amber
                          : StaffPillTone.neutral,
                    ),
                    const SizedBox(height: 12),
                    StaffKeyValueCard(
                      rows: [
                        (label: s.receiverPhysical, value: '${lot.physical}'),
                        (label: s.receiverSellable, value: '${lot.sellable}'),
                        (label: s.receiverAvailable, value: '${lot.available}'),
                        (label: s.receiverOnHold, value: '${lot.blocked}'),
                        (label: s.receiverReserved, value: '${lot.reserved}'),
                        (label: s.receiverPicked, value: '${lot.picked}'),
                        if (lot.expiry != null)
                          (label: s.receiverExpiry, value: lot.expiry!),
                        if (lot.originalBin != null)
                          (
                            label: s.receiverOriginalBin,
                            value: lot.originalBin!,
                          ),
                      ],
                    ),
                    TextButton.icon(
                      onPressed: _busy ? null : () => _showBins(lot),
                      icon: const Icon(Icons.location_on_outlined),
                      label: Text(s.receiverViewBins),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }
}

class _ReceiverGridTile extends StatelessWidget {
  const _ReceiverGridTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tint,
    required this.accent,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color tint;
  final Color accent;
  final VoidCallback? onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(
        color: highlighted
            ? Color.alphaBlend(accent.withValues(alpha: 0.17), tint)
            : StaffColors.border,
      ),
    );
    return Opacity(
      opacity: onTap == null ? 0.62 : 1,
      child: Material(
        color: highlighted
            ? Color.lerp(Colors.white, tint, 0.55)
            : Colors.white,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        elevation: 1,
        shadowColor: const Color(0x1826216a),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: tint,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(icon, color: accent, size: 23),
                    ),
                    const Spacer(),
                    Icon(Icons.arrow_forward_rounded, color: accent, size: 17),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  style: const TextStyle(
                    color: StaffColors.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: StaffColors.muted,
                    fontSize: 12.5,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
