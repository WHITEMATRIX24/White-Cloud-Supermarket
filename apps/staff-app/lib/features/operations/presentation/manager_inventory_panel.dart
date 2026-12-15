import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/core/network/staff_commands.dart';
import 'package:white_cloud_staff/core/theme/app_theme.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/home/presentation/operation_dialog.dart';
import 'package:white_cloud_staff/features/operations/domain/work.dart';
import 'package:white_cloud_staff/features/operations/presentation/task_panel.dart';
import 'package:white_cloud_staff/features/receiving/data/http_receiving.dart';
import 'package:white_cloud_staff/features/receiving/presentation/supplier_requests.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

enum _Queue { exceptions, counts, requests }

enum _ExceptionsMode { inventory, delivery }

enum _ReviewsMode { counts, requests, shortages, suppliers }

class ManagerInventoryPanel extends ConsumerStatefulWidget {
  const ManagerInventoryPanel(
    this.scope, {
    this.activeTab = 0,
    this.onTabSelected,
    super.key,
  });

  final StaffScope scope;
  final int activeTab;
  final ValueChanged<int>? onTabSelected;

  @override
  ConsumerState<ManagerInventoryPanel> createState() =>
      _ManagerInventoryPanelState();
}

class _ManagerInventoryPanelState extends ConsumerState<ManagerInventoryPanel> {
  final _reads = CancelToken();
  late final _receiving = HttpReceiving(
    _api,
    widget.scope.storeId,
    staffId: widget.scope.staffId,
  );
  late final StaffApi _api = ref.read(staffApiProvider);
  late final StaffCommands _commands = StaffCommands(_api);

  final Map<_Queue, List<Json>> _items = {
    _Queue.exceptions: [],
    _Queue.counts: [],
    _Queue.requests: [],
  };
  final Map<_Queue, String?> _next = {};
  String? _message;
  bool _busy = false;
  _ExceptionsMode _exceptionsMode = _ExceptionsMode.inventory;
  _ReviewsMode _reviewsMode = _ReviewsMode.counts;

  String get _base => '/v1/manager/stores/${widget.scope.storeId}/inventory';

  bool get _assigned =>
      mounted &&
      ref.read(selectedGrantProvider) ==
          (role: StaffRole.manager, storeId: widget.scope.storeId) &&
      ref.read(authControllerProvider).asData?.value?.id ==
          widget.scope.staffId;

  bool _needsAction(_Queue queue, Json row) => switch (queue) {
    _Queue.exceptions =>
      row['acknowledged_at'] == null && row['resolved_at'] == null,
    _Queue.counts => const {'PENDING', 'STALE'}.contains(row['review_status']),
    _Queue.requests => row['state'] == 'PENDING',
  };

