import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/core/network/staff_commands.dart';
import 'package:white_cloud_staff/core/storage/secure_store.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/features/receiving/domain/stock_count.dart';

class HttpStockCount implements StockCountRepository {
  HttpStockCount(this._api, this._store) : _commands = StaffCommands(_api);
  final StaffApi _api;
  final String _store;
  final StaffCommands _commands;
  final _reads = CancelToken();

  String get _root => '/v1/staff/stores/$_store/inventory';

  @override
  Future<Result<CountSession>> create(
    List<CountLocation> locations, {
    String? recount,
  }) => _commands.send(
    '$_root/counts',
    _decode,
    body: {
      'locations': [
        for (final location in locations)
          {'lot_id': location.lot, 'bin_id': location.bin},
      ],
      'recount_of_id': ?recount,
    },
  );

  @override
  Future<Result<CountSession>> get(String id) =>
      _api.request('GET', '$_root/counts/$id', _decode, cancelToken: _reads);

  @override
  Future<Result<CountSession>> submit(PendingCount pending) => _commands.send(
    '$_root/counts/${pending.session}/submit',
    _decode,
    durableKey: pending.key,
    body: {
      'observations': pending.observations.map(_encodeObservation).toList(),
    },
  );

  @override
  Future<Result<int>> damageRevision(String lot) => _api.request(
    'GET',
    '$_root/lots/$lot',
    (body) => jsonObject(body)['revision'] as int,
    cancelToken: _reads,
  );

  @override
  Future<Result<String>> reportDamage({
    required String lot,
    required String bin,
    required int quantity,
    required String reason,
    required String evidence,
    required int revision,
    required String key,
  }) => _commands.send(
    '$_root/damage-reports',
    (body) => jsonObject(body)['id'] as String,
    durableKey: key,
    body: {
      'lot_id': lot,
      'bin_id': bin,
      'quantity': quantity,
      'reason': reason,
      'evidence_id': evidence,
      'expected_revision': revision,
      'cause': 'DAMAGE',
    },
  );

  @override
  void cancelReads() => _reads.cancel();
}

Json _encodeObservation(CountObservation item) => {
  'line_id': item.line,
  'expected_revision': item.revision,
  'quantity': item.quantity,
  'observed_at': item.at.toUtc().toIso8601String(),
  'remarks': ?item.remarks,
  'evidence_id': ?item.evidence,
};

CountObservation _decodeObservation(Object? item) {
  final row = jsonObject(item);
  return (
    line: row['line_id'] as String,
    revision: row['expected_revision'] as int,
    quantity: row['quantity'] as int,
    at: DateTime.parse(row['observed_at'] as String),
    remarks: row['remarks'] as String?,
    evidence: row['evidence_id'] as String?,
  );
}

CountSession _decode(Object? body) {
  final row = jsonObject(body);
  return (
    id: row['id'] as String,
    actor: row['counter_id'] as String,
    review: row['review_status'] as String?,
    lines: jsonList(row['lines'])
        .map((value) {
          final line = jsonObject(value);
          return (
            id: line['id'] as String,
            location: (
              lot: line['lot_id'] as String,
              bin: line['bin_id'] as String,
            ),
            revision: line['revision'] as int,
            expected: line['expected'] as int,
            observed: line['observed'] as int?,
            productName: line['product_name'] as String?,
            batch: line['batch_no'] as String?,
            binCode: line['bin_code'] as String?,
          );
        })
        .toList(growable: false),
  );
}

class LocalCountStore {
  LocalCountStore(
    this._secure, {
    required String origin,
    required String staff,
    required String store,
  }) : _key = 'white-cloud.staff.counts.$origin.$staff.$store';
  final SecureStore _secure;
  final String _key;

  Future<Result<PendingCount?>> read() async {
    try {
      final encoded = await _secure.read(_key);
      if (encoded == null) return const Result.ok(null);
      final data = jsonObject(jsonDecode(encoded));
      return Result.ok((
        session: data['session'] as String,
        key: data['key'] as String,
        state: DraftSyncState.values.byName(data['state'] as String),
        attempts: data['attempts'] as int,
        observations: jsonList(
          data['observations'],
        ).map(_decodeObservation).toList(growable: false),
        review: data['review'] as String?,
      ));
    } on Object {
      return const Result.err(CacheFailure());
    }
  }

  Future<Result<void>> save(PendingCount count) async {
    try {
      await _secure.write(
        _key,
        jsonEncode({
          'session': count.session,
          'key': count.key,
          'state': count.state.name,
          'attempts': count.attempts,
          'observations': count.observations.map(_encodeObservation).toList(),
          'review': count.review,
        }),
      );
      return const Result.ok(null);
    } on Exception {
      return const Result.err(CacheFailure());
    }
  }
}
