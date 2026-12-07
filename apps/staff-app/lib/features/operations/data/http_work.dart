import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/core/network/staff_commands.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/features/operations/domain/work.dart';

class HttpWork implements WorkRepository {
  HttpWork(this._api, this._store) : _commands = StaffCommands(_api);

  final StaffApi _api;
  final String _store;
  final StaffCommands _commands;
  final _reads = CancelToken();
  final _scanRefs = <String, String>{};

  String get _picks => '/v1/fulfilment/stores/$_store/pick-tasks';
  String get _deliveries => '/v1/delivery/stores/$_store/tasks';

  Future<Result<T>> _read<T>(String path, T Function(Object?) decode) =>
      _api.request('GET', path, decode, cancelToken: _reads);

  @override
  Future<Result<List<TaskSummary>>> queue(WorkQueue queue) => _read(
    queue == WorkQueue.picks ? _picks : _deliveries,
    (body) => jsonList(body).map(_task).toList(growable: false),
  );

  @override
  Future<Result<PickWork>> pick(String task) => _read('$_picks/$task', (body) {
    final json = jsonObject(body);
    return (
      task: _task(json),
      revision: json['order_revision'] as int,
      allocations: jsonList(json['allocations'])
          .map((item) {
            final data = jsonObject(item);
            return (
              id: data['id'] as String,
              sku: data['sku_id'] as String,
              lot: data['lot_id'] as String,
              bin: data['bin_id'] as String,
              remaining: data['remaining'] as int,
            );
          })
          .toList(growable: false),
    );
  });

  @override
  Future<Result<void>> claim(String task) =>
      _commands.send('$_picks/$task/claim', (_) {});

  Future<Result<T>> _pickCommand<T>(
    String path,
    PickWork work,
    PickAllocation allocation, {
    required String sku,
    required String lot,
    required String bin,
    required int count,
    String? reason,
    required T Function(Object?) decode,
  }) async {
    final body = <String, Object?>{
      'expected_revision': work.revision,
      'allocation_id': allocation.id,
      'sku_id': sku,
      'lot_id': lot,
      'bin_id': bin,
      'quantity': count,
      'reason': ?reason,
    };
    final signature = jsonEncode([path, body]);
    final scan = _scanRefs.putIfAbsent(signature, commandKey);
    final result = await _commands.send(
      path,
      decode,
      body: {...body, 'scan_ref': scan},
    );
    final failure = result.failureOrNull;
    if (result.isOk ||
        failure is ServerFailure &&
            (failure.statusCode ?? 500) < 500 &&
            failure.statusCode != 429) {
      _scanRefs.remove(signature);
    }
    return result;
  }

  @override
  Future<Result<String>> scan(
    PickWork work,
    PickAllocation allocation, {
    required String sku,
    required String lot,
    required String bin,
    required int count,
  }) => _pickCommand(
    '$_picks/${work.task.id}/scans',
    work,
    allocation,
    sku: sku,
    lot: lot,
    bin: bin,
    count: count,
    decode: (body) => jsonObject(body)['id'] as String,
  );

  @override
  Future<Result<ShortPick>> short(
    PickWork work,
    PickAllocation allocation,
    int units,
    String reason,
  ) => _pickCommand(
    '$_picks/${work.task.id}/short-picks',
    work,
    allocation,
    sku: allocation.sku,
    lot: allocation.lot,
    bin: allocation.bin,
    count: units,
    reason: reason,
    decode: _short,
  );

  @override
  Future<Result<List<ShortPick>>> shortages(String task) => _read(
    '$_picks/$task/short-picks',
    (body) => jsonList(body).map(_short).toList(growable: false),
  );

  @override
  Future<Result<Bag>> createBag(String task) =>
      _commands.send('$_picks/$task/bags', _bag, body: {});

  @override
  Future<Result<Bag>> bagItem(
    String task,
    String bag,
    String scan,
    int count,
  ) => _commands.send(
    '$_picks/$task/bags/$bag/items',
    _bag,
    body: {'pick_scan_id': scan, 'quantity': count},
  );

  @override
  Future<Result<Bag>> seal(String task, Bag bag, String scannedLabel) =>
      _commands.send(
        '$_picks/$task/bags/${bag.id}/seal',
        _bag,
        body: {'label_code': scannedLabel},
      );

  @override
  Future<Result<void>> pack(PickWork work) => _commands.send(
    '$_picks/${work.task.id}/pack',
    (_) {},
    body: {'expected_revision': work.revision},
  );