  bool _safetyHold(Json row) =>
      row['code'] == 'SAFETY_HOLD_RECONCILIATION_REQUIRED' &&
      row['resolved_at'] == null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _run(_loadAll);
    });
  }

  @override
  void dispose() {
    _reads.cancel();
    _receiving.cancelReads();
    super.dispose();
  }

  Future<void> _loadAll() async {
    for (final q in _Queue.values) {
      if (!_assigned) return;
      await _load(q);
    }
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (!_assigned || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await operation();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load(_Queue queue, {String? after}) async {
    final result = await _api.request(
      'GET',
      '$_base/${queue.name}',
      jsonObject,
      query: {'after': ?after},
      cancelToken: _reads,
    );
    if (!_assigned) return;
    setState(() {
      final page = result.valueOrNull;
      if (page == null) {
        _message = result.failureOrNull?.localizedMessage(context);
        return;
      }
      _items[queue] = [
        if (after != null) ..._items[queue]!,
        ...jsonList(page['items']).map(jsonObject),
      ];
      _next[queue] = page['next_after'] as String?;
    });
  }

  Future<void> _act(_Queue queue, Json row, String action, String label) async {
    final reason = await requestFields(
      context,
      label,
      [field(context.l10n.staffReason)],
      summary: Text(_formatRowTitle(row)),
      submitLabel: label,
    );
    if (reason == null || !_assigned) return;
    await _run(() async {
      final operation = switch (queue) {
        _Queue.exceptions => 'acknowledge',
        _Queue.counts => 'review',
        _Queue.requests => 'decision',
      };
      final result = await _commands.send(
        '$_base/${queue.name}/${row['id']}/$operation',
        (_) {},
        body: {
          'reason': reason.single,
          if (queue != _Queue.exceptions) 'action': action,
          if (queue == _Queue.requests) 'expected_revision': row['revision'],
        },
      );
      if (!_assigned) return;
      if (result.isOk) {
        await _load(queue);
      } else {
        setState(
          () => _message = result.failureOrNull?.localizedMessage(context),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_busy)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: LinearProgressIndicator(semanticsLabel: s.staffReload),
          ),
        if (_message case final message?) ...[
          Semantics(
            liveRegion: true,
            child: StaffNoticeBanner(
              icon: Icons.error_outline_rounded,
              title: message,
              tone: StaffNoticeTone.danger,
            ),
          ),
          const SizedBox(height: 12),
        ],
        switch (widget.activeTab) {
          0 => _buildHomeTab(context),
          1 => _buildExceptionsTab(context),
          _ => _buildReviewsTab(context),
        },
      ],
    );
  }

  Widget _buildHomeTab(BuildContext context) {
    final s = context.l10n;
    final exceptions = _items[_Queue.exceptions]!;
    final counts = _items[_Queue.counts]!;
    final requests = _items[_Queue.requests]!;
    final pendingCounts = counts
        .where((row) => _needsAction(_Queue.counts, row))
        .length;
    final pendingRequests = requests
        .where((row) => _needsAction(_Queue.requests, row))
        .length;
    final waitingExceptions = exceptions
        .where((row) => _needsAction(_Queue.exceptions, row))
        .length;
    final hasSafetyHold = exceptions.any(_safetyHold);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StaffHeroCard(
          eyebrow: s.staffStoreOpsEyebrow,
          title: hasSafetyHold ? s.staffSafetyHoldTitle : s.staffNeedsDecision,
          subtitle: s.workspaceManager,
          ctaLabel: hasSafetyHold || waitingExceptions > 0
              ? s.staffViewExceptions
              : s.staffNavReviews,
          heroIcon: Icons.verified_user_outlined,
          onPressed: _busy
              ? null
              : () {
                  if (hasSafetyHold || waitingExceptions > 0) {
                    setState(() => _exceptionsMode = _ExceptionsMode.inventory);
                    widget.onTabSelected?.call(1);
                  } else {
                    setState(
                      () => _reviewsMode =
                          pendingCounts == 0 && pendingRequests > 0
                          ? _ReviewsMode.requests
                          : _ReviewsMode.counts,
                    );
                    widget.onTabSelected?.call(2);
                  }
                },
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: StaffStatCard(
                value: '$waitingExceptions',
                label: s.staffInventoryExceptions,
                onTap: () {
                  setState(() => _exceptionsMode = _ExceptionsMode.inventory);
                  widget.onTabSelected?.call(1);
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: StaffStatCard(
                value: '${pendingCounts + pendingRequests}',
                label: s.staffNeedsDecision,
                onTap: () => widget.onTabSelected?.call(2),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        SectionHeader(
          title: s.staffNeedsDecision,
          trailing: IconButton(
            tooltip: s.staffReload,
            onPressed: _busy ? null : () => _run(_loadAll),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
        StaffActionTile(
          icon: Icons.fact_check_outlined,
          iconTone: pendingCounts > 0
              ? StaffPillTone.amber
              : StaffPillTone.mint,
          title: s.staffInventoryCounts,
          subtitle: s.staffCount,
          pillLabel: '$pendingCounts',
          pillTone: pendingCounts > 0
              ? StaffPillTone.amber
              : StaffPillTone.mint,
          onTap: () {
            setState(() => _reviewsMode = _ReviewsMode.counts);
            widget.onTabSelected?.call(2);
          },
        ),
        const SizedBox(height: 10),
        StaffActionTile(
          icon: Icons.rule_outlined,
          iconTone: pendingRequests > 0
              ? StaffPillTone.danger
              : StaffPillTone.mint,
          title: s.staffInventoryDecisions,
          subtitle: s.staffDecisionRequestsSubtitle,
          pillLabel: '$pendingRequests',
          pillTone: pendingRequests > 0
              ? StaffPillTone.danger
              : StaffPillTone.mint,
          onTap: () {
            setState(() => _reviewsMode = _ReviewsMode.requests);
            widget.onTabSelected?.call(2);
          },
        ),
        const SizedBox(height: 10),
        StaffActionTile(
          icon: Icons.local_shipping_outlined,
          title: s.staffDeliveryFailures,
          subtitle: s.staffReviewReturn,
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () {
            setState(() => _exceptionsMode = _ExceptionsMode.delivery);
            widget.onTabSelected?.call(1);
          },
        ),
        const SizedBox(height: 10),
        StaffActionTile(
          icon: Icons.inventory_2_outlined,
          title: s.staffPickExceptions,
          onTap: () {
            setState(() => _reviewsMode = _ReviewsMode.shortages);
            widget.onTabSelected?.call(2);
          },
        ),
        const SizedBox(height: 14),
        StaffActionTile(
          icon: Icons.local_shipping_outlined,
          title: s.supplierRequests,
          subtitle: s.supplierReviewHint,
          onTap: () {
            setState(() => _reviewsMode = _ReviewsMode.suppliers);
            widget.onTabSelected?.call(2);
          },
        ),
        const SizedBox(height: 14),
        StaffNoticeBanner(
          icon: Icons.verified_user_outlined,
          title: s.staffIndependentDecisions,
          body: s.staffIndependentDecisionsBody,
        ),
      ],
    );
  }

  Widget _buildExceptionsTab(BuildContext context) {
    final s = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StaffSubPageHeader(
          backLabel: s.staffNavHome,
          onBack: () => widget.onTabSelected?.call(0),
          title: s.staffNavExceptions,
          subtitle: s.workspaceManager,
        ),
        const SizedBox(height: 14),
        StaffFilterPills<_ExceptionsMode>(
          options: [
            (
              value: _ExceptionsMode.inventory,
              label: s.staffInventoryExceptions,
            ),
            (value: _ExceptionsMode.delivery, label: s.staffDeliveries),
          ],
          selected: _exceptionsMode,
          onSelected: (mode) => setState(() => _exceptionsMode = mode),
        ),
        const SizedBox(height: 14),
        if (_exceptionsMode == _ExceptionsMode.inventory) ...[
          if (_items[_Queue.exceptions]!.any(_safetyHold)) ...[
            StaffNoticeBanner(
              icon: Icons.warning_amber_rounded,
              title: s.staffDispatchBlockedTitle,
              body: s.staffDispatchBlockedBody,
              tone: StaffNoticeTone.danger,
            ),
            const SizedBox(height: 12),
          ],
          ..._buildQueueCards(_Queue.exceptions),
        ] else
          TaskPanel(
            widget.scope,
            activeTab: 1,
            forcedQueue: WorkQueue.deliveries,
            hideHome: true,
            onTabSelected: widget.onTabSelected,
          ),
      ],
    );
  }

  Widget _buildReviewsTab(BuildContext context) {
    final s = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StaffSubPageHeader(
          backLabel: s.staffNavHome,
          onBack: () => widget.onTabSelected?.call(0),
          title: s.staffNavReviews,
          subtitle: s.staffNeedsDecision,
        ),
        const SizedBox(height: 14),
        StaffFilterPills<_ReviewsMode>(
          options: [
            (value: _ReviewsMode.counts, label: s.staffInventoryCounts),
            (value: _ReviewsMode.requests, label: s.staffInventoryDecisions),
            (value: _ReviewsMode.shortages, label: s.staffTasks),
            (value: _ReviewsMode.suppliers, label: s.supplierRequests),
          ],
          selected: _reviewsMode,
          onSelected: (mode) => setState(() => _reviewsMode = mode),
        ),
        const SizedBox(height: 14),
        switch (_reviewsMode) {
          _ReviewsMode.counts => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _buildQueueCards(_Queue.counts),
          ),
          _ReviewsMode.requests => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _buildQueueCards(_Queue.requests),
          ),
          _ReviewsMode.suppliers => SupplierRequests(
            load: ({String? after}) => _api.request(
              'GET',
              '/v1/manager/stores/${widget.scope.storeId}/supplier-requests',
              jsonObject,
              query: {'after': ?after},
              staffId: widget.scope.staffId,
              cancelToken: _reads,
            ),
            decide: (id, outcome, reason) => _commands.send(
              '/v1/manager/stores/${widget.scope.storeId}/supplier-requests/$id/decision',
              jsonObject,
              body: {'outcome': outcome, 'reason': reason},
              staffId: widget.scope.staffId,
            ),
            readInvoice: _receiving.readEvidenceImage,
          ),
          _ReviewsMode.shortages => TaskPanel(
            widget.scope,
            activeTab: 1,
            forcedQueue: WorkQueue.picks,
            hideHome: true,
            onTabSelected: widget.onTabSelected,
          ),
        },
      ],
    );
  }

  String _formatRowTitle(Json row) {
    final raw =
        (row['code'] ??
                row['kind'] ??
                row['title'] ??
                row['review_status'] ??
                row['id'])
            .toString();
    if (!raw.contains('_')) return raw;
    final words = raw
        .split('_')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}');
    return words.join(' ');
  }

  List<Widget> _buildQueueCards(_Queue queue) {
    final s = context.l10n;
    final items = _items[queue]!;
    final ordered = [
      ...items.where(_safetyHold),
      ...items.where((row) => !_safetyHold(row) && _needsAction(queue, row)),
      ...items.where((row) => !_safetyHold(row) && !_needsAction(queue, row)),
    ];
    final next = _next[queue];
    if (items.isEmpty && !_busy) {
      return [EmptyView(message: s.staffNoWork)];
    }

    return [
      for (final row in ordered) ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    StaffIconBadge(
                      switch (queue) {
                        _Queue.exceptions => Icons.gpp_maybe_outlined,
                        _Queue.counts => Icons.fact_check_outlined,
                        _Queue.requests => Icons.rule_outlined,
                      },
                      tone: queue == _Queue.exceptions
                          ? StaffPillTone.danger
                          : StaffPillTone.indigo,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _formatRowTitle(row),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    if ((row['review_status'] ?? row['state'])
                        case final String status)
                      StaffStatusPill(
                        status.replaceAll('_', ' '),
                        tone: const {'PENDING', 'STALE'}.contains(status)
                            ? StaffPillTone.amber
                            : StaffPillTone.mint,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                StaffKeyValueCard(
                  rows: [
                    if (row['lot_id'] case final lot?)
                      (label: s.staffLot, value: '$lot'),
                    if (row['quantity'] case final qty?)
                      (label: s.staffQuantity, value: '$qty'),
                    if (row['reason'] case final r?)
                      (label: s.staffReason, value: '$r'),
                    if (row['acknowledgement'] case final ack?)
                      (label: s.staffAcknowledgeException, value: '$ack'),
                    if (row['review_reason'] case final rr?)
                      (label: s.staffRemarks, value: '$rr'),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (action, label) in switch (queue) {
                      _Queue.exceptions when _needsAction(queue, row) => [
                        ('acknowledge', s.staffAcknowledgeException),
                      ],
                      _Queue.counts when row['review_status'] == 'PENDING' => [
                        ('accept', s.staffConfirm),
                        ('recount', s.staffRequestRecount),
                      ],
                      _Queue.counts when row['review_status'] == 'STALE' => [
                        ('recount', s.staffRequestRecount),
                      ],
                      _Queue.requests when row['state'] == 'PENDING' => [
                        ('approve', s.staffApproveAction),
                        ('reject', s.staffRejectAction),
                      ],
                      _ => <(String, String)>[],
                    })
                      if (const {'recount', 'reject'}.contains(action))
                        OutlinedButton(
                          style: action == 'reject'
                              ? OutlinedButton.styleFrom(
                                  foregroundColor: StaffColors.dangerInk,
                                  side: const BorderSide(
                                    color: StaffColors.danger,
                                  ),
                                )
                              : null,
                          onPressed: _busy
                              ? null
                              : () => _act(queue, row, action, label),
                          child: Text(label),
                        )
                      else
                        FilledButton(
                          onPressed: _busy
                              ? null
                              : () => _act(queue, row, action, label),
                          child: Text(label),
                        ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
      ],
      if (next != null)
        OutlinedButton(
          onPressed: _busy ? null : () => _run(() => _load(queue, after: next)),
          child: Text(s.staffMore),
        ),
    ];
  }
}
