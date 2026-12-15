import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/providers/core_providers.dart';
import 'package:white_cloud_staff/core/theme/app_theme.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/home/presentation/operation_dialog.dart';
import 'package:white_cloud_staff/features/receiving/data/http_stock_count.dart';
import 'package:white_cloud_staff/features/receiving/data/offline_evidence.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/features/receiving/domain/stock_count.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receipt_form.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receiving_providers.dart';
import 'package:white_cloud_staff/features/receiving/presentation/stock_location_picker.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

final stockCountProvider = Provider.autoDispose
    .family<StockCountRepository, StaffScope>((ref, scope) {
      final repo = HttpStockCount(ref.watch(staffApiProvider), scope.storeId);
      ref.onDispose(repo.cancelReads);
      return repo;
    });

final countStoreProvider = Provider.autoDispose
    .family<LocalCountStore, StaffScope>((ref, scope) {
      final api = ref.watch(staffApiProvider);
      return LocalCountStore(
        ref.watch(secureStoreProvider),
        origin: api.dio.options.baseUrl,
        staff: scope.staffId,
        store: scope.storeId,
      );
    });

class CountPanel extends ConsumerStatefulWidget {
  const CountPanel(
    this.scope, {
    this.onPendingChanged,
    this.damageOnly = false,
    super.key,
  });

  final StaffScope scope;
  final bool damageOnly;
  final ValueChanged<int>? onPendingChanged;

  @override
  ConsumerState<CountPanel> createState() => _CountPanelState();
}

class _CountPanelState extends ConsumerState<CountPanel> {
  CountSession? _session;
  PendingCount? _pending;
  Failure? _failure;
  String? _damageReference;
  ({
    SelectedLocation location,
    int quantity,
    String reason,
    String evidence,
    int revision,
    String key,
  })?
  _damagePending;
  bool _damageDefiniteFailure = false;
  bool _busy = false;
  bool _loaded = false;
  final Map<String, TextEditingController> _quantityEditors = {};
  final Map<String, TextEditingController> _lineNotes = {};
  final Map<String, TextEditingController> _lineEvidence = {};

  StockCountRepository get _repo => ref.read(stockCountProvider(widget.scope));
  LocalCountStore get _store => ref.read(countStoreProvider(widget.scope));