  @override
  Future<Result<List<UnpickWork>>> unpick(String task) => _read(
    '$_picks/$task/unpick',
    (body) => jsonList(body)
        .map((item) {
          final row = jsonObject(item);
          return (
            id: row['id'] as String,
            scan: row['scan_id'] as String,
            quantity: row['quantity'] as int,
            reason: row['reason'] as String,
          );
        })
        .toList(growable: false),
  );

  @override
  Future<Result<void>> confirmUnpick(
    String task,
    UnpickWork work, {
    required String sku,
    required String lot,
    required String bin,
    required bool damaged,
    required List<String> bagLabels,
  }) => _commands.send(
    '$_picks/$task/unpick/${work.id}',
    (_) {},
    body: {
      'sku_id': sku,
      'lot_id': lot,
      'bin_id': bin,
      'quantity': work.quantity,
      'damaged': damaged,
      'bag_labels': bagLabels,
    },
  );

  @override
  Future<Result<RiderWork>> delivery(String task) =>
      _read('$_deliveries/$task', (body) {
        final json = jsonObject(body);
        final attempt = json['attempt'] as Json?;
        final address = json['address'] as Json?;
        return (
          task: _task(json),
          revision: json['order_revision'] as int,
          attempt: attempt?['id'] as String?,
          outstandingBags: json['outstanding_bags'] as int,
          amountDue: json['collection_due_paise'] as int?,
          address: address == null
              ? null
              : [
                  address['recipient_name'],
                  address['building'],
                  address['street'],
                  address['locality'],
                  address['city'],
                  address['state'],
                  address['postal_code'],
                ].join(', '),
          instructions: address?['delivery_instructions'] as String?,
        );
      });

  @override
  Future<Result<void>> accept(String task) =>
      _commands.send('$_deliveries/$task/accept', (_) {});

  @override
  Future<Result<void>> bagScan(String task, String label) => _commands.send(
    '$_deliveries/$task/bag-scans',
    (_) {},
    body: {'label_code': label},
  );

  @override
  Future<Result<void>> dispatch(RiderWork work) => _commands.send(
    '$_deliveries/${work.task.id}/dispatch',
    (_) {},
    body: {'expected_revision': work.revision},
  );

  @override
  Future<Result<void>> cash(RiderWork work, int paise) => _commands.send(
    '$_deliveries/${work.task.id}/cash-collection',
    (_) {},
    body: {'amount_paise': paise},
  );

  @override
  Future<Result<UpiSession>> startUpi(String task) =>
      _api.request('POST', '$_deliveries/$task/upi', (body) {
        final json = jsonObject(body);
        return (
          id: json['id'] as String,
          amount: json['amount_paise'] as int,
          expires: DateTime.parse(json['expires_at'] as String),
          image: Uri.parse(json['image_url'] as String),
        );
      });

  @override
  Future<Result<void>> verifyUpi(String task, String session) =>
      _commands.send('$_deliveries/$task/upi/$session/verify', (_) {});

  @override
  Future<Result<DeliveryChallenge>> requestProof(String task) =>
      _commands.send('$_deliveries/$task/otp', (body) {
        final json = jsonObject(body);
        return (
          id: json['challenge_id'] as String,
          expires: DateTime.parse(json['expires_at'] as String),
        );
      });

  @override
  Future<Result<void>> verifyProof(
    String task,
    DeliveryChallenge challenge,
    String code,
  ) => _api.request(
    'POST',
    '$_deliveries/$task/delivery-proof',
    (_) {},
    body: {'challenge_id': challenge.id, 'code': code},
    key: commandKey(),
  );

  @override
  Future<Result<void>> failDelivery(String task, String reason) => _commands
      .send('$_deliveries/$task/failure', (_) {}, body: {'reason': reason});

  @override
  void cancelReads() => _reads.cancel();
}

TaskSummary _task(Object? body) {
  final row = jsonObject(body);
  return (
    id: row['id'] as String,
    orderId: row['order_id'] as String,
    state: row['state'] as String,
    assignee: (row['picker_id'] ?? row['rider_id']) as String?,
  );
}

ShortPick _short(Object? body) {
  final row = jsonObject(body);
  return (
    id: row['id'] as String,
    state: row['state'] as String,
    missing: row['missing'] as int,
    unresolved: row['still_unallocated'] as int,
  );
}

Bag _bag(Object? body) {
  final row = jsonObject(body);
  return (
    id: row['id'] as String,
    label: row['label_code'] as String,
    state: row['state'] as String,
  );
}
