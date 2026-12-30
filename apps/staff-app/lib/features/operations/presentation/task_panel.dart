import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/theme/app_theme.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/home/presentation/barcode_camera.dart';
import 'package:white_cloud_staff/features/home/presentation/operation_dialog.dart';
import 'package:white_cloud_staff/features/operations/domain/work.dart';
import 'package:white_cloud_staff/features/operations/presentation/bag_label.dart';
import 'package:white_cloud_staff/features/operations/presentation/return_to_stock.dart';
import 'package:white_cloud_staff/features/operations/presentation/work_providers.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

enum _PickerFilter { available, mine, packed }

enum _RiderFilter { all, active, completed }

enum _PaymentChoice { cash, upi }

enum _ReattemptChoice { reattempt, coordinateReturn }

class PackInstructions extends StatelessWidget {
  const PackInstructions(this.pack, {required this.picking, super.key});
  final OrderedPack pack;
  final bool picking;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: StaffNoticeBanner(
      icon: Icons.inventory_2_outlined,
      title: '${pack.quantity} × ${pack.name}',
      body: picking
          ? 'Pack each set before dispatch. Per set\n${pack.contents.join('\n')}'
                '\nFollow the pick list for total quantities. Keep food separate from cleaning products.'
          : 'Hand over as a complete set. Check all bag labels.',
    ),
  );
}

class TaskPanel extends ConsumerStatefulWidget {
  const TaskPanel(
    this.scope, {
    this.activeTab = 0,
    this.onTabSelected,
    this.forcedQueue,
    this.hideHome = false,
    this.onReturnPickups,
    super.key,
  });

  final StaffScope scope;
  final int activeTab;
  final ValueChanged<int>? onTabSelected;
  final WorkQueue? forcedQueue;
  final bool hideHome;
  final VoidCallback? onReturnPickups;

  @override
  ConsumerState<TaskPanel> createState() => _TaskPanelState();
}

class _TaskPanelState extends ConsumerState<TaskPanel> {
  Timer? _assignmentPoll;
  bool _pollingAssignments = false;
  WorkQueue? _queue;
  List<TaskSummary>? _tasks;
  String? _task;
  String? _selectedTaskId;
  PickWork? _pick;
  PickWork? _dashboardPick;
  RiderWork? _dashboardDelivery;
  RiderWork? _delivery;
  List<ReturnReviewLine> _returnReview = [];
  List<ShortPick> _shortages = [];
  List<UnpickWork> _unpick = [];
  List<RiderSettlement>? _settlements;
  DeliveryChallenge? _challenge;
  UpiSession? _upi;
  Failure? _failure;
  bool _busy = false;
  bool _scanConfirmed = false;
  Future<void> Function()? _uncertain;

  _PickerFilter _pickerFilter = _PickerFilter.mine;
  _RiderFilter _riderFilter = _RiderFilter.all;
  final _pickSearch = TextEditingController();
  final _riderSearch = TextEditingController();
  _PaymentChoice _paymentChoice = _PaymentChoice.cash;
  _ReattemptChoice _reattemptChoice = _ReattemptChoice.reattempt;
  final _deliveryReason = TextEditingController();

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

