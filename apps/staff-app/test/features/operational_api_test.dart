import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/features/assisted/data/http_assisted.dart';
import 'package:white_cloud_staff/features/assisted/domain/assisted.dart';
import 'package:white_cloud_staff/features/operations/data/http_work.dart';
import 'package:white_cloud_staff/features/operations/domain/work.dart';

import '../support/recording_transport.dart';
import '../support/staff_fixture.dart';

const _task = 'task';
const _pick = (
  task: (
    id: _task,
    orderId: 'order',
    state: 'ASSIGNED',
    assignee: staffUser as String?,
  ),
  revision: 4,
  allocations: [_allocation],
  safetyBlocked: false,
  scans: <AcceptedScan>[],
  bags: <ExistingBag>[],
);
const _allocation = (
  id: 'allocation',
  sku: 'sku',
  lot: 'lot',
  bin: 'bin',
  remaining: 2,
  name: null as String?,
  skuCode: null as String?,
  batch: null as String?,
  binCode: null as String?,
  expiry: null as String?,
  image: null as Uri?,
);
const _delivery = (
  task: (
    id: _task,
    orderId: 'order',
    state: 'OUT_FOR_DELIVERY',
    assignee: staffUser as String?,
  ),
  revision: 7,
  attempt: 'attempt' as String?,
  outstandingBags: 0,
  amountDue: 3000 as int?,
  address: null as String?,
  instructions: null as String?,
  contactPhone: null as String?,
  orderStatus: null as String?,
  attemptNumber: null as int?,
  attemptState: null as String?,
  collectionState: null as String?,
  payment: null as CollectedPayment?,
  exceptions: <String>[],
  bagsReturned: 0,
  reattemptAvailable: false,
);

void main() {
  test(
    'uncertain pick scan retains its exact allocation, revision and key',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://fixture.invalid'));
      addTearDown(dio.close);
      late final RecordingAdapter adapter;
      adapter = RecordingAdapter((r) async {
        if (adapter.requests.length == 1) {
          throw DioException.receiveTimeout(
            timeout: const Duration(seconds: 1),
            requestOptions: r,
          );
        }
        return response({'id': 'scan'});
      });
      dio.httpClientAdapter = adapter;
      final repo = HttpWork(StaffApi(dio), staffStoreA);
      Future<void> submit(bool fail) async {
        final result = await repo.scan(
          _pick,
          _allocation,
          sku: 'sku',
          lot: 'lot',
          bin: 'bin',
          count: 1,
        );
        expect(result.isErr, fail);
        if (!fail) expect(result.valueOrNull, 'scan');
      }

      await submit(true);
      await submit(false);
      final first = adapter.requests.first;
      final body = jsonObject(first.data);
      expect(
        first.path,
        '/v1/fulfilment/stores/$staffStoreA/pick-tasks/$_task/scans',
      );
      expect(body['expected_revision'], 4);
      expect(body['allocation_id'], 'allocation');
      expect(body['lot_id'], 'lot');
      expect(body['bin_id'], 'bin');
      expect(first.data, adapter.requests.last.data);
      expect(
        first.headers['Idempotency-Key'],
        adapter.requests.last.headers['Idempotency-Key'],
      );
    },
  );

  test('held or incorrect allocations surface the server denial', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://fixture.invalid'));
    addTearDown(dio.close);
    final adapter = RecordingAdapter(
      (_) async => response({
        'detail': {'code': 'PICK_SCAN_MISMATCH'},
      }, status: 409),
    );
    dio.httpClientAdapter = adapter;
    final result = await HttpWork(StaffApi(dio), staffStoreA).scan(
      _pick,
      _allocation,
      sku: 'sku',
      lot: 'wrong-lot',
      bin: 'bin',
      count: 1,
    );
    expect(
      result.failureOrNull,
      isA<ServerFailure>().having(
        (failure) => failure.code,
        'code',
        'PICK_SCAN_MISMATCH',
      ),
    );
    expect(adapter.requests, hasLength(1));
  });

  test('Rider uses distinct online cash and delivery-proof requests', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://fixture.invalid'));
    addTearDown(dio.close);
    final adapter = RecordingAdapter((r) async {
      if (r.path.endsWith('/cash-collection')) {
        return response({'amount_paise': 3000}, status: 201);
      }
      return response({
        'detail': {'code': 'DELIVERY_OTP_INVALID_OR_EXPIRED'},
      }, status: 409);
    });
    dio.httpClientAdapter = adapter;
    final repo = HttpWork(StaffApi(dio), staffStoreA);
    expect((await repo.cash(_delivery, 3000)).isOk, isTrue);
    final DeliveryChallenge challenge = (
      id: 'challenge',
      expires: DateTime.utc(2030),
    );
    expect((await repo.verifyProof(_task, challenge, '123456')).isErr, isTrue);
    expect(adapter.requests.first.data, {'amount_paise': 3000});
    expect(adapter.requests.last.data, {
      'challenge_id': 'challenge',
      'code': '123456',
    });
    expect(
      adapter.requests.first.headers['Idempotency-Key'],
      isNot(adapter.requests.last.headers['Idempotency-Key']),
    );
  });

  test(
    'assisted placement submits the exact revision and accepted quote total',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://fixture.invalid'));
      addTearDown(dio.close);
      final adapter = RecordingAdapter(
        (_) async => response({
          'public_ref': 'WC-REF',
          'status': 'CONFIRMED',
          'payment_status': 'COLLECTION_DUE',
          'payment_link_queued': false,
        }, status: 201),
      );
      dio.httpClientAdapter = adapter;
      final repo = HttpAssisted(StaffApi(dio), staffStoreA);
      final CallQuote quote = (
        id: 'quote',
        revision: 3,
        total: 2250,
        delivery: 200,
        tax: 50,
        expires: DateTime.utc(2030),
        start: DateTime.utc(2030),
        end: DateTime.utc(2030),
        lines: [],
      );
      final order = await repo.place('session', quote, CallPayment.atDoor);
      expect(order.valueOrNull?.payment, 'COLLECTION_DUE');
      final request = adapter.requests.single;
      expect(
        request.path,
        '/v1/call-desk/stores/$staffStoreA/assisted/session/orders',
      );
      expect(request.data, {
        'quote_id': 'quote',
        'expected_revision': 3,
        'payable_paise': 2250,
        'customer_confirmed': true,
        'mode': 'PAY_AT_DOOR',
      });
    },
  );
}
