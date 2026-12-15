import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

class SupplierHistoryDialog extends StatelessWidget {
  const SupplierHistoryDialog({super.key, required this.load});
  final Future<Result<Json>> Function({String? after}) load;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.l10n.supplierHistory),
    content: SizedBox(
      width: 440,
      height: 430,
      child: SupplierRequests(load: load),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.cancel),
      ),
    ],
  );
}

class SupplierRequests extends StatefulWidget {
  const SupplierRequests({
    super.key,
    required this.load,
    this.decide,
    this.readInvoice,
  });
  final Future<Result<Json>> Function({String? after}) load;
  final Future<Result<Json>> Function(String id, String outcome, String reason)?
  decide;
  final Future<Result<List<int>>> Function(String id)? readInvoice;
  @override
  State<SupplierRequests> createState() => _SupplierRequestsState();
}

class _SupplierRequestsState extends State<SupplierRequests> {
  Json? _page;
  String? _after, _error;
  bool _loading = true, _busy = false;
  final _previous = <String?>[];
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final result = await widget.load(after: _after);
    if (!mounted) return;
    setState(() {
      _page = result.valueOrNull;
      _error = result.failureOrNull?.localizedMessage(context);
      _loading = false;
    });
  }

  String _status(String? code) {
    final s = context.l10n;
    return switch (code) {
      'APPROVED' => s.supplierApproved,
      'REJECTED' => s.supplierRejected,
      _ => s.supplierPending,
    };
  }

  Future<void> _review(Json row) async {
    final decide = widget.decide;
    final read = widget.readInvoice;
    if (decide == null || read == null || _busy) return;
    final s = context.l10n;
    final result = await showDialog<({String outcome, String reason})>(
      context: context,
      builder: (_) => _SupplierDecisionDialog(row: row, readInvoice: read),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    final saved = await decide(
      row['id'] as String,
      result.outcome,
      result.reason,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (saved.isOk) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(s.supplierDecisionSaved)));
      await _refresh();
    } else {
      setState(() => _error = saved.failureOrNull?.localizedMessage(context));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final page = _page;
    final items = (page?['items'] as List<Object?>? ?? [])
        .map(jsonObject)
        .toList();
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  s.supplierRequests,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: s.supplierRefresh,
                onPressed: _loading || _busy ? null : _refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          if (page != null)
            Row(
              children: [
                for (final (name, key) in [
                  (s.supplierPending, 'pending'),
                  (s.supplierApproved, 'approved'),
                  (s.supplierRejected, 'rejected'),
                ])
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          children: [
                            Text(
                              '${page[key] ?? 0}',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            Text(
                              name,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(_error!, style: TextStyle(color: colors.error)),
            ),
          if (!_loading && items.isEmpty && _error == null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(s.supplierNoRequests),
            ),
          for (final row in items)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.local_shipping_outlined),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${row['name']}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        Chip(label: Text(_status(row['status'] as String?))),
                      ],
                    ),
                    if (row['requester_name'] != null)
                      Text('${row['requester_name']}'),
                    Text('${row['phone']}'),
                    Text('${row['address']}'),
                    if (row['decision_reason'] != null)
                      Text('${s.supplierReason}: ${row['decision_reason']}'),
                    if (widget.decide != null && row['status'] == 'PENDING')
                      FilledButton(
                        onPressed: _busy ? null : () => _review(row),
                        child: Text(s.supplierReview),
                      ),
                  ],
                ),
              ),
            ),
          if (_previous.isNotEmpty || page?['next_after'] != null)
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: _loading || _previous.isEmpty
                        ? null
                        : () {
                            _after = _previous.removeLast();
                            _refresh();
                          },
                    child: Text(s.supplierBack),
                  ),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: _loading || page?['next_after'] == null
                        ? null
                        : () {
                            _previous.add(_after);
                            _after = page!['next_after'] as String;
                            _refresh();
                          },
                    child: Text(s.supplierNext),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _SupplierDecisionDialog extends StatefulWidget {
  const _SupplierDecisionDialog({required this.row, required this.readInvoice});
  final Json row;
  final Future<Result<List<int>>> Function(String) readInvoice;
  @override
  State<_SupplierDecisionDialog> createState() =>
      _SupplierDecisionDialogState();
}

class _SupplierDecisionDialogState extends State<_SupplierDecisionDialog> {
  final _reason = TextEditingController();
  late final _invoice = widget.readInvoice(
    widget.row['invoice_evidence_id'] as String,
  );
  bool _checked = false;
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text('${widget.row['name']}'),
      content: SizedBox(
        width: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.supplierReviewHint),
            const SizedBox(height: 8),
            Text('${s.receiver3SupplierPhone}: ${widget.row['phone']}'),
            Text('${s.receiver3SupplierGst}: ${widget.row['gstin'] ?? "—"}'),
            Text('${s.receiver3SupplierAddress}: ${widget.row['address']}'),
            const SizedBox(height: 12),
            FutureBuilder<Result<List<int>>>(
              future: _invoice,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final bytes = snapshot.data?.valueOrNull;
                if (bytes == null) return Text(s.supplierInvoiceFailed);
                return Column(
                  children: [
                    SizedBox(
                      height: 240,
                      child: InteractiveViewer(
                        minScale: 1,
                        maxScale: 5,
                        child: Image.memory(
                          Uint8List.fromList(bytes),
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) =>
                              Text(s.supplierInvoiceFailed),
                        ),
                      ),
                    ),
                    CheckboxListTile(
                      value: _checked,
                      onChanged: (v) => setState(() => _checked = v ?? false),
                      title: Text(s.supplierReviewHint),
                    ),
                  ],
                );
              },
            ),
            TextField(
              controller: _reason,
              minLines: 2,
              maxLines: 3,
              maxLength: 500,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: s.supplierReason),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        OutlinedButton(
          onPressed: _reason.text.trim().length < 3
              ? null
              : () => Navigator.pop(context, (
                  outcome: 'REJECTED',
                  reason: _reason.text.trim(),
                )),
          child: Text(s.supplierReject),
        ),
        FilledButton(
          onPressed: !_checked || _reason.text.trim().length < 3
              ? null
              : () => Navigator.pop(context, (
                  outcome: 'APPROVED',
                  reason: _reason.text.trim(),
                )),
          child: Text(s.supplierApprove),
        ),
      ],
    );
  }
}