  @override
  void initState() {
    super.initState();
    _assignmentPoll = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) unawaited(_refreshAssignments());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final initial =
          widget.forcedQueue ??
          (_role == StaffRole.rider ? WorkQueue.deliveries : WorkQueue.picks);
      _list(initial);
    });
  }

  @override
  void didUpdateWidget(covariant TaskPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.forcedQueue != null && widget.forcedQueue != _queue) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _list(widget.forcedQueue!);
      });
    }
  }

  @override
  void dispose() {
    _assignmentPoll?.cancel();
    _deliveryReason.dispose();
    _pickSearch.dispose();
    _riderSearch.dispose();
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

  bool _apply<T>(Result<T> result, ValueChanged<T> apply) {
    if (!_authorized) return false;
    setState(
      () => result.when(ok: apply, err: (failure) => _failure = failure),
    );
    return result.isOk;
  }

  Future<void> _refreshAssignments() async {
    final queue = _queue;
    if (queue == null ||
        _tasks == null ||
        _task != null ||
        _selectedTaskId != null ||
        _blocked ||
        _pollingAssignments ||
        !_authorized ||
        widget.activeTab > 1 ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _pollingAssignments = true;
    try {
      final result = await _repo.queue(queue);
      if (mounted &&
          _authorized &&
          _queue == queue &&
          !_blocked &&
          _task == null &&
          _selectedTaskId == null) {
        final tasks = result.valueOrNull;
        if (tasks != null) {
          setState(() => _tasks = tasks);
          if (widget.activeTab == 0) await _refreshDashboardPreview();
        }
      }
    } finally {
      _pollingAssignments = false;
    }
  }

  bool _myActivePick(TaskSummary t) =>
      t.assignee == widget.scope.staffId &&
      const {'ASSIGNED', 'PICKING'}.contains(t.state);

  bool _myActiveDelivery(TaskSummary t) =>
      t.assignee == widget.scope.staffId &&
      const {
        'ASSIGNED',
        'ACCEPTED',
        'OUT_FOR_DELIVERY',
        'DELIVERY_FAILED',
      }.contains(t.state);

  TaskSummary? _currentDelivery(List<TaskSummary> tasks) {
    final mine = tasks.where(_myActiveDelivery);
    return mine.where((t) => t.state == 'OUT_FOR_DELIVERY').firstOrNull ??
        mine.where((t) => t.state == 'ACCEPTED').firstOrNull ??
        mine.where((t) => t.state == 'ASSIGNED').firstOrNull ??
        mine.firstOrNull;
  }

  Future<void> _refreshDashboardPreview() async {
    if (!_authorized || widget.hideHome || widget.activeTab != 0) return;
    final tasks = _tasks ?? const <TaskSummary>[];
    if (_role == StaffRole.picker) {
      final active = tasks.where(_myActivePick).firstOrNull;
      if (active == null) {
        if (mounted) setState(() => _dashboardPick = null);
        return;
      }
      final result = await _repo.pick(active.id);
      if (_authorized &&
          widget.activeTab == 0 &&
          _tasks?.any((t) => t.id == active.id && _myActivePick(t)) == true) {
        setState(() => _dashboardPick = result.valueOrNull);
      }
    } else if (_role == StaffRole.rider) {
      final active = _currentDelivery(tasks);
      if (active == null) {
        if (mounted) setState(() => _dashboardDelivery = null);
        return;
      }
      final result = await _repo.delivery(active.id);
      if (_authorized &&
          widget.activeTab == 0 &&
          _tasks?.any((t) => t.id == active.id && _myActiveDelivery(t)) ==
              true) {
        setState(() => _dashboardDelivery = result.valueOrNull);
      }
    }
  }

  Future<void> _list(WorkQueue queue) => _run(() async {
    _settlements = null;
    _dashboardPick = null;
    _dashboardDelivery = null;
    _queue = queue;
    _select(null);
    _tasks = null;
    _apply(await _repo.queue(queue), (tasks) => _tasks = tasks);
    if (_role == StaffRole.rider && _authorized) {
      _apply(await _repo.settlements(), (items) => _settlements = items);
    }
    await _refreshDashboardPreview();
  });

  void _select(String? task) {
    _task = task;
    _selectedTaskId = task;
    _pick = null;
    _delivery = null;
    _returnReview = [];
    _shortages = [];
    _unpick = [];
    _challenge = null;
    _upi = null;
    _scanConfirmed = false;
  }

  Future<void> _reload() async {
    final task = _task;
    if (task == null) return;
    if (_queue == WorkQueue.picks) {
      _pick = null;
      if (!_apply(await _repo.pick(task), (work) {
            _pick = work;
          }) ||
          !_authorized) {
        return;
      }
      _apply(await _repo.shortages(task), (work) => _shortages = work);
      if (_role == StaffRole.picker &&
          _authorized &&
          _pick?.task.assignee == widget.scope.staffId) {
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
    if (_blocked ||
        !_authorized ||
        _task != work.task.id ||
        allocation.remaining <= 0) {
      return;
    }
    final s = context.l10n;
    final maximum = allocation.remaining.clamp(1, 99);
    final inputs = await requestFields(
      context,
      s.staffPickScan,
      [
        field(
          s.staffQuantity,
          error: units(context, maximum: maximum),
          numeric: true,
          initial: maximum.toString(),
        ),
      ],
      summary: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            allocation.name ?? allocation.skuCode ?? allocation.sku,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 10),
          StaffKeyValueCard(
            rows: [
              (label: s.staffBin, value: allocation.binCode ?? allocation.bin),
              (label: s.staffLot, value: allocation.batch ?? allocation.lot),
              (
                label: s.staffPickRemaining,
                value: allocation.remaining.toString(),
              ),
              if (allocation.expiry case final expiry?)
                (label: s.staffExpires, value: expiry),
            ],
          ),
          const SizedBox(height: 10),
          Text(s.staffPickPhysicalCheck),
        ],
      ),
      submitLabel: s.staffPickConfirmQuantity,
    );
    if (inputs == null ||
        !_authorized ||
        _blocked ||
        _task != work.task.id ||
        _pick?.revision != work.revision ||
        _pick?.allocations.any(
              (a) =>
                  a.id == allocation.id && a.remaining == allocation.remaining,
            ) !=
            true) {
      return;
    }
    await _command(
      () => _repo.scan(
        work,
        allocation,
        sku: allocation.sku,
        lot: allocation.lot,
        bin: allocation.bin,
        count: int.parse(inputs.single),
      ),
      (_) => _scanConfirmed = true,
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
        title: Text(s.staffAddToBag),
        children: [
          for (final entry in available.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, entry.key),
              child: Text(
                '${_scanItemLabel(work, entry.key)} · ${entry.value}',
              ),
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

  Future<void> _deleteBag(String task, Bag bag) async {
    if (_blocked || !_authorized || bag.state != 'OPEN') return;
    final s = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: s.staffDeleteBag,
      message: s.staffDeleteBagConfirm,
      confirmLabel: s.staffDeleteBag,
      cancelLabel: s.staffKeepBag,
      isDestructive: true,
    );
    if (!confirmed || !mounted || !_authorized || _blocked) return;
    await _command(() => _repo.deleteBag(task, bag.id), (_) {});
  }

  Future<void> _seal(String task, Bag bag) async {
    final label = await _barcode(context.l10n.staffBagCode);
    if (label == null || !_authorized) return;
    await _command(() => _repo.seal(task, bag, label), (_) {});
  }

  Future<void> _printLabel(Bag bag) => showBagLabel(context, bag.label);

  Future<void> _confirmUnpick(String task, UnpickWork work) async {
    if (_blocked || !_authorized || _task != task) return;
    final decision = await Navigator.of(context).push<ReturnDecision>(
      MaterialPageRoute(builder: (_) => ReturnToStockPage(work: work)),
    );
    if (decision == null || !_authorized || _blocked || _task != task) return;
    await _command(
      () => _repo.confirmUnpick(
        task,
        work,
        sku: work.sku,
        lot: work.lot,
        bin: work.bin,
        damaged: decision.damaged,
        bagLabels: decision.labels,
      ),
      (_) {},
    );
  }

  Future<void> _scanDeliveryBag(String task) async {
    final label = await _barcode(context.l10n.staffBagCode);
    if (label == null || !_authorized || _task != task) return;
    await _command(() => _repo.bagScan(task, label), (_) {});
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
    if (!challenge.expires.isAfter(DateTime.now())) {
      setState(() => _challenge = null);
      return;
    }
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

  String _shortRef(String id) =>
      id.length <= 12 ? id : id.substring(0, 8).toUpperCase();

  StaffPillTone _stateTone(String state) => switch (state) {
    'PACKED' || 'DELIVERED' || 'DONE' || 'VERIFIED' => StaffPillTone.mint,
    'PICKING' || 'OUT_FOR_DELIVERY' || 'ACCEPTED' => StaffPillTone.neutral,
    'DELIVERY_FAILED' || 'FAILED' || 'BLOCKED' => StaffPillTone.danger,
    _ => StaffPillTone.amber,
  };

  @override
  Widget build(BuildContext context) {
    ref.watch(workRepositoryProvider(widget.scope));
    final s = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_busy)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: LinearProgressIndicator(semanticsLabel: s.staffReload),
          ),
        if (_failure case final failure?) ...[
          Semantics(
            liveRegion: true,
            child: StaffNoticeBanner(
              icon: Icons.error_outline_rounded,
              title: failure.localizedMessage(context),
              tone: StaffNoticeTone.danger,
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (_uncertain case final retry?) ...[
          StaffPrimaryButton(
            label: s.staffRetryUncertain,
            onPressed: _busy ? null : retry,
          ),
          const SizedBox(height: 12),
        ],
        switch (_role) {
          StaffRole.picker => _buildPickerTab(context),
          StaffRole.rider => _buildRiderTab(context),
          _ => _buildManagerTaskTab(context),
        },
      ],
    );
  }

  Widget _buildPickerTab(BuildContext context) => switch (widget.activeTab) {
    0 when !widget.hideHome => _buildPickerHome(context),
    _ => _buildPickerTasksTab(context),
  };

  Widget _dashboardCard({
    required String heading,
    required IconData icon,
    required String title,
    required String body,
    required String action,
    required VoidCallback? onPressed,
    TaskSummary? task,
    List<Widget> details = const [],
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionHeader(title: heading),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StaffIconBadge(icon),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          body,
                          style: const TextStyle(
                            color: StaffColors.muted,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (task != null) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: StaffStatusPill(
                    task.state.replaceAll('_', ' '),
                    tone: _stateTone(task.state),
                  ),
                ),
              ],
              ...details,
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: StaffColors.indigo,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(48, 50),
                ),
                onPressed: onPressed,
                icon: const Icon(Icons.arrow_forward_rounded),
                label: Text(action),
              ),
            ],
          ),
        ),
      ),
    ],
  );

  void _openPickTask(TaskSummary? active, _PickerFilter filter) {
    if (_blocked) return;
    setState(() {
      _pickerFilter = filter;
      _pickSearch.clear();
      if (active == null) _select(null);
    });
    widget.onTabSelected?.call(1);
    if (active != null && (_task != active.id || _pick == null)) {
      unawaited(_selectTask(active));
    }
  }

  Widget _buildPickerHome(BuildContext context) {
    final s = context.l10n;
    final tasks = _tasks ?? const <TaskSummary>[];
    final available = tasks
        .where((t) => t.assignee == null && t.state != 'PACKED')
        .length;
    final mine = tasks.where(_myActivePick).toList();
    final active = _pick != null && _myActivePick(_pick!.task)
        ? _pick!.task
        : mine.firstOrNull;
    final work = _pick?.task.id == active?.id && active != null
        ? _pick
        : _dashboardPick?.task.id == active?.id
        ? _dashboardPick
        : null;
    final scanned =
        work?.scans.fold<int>(0, (sum, i) => sum + i.quantity - i.unpicked) ??
        0;
    final remaining =
        work?.allocations.fold<int>(0, (sum, a) => sum + a.remaining) ?? 0;
    final total = work?.requiredUnits ?? 0;
    final packed = tasks
        .where((t) => t.assignee == widget.scope.staffId && t.state == 'PACKED')
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _dashboardCard(
          heading: 'Your current task',
          icon: Icons.inventory_2_outlined,
          title: active == null
              ? (_tasks == null
                    ? 'Checking assignments'
                    : 'No active picking task')
              : 'Order ${_shortRef(active.orderId)}',
          body: active == null
              ? 'Assigned orders appear here. View your store queue for available work.'
              : 'Pick and pack this assigned order.',
          task: active,
          details: [
            if (work != null && work.safetyBlocked) ...[
              const SizedBox(height: 10),
              const StaffNoticeBanner(
                icon: Icons.warning_amber_rounded,
                title: 'Picking blocked. Open task for details.',
                tone: StaffNoticeTone.warning,
              ),
            ],
            if (total > 0) ...[
              const SizedBox(height: 14),
              Text(
                '$scanned of $total units picked',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              StaffProgressBar(
                value: (scanned / total).clamp(0.0, 1.0).toDouble(),
              ),
              const SizedBox(height: 6),
              Text(
                '$remaining units remaining to pick',
                style: const TextStyle(color: StaffColors.muted),
              ),
            ],
          ],
          action: active == null ? s.staffViewTasks : s.staffResumePicking,
          onPressed: _blocked
              ? null
              : () => _openPickTask(
                  active,
                  active == null && available > 0
                      ? _PickerFilter.available
                      : _PickerFilter.mine,
                ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: StaffStatCard(
                value: _tasks == null ? '—' : '$available',
                label: s.staffAvailableTasks,
                onTap: () => _openPickTask(null, _PickerFilter.available),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StaffStatCard(
                value: _tasks == null ? '—' : '${mine.length}',
                label: s.staffActiveTask,
                onTap: () => _openPickTask(null, _PickerFilter.mine),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        StaffActionTile(
          icon: Icons.task_alt_rounded,
          title: s.staffFilterPacked,
          subtitle: 'Packed orders in your queue',
          pillLabel: _tasks == null ? '—' : '$packed',
          iconTone: StaffPillTone.mint,
          onTap: _blocked
              ? null
              : () => _openPickTask(null, _PickerFilter.packed),
        ),
        const SizedBox(height: 10),
        StaffActionTile(
          icon: Icons.shopping_bag_outlined,
          title: s.staffPackBags,
          subtitle: s.staffCurrentOrder,
          iconTone: StaffPillTone.mint,
          onTap: _blocked
              ? null
              : () => _openPickTask(active, _PickerFilter.mine),
        ),
        const SizedBox(height: 10),
        StaffActionTile(
          icon: Icons.warning_amber_rounded,
          title: s.staffExceptionsTitle,
          subtitle: s.staffShortageSafety,
          iconTone: StaffPillTone.amber,
          onTap: _blocked
              ? null
              : () => _openPickTask(active, _PickerFilter.mine),
        ),
      ],
    );
  }

  Widget _buildPickerTasksTab(BuildContext context) {
    final s = context.l10n;
    final pick = _pick;
    if (_task != null && pick != null) {
      return _buildActivePickDetail(context, pick);
    }

    final tasks = _tasks ?? const <TaskSummary>[];
    final candidates = switch (_pickerFilter) {
      _PickerFilter.available =>
        tasks
            .where((t) => t.assignee == null && t.state != 'PACKED')
            .toList(growable: false),
      _PickerFilter.mine =>
        tasks
            .where(
              (t) => t.assignee == widget.scope.staffId && t.state != 'PACKED',
            )
            .toList(growable: false),
      _PickerFilter.packed =>
        tasks.where((t) => t.state == 'PACKED').toList(growable: false),
    };
    final filtered = candidates
        .where((t) => _matchesTask(t, _pickSearch.text))
        .toList();
    final selectedSummary = filtered
        .where((t) => t.id == _selectedTaskId)
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StaffSubPageHeader(
          backLabel: s.staffNavHome,
          onBack: () => widget.onTabSelected?.call(0),
          title: s.staffTasks,
          subtitle: s.workspacePicking,
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: StaffFilterPills<_PickerFilter>(
                options: [
                  (
                    value: _PickerFilter.available,
                    label: s.staffFilterAvailable,
                  ),
                  (value: _PickerFilter.mine, label: s.staffFilterMyTasks),
                  (value: _PickerFilter.packed, label: s.staffFilterPacked),
                ],
                selected: _pickerFilter,
                onSelected: (f) => setState(() {
                  _pickerFilter = f;
                  _selectedTaskId = null;
                }),
              ),
            ),
            IconButton(
              tooltip: s.staffReload,
              onPressed: _blocked ? null : () => _list(WorkQueue.picks),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _taskSearch(_pickSearch, () => setState(() => _selectedTaskId = null)),
        const SizedBox(height: 12),
        if (_tasks == null && _busy)
          const Center(child: CircularProgressIndicator())
        else if (filtered.isEmpty)
          EmptyView(
            message: _pickSearch.text.trim().isNotEmpty
                ? 'No matching tasks'
                : switch (_pickerFilter) {
                    _PickerFilter.available => 'No available picking tasks',
                    _PickerFilter.mine => 'No assigned picking tasks',
                    _PickerFilter.packed => 'No packed orders in this queue',
                  },
          )
        else
          for (final task in filtered) ...[
            StaffActionTile(
              icon: Icons.inventory_2_outlined,
              iconTone: task.assignee == null
                  ? StaffPillTone.mint
                  : StaffPillTone.indigo,
              title: _shortRef(task.id),
              subtitle: 'Order ${_shortRef(task.orderId)} · ${task.state}',
              pillLabel: task.assignee == null ? 'Ready' : task.state,
              pillTone: _stateTone(task.state),
              selected: task.id == _selectedTaskId,
              onTap: _blocked
                  ? null
                  : () {
                      if (task.assignee == null) {
                        setState(() => _selectedTaskId = task.id);
                      } else {
                        _selectTask(task);
                      }
                    },
            ),
            const SizedBox(height: 10),
          ],
        if (selectedSummary != null && selectedSummary.assignee == null) ...[
          const SizedBox(height: 12),
          StaffPrimaryButton(
            label: s.staffClaim,
            isLoading: _busy,
            onPressed: _blocked ? null : () => _claim(selectedSummary),
          ),
        ],
      ],
    );
  }

  Widget _buildActivePickDetail(BuildContext context, PickWork work) {
    final s = context.l10n;
    final owned =
        _role == StaffRole.picker && work.task.assignee == widget.scope.staffId;
    final picking =
        owned &&
        !work.safetyBlocked &&
        work.orderStatus != 'CANCEL_REQUESTED' &&
        const {'ASSIGNED', 'PICKING'}.contains(work.task.state);
    final scanned = work.scans.fold<int>(
      0,
      (sum, i) => sum + i.quantity - i.unpicked,
    );
    final remaining = work.allocations.fold<int>(
      0,
      (sum, a) => sum + a.remaining,
    );
    final total = work.requiredUnits > 0
        ? work.requiredUnits
        : scanned +
              remaining +
              _shortages.fold<int>(0, (sum, s) => sum + s.unresolved);
    final next = work.allocations
        .where((item) => item.remaining > 0)
        .firstOrNull;
    final unresolved = _shortages.any((shortage) => shortage.unresolved > 0);
    final packing =
        picking &&
        next == null &&
        !unresolved &&
        _unpick.isEmpty &&
        scanned == total;
    final packedBags = work.bags.where((entry) => entry.bag.state != 'VOIDED');
    final canFinish =
        packing &&
        packedBags.isNotEmpty &&
        packedBags.every((entry) => entry.bag.state == 'SEALED') &&
        packedBags
                .expand((entry) => entry.items)
                .fold<int>(0, (sum, item) => sum + item.quantity) ==
            work.scans.fold<int>(0, (sum, scan) => sum + scan.inCustody);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: StaffSubPageHeader(
                backLabel: s.staffNavTasks,
                onBack: () => setState(() => _select(null)),
                title: '${s.staffPickTaskTitle} ${_shortRef(work.task.id)}',
                subtitle:
                    'Order ${_shortRef(work.task.orderId)} · ${work.task.state}',
              ),
            ),
            IconButton(
              tooltip: s.staffReload,
              onPressed: _blocked ? null : () => _run(_reload),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        for (final pack in work.packs) PackInstructions(pack, picking: true),
        if (total > 0) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                s.staffOrderProgress,
                style: const TextStyle(color: StaffColors.muted, fontSize: 13),
              ),
              const Spacer(),
              Text(
                '$scanned/$total',
                style: const TextStyle(
                  color: StaffColors.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          StaffProgressBar(value: (scanned / total).clamp(0.0, 1.0).toDouble()),
        ],
        const SizedBox(height: 14),
        if (work.orderStatus == 'CANCEL_REQUESTED') ...[
          StaffNoticeBanner(
            icon: Icons.undo_rounded,
            title: s.staffReturnCancellation,
            body: _unpick.isNotEmpty
                ? s.staffReturnCancellationBody
                : s.staffReturnAwaitManager,
            tone: StaffNoticeTone.danger,
          ),
          const SizedBox(height: 12),
        ] else if (work.safetyBlocked) ...[
          StaffNoticeBanner(
            icon: Icons.gpp_bad_outlined,
            title:
                work.blockingReasons.any(
                  (r) => r.startsWith('DELIVERY_WINDOW_'),
                )
                ? s.staffDeliveryDelayTitle
                : s.staffDispatchBlockedTitle,
            body:
                work.blockingReasons.any(
                  (r) => r.startsWith('DELIVERY_WINDOW_'),
                )
                ? s.staffDeliveryDelayBody
                : s.staffPickingSafetyHold,
            tone: StaffNoticeTone.danger,
          ),
          const SizedBox(height: 12),
        ],
        if (_scanConfirmed) ...[
          StaffNoticeBanner(
            icon: Icons.check_rounded,
            title: s.staffPickAccepted,
            tone: StaffNoticeTone.success,
          ),
          const SizedBox(height: 12),
        ],
        if (picking && next != null && _unpick.isEmpty) ...[
          SectionHeader(title: s.staffNextPick),
          const SizedBox(height: 8),
          _buildNextAllocation(context, work, next),
        ],
        if (_shortages.isNotEmpty) ...[
          SectionHeader(title: s.staffShortPick),
          for (final shortage in _shortages) ...[
            StaffActionTile(
              icon: Icons.warning_amber_rounded,
              iconTone: StaffPillTone.amber,
              title: shortage.productName ?? s.staffShortPick,
              subtitle: [
                shortage.reason,
                shortage.unresolved > 0 ? s.staffAwaitManager : shortage.state,
              ].whereType<String>().join(' · '),
              pillLabel: '${shortage.unresolved} / ${shortage.missing}',
              pillTone: shortage.unresolved > 0
                  ? StaffPillTone.danger
                  : StaffPillTone.mint,
            ),
            const SizedBox(height: 8),
          ],
        ],
        if (_unpick.isNotEmpty) ...[
          SectionHeader(title: s.staffUnpick),
          for (final item in _unpick) ...[
            StaffActionTile(
              icon: Icons.undo_rounded,
              iconTone: StaffPillTone.danger,
              title: item.productName,
              subtitle: '${item.quantity} · ${item.batch} · ${item.binCode}',
              onTap: !owned || _blocked
                  ? null
                  : () => _confirmUnpick(work.task.id, item),
            ),
            const SizedBox(height: 8),
          ],
        ],
        if (work.task.state == 'PACKED' &&
            work.orderStatus == 'PACKED' &&
            !work.safetyBlocked &&
            _unpick.isEmpty)
          StaffNoticeBanner(
            icon: Icons.check_circle_outline,
            title: s.staffReadyForRider,
            tone: StaffNoticeTone.success,
          ),
        if (packing || work.bags.isNotEmpty) ...[
          SectionHeader(title: s.staffPackBags),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Bag verification',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  StaffKeyValueCard(
                    rows: [
                      (
                        label: 'Sealed bags',
                        value:
                            '${packedBags.where((b) => b.bag.state == 'SEALED').length} / ${packedBags.length}',
                      ),
                      (
                        label: 'Units placed in bags',
                        value:
                            '${packedBags.expand((b) => b.items).fold<int>(0, (sum, i) => sum + i.quantity)} / ${work.scans.fold<int>(0, (sum, i) => sum + i.inCustody)}',
                      ),
                    ],
                  ),
                  if (packing) ...[
                    const SizedBox(height: 8),
                    Text(
                      canFinish
                          ? 'All bag checks complete. Ready to finish packing.'
                          : 'Add picked units, then verify and seal each bag.',
                      style: const TextStyle(color: StaffColors.muted),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (packing && !canFinish) ...[
          OutlinedButton.icon(
            onPressed: _blocked
                ? null
                : () => _command(() => _repo.createBag(work.task.id), (_) {}),
            icon: const Icon(Icons.add_box_outlined),
            label: Text(s.staffNewBag),
          ),
          const SizedBox(height: 10),
        ],
        for (final (bag: bag, items: items) in work.bags.where(
          (entry) => entry.bag.state != 'VOIDED' || entry.items.isNotEmpty,
        )) ...[
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: StaffIconBadge(
                    Icons.shopping_bag_outlined,
                    tone: bag.state == 'SEALED'
                        ? StaffPillTone.mint
                        : StaffPillTone.indigo,
                  ),
                  title: Text(
                    bag.label,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StaffStatusPill(
                          bag.state,
                          tone: bag.state == 'SEALED'
                              ? StaffPillTone.mint
                              : StaffPillTone.neutral,
                        ),
                        Text(
                          '${items.fold<int>(0, (sum, i) => sum + i.quantity)} units',
                        ),
                      ],
                    ),
                  ),
                  trailing: IconButton(
                    tooltip: s.staffBagCode,
                    onPressed: () => _printLabel(bag),
                    icon: const Icon(Icons.qr_code_rounded),
                  ),
                ),
                for (final item in items)
                  ListTile(
                    dense: true,
                    title: Text(_scanItemLabel(work, item.scan)),
                    trailing: Text('${item.quantity}'),
                  ),
                if (owned &&
                    work.task.state == 'PICKING' &&
                    !work.safetyBlocked &&
                    bag.state == 'OPEN')
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      onPressed: _blocked
                          ? null
                          : () => _deleteBag(work.task.id, bag),
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: Text(s.staffDeleteBag),
                    ),
                  ),
                if (packing && bag.state == 'OPEN')
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed:
                                _blocked ||
                                    !work.scans.any((s) => s.inCustody > 0)
                                ? null
                                : () => _bagItem(work, bag),
                            child: Text(s.staffAddToBag),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            onPressed: _blocked
                                ? null
                                : () => _seal(work.task.id, bag),
                            child: Text(s.staffSealBag),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (canFinish)
          StaffPrimaryButton(
            label: s.staffPack,
            isLoading: _busy,
            onPressed: _blocked
                ? null
                : () => _command(() => _repo.pack(work), (_) {}),
          ),
      ],
    );
  }

  String _scanItemLabel(PickWork work, String scanId) {
    final scan = work.scans.where((item) => item.id == scanId).firstOrNull;
    final allocation = work.allocations
        .where((item) => item.id == scan?.allocation)
        .firstOrNull;
    return [
      scan?.productName ??
          allocation?.name ??
          scan?.skuCode ??
          allocation?.skuCode ??
          context.l10n.staffPickAccepted,
      ?(scan?.batch ?? allocation?.batch),
      ?(scan?.binCode ?? allocation?.binCode),
    ].join(' · ');
  }

  Widget _buildNextAllocation(
    BuildContext context,
    PickWork work,
    PickAllocation allocation,
  ) {
    final s = context.l10n;
    final remaining = work.allocations.where(
      (a) => a.remaining > 0 && a.id != allocation.id,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (allocation.image case final image?)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          image.toString(),
                          width: 76,
                          height: 76,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const StaffIconBadge(
                            Icons.inventory_2_outlined,
                            tone: StaffPillTone.amber,
                          ),
                        ),
                      )
                    else
                      const StaffIconBadge(
                        Icons.inventory_2_outlined,
                        tone: StaffPillTone.amber,
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            allocation.name ??
                                allocation.skuCode ??
                                allocation.sku,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${s.staffSku} ${allocation.skuCode ?? allocation.sku}',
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
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _operationMetric(
                        s.staffGoToBin,
                        allocation.binCode ?? allocation.bin,
                        StaffColors.mint,
                        StaffColors.mintInk,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _operationMetric(
                        s.staffPickRemaining,
                        '${allocation.remaining}',
                        StaffColors.lavender,
                        StaffColors.indigo,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                StaffKeyValueCard(
                  rows: [
                    (
                      label: s.staffLot,
                      value: allocation.batch ?? allocation.lot,
                    ),
                    if (allocation.expiry case final expiry?)
                      (label: s.staffExpires, value: expiry),
                  ],
                ),
                const SizedBox(height: 12),
                StaffPrimaryButton(
                  label: s.staffPickScan,
                  isLoading: _busy,
                  onPressed: _blocked ? null : () => _scan(work, allocation),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: StaffColors.amberInk,
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: _blocked ? null : () => _short(work, allocation),
                  icon: const Icon(Icons.warning_amber_rounded),
                  label: Text(s.staffShortPick),
                ),
              ],
            ),
          ),
        ),
        if (remaining.isNotEmpty) ...[
          const SizedBox(height: 12),
          const SectionHeader(title: 'Remaining items'),
          for (final item in remaining) ...[
            StaffActionTile(
              icon: Icons.inventory_2_outlined,
              title: item.name ?? item.skuCode ?? item.sku,
              subtitle: '${s.staffBin}: ${item.binCode ?? item.bin}',
              pillLabel: '${item.remaining} units',
            ),
            const SizedBox(height: 8),
          ],
        ],
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _operationMetric(
    String label,
    String value,
    Color background,
    Color foreground,
  ) => Container(
    constraints: const BoxConstraints(minHeight: 96),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: foreground,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: TextStyle(
            color: foreground,
            fontSize: 24,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );

  bool _matchesTask(TaskSummary task, String query) {
    final q = query.trim().toLowerCase();
    return q.isEmpty ||
        [
          task.id,
          task.orderId,
          task.state.replaceAll('_', ' '),
        ].any((v) => v.toLowerCase().contains(q));
  }

  Widget _taskSearch(TextEditingController controller, VoidCallback changed) =>
      TextField(
        controller: controller,
        onChanged: (_) => changed(),
        decoration: InputDecoration(
          hintText: 'Search order or task ID',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  onPressed: () {
                    controller.clear();
                    changed();
                  },
                  icon: const Icon(Icons.close),
                ),
        ),
      );

  Widget _buildRiderTab(BuildContext context) => switch (widget.activeTab) {
    0 when !widget.hideHome => _buildRiderHome(context),
    2 => _buildRiderCashTab(context),
    _ => _buildRiderDeliveriesTab(context),
  };

  Widget _buildRiderHome(BuildContext context) {
    final s = context.l10n;
    final tasks = _tasks ?? const <TaskSummary>[];
    final mine = tasks.where((t) => t.assignee == widget.scope.staffId);
    final assigned = mine.where((t) => t.state == 'ASSIGNED').length;
    final inProgress = mine
        .where((t) => const {'ACCEPTED', 'OUT_FOR_DELIVERY'}.contains(t.state))
        .length;
    final delivered = mine.where((t) => t.state == 'DELIVERED').length;
    final active = _delivery != null && _myActiveDelivery(_delivery!.task)
        ? _delivery!.task
        : _currentDelivery(tasks);
    final work = _delivery?.task.id == active?.id && active != null
        ? _delivery
        : _dashboardDelivery?.task.id == active?.id
        ? _dashboardDelivery
        : null;
    final records = _settlements ?? const <RiderSettlement>[];
    final received = records.fold<int>(0, (sum, item) => sum + item.received);
    void open() {
      if (_blocked) return;
      setState(() {
        _riderFilter = active == null ? _RiderFilter.all : _RiderFilter.active;
        _riderSearch.clear();
        if (active == null) _select(null);
      });
      widget.onTabSelected?.call(1);
      if (active != null && (_task != active.id || _delivery == null)) {
        unawaited(_selectTask(active));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _dashboardCard(
          heading: 'Current delivery',
          icon: Icons.local_shipping_outlined,
          title: active == null
              ? (_tasks == null ? 'Checking assignments' : 'No active delivery')
              : 'Order ${_shortRef(active.orderId)}',
          body: active == null
              ? 'New assigned deliveries will appear here.'
              : 'Open your delivery to complete the next step.',
          task: active,
          details: [
            if (work != null) ...[
              if (work.address case final address?) ...[
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      color: StaffColors.indigo,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        address,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
              for (final pack in work.packs)
                PackInstructions(pack, picking: false),
              const SizedBox(height: 12),
              StaffKeyValueCard(
                rows: [
                  (label: 'Bags to verify', value: '${work.outstandingBags}'),
                  if (work.amountDue case final due?)
                    (label: s.staffCollectionDue, value: _amount(due)),
                ],
              ),
            ],
          ],
          action: active == null ? s.staffViewDeliveries : s.staffOpenDelivery,
          onPressed: _blocked ? null : open,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: StaffStatCard(
                value: _tasks == null ? '—' : '$assigned',
                label: s.staffAssignedCount,
                onTap: () => _openRiderQueue(_RiderFilter.active),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StaffStatCard(
                value: _tasks == null ? '—' : '$inProgress',
                label: s.staffInProgressCount,
                onTap: () => _openRiderQueue(_RiderFilter.active),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        StaffActionTile(
          icon: Icons.check_circle_outline,
          title: 'Delivered',
          subtitle: 'Completed deliveries in your queue',
          pillLabel: _tasks == null ? '—' : '$delivered',
          iconTone: StaffPillTone.mint,
          onTap: () => _openRiderQueue(_RiderFilter.completed),
        ),
        const SizedBox(height: 12),
        Card(
          color: StaffColors.mint,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Cash received in settlement records',
                  style: TextStyle(
                    color: StaffColors.mintInk,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _settlements == null ? '—' : _amount(received),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: StaffColors.mintInk,
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _blocked
                      ? null
                      : () => widget.onTabSelected?.call(2),
                  icon: const Icon(Icons.payments_outlined),
                  label: Text(s.staffViewSettlement),
                ),
              ],
            ),
          ),
        ),
        if (widget.onReturnPickups != null) ...[
          const SizedBox(height: 10),
          StaffActionTile(
            icon: Icons.assignment_return_outlined,
            title: 'Return pickups',
            onTap: widget.onReturnPickups,
          ),
        ],
      ],
    );
  }

  void _openRiderQueue(_RiderFilter filter) {
    if (_blocked) return;
    setState(() {
      _select(null);
      _riderFilter = filter;
      _riderSearch.clear();
    });
    widget.onTabSelected?.call(1);
  }

  Widget _buildRiderDeliveriesTab(BuildContext context) {
    final s = context.l10n;
    final delivery = _delivery;
    if (_task != null && delivery != null) {
      return _buildDeliveryDetail(context, delivery);
    }

    final tasks = (_tasks ?? const <TaskSummary>[])
        .where(
          (t) =>
              _matchesTask(t, _riderSearch.text) &&
              switch (_riderFilter) {
                _RiderFilter.all => true,
                _RiderFilter.active => _myActiveDelivery(t),
                _RiderFilter.completed =>
                  t.state == 'DELIVERED' || t.state == 'CLOSED',
              },
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: StaffSubPageHeader(
                backLabel: s.staffNavHome,
                onBack: () => widget.onTabSelected?.call(0),
                title: s.staffDeliveries,
                subtitle: s.workspaceRider,
              ),
            ),
            IconButton(
              tooltip: s.staffReload,
              onPressed: _blocked ? null : () => _list(WorkQueue.deliveries),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        const SizedBox(height: 12),
        StaffFilterPills<_RiderFilter>(
          options: const [
            (value: _RiderFilter.all, label: 'All'),
            (value: _RiderFilter.active, label: 'Active'),
            (value: _RiderFilter.completed, label: 'Completed'),
          ],
          selected: _riderFilter,
          onSelected: (value) => setState(() => _riderFilter = value),
        ),
        const SizedBox(height: 10),
        _taskSearch(_riderSearch, () => setState(() {})),
        const SizedBox(height: 12),
        if (_tasks == null && _busy)
          const Center(child: CircularProgressIndicator())
        else if (tasks.isEmpty)
          EmptyView(
            message: _riderSearch.text.trim().isNotEmpty
                ? 'No matching deliveries'
                : switch (_riderFilter) {
                    _RiderFilter.all => 'No deliveries in your queue',
                    _RiderFilter.active => 'No active deliveries',
                    _RiderFilter.completed => 'No completed deliveries',
                  },
          )
        else
          for (final task in tasks) ...[
            StaffActionTile(
              icon: Icons.local_shipping_outlined,
              iconTone: StaffPillTone.mint,
              title: _shortRef(task.id),
              subtitle: 'Order ${_shortRef(task.orderId)} · ${task.state}',
              pillLabel: task.state.replaceAll('_', ' '),
              pillTone: _stateTone(task.state),
              onTap: _blocked ? null : () => _selectTask(task),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _buildDeliveryDetail(BuildContext context, RiderWork work) {
    final s = context.l10n;
    final task = work.task;
    final owned =
        _role == StaffRole.rider && task.assignee == widget.scope.staffId;
    final due = work.amountDue;
    final challenge = _challenge;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: StaffSubPageHeader(
                backLabel: s.staffDeliveries,
                onBack: () => setState(() => _select(null)),
                title: '${s.staffDeliveryTaskTitle} ${_shortRef(task.id)}',
                subtitle: [
                  if (work.attemptNumber case final number?)
                    '${s.staffAttempt} $number',
                  work.attemptState ?? task.state,
                ].join(' · '),
              ),
            ),
            IconButton(
              tooltip: s.staffReload,
              onPressed: _blocked ? null : () => _run(_reload),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _deliveryProgress(work),
        if (due != null && due > 0) ...[
          const SizedBox(height: 12),
          StaffNoticeBanner(
            icon: Icons.payments_outlined,
            title: s.staffPayDoor,
            body: '${s.staffCollectionDue}: ${_amount(due)}',
            tone: StaffNoticeTone.warning,
          ),
        ],
        if (work.address case final address?) ...[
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
                      const StaffIconBadge(Icons.location_on_outlined),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              address,
                              style: const TextStyle(
                                color: StaffColors.ink,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (work.instructions case final instr?
                                when instr.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                instr,
                                style: const TextStyle(
                                  color: StaffColors.muted,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (owned &&
                      const {
                        'ACCEPTED',
                        'OUT_FOR_DELIVERY',
                      }.contains(task.state)) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.navigation_outlined),
                      label: const Text('Open directions'),
                      onPressed: () async {
                        if (!_authorized) return;
                        final uri = Uri(
                          scheme: 'geo',
                          path: '0,0',
                          query: 'q=${Uri.encodeComponent(address)}',
                        );
                        var launched = false;
                        try {
                          launched = await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                        } on Exception {
                          // Use the same message as a failed launch below.
                          launched = false;
                        }
                        if (_authorized && !launched && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'No compatible map app is available.',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  ],
                  if (work.contactPhone case final phone?
                      when owned &&
                          RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(phone)) ...[
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        backgroundColor: StaffColors.lavender,
                        foregroundColor: StaffColors.indigo,
                      ),
                      icon: const Icon(Icons.phone_outlined, size: 18),
                      label: Text(s.staffCallRecipient),
                      onPressed: () async {
                        if (!_authorized) return;
                        var launched = false;
                        try {
                          launched = await launchUrl(
                            Uri(scheme: 'tel', path: phone),
                          );
                        } on Exception {
                          // The platform may have no telephone handler.
                        }
                        if (_authorized && !launched) {
                          setState(() => _failure = const DataFailure());
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        for (final pack in work.packs) PackInstructions(pack, picking: false),
        const SizedBox(height: 12),
        StaffKeyValueCard(
          rows: [
            (label: 'Bags to verify', value: '${work.outstandingBags}'),
            (
              label: s.staffPaymentCollection,
              value:
                  work.collectionState?.replaceAll('_', ' ') ??
                  (due != null && due > 0 ? _amount(due) : s.staffConfirm),
            ),
            if (work.attemptNumber case final attempt?)
              (label: s.staffAttempt, value: '$attempt of 2'),
          ],
        ),
        const SizedBox(height: 14),
        if (owned && task.state == 'ASSIGNED')
          StaffPrimaryButton(
            label: s.staffAccept,
            isLoading: _busy,
            onPressed: _blocked
                ? null
                : () => _command(() => _repo.accept(task.id), (_) {}),
          ),
        if (owned && task.state == 'ACCEPTED') ...[
          if (work.outstandingBags > 0)
            StaffScannerCard(
              topLabel: s.staffScanBag,
              bottomLabel: s.staffBagsLeft(work.outstandingBags),
              onTap: _blocked ? null : () => _scanDeliveryBag(task.id),
            )
          else
            StaffPrimaryButton(
              label: s.staffDispatch,
              isLoading: _busy,
              onPressed: _blocked
                  ? null
                  : () => _command(() => _repo.dispatch(work), (_) {}),
            ),
        ],
        if (owned && task.state == 'DELIVERY_FAILED')
          StaffNoticeBanner(
            icon: Icons.assignment_return_outlined,
            title: work.reattemptAvailable
                ? s.staffWaitingForReattempt
                : s.staffReturnToReceiving,
            tone: StaffNoticeTone.warning,
          ),
        if (owned && task.state == 'DELIVERED')
          StaffNoticeBanner(
            icon: Icons.check_rounded,
            title: s.staffDeliveryVerified,
            tone: StaffNoticeTone.success,
          ),
        if (owned && task.state == 'OUT_FOR_DELIVERY') ...[
          if (due != null && due > 0) ...[
            _buildRiderCollection(context, work),
          ] else ...[
            SectionHeader(title: s.staffDeliveryProof),
            const SizedBox(height: 8),
            if (challenge != null && challenge.expires.isAfter(DateTime.now()))
              StaffPrimaryButton(
                label: s.staffVerifyProof,
                onPressed: _blocked ? null : () => _proof(task.id, challenge),
              )
            else
              StaffPrimaryButton(
                label: s.staffRequestProof,
                isLoading: _busy,
                onPressed: _blocked
                    ? null
                    : () => _command(
                        () => _repo.requestProof(task.id),
                        (code) => _challenge = code,
                      ),
              ),
          ],
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: _blocked ? null : () => _deliveryFailure(task.id),
              child: Text(s.staffReportFailure),
            ),
          ),
        ],
      ],
    );
  }

  Widget _deliveryProgress(RiderWork work) {
    final state = work.task.state;
    final stage = switch (state) {
      'ASSIGNED' => 0,
      'ACCEPTED' => work.outstandingBags > 0 ? 1 : 2,
      'OUT_FOR_DELIVERY' => 3,
      'DELIVERED' => 4,
      _ => -1,
    };
    const labels = [
      'Accept assignment',
      'Verify bags',
      'Dispatch order',
      'Payment and delivery proof',
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Delivery progress',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                StaffStatusPill(
                  state.replaceAll('_', ' '),
                  tone: _stateTone(state),
                ),
              ],
            ),
            if (stage >= 0) ...[
              const SizedBox(height: 12),
              StaffProgressBar(value: stage / labels.length),
              const SizedBox(height: 10),
              for (var i = 0; i < labels.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Icon(
                        i < stage
                            ? Icons.check_circle
                            : i == stage
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        color: i < stage
                            ? StaffColors.mintInk
                            : i == stage
                            ? StaffColors.indigo
                            : StaffColors.muted,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          labels[i],
                          style: TextStyle(
                            fontWeight: i == stage
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ] else ...[
              const SizedBox(height: 8),
              const Text(
                'Check the delivery status and follow the next action below.',
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRiderCollection(BuildContext context, RiderWork work) {
    final s = context.l10n;
    final upi = _upi;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: s.staffPaymentCollection),
        const SizedBox(height: 8),
        StaffRadioOptionCard<_PaymentChoice>(
          selected: _paymentChoice,
          onChanged: (value) => setState(() => _paymentChoice = value),
          options: [
            (
              value: _PaymentChoice.cash,
              title: s.staffNavCash,
              subtitle: s.staffCashPrompt,
            ),
            (
              value: _PaymentChoice.upi,
              title: s.staffStartUpi,
              subtitle: s.staffVerifyUpi,
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_paymentChoice == _PaymentChoice.cash) ...[
          StaffNoticeBanner(
            icon: Icons.lock_outline_rounded,
            title: s.staffDeliveryProof,
            body: s.staffDeliveryCashConfirmNote,
          ),
          const SizedBox(height: 14),
          StaffPrimaryButton(
            label: s.staffCollectCash,
            isLoading: _busy,
            onPressed: _blocked ? null : () => _cash(work),
          ),
        ] else ...[
          if (upi != null && upi.expires.isAfter(DateTime.now())) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Text(
                      _amount(upi.amount),
                      style: const TextStyle(
                        color: StaffColors.ink,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (upi.image.scheme == 'https' &&
                        upi.image.host.isNotEmpty &&
                        upi.image.userInfo.isEmpty)
                      Image.network(
                        upi.image.toString(),
                        height: 190,
                        semanticLabel: s.staffStartUpi,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.qr_code_2_rounded,
                          size: 160,
                          color: StaffColors.ink,
                        ),
                      )
                    else
                      const Icon(
                        Icons.qr_code_2_rounded,
                        size: 160,
                        color: StaffColors.ink,
                      ),
                    const SizedBox(height: 10),
                    StaffStatusPill(
                      MaterialLocalizations.of(context).formatTimeOfDay(
                        TimeOfDay.fromDateTime(upi.expires.toLocal()),
                      ),
                      tone: StaffPillTone.amber,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            StaffNoticeBanner(
              icon: Icons.verified_user_outlined,
              title: s.staffVerifyUpi,
              tone: StaffNoticeTone.warning,
            ),
            const SizedBox(height: 14),
            StaffPrimaryButton(
              label: s.staffVerifyUpi,
              isLoading: _busy,
              onPressed: _blocked
                  ? null
                  : () => _command(
                      () => _repo.verifyUpi(work.task.id, upi.id),
                      (_) => _upi = null,
                    ),
            ),
          ] else
            StaffPrimaryButton(
              label: s.staffStartUpi,
              isLoading: _busy,
              onPressed: _blocked
                  ? null
                  : () => _command(
                      () => _repo.startUpi(work.task.id),
                      (session) => _upi = session,
                    ),
            ),
        ],
      ],
    );
  }

  Widget _buildRiderCashTab(BuildContext context) {
    final s = context.l10n;
    final settlements = _settlements ?? const <RiderSettlement>[];
    final expected = settlements.fold<int>(
      0,
      (sum, item) => sum + item.expected,
    );
    final received = settlements.fold<int>(
      0,
      (sum, item) => sum + item.received,
    );
    final variance = received - expected;
    final verified = settlements
        .where((item) => item.state == 'VERIFIED')
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StaffSubPageHeader(
          backLabel: s.staffNavHome,
          onBack: () => widget.onTabSelected?.call(0),
          title: s.staffCashSettlements,
          subtitle: s.staffPhysicalCashLabel,
        ),
        const SizedBox(height: 12),
        if (_settlements != null) ...[
          Card(
            color: StaffColors.mint,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Received in settlement records',
                    style: TextStyle(
                      color: StaffColors.mintInk,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _amount(received),
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: StaffColors.mintInk,
                    ),
                  ),
                  const SizedBox(height: 10),
                  StaffKeyValueCard(
                    rows: [
                      (label: 'Expected', value: _amount(expected)),
                      (
                        label: 'Difference',
                        value:
                            '${variance < 0
                                ? '-'
                                : variance > 0
                                ? '+'
                                : ''}${_amount(variance.abs())}',
                      ),
                      (
                        label: 'Verified records',
                        value: '$verified / ${settlements.length}',
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Settlement records only; not a live cash-in-hand balance.',
                    style: TextStyle(color: StaffColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        SectionHeader(
          title: 'Settlement history',
          trailing: IconButton(
            tooltip: s.staffReload,
            onPressed: _blocked
                ? null
                : () => _run(() async {
                    _apply(
                      await _repo.settlements(),
                      (items) => _settlements = items,
                    );
                  }),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
        if (settlements.isEmpty)
          const EmptyView(message: 'No settlement records')
        else
          for (final settlement in settlements) ...[
            StaffActionTile(
              icon: Icons.payments_outlined,
              iconTone: StaffPillTone.mint,
              title: settlement.state.replaceAll('_', ' '),
              subtitle: MaterialLocalizations.of(
                context,
              ).formatMediumDate(settlement.at.toLocal()),
              pillLabel:
                  '${_amount(settlement.received)} / ${_amount(settlement.expected)}',
              pillTone: settlement.variance == 0
                  ? StaffPillTone.mint
                  : StaffPillTone.amber,
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  Widget _buildManagerTaskTab(BuildContext context) {
    final s = context.l10n;
    final tasks = _tasks ?? const <TaskSummary>[];
    final queue = _queue ?? widget.forcedQueue ?? WorkQueue.deliveries;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                queue == WorkQueue.picks ? s.staffTasks : s.staffDeliveries,
                style: const TextStyle(
                  color: StaffColors.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: s.staffReload,
              onPressed: _blocked ? null : () => _list(queue),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_task == null) ...[
          if (tasks.isEmpty)
            EmptyView(message: s.staffNoWork)
          else
            for (final task in tasks) ...[
              StaffActionTile(
                icon: queue == WorkQueue.picks
                    ? Icons.inventory_2_outlined
                    : Icons.local_shipping_outlined,
                iconTone: _stateTone(task.state),
                title: _shortRef(task.id),
                subtitle: 'Order ${_shortRef(task.orderId)} · ${task.state}',
                pillLabel: task.state.replaceAll('_', ' '),
                pillTone: _stateTone(task.state),
                onTap: _blocked ? null : () => _selectTask(task),
              ),
              const SizedBox(height: 8),
            ],
        ] else ...[
          OutlinedButton.icon(
            onPressed: _blocked ? null : () => setState(() => _select(null)),
            icon: const Icon(Icons.chevron_left_rounded),
            label: Text(s.staffReload),
          ),
          const SizedBox(height: 12),
          if (_pick case final pick?) _buildManagerPickDetail(context, pick),
          if (_delivery case final delivery?)
            _buildManagerDeliveryDetail(context, delivery),
        ],
      ],
    );
  }

  Widget _buildManagerPickDetail(BuildContext context, PickWork work) {
    final s = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StaffActionTile(
          icon: Icons.inventory_2_outlined,
          iconTone: StaffPillTone.amber,
          title: 'Order ${_shortRef(work.task.orderId)}',
          subtitle: work.task.state,
          pillLabel: '${_shortages.length} shortages',
          pillTone: _shortages.isEmpty
              ? StaffPillTone.mint
              : StaffPillTone.danger,
        ),
        if (_shortages.isEmpty && work.allocations.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (final alloc in work.allocations) ...[
            StaffKeyValueCard(
              rows: [
                (
                  label: alloc.name ?? alloc.skuCode ?? alloc.sku,
                  value: '${alloc.remaining} remaining',
                ),
                (label: s.staffLot, value: alloc.batch ?? alloc.lot),
                (label: s.staffBin, value: alloc.binCode ?? alloc.bin),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ],
        for (final shortage in _shortages) ...[
          const SizedBox(height: 10),
          StaffKeyValueCard(
            rows: [
              (label: s.staffShortPick, value: shortage.state),
              (label: 'Missing', value: '${shortage.missing} units'),
              (label: 'Unresolved', value: '${shortage.unresolved} units'),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildManagerDeliveryDetail(BuildContext context, RiderWork work) {
    final s = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StaffKeyValueCard(
          rows: [
            (
              label: s.staffAttempt,
              value:
                  '${work.attemptNumber ?? 1} · ${work.attemptState ?? work.task.state}',
            ),
            (label: s.staffBagCode, value: '${work.outstandingBags}'),
            if (work.payment case final payment?)
              (
                label: s.staffPaymentCollection,
                value: '${payment.method} · ${_amount(payment.amount)}',
              ),
          ],
        ),
        if (_returnReview.isNotEmpty) ...[
          const SizedBox(height: 14),
          SectionHeader(title: s.staffReviewReturn),
          for (final line in _returnReview) ...[
            StaffActionTile(
              icon: Icons.assignment_return_outlined,
              iconTone: line.decision == null
                  ? StaffPillTone.amber
                  : StaffPillTone.mint,
              title: line.label,
              subtitle:
                  '${line.received} / ${line.expected} · ${line.decision ?? s.staffReviewRequired}',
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
                          work.task.id,
                          line,
                          decision,
                          reason.single,
                        ),
                        (_) {},
                      );
                    },
            ),
            const SizedBox(height: 8),
          ],
          if (work.orderStatus == 'RETURN_RECEIVED' &&
              _returnReview.every((line) => line.decision != null)) ...[
            const SizedBox(height: 8),
            StaffPrimaryButton(
              label: s.staffConfirmReturnReview,
              isLoading: _busy,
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
                        () => _repo.closeReturn(work.task.id, reason.single),
                        (_) {},
                      );
                    },
            ),
          ],
        ],
        if (work.reattemptAvailable && work.task.assignee != null) ...[
          const SizedBox(height: 14),
          StaffRadioOptionCard<_ReattemptChoice>(
            selected: _reattemptChoice,
            onChanged: (value) => setState(() => _reattemptChoice = value),
            options: [
              (
                value: _ReattemptChoice.reattempt,
                title: s.staffAuthorizeReattempt,
                subtitle: 'CUSTOMER_RESCHEDULED / ADDRESS_CONFIRMED',
              ),
              (
                value: _ReattemptChoice.coordinateReturn,
                title: s.staffReturnHandoff,
                subtitle: s.staffReviewReturn,
              ),
            ],
          ),
          const SizedBox(height: 12),
          StaffNoticeBanner(
            icon: Icons.verified_user_outlined,
            title: s.staffNoRepeatDeductionTitle,
            body: s.staffNoRepeatDeductionBody,
          ),
          const SizedBox(height: 12),
          if (_reattemptChoice == _ReattemptChoice.reattempt)
            StaffPrimaryButton(
              label: s.staffAuthorizeReattempt,
              isLoading: _busy,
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
                        () => _repo.reattempt(
                          work.task.id,
                          work.task.assignee!,
                          reason,
                        ),
                        (_) {},
                      );
                    },
            ),
        ],
      ],
    );
  }
}
