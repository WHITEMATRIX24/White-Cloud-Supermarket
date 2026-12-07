import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/providers/core_providers.dart';
import 'package:white_cloud_staff/core/theme/app_spacing.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/home/presentation/operation_dialog.dart';
import 'package:white_cloud_staff/features/receiving/data/http_stock_count.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/features/receiving/domain/stock_count.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receiving_providers.dart';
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
  const CountPanel(this.scope, {super.key});
  final StaffScope scope;

  @override
  ConsumerState<CountPanel> createState() => _CountPanelState();
}

class _CountPanelState extends ConsumerState<CountPanel> {
  CountSession? _session;
  PendingCount? _pending;
  Failure? _failure;
  String? _damageReference;
  bool _busy = false;
  bool _loaded = false;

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
      if (mounted) _run(_restore);
    });
  }

  Future<void> _restore() async => _apply(await _store.read(), (count) {
    _pending = count;
    _loaded = true;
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

  Future<void> _open() async {
    final s = context.l10n;
    final input = await requestFields(context, s.staffCount, [
      field(s.staffCountReference, error: identifier(context)),
    ]);
    if (input == null || !_authorized) return;
    await _run(
      () async =>
          _apply(await _repo.get(input.first), (session) => _session = session),
    );
  }

  Future<void> _create() async {
    final s = context.l10n;
    final check = identifier(context);
    final values = await requestFields(context, s.staffCount, [
      field(s.staffLot, error: check),
      field(s.staffBin, error: check),
    ]);
    if (values == null || !_authorized) return;
    await _run(
      () async => _apply(
        await _repo.create([(lot: values[0], bin: values[1])]),
        (session) => _session = session,
      ),
    );
  }

  Future<void> _save(CountSession session) async {
    final s = context.l10n;
    final submitted = <CountObservation>[];
    for (final line in session.lines) {
      final values = await requestFields(context, s.staffCount, [
        field(
          '${s.staffObserved} · ${line.location.bin}',
          error: units(context, minimum: 0),
          numeric: true,
        ),
        field(s.staffRemarks, error: (_) => ''),
        field(
          s.staffApprovedEvidenceId,
          error: identifier(context, optional: true),
        ),
      ]);
      if (values == null || !_authorized) return;
      final count = int.parse(values[0]);
      if (count != line.expected && values[1].isEmpty && values[2].isEmpty) {
        setState(() => _failure = const ServerFailure(statusCode: 422));
        return;
      }
      submitted.add((
        line: line.id,
        revision: line.revision,
        quantity: count,
        at: DateTime.now(),
        remarks: optionalText(values[1]),
        evidence: optionalText(values[2]),
      ));
    }
    if (!_authorized || submitted.isEmpty) return;
    await _run(() async {
      final count = (
        session: session.id,
        key: newDraftKey(),
        observations: submitted,
        state: DraftSyncState.local,
        attempts: 0,
        review: null as String?,
      );
      _apply(await _store.save(count), (_) => _pending = count);
    });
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
    if (!_apply(await _store.save(pending), (_) => _pending = pending) ||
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
    if (_apply(await _store.save(saved), (_) => _pending = saved)) {
      _apply(result, (value) => _session = value);
    }
  });

  Future<void> _damage() async {
    final s = context.l10n;
    final check = identifier(context);
    final values = await requestFields(context, s.staffDamage, [
      field(s.staffLot, error: check),
      field(s.staffBin, error: check),
      field(s.staffQuantity, error: units(context), numeric: true),
      field(s.staffApprovedEvidenceId, error: check),
      field(s.staffReason),
    ]);
    if (values == null || !_authorized) return;
    await _run(
      () async => _apply(
        await _repo.reportDamage(
          lot: values[0],
          bin: values[1],
          quantity: int.parse(values[2]),
          evidence: values[3],
          reason: values[4],
        ),
        (id) => _damageReference = id,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(stockCountProvider(widget.scope));
    ref.watch(countStoreProvider(widget.scope));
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
        SectionHeader(title: s.staffCount),
        if (_busy) LinearProgressIndicator(semanticsLabel: s.staffSyncing),
        if (_failure case final failure?)
          Text(failure.localizedMessage(context)),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            TextButton(
              onPressed: _busy ? null : _create,
              child: Text(s.staffCount),
            ),
            TextButton(
              onPressed: _busy ? null : _open,
              child: Text(s.staffCountReference),
            ),
            TextButton(
              onPressed: _busy ? null : _damage,
              child: Text(s.staffDamage),
            ),
            if (!_loaded)
              TextButton(
                onPressed: _busy ? null : () => _run(_restore),
                child: Text(s.staffReload),
              ),
          ],
        ),
        if (_damageReference case final id?) SelectableText(id),
        if (pending != null)
          Card(
            child: ListTile(
              title: Text(pending.session),
              subtitle: Text(switch (pending.state) {
                DraftSyncState.local => s.staffLocalDraft,
                DraftSyncState.pending =>
                  _busy ? s.staffSyncing : s.staffPendingUpload,
                DraftSyncState.accepted => s.staffAccepted,
                DraftSyncState.conflict => s.staffConflict,
                DraftSyncState.failed => s.staffSyncFailed,
                DraftSyncState.review => s.staffReviewRequired,
              }),
              trailing: TextButton(
                onPressed: _busy || !retryable ? null : () => _sync(pending),
                child: Text(s.staffSync),
              ),
            ),
          ),
        if (count != null) ...[
          SelectableText(count.id),
          if (count.review case final state?) BrandStatus(state),
          for (final line in count.lines)
            ListTile(
              title: Text(line.location.lot),
              subtitle: Text(line.location.bin),
              trailing: Text('${line.observed ?? '—'} / ${line.expected}'),
            ),
          if (count.actor == widget.scope.staffId &&
              count.review == null &&
              (!retryable || pending == null))
            TextButton(
              onPressed: _busy || !_loaded ? null : () => _save(count),
              child: Text(s.staffSaveDraft),
            ),
          if (const {'STALE', 'RECOUNT_REQUIRED'}.contains(count.review))
            TextButton(
              onPressed: _busy || retryable
                  ? null
                  : () => _run(
                      () async => _apply(
                        await _repo.create(
                          count.lines.map((line) => line.location).toList(),
                          recount: count.id,
                        ),
                        (value) => _session = value,
                      ),
                    ),
              child: Text(s.staffRecount),
            ),
        ],
      ],
    );
  }
}
