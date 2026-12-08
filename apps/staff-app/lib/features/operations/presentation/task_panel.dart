import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/theme/app_spacing.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/home/presentation/barcode_camera.dart';
import 'package:white_cloud_staff/features/home/presentation/operation_dialog.dart';
import 'package:white_cloud_staff/features/operations/domain/work.dart';
import 'package:white_cloud_staff/features/operations/presentation/bag_label.dart';
import 'package:white_cloud_staff/features/operations/presentation/work_providers.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

class TaskPanel extends ConsumerStatefulWidget {
  const TaskPanel(this.scope, {super.key});
  final StaffScope scope;

  @override
  ConsumerState<TaskPanel> createState() => _TaskPanelState();
}

class _TaskPanelState extends ConsumerState<TaskPanel> {
  WorkQueue? _queue;
  List<TaskSummary>? _tasks;
  String? _task;
  PickWork? _pick;
  RiderWork? _delivery;
  List<ReturnReviewLine> _returnReview = [];
  List<ShortPick> _shortages = [];
  List<UnpickWork> _unpick = [];
  List<RiderSettlement>? _settlements;
  DeliveryChallenge? _challenge;
  UpiSession? _upi;
  Failure? _failure;
  bool _busy = false;
  Future<void> Function()? _uncertain;

  bool get _blocked => _busy || _uncertain != null;

  StaffRole get _role => widget.scope.role;
  WorkRepository get _repo => ref.read(workRepositoryProvider(widget.scope));

