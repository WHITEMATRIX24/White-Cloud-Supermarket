import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/core/network/staff_commands.dart';
import 'package:white_cloud_staff/core/theme/app_spacing.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/home/presentation/operation_dialog.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

enum _Queue { exceptions, counts, requests }

class ManagerInventoryPanel extends ConsumerStatefulWidget {
  const ManagerInventoryPanel(this.scope, {super.key});
  final StaffScope scope;

  @override
  ConsumerState<ManagerInventoryPanel> createState() =>
      _ManagerInventoryPanelState();
}

class _ManagerInventoryPanelState extends ConsumerState<ManagerInventoryPanel> {
  final _reads = CancelToken();
  late final StaffApi _api = ref.read(staffApiProvider);
  late final StaffCommands _commands = StaffCommands(_api);
  _Queue? _queue;
  List<Json> _items = [];
  String? _message;
  String? _next;
  bool _busy = false;
  String get _base => '/v1/manager/stores/${widget.scope.storeId}/inventory';
  bool get _assigned =>
      mounted &&
      ref.read(selectedGrantProvider) ==
          (role: StaffRole.manager, storeId: widget.scope.storeId) &&
      ref.read(authControllerProvider).asData?.value?.id ==
          widget.scope.staffId;

  @override
  void dispose() {
    _reads.cancel();
    super.dispose();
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
      _queue = queue;
      _items = [
        if (after != null) ..._items,
        ...jsonList(page['items']).map(jsonObject),
      ];
      _next = page['next_after'] as String?;
    });
  }

  Future<void> _act(_Queue queue, Json row, String action, String label) async {
    final reason = await requestFields(context, label, [
      field(context.l10n.staffReason),
    ]);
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
    final queue = _queue;
    final queues = {
      _Queue.exceptions: s.staffInventoryExceptions,
      _Queue.counts: s.staffInventoryCounts,
      _Queue.requests: s.staffInventoryDecisions,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final option in queues.entries)
              ChoiceChip(
                selected: queue == option.key,
                onSelected: _busy ? null : (_) => _run(() => _load(option.key)),
                label: Text(option.value),
              ),
          ],
        ),
        if (_busy) LinearProgressIndicator(semanticsLabel: s.staffReload),
        if (_message case final message?)
          Semantics(liveRegion: true, child: Text(message)),
        if (queue != null) ...[
          SectionHeader(title: queues[queue]!),
          if (_items.isEmpty && !_busy) EmptyView(message: s.staffNoWork),
          for (final row in _items)
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(switch (queue) {
                      _Queue.exceptions => Icons.inventory_2_outlined,
                      _Queue.counts => Icons.fact_check_outlined,
                      _Queue.requests => Icons.rule_outlined,
                    }),
                    title: Text(
                      '${row['code'] ?? row['review_status'] ?? row['kind'] ?? row['id']}',
                    ),
                    subtitle: Text(
                      [
                        row['id'],
                        row['lot_id'],
                        row['reason'],
                        row['acknowledgement'],
                        row['review_reason'],
                        row['quantity'],
                      ].whereType<Object>().join('\n'),
                    ),
                  ),
                  if ((row['review_status'] ?? row['state'])
                      case final String status)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                        child: BrandStatus(
                          status.replaceAll('_', ' '),
                          tone: const {'PENDING', 'STALE'}.contains(status)
                              ? BrandStatusTone.warning
                              : BrandStatusTone.neutral,
                        ),
                      ),
                    ),
                  Wrap(
                    spacing: AppSpacing.sm,
                    children: [
                      for (final (action, label) in switch (queue) {
                        _Queue.exceptions when row['acknowledged_at'] == null =>
                          [('acknowledge', s.staffAcknowledgeException)],
                        _Queue.counts when row['review_status'] == 'PENDING' =>
                          [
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
                        TextButton(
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
          if (_next case final next?)
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _run(() => _load(queue, after: next)),
              child: Text(s.staffMore),
            ),
        ],
      ],
    );
  }
}
