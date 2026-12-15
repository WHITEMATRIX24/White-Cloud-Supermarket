import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/core/theme/app_theme.dart';
import 'package:white_cloud_staff/core/network/staff_commands.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';

class CustomerReturnsPage extends ConsumerStatefulWidget {
  const CustomerReturnsPage(this.scope, {super.key});
  final StaffScope scope;
  @override
  ConsumerState<CustomerReturnsPage> createState() =>
      _CustomerReturnsPageState();
}

class _CustomerReturnsPageState extends ConsumerState<CustomerReturnsPage> {
  List<Json>? _rows;
  bool _busy = false;
  String? _error;
  late final StaffCommands _commands;
  bool get _rider => widget.scope.role == StaffRole.rider;
  String get _path =>
      '/v1/staff/stores/${widget.scope.storeId}/customer-returns/${_rider ? "rider" : "receiver"}';
  bool get _authorized {
    final grant = ref.read(selectedGrantProvider);
    return mounted &&
        grant?.role == widget.scope.role &&
        grant?.storeId == widget.scope.storeId &&
        ref.read(authControllerProvider).asData?.value?.id ==
            widget.scope.staffId;
  }

  @override
  void initState() {
    super.initState();
    _commands = StaffCommands(ref.read(staffApiProvider));
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!_authorized || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await _commands.api.request(
      'GET',
      _path,
      (body) => jsonList(body).map(jsonObject).toList(),
      staffId: widget.scope.staffId,
    );
    if (!mounted || !_authorized) return;
    setState(() {
      _busy = false;
      _rows = result.valueOrNull;
      _error = result.failureOrNull?.localizedMessage(context);
    });
  }

  Future<void> _open(Json item) async {
    if (!_authorized || _busy) return;
    final plan = jsonObject(item['plan']);
    final lines = jsonList(plan['lines']).map(jsonObject).toList();
    final bins = jsonList(plan['bins']).map(jsonObject).toList();
    final checks = <String>{};
    String? bin;
    String note = '';
    final body = await showDialog<Json>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(
            _rider ? 'Confirm return pickup' : 'Receive returned products',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Check the physical product, batch and exact quantity. If anything differs, contact the Manager before confirming.',
                ),
                for (final line in lines)
                  CheckboxListTile(
                    value: checks.contains(line['scan_id']),
                    title: Text(line['name'] as String),
                    subtitle: Text(
                      'Batch ${line['batch']} ? ${line['quantity']} units',
                    ),
                    onChanged: (v) => update(() {
                      if (v == true) {
                        checks.add(line['scan_id'] as String);
                      } else {
                        checks.remove(line['scan_id']);
                      }
                    }),
                  ),
                if (!_rider)
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Actual return storage bin',
                    ),
                    items: [
                      for (final b in bins)
                        DropdownMenuItem(
                          value: b['id'] as String,
                          child: Text(b['code'] as String),
                        ),
                    ],
                    onChanged: (v) => update(() => bin = v),
                  ),
                TextFormField(
                  maxLength: 240,
                  decoration: InputDecoration(
                    labelText: _rider
                        ? 'Pickup confirmation note'
                        : 'Condition / inspection note',
                  ),
                  onChanged: (v) => update(() => note = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed:
                  checks.length == lines.length &&
                      lines.isNotEmpty &&
                      note.trim().length >= 4 &&
                      (_rider || bin != null)
                  ? () => Navigator.pop(context, <String, Object?>{
                      'action': _rider ? 'collect' : 'receive',
                      'expected_revision': plan['revision'],
                      'confirmed': true,
                      'reason': note.trim(),
                      'lines': [
                        for (final l in lines)
                          {'scan_id': l['scan_id'], 'quantity': l['quantity']},
                      ],
                      if (!_rider) 'bin_id': bin,
                    })
                  : null,
              child: const Text('Confirm physical handover'),
            ),
          ],
        ),
      ),
    );
    if (body == null || !_authorized) return;
    await _save(item, body);
  }

  Future<void> _save(Json item, Json body) async {
    if (!_authorized || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await _commands.send(
      '$_path/${item['case_id']}',
      jsonObject,
      body: body,
      staffId: widget.scope.staffId,
    );
    if (!_authorized) return;
    setState(() {
      _busy = false;
      _error = result.failureOrNull?.localizedMessage(context);
    });
    if (result.isOk) {
      await _load();
    } else if (mounted) {
      final retry = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Return not confirmed'),
          content: Text(
            _error ??
                'Unable to confirm return. Retry the same request or refresh the queue.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Refresh'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Retry same request'),
            ),
          ],
        ),
      );
      if (retry == true && _authorized) {
        await _save(item, body);
      } else if (_authorized) {
        await _load();
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_rider ? 'Return pickups' : 'Receive customer returns'),
      actions: [
        IconButton(
          onPressed: _busy ? null : _load,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: _busy
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (_rider && _rows != null) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.assignment_return_outlined,
                            color: StaffColors.indigo,
                            size: 32,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${_rows!.length} pending pickups',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const Text(
                                  'Verify products and quantities before confirming.',
                                  style: TextStyle(color: StaffColors.muted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_rows?.isEmpty == true)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: Column(
                      children: [
                        if (_rider)
                          const Icon(
                            Icons.check_circle_outline,
                            size: 44,
                            color: StaffColors.mintInk,
                          ),
                        const SizedBox(height: 10),
                        const Text('No pending returns'),
                      ],
                    ),
                  ),
                for (final item in _rows ?? const <Json>[])
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            item['reference'] as String,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          if (item['address'] case final String address)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(address),
                            ),
                          for (final line in jsonList(
                            jsonObject(item['plan'])['lines'],
                          ).map(jsonObject))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(line['name'] as String),
                              subtitle: Text('Batch ${line['batch']}'),
                              trailing: Text('${line['quantity']} units'),
                            ),
                          FilledButton(
                            onPressed: () => _open(item),
                            child: Text(
                              _rider
                                  ? 'Collect products'
                                  : 'Receive and inspect',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    ),
  );
}