  bool get _authorized =>
      mounted &&
      ref.read(selectedGrantProvider) ==
          (role: StaffRole.receiver, storeId: widget.scope.storeId) &&
      ref.read(authControllerProvider).asData?.value?.id ==
          widget.scope.staffId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _run(widget.damageOnly ? _restoreDamage : _restore);
    });
  }

  @override
  void dispose() {
    for (final c in _quantityEditors.values) {
      c.dispose();
    }
    for (final c in _lineNotes.values) {
      c.dispose();
    }
    for (final c in _lineEvidence.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _notifyPending(PendingCount? count) {
    final retryable = const {
      DraftSyncState.local,
      DraftSyncState.pending,
      DraftSyncState.failed,
    }.contains(count?.state);
    widget.onPendingChanged?.call(retryable ? 1 : 0);
  }

  Future<void> _restore() async => _apply(await _store.read(), (count) {
    _pending = count;
    _loaded = true;
    _notifyPending(count);
  });

  Future<void> _run(Future<void> Function() operation) async {
    if (!_authorized || _busy) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await operation();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _apply<T>(Result<T> result, ValueChanged<T> onSuccess) {
    if (!_authorized) return false;
    setState(
      () => result.when(ok: onSuccess, err: (failure) => _failure = failure),
    );
    return result.isOk;
  }

  void _initLineEditors(CountSession session) {
    for (final line in session.lines) {
      _quantityEditors.putIfAbsent(
        line.id,
        () => TextEditingController(text: line.observed?.toString() ?? ''),
      );
      _lineNotes.putIfAbsent(line.id, TextEditingController.new);
      _lineEvidence.putIfAbsent(line.id, TextEditingController.new);
    }
  }

  Future<void> _open() async {
    final s = context.l10n;
    final input = await requestFields(context, s.staffCount, [
      field(s.staffCountReference, error: identifier(context)),
    ]);
    if (input == null || !_authorized) return;
    await _run(
      () async => _apply(await _repo.get(input.first), (session) {
        _session = session;
        _initLineEditors(session);
      }),
    );
  }

  Future<void> _create() async {
    if (_busy || !_authorized || !_loaded || _hasUnresolvedCount) return;
    final location = await chooseStockLocation(
      context,
      ref.read(receivingProvider(widget.scope)),
      () => _authorized,
    );
    if (location == null || !_authorized) return;
    await _run(
      () async => _apply(
        await _repo.create([(lot: location.lot, bin: location.bin)]),
        (session) {
          _session = session;
          _initLineEditors(session);
        },
      ),
    );
  }

  bool get _hasUnresolvedCount =>
      _pending != null &&
      _pending!.state != DraftSyncState.accepted &&
      !(_pending!.state == DraftSyncState.review &&
          const {'STALE', 'RECOUNT_REQUIRED'}.contains(_pending!.review));

  Future<void> _saveInline(CountSession session) async {
    final checkOptional = identifier(context, optional: true);
    final submitted = <CountObservation>[];
    for (final line in session.lines) {
      final count = int.tryParse(_quantityEditors[line.id]?.text.trim() ?? '');
      if (count == null || count < 0 || count > 2147483647) {
        setState(
          () => _failure = const ServerFailure(code: 'COUNT_QUANTITY_REQUIRED'),
        );
        return;
      }
      final note = _lineNotes[line.id]?.text.trim() ?? '';
      final evidenceText = _lineEvidence[line.id]?.text.trim() ?? '';
      if (checkOptional(evidenceText).isNotEmpty ||
          (count != line.expected && note.isEmpty && evidenceText.isEmpty)) {
        setState(() => _failure = const ServerFailure(statusCode: 422));
        return;
      }
      submitted.add((
        line: line.id,
        revision: line.revision,
        quantity: count,
        at: DateTime.now(),
        remarks: optionalText(note),
        evidence: optionalText(evidenceText),
      ));
    }
    if (!_authorized || submitted.isEmpty || _hasUnresolvedCount) return;
    await _run(() async {
      final count = (
        session: session.id,
        key: newDraftKey(),
        observations: submitted,
        state: DraftSyncState.local,
        attempts: 0,
        review: null as String?,
      );
      _apply(await _store.save(count), (_) {
        _pending = count;
        _notifyPending(count);
      });
    });
    if (_pending case final saved?
        when _authorized &&
            _failure == null &&
            saved.state == DraftSyncState.local) {
      await _sync(saved);
    }
  }

  Future<void> _sync(PendingCount count) => _run(() async {
    final pending = (
      session: count.session,
      key: count.key,
      observations: count.observations,
      state: DraftSyncState.pending,
      attempts: count.attempts + 1,
      review: count.review,
    );
    if (!_apply(await _store.save(pending), (_) {
          _pending = pending;
          _notifyPending(pending);
        }) ||
        !_authorized) {
      return;
    }
    final result = await _repo.submit(pending);
    if (!_authorized) return;
    final failure = result.failureOrNull;
    final accepted = result.valueOrNull;
    final state = switch (failure) {
      null =>
        accepted?.review == 'STALE'
            ? DraftSyncState.review
            : DraftSyncState.accepted,
      ServerFailure(statusCode: 409) => DraftSyncState.conflict,
      ServerFailure(statusCode: 403 || 404 || 422) => DraftSyncState.review,
      _ => DraftSyncState.failed,
    };
    final saved = (
      session: pending.session,
      key: pending.key,
      observations: pending.observations,
      state: state,
      attempts: pending.attempts,
      review: accepted?.review,
    );
    if (_apply(await _store.save(saved), (_) {
      _pending = saved;
      _notifyPending(saved);
    })) {
      _apply(result, (value) {
        _session = value;
        _initLineEditors(value);
      });
    }
  });

  Future<void> _resumeCount() async {
    final pending = _pending;
    if (pending == null) {
      await _open();
      return;
    }
    await _run(
      () async => _apply(await _repo.get(pending.session), (session) {
        _session = session;
        _initLineEditors(session);
        for (final observation in pending.observations) {
          _quantityEditors[observation.line]?.text = observation.quantity
              .toString();
          _lineNotes[observation.line]?.text = observation.remarks ?? '';
          _lineEvidence[observation.line]?.text = observation.evidence ?? '';
        }
      }),
    );
  }

  String get _damageKey =>
      'white-cloud.staff.damage.${sha256.convert(utf8.encode(jsonEncode([ref.read(staffApiProvider).dio.options.baseUrl, widget.scope.staffId, widget.scope.storeId])))}';

  Future<void> _restoreDamage() async {
    try {
      final raw = await ref.read(secureStoreProvider).read(_damageKey);
      if (!_authorized) return;
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        setState(
          () => _damagePending = (
            location: (
              lot: data['lot'] as String,
              bin: data['bin'] as String,
              title: data['title'] as String,
              binName: data['binName'] as String,
            ),
            quantity: data['quantity'] as int,
            reason: data['reason'] as String,
            evidence: data['evidence'] as String,
            revision: data['revision'] as int,
            key: data['key'] as String,
          ),
        );
      }
      setState(() => _loaded = true);
    } on Exception {
      if (_authorized) setState(() => _failure = const CacheFailure());
    }
  }

  Future<void> _persistDamage() async {
    final draft = _damagePending;
    if (draft == null || !_authorized) return;
    try {
      await ref
          .read(secureStoreProvider)
          .write(
            _damageKey,
            jsonEncode({
              'lot': draft.location.lot,
              'bin': draft.location.bin,
              'title': draft.location.title,
              'binName': draft.location.binName,
              'quantity': draft.quantity,
              'reason': draft.reason,
              'evidence': draft.evidence,
              'revision': draft.revision,
              'key': draft.key,
            }),
          );
    } on Exception {
      if (_authorized) setState(() => _failure = const CacheFailure());
    }
  }

  Future<void> _sendDamage() async {
    final draft = _damagePending;
    if (draft == null) return;
    await _run(() async {
      await _persistDamage();
      if (!_authorized || _failure != null) return;
      final result = await _repo.reportDamage(
        lot: draft.location.lot,
        bin: draft.location.bin,
        quantity: draft.quantity,
        reason: draft.reason,
        evidence: draft.evidence,
        revision: draft.revision,
        key: draft.key,
      );
      if (!_authorized) return;
      if (result.valueOrNull case final id?) {
        try {
          await ref.read(secureStoreProvider).delete(_damageKey);
          if (_authorized) {
            setState(() {
              _damageReference = id;
              _damagePending = null;
              _damageDefiniteFailure = false;
            });
          }
        } on Exception {
          if (_authorized) setState(() => _failure = const CacheFailure());
        }
      } else {
        _apply(result, (_) {});
        final failure = result.failureOrNull;
        if (_authorized) {
          setState(
            () => _damageDefiniteFailure =
                failure is ServerFailure &&
                const {400, 409, 422}.contains(failure.statusCode),
          );
        }
      }
    });
  }

  Future<void> _discardRejectedDamage() async {
    if (!_authorized || !_damageDefiniteFailure) return;
    final s = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: s.receiverDiscardRejected,
      message: s.receiverDiscardRejectedHint,
      confirmLabel: s.receiverDiscardRejected,
      cancelLabel: s.cancel,
    );
    if (!confirmed || !_authorized) return;
    await _run(() async {
      try {
        await ref.read(secureStoreProvider).delete(_damageKey);
        if (_authorized) {
          setState(() {
            _damagePending = null;
            _damageDefiniteFailure = false;
          });
        }
      } on Exception {
        if (_authorized) setState(() => _failure = const CacheFailure());
      }
    });
  }

  Future<void> _damage() async {
    if (!_authorized || _busy || !_loaded) return;
    if (_damagePending != null) {
      await _sendDamage();
      return;
    }
    final s = context.l10n;
    final location = await chooseStockLocation(
      context,
      ref.read(receivingProvider(widget.scope)),
      () => _authorized,
    );
    if (location == null || !mounted || !_authorized) return;
    final values = await showDialog<List<String>>(
      context: context,
      builder: (_) => _DamageDetailsDialog(location: location),
    );
    if (values == null || !mounted || !_authorized) return;
    final source = await showDialog<ImageSource>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(s.receiverAddPhoto),
        children: [
          if (offlineEvidenceSupported)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, ImageSource.camera),
              child: Text(s.receiverNewPhoto),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, ImageSource.gallery),
            child: Text(s.receiverGalleryPhoto),
          ),
        ],
      ),
    );
    if (source == null || !mounted || !_authorized) return;
    final confirmed = await showConfirmDialog(
      context,
      title: s.staffDamage,
      message:
          '${location.title} · ${location.binName}\n${s.staffQuantity}: ${values[0]}\n${values[1]}',
      confirmLabel: s.staffConfirm,
      cancelLabel: s.cancel,
    );
    if (!confirmed || !_authorized) return;
    await _run(() async {
      XFile? photo;
      try {
        photo = await ImagePicker().pickImage(source: source, maxWidth: 2400);
        if (photo == null || !_authorized) return;
        final size = await photo.length();
        final name = photo.name.toLowerCase();
        final mime = name.endsWith('.png')
            ? 'image/png'
            : name.endsWith('.jpg') || name.endsWith('.jpeg')
            ? 'image/jpeg'
            : null;
        if (!_authorized) return;
        if (mime == null || size <= 0 || size > OfflineEvidence.maxBytes) {
          setState(
            () => _failure = const ServerFailure(code: 'LABEL_FILE_INVALID'),
          );
          return;
        }
        final bytes = await photo.readAsBytes();
        if (!_authorized) return;
        final revision = await _repo.damageRevision(location.lot);
        if (!_apply(revision, (_) {}) || !_authorized) return;
        final uploaded = await ref
            .read(receivingProvider(widget.scope))
            .upload(bytes, mime, 'LOT');
        if (_apply(
              uploaded,
              (id) => _damagePending = (
                location: location,
                quantity: int.parse(values[0]),
                reason: values[1],
                evidence: id,
                revision: revision.valueOrNull!,
                key: newDraftKey(),
              ),
            ) &&
            _authorized) {
          await _persistDamage();
        }
      } on Exception {
        if (_authorized) setState(() => _failure = const CacheFailure());
      } finally {
        if (photo != null &&
            source == ImageSource.camera &&
            offlineEvidenceSupported) {
          try {
            await clearCameraTemporaryFile(photo.path);
          } on Exception {
            if (_authorized) setState(() => _failure = const CacheFailure());
          }
        }
      }
    });
    if (_authorized && _failure == null) await _sendDamage();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(stockCountProvider(widget.scope));
    ref.watch(countStoreProvider(widget.scope));
    ref.watch(receivingProvider(widget.scope));
    final s = context.l10n;
    final count = _session;
    final pending = _pending;
    final retryable = const {
      DraftSyncState.local,
      DraftSyncState.pending,
      DraftSyncState.failed,
    }.contains(pending?.state);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.damageOnly ? s.staffDamage : s.staffCount,
          style: const TextStyle(
            color: StaffColors.ink,
            fontSize: 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          widget.damageOnly ? s.receiverDamageHint : s.staffCountBinSubtitle,
          style: const TextStyle(color: StaffColors.muted, fontSize: 13.5),
        ),
        const SizedBox(height: 14),
        if (_busy)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: LinearProgressIndicator(semanticsLabel: s.staffSyncing),
          ),
        if (_failure case final failure?) ...[
          Semantics(
            liveRegion: true,
            child: StaffNoticeBanner(
              icon: Icons.error_outline_rounded,
              title:
                  failure is ServerFailure &&
                      failure.code == 'COUNT_QUANTITY_REQUIRED'
                  ? s.receiverCountQuantityRequired
                  : failure.localizedMessage(context),
              tone: StaffNoticeTone.danger,
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (widget.damageOnly) ...[
          StaffPrimaryButton(
            label: _damagePending == null
                ? s.receiverSelectBatch
                : s.receiverRetryDamage,
            icon: Icons.report_problem_outlined,
            isLoading: _busy,
            onPressed: _busy || !_loaded ? null : _damage,
          ),
          if (!_loaded)
            TextButton(
              onPressed: _busy ? null : () => _run(_restoreDamage),
              child: Text(s.staffReload),
            ),
          if (_damagePending case final draft?)
            StaffKeyValueCard(
              rows: [
                (label: s.staffLot, value: draft.location.title),
                (label: s.staffBin, value: draft.location.binName),
                (label: s.staffQuantity, value: '${draft.quantity}'),
                (label: s.staffReason, value: draft.reason),
              ],
            ),
          if (_damageDefiniteFailure)
            TextButton(
              onPressed: _busy ? null : _discardRejectedDamage,
              child: Text(s.receiverDiscardRejected),
            ),
          Text(s.receiverRetryDamageHint),
          if (_damageReference != null)
            StaffNoticeBanner(
              icon: Icons.check_circle_outline,
              title: s.receiverDamageRecorded,
              body: s.receiverDamageRecordedHint,
              tone: StaffNoticeTone.success,
            ),
        ] else ...[
          StaffPrimaryButton(
            label: s.receiverStartCount,
            icon: Icons.fact_check_outlined,
            isLoading: _busy,
            onPressed: _busy || !_loaded || _hasUnresolvedCount
                ? null
                : _create,
          ),
          if (pending != null)
            TextButton(
              onPressed: _busy ? null : _resumeCount,
              child: Text(s.receiverResumeCount),
            ),
          if (_hasUnresolvedCount) Text(s.receiverCountNeedsReview),
          ExpansionTile(
            title: Text(s.receiverAdvanced),
            children: [
              TextButton(
                onPressed: _busy ? null : _open,
                child: Text(s.staffCountReference),
              ),
            ],
          ),
          if (pending != null) ...[
            const SizedBox(height: 14),
            StaffActionTile(
              icon: Icons.sync_rounded,
              iconTone: retryable ? StaffPillTone.amber : StaffPillTone.mint,
              title: '${s.staffCount} · ${pending.observations.length}',
              subtitle: s.receiverResumeCount,
              pillLabel: switch (pending.state) {
                DraftSyncState.accepted => s.receiverSynced,
                DraftSyncState.review => s.staffReviewRequired,
                DraftSyncState.conflict => s.staffConflict,
                DraftSyncState.failed => s.staffSyncFailed,
                _ => s.staffPendingUpload,
              },
              pillTone: retryable ? StaffPillTone.amber : StaffPillTone.mint,
            ),
            if (retryable) ...[
              const SizedBox(height: 10),
              StaffPrimaryButton(
                label: s.staffSync,
                isLoading: _busy,
                onPressed: _loaded && !_busy ? () => _sync(pending) : null,
              ),
            ],
          ],
          if (count != null) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const StaffIconBadge(
                      Icons.inventory_2_outlined,
                      tone: StaffPillTone.mint,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${s.staffCount} · ${switch (count.review) {
                              'PENDING' => s.staffReviewRequired,
                              'STALE' || 'RECOUNT_REQUIRED' => s.staffRecount,
                              'REVIEWED' => s.receiverReviewedCount,
                              _ => s.receiverUnfinished,
                            }}',
                            style: const TextStyle(
                              color: StaffColors.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s.staffObservationOnlyTitle,
                            style: const TextStyle(
                              color: StaffColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final line in count.lines) ...[
              _CountLineStepperCard(
                line: line,
                quantityController: _quantityEditors[line.id]!,
                noteController: _lineNotes[line.id]!,
                evidenceController: _lineEvidence[line.id]!,
                enabled:
                    !_busy &&
                    count.actor == widget.scope.staffId &&
                    count.review == null &&
                    !_hasUnresolvedCount,
              ),
              const SizedBox(height: 12),
            ],
            StaffNoticeBanner(
              icon: Icons.verified_user_outlined,
              title: s.staffObservationOnlyTitle,
              body: s.staffObservationOnlyBody,
            ),
            if (count.actor == widget.scope.staffId &&
                count.review == null &&
                !_hasUnresolvedCount) ...[
              const SizedBox(height: 14),
              StaffPrimaryButton(
                label: s.staffSubmitObservation,
                isLoading: _busy,
                onPressed: _busy || !_loaded ? null : () => _saveInline(count),
              ),
            ],
            if (const {'STALE', 'RECOUNT_REQUIRED'}.contains(count.review)) ...[
              const SizedBox(height: 14),
              StaffPrimaryButton(
                label: s.staffRecount,
                isLoading: _busy,
                onPressed: _busy || retryable
                    ? null
                    : () => _run(
                        () async => _apply(
                          await _repo.create(
                            count.lines.map((line) => line.location).toList(),
                            recount: count.id,
                          ),
                          (value) {
                            _session = value;
                            _initLineEditors(value);
                          },
                        ),
                      ),
              ),
            ],
          ],
        ],
      ],
    );
  }
}