  bool get _authorized {
    if (!mounted) return false;
    final grant = ref.read(selectedGrantProvider);
    final scope = widget.scope;
    return grant?.role == scope.role &&
        grant?.storeId == scope.storeId &&
        ref.read(authControllerProvider).asData?.value?.id == scope.staffId;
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

  bool _apply<T>(Result<T> result, ValueChanged<T> apply) {
    if (!_authorized) return false;
    setState(
      () => result.when(ok: apply, err: (failure) => _failure = failure),
    );
    return result.isOk;
  }

  Future<void> _list(WorkQueue queue) => _run(() async {
    _settlements = null;
    _queue = queue;
    _select(null);
    _tasks = null;
    _apply(await _repo.queue(queue), (tasks) => _tasks = tasks);
  });

  void _select(String? task) {
    _task = task;
    _pick = null;
    _delivery = null;
    _returnReview = [];
    _shortages = [];
    _unpick = [];
    _challenge = null;
    _upi = null;
  }

  Future<void> _reload() async {
    final task = _task;
    if (task == null) return;
    if (_queue == WorkQueue.picks) {
      _pick = null;
      if (!_apply(await _repo.pick(task), (work) => _pick = work) ||
          !_authorized) {
        return;
      }
      _apply(await _repo.shortages(task), (work) => _shortages = work);
      if (_role == StaffRole.picker && _authorized) {
        _apply(await _repo.unpick(task), (work) => _unpick = work);
      }
    } else {
      final previousAttempt = _delivery?.attempt;
      _delivery = null;
      _apply(await _repo.delivery(task), (work) {
        _delivery = work;
        if (work.attempt != previousAttempt ||
            work.task.state != 'OUT_FOR_DELIVERY') {
          _challenge = null;
          _upi = null;
        }
      });
      if (_role == StaffRole.manager &&
          _authorized &&
          (_delivery?.bagsReturned ?? 0) > 0) {
        _apply(
          await _repo.returnReview(task),
          (items) => _returnReview = items,
        );
      }
    }
  }

  Future<void> _command<T>(
    Future<Result<T>> Function() run,
    ValueChanged<T> apply, {
    bool retryUncertain = true,
  }) => _run(() async {
    final result = await run();
    _apply(result, apply);
    if (!_authorized) return;
    final failure = result.failureOrNull;
    final uncertain =
        failure is NetworkFailure ||
        failure is DataFailure ||
        failure is ServerFailure && (failure.statusCode ?? 500) >= 500;
    setState(
      () => _uncertain = retryUncertain && uncertain
          ? () => _command(run, apply)
          : null,
    );
    if (_uncertain != null) return;
    if (_authorized) await _reload();
  });

  Future<String?> _barcode(String label) async {
    if (barcodeCameraSupported) {
      final camera = await showConfirmDialog(
        context,
        title: label,
        message: context.l10n.staffChooseScan,
        confirmLabel: context.l10n.staffUseCamera,
        cancelLabel: context.l10n.staffManualEntry,
      );
      if (!mounted || !_authorized) return null;
      if (camera) {
        final value = await scanBarcode(context);
        // Back or denied permission returns to the manual entry form.
        if (value != null || !mounted || !_authorized) return value;
      }
    }
    final value = await requestFields(context, label, [field(label)]);
    return value?.first;
  }

  Future<void> _selectTask(TaskSummary task) => _run(() async {
    _select(task.id);
    await _reload();
  });

  Future<void> _claim(TaskSummary task) => _run(() async {
    if (!_apply(await _repo.claim(task.id), (_) {}) || !_authorized) return;
    _select(task.id);
    await _reload();
  });

  Future<void> _scan(PickWork work, PickAllocation allocation) async {
    final s = context.l10n;
    final invalid = s.staffInvalidInput;
    final quantity = units(context, maximum: allocation.remaining.clamp(1, 99));
    final inputs = await requestFields(context, s.staffPickScan, [
      field(
        s.staffSku,
        error: (value) => value == allocation.sku || value == allocation.skuCode
            ? ''
            : invalid,
      ),
      field(
        s.staffLot,
        error: (value) =>
            value == allocation.lot || value == allocation.batch ? '' : invalid,
      ),
      field(
        s.staffBin,
        error: (value) => value == allocation.bin || value == allocation.binCode
            ? ''
            : invalid,
      ),
      field(s.staffQuantity, error: quantity, numeric: true),
    ]);
    if (inputs == null || !_authorized) return;
    await _command(
      () => _repo.scan(
        work,
        allocation,
        sku: allocation.sku,
        lot: allocation.lot,
        bin: allocation.bin,
        count: int.parse(inputs[3]),
      ),
      (_) {},
    );
  }

  Future<void> _short(PickWork work, PickAllocation allocation) async {
    final reasons = ['MISSING', 'DAMAGED', 'INELIGIBLE'];
    final reason = await _choose(reasons);
    if (reason == null || !mounted || !_authorized) return;
    final quantity = await requestFields(context, context.l10n.staffShortPick, [
      field(
        context.l10n.staffQuantity,
        error: units(context, maximum: allocation.remaining.clamp(1, 99)),
        numeric: true,
      ),
    ]);
    if (quantity == null || !_authorized) return;
    await _command(
      () => _repo.short(work, allocation, int.parse(quantity.first), reason),
      (_) {},
    );
  }

  Future<String?> _choose(List<String> options) => showModalBottomSheet<String>(
    context: context,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(title: Text(context.l10n.staffFailures)),
          for (final option in options)
            ListTile(
              title: Text(option.replaceAll('_', ' ')),
              onTap: () => Navigator.pop(context, option),
            ),
        ],
      ),
    ),
  );

  Future<void> _bagItem(PickWork work, Bag bag) async {
    final s = context.l10n;
    final packed = <String, int>{};
    for (final entry in work.bags.where(
      (entry) => entry.bag.state != 'VOIDED',
    )) {
      for (final item in entry.items) {
        packed.update(
          item.scan,
          (total) => total + item.quantity,
          ifAbsent: () => item.quantity,
        );
      }
    }
    final available = {
      for (final scan in work.scans)
        if (scan.inCustody > (packed[scan.id] ?? 0))
          scan.id: scan.inCustody - (packed[scan.id] ?? 0),
    };
    final scan = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(s.staffScanRef),
        children: [
          for (final entry in available.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, entry.key),
              child: Text('${entry.key} · ${entry.value}'),
            ),
        ],
      ),
    );
    if (scan == null || !mounted || !_authorized) return;
    final values = await requestFields(context, s.staffAddToBag, [
      field(
        s.staffQuantity,
        error: units(context, maximum: available[scan]),
        numeric: true,
      ),
    ]);
    if (values == null || !_authorized) return;
    await _command(
      () => _repo.bagItem(work.task.id, bag.id, scan, int.parse(values.single)),
      (_) {},
    );
  }

  Future<void> _seal(String task, Bag bag) async {
    final label = await _barcode(context.l10n.staffBagCode);
    if (label == null || !_authorized) return;
    await _command(() => _repo.seal(task, bag, label), (_) {});
  }

  Future<void> _printLabel(Bag bag) => showBagLabel(context, bag.label);

  Future<void> _confirmUnpick(String task, UnpickWork work) async {
    final s = context.l10n;
    final check = identifier(context);
    final values = await requestFields(context, s.staffUnpick, [
      field(s.staffSku, error: check),
      field(s.staffLot, error: check),
      field(s.staffBin, error: check),
      field(s.staffBagCode, error: (_) => ''),
    ]);
    if (values == null || !_authorized) return;
    final condition = await _choose(['INTACT', 'DAMAGED']);
    if (condition == null || !_authorized) return;
    await _command(
      () => _repo.confirmUnpick(
        task,
        work,
        sku: values[0],
        lot: values[1],
        bin: values[2],
        damaged: condition == 'DAMAGED',
        bagLabels: values[3]
            .split(',')
            .map((label) => label.trim())
            .where((label) => label.isNotEmpty)
            .toList(),
      ),
      (_) {},
    );
  }

  Future<void> _cash(RiderWork work) async {
    final due = work.amountDue;
    if (due == null || due <= 0) return;
    final s = context.l10n;
    final confirm = await showConfirmDialog(
      context,
      title: s.staffCollectCash,
      message: '${_amount(due)}\n${s.staffCashPrompt}',
      confirmLabel: s.staffConfirm,
      cancelLabel: s.cancel,
      isDestructive: true,
    );
    if (!confirm || !_authorized) return;
    await _command(() => _repo.cash(work, due), (_) {});
  }

  Future<void> _proof(String task, DeliveryChallenge challenge) async {
    if (!challenge.expires.isAfter(DateTime.now())) return;
    final strings = context.l10n;
    final values = await requestFields(context, strings.staffVerifyProof, [
      field(
        strings.staffDeliveryCode,
        numeric: true,
        secret: true,
        error: (value) => RegExp(r'^[0-9]{6}$').hasMatch(value)
            ? ''
            : strings.staffMfaInvalid,
      ),
    ]);
    if (values == null || !_authorized) return;
    await _command(
      () => _repo.verifyProof(task, challenge, values.first),
      (_) => _challenge = null,
      retryUncertain: false,
    );
  }

  Future<void> _deliveryFailure(String task) async {
    final reason = await _choose([
      'CUSTOMER_UNAVAILABLE',
      'ADDRESS_ISSUE',
      'COLLECTION_FAILED',
      'DELIVERY_REFUSED',
      'OPERATIONAL_EXCEPTION',
    ]);
    if (reason == null || !_authorized) return;
    await _command(() => _repo.failDelivery(task, reason), (_) {});
  }

  String _amount(int paise) =>
      '₹${paise ~/ 100}.${(paise % 100).toString().padLeft(2, '0')}';

  List<Widget> _pickActions(PickWork work) {
    final s = context.l10n;
    final owned =
        _role == StaffRole.picker && work.task.assignee == widget.scope.staffId;
    final picking =
        owned &&
        !work.safetyBlocked &&
        const {'ASSIGNED', 'PICKING'}.contains(work.task.state);
    return [
      SectionHeader(title: s.staffAssignedStock),
      if (work.safetyBlocked)
        Semantics(
          liveRegion: true,
          child: Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: ListTile(
              leading: const Icon(Icons.gpp_bad_outlined),
              title: Text(s.staffPickingSafetyHold),
              textColor: Theme.of(context).colorScheme.onErrorContainer,
              iconColor: Theme.of(context).colorScheme.onErrorContainer,
            ),
          ),
        ),
      for (final allocation in work.allocations)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (allocation.name case final name?)
                  Text(name, style: Theme.of(context).textTheme.titleMedium),
                if (allocation.image case final image?)
                  Image.network(
                    image.toString(),
                    width: 96,
                    height: 96,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                SelectableText(
                  '${s.staffSku} · ${allocation.skuCode ?? allocation.sku}\n'
                  '${s.staffLot} · ${allocation.batch ?? allocation.lot}\n'
                  '${s.staffBin} · ${allocation.binCode ?? allocation.bin}\n'
                  '${s.staffPickRemaining} · ${allocation.remaining}',
                ),
                if (allocation.expiry case final expiry?)
                  Text('${s.staffExpires} · $expiry'),
                if (picking && allocation.remaining > 0)
                  Wrap(
                    spacing: AppSpacing.sm,
                    children: [
                      FilledButton.icon(
                        onPressed: _blocked
                            ? null
                            : () => _scan(work, allocation),
                        icon: const Icon(Icons.qr_code_scanner),
                        label: Text(s.staffPickScan),
                      ),
                      TextButton(
                        onPressed: _blocked
                            ? null
                            : () => _short(work, allocation),
                        child: Text(s.staffShortPick),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      for (final scan in work.scans)
        ListTile(
          title: Text('${s.staffScanRef} · ${scan.id}'),
          subtitle: Text(
            s.staffPickScanCustody(
              scan.inCustody,
              scan.unpicked,
              scan.dispatched,
            ),
          ),
          trailing: Text('${scan.quantity}'),
        ),
      for (final shortage in _shortages)
        ListTile(
          title: Text(shortage.state),
          subtitle: Text(shortage.id),
          trailing: Text('${shortage.unresolved} / ${shortage.missing}'),
        ),
      for (final item in _unpick)
        ListTile(
          title: Text('${s.staffUnpick} · ${item.quantity}'),
          subtitle: Text('${item.reason} · ${item.scan}'),
          onTap: !owned || _blocked
              ? null
              : () => _confirmUnpick(work.task.id, item),
        ),
      if (picking) ...[
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            TextButton(
              onPressed: _blocked
                  ? null
                  : () => _command(() => _repo.createBag(work.task.id), (_) {}),
              child: Text(s.staffNewBag),
            ),
            TextButton(
              onPressed: _blocked
                  ? null
                  : () => _command(() => _repo.pack(work), (_) {}),
              child: Text(s.staffPack),
            ),
          ],
        ),
      ],
      for (final (bag: bag, items: items) in work.bags)
        Card(
          child: Column(
            children: [
              ListTile(
                title: Text(bag.label),
                subtitle: Text(bag.state),
                trailing: IconButton(
                  tooltip: s.staffBagCode,
                  onPressed: () => _printLabel(bag),
                  icon: const Icon(Icons.qr_code),
                ),
              ),
              for (final item in items)
                ListTile(
                  title: Text(item.scan),
                  trailing: Text('${item.quantity}'),
                ),
              if (picking && bag.state == 'OPEN')
                Wrap(
                  spacing: AppSpacing.sm,
                  children: [
                    TextButton(
                      onPressed:
                          _blocked ||
                              !work.scans.any((scan) => scan.inCustody > 0)
                          ? null
                          : () => _bagItem(work, bag),
                      child: Text(s.staffAddToBag),
                    ),
                    TextButton(
                      onPressed: _blocked
                          ? null
                          : () => _seal(work.task.id, bag),
                      child: Text(s.staffSealBag),
                    ),
                  ],
                ),
            ],
          ),
        ),
    ];
  }

  List<Widget> _deliveryActions(RiderWork work) {
    final s = context.l10n;
    final task = work.task;
    final owned =
        _role == StaffRole.rider && task.assignee == widget.scope.staffId;
    final due = work.amountDue;
    final challenge = _challenge;
    final upi = _upi;
    return [
      if (work.orderStatus case final status? when status != task.state)
        Text(status.replaceAll('_', ' ')),
      if (work.attemptNumber case final number?)
        Text('${s.staffAttempt} $number · ${work.attemptState ?? ''}'),
      if (work.address case final address?)
        Card(
          child: ListTile(
            leading: const Icon(Icons.location_on_outlined),
            title: Text(address),
            subtitle: switch (work.instructions) {
              final instructions? when instructions.isNotEmpty => Text(
                instructions,
              ),
              _ => null,
            },
          ),
        ),
      if (work.contactPhone case final phone?
          when owned && RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(phone))
        TextButton.icon(
          icon: const Icon(Icons.phone_outlined),
          label: Text(s.staffCallRecipient),
          onPressed: () async {
            if (!_authorized) return;
            var launched = false;
            try {
              launched = await launchUrl(Uri(scheme: 'tel', path: phone));
            } on Exception {
              // The platform may have no telephone handler.
            }
            if (_authorized && !launched) {
              setState(() => _failure = const DataFailure());
            }
          },
        ),
      if (work.instructions case final instructions?
          when work.address == null && instructions.isNotEmpty)
        Text(instructions),
      Text('${s.staffBagCode} · ${work.outstandingBags}'),
      if (work.bagsReturned > 0)
        Text('${s.staffBagsReturned} · ${work.bagsReturned}'),
      if (_role == StaffRole.manager) ...[
        for (final line in _returnReview)
          ListTile(
            title: Text(line.label),
            subtitle: Text(
              '${line.received} / ${line.expected} · ${line.decision ?? s.staffReviewRequired}',
            ),
            onTap: _blocked || line.decision != null
                ? null
                : () async {
                    final decision = line.received == 0
                        ? 'MISSING_REVIEWED'
                        : 'KEEP_BLOCKED';
                    final reason = await requestFields(
                      context,
                      s.staffReviewReturn,
                      [field(s.staffReason)],
                    );
                    if (reason == null || !_authorized) return;
                    await _command(
                      () => _repo.disposition(
                        task.id,
                        line,
                        decision,
                        reason.single,
                      ),
                      (_) {},
                    );
                  },
          ),
        if (work.orderStatus == 'RETURN_RECEIVED' &&
            _returnReview.isNotEmpty &&
            _returnReview.every((line) => line.decision != null))
          TextButton(
            onPressed: _blocked
                ? null
                : () async {
                    final reason = await requestFields(
                      context,
                      s.staffConfirmReturnReview,
                      [
                        field(
                          s.staffReason,
                          error: (value) =>
                              value.length >= 8 ? '' : s.staffInvalidInput,
                        ),
                      ],
                    );
                    if (reason == null || !_authorized) return;
                    await _command(
                      () => _repo.closeReturn(task.id, reason.single),
                      (_) {},
                    );
                  },
            child: Text(s.staffConfirmReturnReview),
          ),
      ],
      if (work.collectionState case final state?)
        Text(state.replaceAll('_', ' ')),
      if (work.payment case final payment?)
        Text('${payment.method} · ${_amount(payment.amount)}'),
      for (final exception in work.exceptions)
        Text(exception.replaceAll('_', ' ')),
      if (owned &&
          work.orderStatus == 'DELIVERY_FAILED' &&
          task.state == 'ASSIGNED')
        Text(s.staffReattemptAuthorized),
      if (_role == StaffRole.manager &&
          work.reattemptAvailable &&
          task.assignee != null)
        TextButton(
          onPressed: _blocked
              ? null
              : () async {
                  final reason = await _choose([
                    'CUSTOMER_RESCHEDULED',
                    'ADDRESS_CONFIRMED',
                    'COLLECTION_RESOLVED',
                  ]);
                  if (reason == null || !_authorized) return;
                  await _command(
                    () => _repo.reattempt(task.id, task.assignee!, reason),
                    (_) {},
                  );
                },
          child: Text(s.staffAuthorizeReattempt),
        ),
      if (due != null) Text('${s.staffCollectionDue} · ${_amount(due)}'),
      if (owned && task.state == 'ASSIGNED')
        AppButton(
          label: s.staffAccept,
          onPressed: _blocked
              ? null
              : () => _command(() => _repo.accept(task.id), (_) {}),
        ),
      if (owned && task.state == 'ACCEPTED') ...[
        AppButton(
          label: s.staffScanBag,
          onPressed: _blocked
              ? null
              : () async {
                  final label = await _barcode(s.staffBagCode);
                  if (label != null && _authorized) {
                    await _command(() => _repo.bagScan(task.id, label), (_) {});
                  }
                },
        ),
        const Gap(AppSpacing.sm),
        AppButton(
          label: s.staffDispatch,
          onPressed: _blocked || work.outstandingBags != 0
              ? null
              : () => _command(() => _repo.dispatch(work), (_) {}),
        ),
      ],
      if (owned && task.state == 'OUT_FOR_DELIVERY') ...[
        if (due != null && due > 0) ...[
          SectionHeader(title: s.staffPaymentCollection),
          AppButton(
            label: s.staffCollectCash,
            onPressed: _blocked ? null : () => _cash(work),
          ),
          TextButton(
            onPressed: _blocked
                ? null
                : () => _command(
                    () => _repo.startUpi(task.id),
                    (session) => _upi = session,
                  ),
            child: Text(s.staffStartUpi),
          ),
          if (upi != null && upi.expires.isAfter(DateTime.now())) ...[
            if (upi.image.scheme == 'https' &&
                upi.image.host.isNotEmpty &&
                upi.image.userInfo.isEmpty)
              Image.network(
                upi.image.toString(),
                height: 180,
                semanticLabel: s.staffStartUpi,
                errorBuilder: (context, _, _) => Text(s.staffUnknownWork),
              ),
            Text('${_amount(upi.amount)} · ${upi.expires.toLocal()}'),
            TextButton(
              onPressed: _blocked
                  ? null
                  : () => _command(
                      () => _repo.verifyUpi(task.id, upi.id),
                      (_) => _upi = null,
                    ),
              child: Text(s.staffVerifyUpi),
            ),
          ],
        ] else ...[
          SectionHeader(title: s.staffDeliveryProof),
          TextButton(
            onPressed: _blocked
                ? null
                : () => _command(
                    () => _repo.requestProof(task.id),
                    (code) => _challenge = code,
                  ),
            child: Text(s.staffRequestProof),
          ),
          if (challenge != null && challenge.expires.isAfter(DateTime.now()))
            AppButton(
              label: s.staffVerifyProof,
              onPressed: _blocked ? null : () => _proof(task.id, challenge),
            ),
        ],
        TextButton(
          onPressed: _blocked ? null : () => _deliveryFailure(task.id),
          child: Text(s.staffReportFailure),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(workRepositoryProvider(widget.scope));
    final s = context.l10n;
    final pick = _pick;
    final delivery = _delivery;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            if (_role != StaffRole.rider)
              ChoiceChip(
                selected: _queue == WorkQueue.picks,
                onSelected: _blocked ? null : (_) => _list(WorkQueue.picks),
                label: Text(s.staffTasks),
              ),
            if (_role != StaffRole.picker)
              ChoiceChip(
                selected: _queue == WorkQueue.deliveries,
                onSelected: _blocked
                    ? null
                    : (_) => _list(WorkQueue.deliveries),
                label: Text(s.staffDeliveries),
              ),
            if (_role == StaffRole.rider)
              TextButton(
                onPressed: _blocked
                    ? null
                    : () => _run(() async {
                        _queue = null;
                        _tasks = null;
                        _select(null);
                        _apply(
                          await _repo.settlements(),
                          (items) => _settlements = items,
                        );
                      }),
                child: Text(s.staffCashSettlements),
              ),
          ],
        ),
        if (_busy) LinearProgressIndicator(semanticsLabel: s.staffReload),
        if (_failure case final failure?)
          Semantics(
            liveRegion: true,
            child: Text(failure.localizedMessage(context)),
          ),
        if (_uncertain case final retry?)
          AppButton(
            label: s.staffRetryUncertain,
            onPressed: _busy ? null : retry,
          ),
        if (_tasks?.isEmpty == true) EmptyView(message: s.staffNoWork),
        if (_settlements case final settlements?)
          if (settlements.isEmpty)
            EmptyView(message: s.staffNoWork)
          else
            for (final settlement in settlements)
              ListTile(
                title: Text(settlement.state.replaceAll('_', ' ')),
                subtitle: Text(
                  MaterialLocalizations.of(
                    context,
                  ).formatMediumDate(settlement.at.toLocal()),
                ),
                trailing: Text(
                  '${_amount(settlement.received)} / ${_amount(settlement.expected)}',
                ),
              ),
        if (_task == null)
          for (final task in _tasks ?? const <TaskSummary>[])
            Card(
              child: ListTile(
                title: Text(task.id),
                subtitle: Align(
                  alignment: Alignment.centerLeft,
                  child: BrandStatus(task.state),
                ),
                trailing:
                    _queue == WorkQueue.picks &&
                        _role == StaffRole.picker &&
                        task.assignee == null
                    ? TextButton(
                        onPressed: _blocked ? null : () => _claim(task),
                        child: Text(s.staffClaim),
                      )
                    : const Icon(Icons.chevron_right),
                onTap:
                    _blocked ||
                        _queue == WorkQueue.picks &&
                            _role == StaffRole.picker &&
                            task.assignee == null
                    ? null
                    : () => _selectTask(task),
              ),
            ),
        if (_task case final task?) ...[
          SectionHeader(title: s.staffTaskReference),
          Row(
            children: [
              Expanded(child: SelectableText(task)),
              IconButton(
                tooltip: s.staffReload,
                onPressed: _blocked ? null : () => _run(_reload),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          if (pick != null) ...[
            BrandStatus(pick.task.state),
            ..._pickActions(pick),
          ],
          if (delivery != null) ...[
            BrandStatus(delivery.task.state),
            ..._deliveryActions(delivery),
          ],
        ],
      ],
    );
  }
}