class _CountLineStepperCard extends StatelessWidget {
  const _CountLineStepperCard({
    required this.line,
    required this.quantityController,
    required this.noteController,
    required this.evidenceController,
    required this.enabled,
  });

  final CountLine line;
  final TextEditingController quantityController;
  final TextEditingController noteController;
  final TextEditingController evidenceController;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const StaffIconBadge(Icons.inventory_2_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        line.productName ?? s.staffLot,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: StaffColors.ink,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        '${line.batch ?? s.staffBatch} · ${s.staffObserved}: ${line.observed ?? '—'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: StaffColors.muted,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StaffStatusPill(
                  '${s.staffBin} ${line.binCode ?? s.receiverUnknownLocation}',
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              s.staffUnitsCounted,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: StaffColors.muted,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: quantityController,
              enabled: enabled,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: s.staffUnitsCounted,
                hintText: '0',
              ),
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: noteController,
              enabled: enabled,
              decoration: InputDecoration(
                labelText: s.staffObservationNote,
                hintText: s.staffRemarks,
              ),
            ),
            const SizedBox(height: 10),
            ExpansionTile(
              title: Text(s.receiverAdvanced),
              children: [
                TextField(
                  controller: evidenceController,
                  enabled: enabled,
                  decoration: InputDecoration(
                    labelText: s.staffApprovedEvidenceId,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DamageDetailsDialog extends StatefulWidget {
  const _DamageDetailsDialog({required this.location});
  final SelectedLocation location;
  @override
  State<_DamageDetailsDialog> createState() => _DamageDetailsDialogState();
}

class _DamageDetailsDialogState extends State<_DamageDetailsDialog> {
  final _form = GlobalKey<FormState>();
  final _quantity = TextEditingController();
  final _other = TextEditingController();
  String? _reason;
  @override
  void dispose() {
    _quantity.dispose();
    _other.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    final choices = [
      ('PACKAGING', s.receiver3DamagePackaging, Icons.inventory_2_outlined),
      ('LEAKAGE', s.receiver3DamageLeak, Icons.water_drop_outlined),
      ('EXPIRED', s.receiver3DamageExpired, Icons.event_busy_outlined),
      ('BROKEN', s.receiver3DamageBroken, Icons.broken_image_outlined),
      ('SEAL', s.receiver3DamageSeal, Icons.shield_outlined),
      ('OTHER', s.receiver3Other, Icons.more_horiz),
    ];
    return AlertDialog(
      scrollable: true,
      title: Text(s.staffDamage),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${widget.location.title} · ${widget.location.binName}'),
              const SizedBox(height: 12),
              ReceivingQuantityInput(
                controller: _quantity,
                label: s.staffQuantity,
                enabled: true,
                validator: (raw) {
                  final error = units(context, maximum: 1000000)(
                    raw?.trim() ?? '',
                  );
                  return error.isEmpty ? null : error;
                },
              ),
              const SizedBox(height: 14),
              Text(s.receiver3DamageReason),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final (key, label, icon) in choices)
                    ChoiceChip(
                      avatar: Icon(icon, size: 17),
                      label: Text(label),
                      selected: _reason == key,
                      onSelected: (selected) =>
                          setState(() => _reason = selected ? key : null),
                    ),
                ],
              ),
              if (_reason == 'OTHER')
                TextFormField(
                  controller: _other,
                  maxLength: 160,
                  maxLines: 2,
                  decoration: InputDecoration(labelText: s.staffReason),
                  validator: (raw) => (raw?.trim().length ?? 0) < 3
                      ? s.staffInvalidInput
                      : null,
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: _reason == null
              ? null
              : () {
                  if (!_form.currentState!.validate()) return;
                  final reason = _reason == 'OTHER'
                      ? _other.text.trim()
                      : choices.firstWhere((choice) => choice.$1 == _reason).$2;
                  Navigator.pop(context, [_quantity.text.trim(), reason]);
                },
          child: Text(s.receiverAddPhoto),
        ),
      ],
    );
  }
}
