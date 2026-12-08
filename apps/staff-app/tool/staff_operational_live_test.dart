import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/core/network/staff_commands.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/features/assisted/data/http_assisted.dart';
import 'package:white_cloud_staff/features/assisted/domain/assisted.dart';
import 'package:white_cloud_staff/features/auth/data/staff_session.dart';
import 'package:white_cloud_staff/features/operations/data/http_work.dart';
import 'package:white_cloud_staff/features/operations/domain/work.dart';
import 'package:white_cloud_staff/features/receiving/data/http_receiving.dart';
import 'package:white_cloud_staff/features/receiving/data/http_stock_count.dart';
import 'package:white_cloud_staff/features/receiving/data/offline_evidence.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/features/receiving/domain/stock_count.dart';

import '../test/support/recording_transport.dart';

T accepted<T>(Result<T> result) => result.when(
  ok: (value) => value,
  err: (failure) => throw StateError(switch (failure) {
    ServerFailure(:final statusCode, :final code) =>
      'Staff API $statusCode ($code)',
    _ => failure.toString(),
  }),
);

void main() {
  const endpoint = String.fromEnvironment('STAFF_E2E_ORIGIN');
  const system = bool.fromEnvironment('SYSTEM_E2E');
  const assisted = bool.fromEnvironment('ASSISTED_E2E');
  const scenario = String.fromEnvironment('SYSTEM_SCENARIO');
  late Uri origin;
  late Dio control;
  late Json fixture;
  late String store;
  late String riderId;
  late StaffApi receiverApi;
  late StaffApi managerApi;
  late StaffApi pickerApi;
  late StaffApi deskApi;
  late HttpAssisted desk;
  late HttpWork picker;
  late HttpWork manager;
  late HttpWork rider;
  late HttpReceiving receiver;
  late String newReceiptLot;
  final clients = <(Dio, StaffSession)>[];

  final roleSessions =
      <
        String,
        ({StaffApi api, StaffSession session, MemorySecureStore storage})
      >{};

  Future<StaffApi> login(String role) async {
    final dio = Dio(BaseOptions(baseUrl: origin.toString()));
    final api = StaffApi(dio);
    final secretStore = MemorySecureStore();
    final session = StaffSession(api, secretStore, origin);
    dio.interceptors.add(session);
    clients.add((dio, session));
    final staff = accepted(
      await session.login(
        '$role.workflow',
        'fixture-password-for-white-cloud',
        role == 'manager' ? fixture['manager_code'] as String : null,
      ),
    );
    expect(staff.grants.single.storeId, store);
    expect(staff.stores[store]?.code, 'STORE');
    expect(staff.mfaVerified, role == 'manager');
    roleSessions[role] = (api: api, session: session, storage: secretStore);
    return api;
  }

  Future<Json> command(StaffApi api, String path, Json body) async =>
      accepted(await StaffCommands(api).send(path, jsonObject, body: body));

  setUpAll(() async {
    origin = Uri.parse(endpoint);
    expect(origin.host, '127.0.0.1');
    control = Dio(BaseOptions(baseUrl: origin.origin));
    fixture = jsonObject(
      (await control.get<Object?>('/__staff_test__/context')).data,
    );
    store = fixture['store'] as String;
    riderId = fixture['rider_id'] as String;
    managerApi = await login('manager');
    receiverApi = await login('receiver');
    receiver = HttpReceiving(receiverApi, store);
    deskApi = await login('call_desk_agent');
    desk = HttpAssisted(deskApi, store);
    pickerApi = await login('picker_packer');
    picker = HttpWork(pickerApi, store);
    manager = HttpWork(managerApi, store);
    rider = HttpWork(await login('rider'), store);
  });

  tearDownAll(() async {
    for (final (dio, session) in clients) {
      dio.close(force: true);
      await session.dispose();
    }
    await control.post<Object?>('/__staff_test__/completed');
    control.close(force: true);
  });

  String deliveryPath(String id) => '/v1/delivery/stores/$store/tasks/$id';
  Future<Json> records() async =>
      jsonObject((await control.get<Object?>('/__staff_test__/records')).data);

  Future<CallOrder> assistedOrder(
    String reference, {
    CallPayment mode = CallPayment.atDoor,
  }) async {
    final policy = accepted(await desk.policy());
    expect(
      policy.methods,
      containsAll([CallPayment.hosted, CallPayment.atDoor]),
    );
    final session = accepted(await desk.lookup('+919810000001'));
    expect(
      accepted(await desk.monitor()).any((row) => row.session.id == session.id),
      isTrue,
    );
    expect((await desk.addresses(session.id)).isErr, isTrue);
    accepted(await desk.consent(session.id, reference));
    final address = accepted(await desk.addresses(session.id)).single;
    final revision = accepted(await desk.address(session.id, address.id));
    final product = accepted(
      await desk.catalogue(null),
    ).products.firstWhere((item) => item.name == 'Cleaner');
    final edited = accepted(
      await desk.change(session.id, revision, product.id, CartEdit.add, 1),
    );
    final recovered = accepted(await desk.recover(session.id));
    expect(recovered.revision, edited);
    expect(recovered.items.single.quantity, 1);
    final quote = accepted(await desk.quote(session.id, edited));
    expect(quote.total, greaterThan(0));
    expect(quote.total, lessThanOrEqualTo(policy.maxAmount));
    expect(quote.lines.single.quantity, 1);
    final order = accepted(await desk.place(session.id, quote, mode));
    final monitored = accepted(
      await desk.monitor(),
    ).firstWhere((row) => row.reference == order.reference);
    expect(
      monitored.status,
      mode == CallPayment.hosted ? 'PENDING_PAYMENT' : 'CONFIRMED',
    );
    expect(
      monitored.collection,
      mode == CallPayment.hosted ? null : 'COLLECTION_DUE',
    );
    expect(monitored.link, mode == CallPayment.hosted ? 'QUEUED' : null);
    expect(monitored.total, quote.total);
    expect(monitored.consentedAt, isNotNull);
    expect(monitored.confirmedAt, isNotNull);
    return order;
  }

  Future<({String task, Bag bag, PickAllocation allocation, String pick})>
  pack({String? orderId, bool replayOnce = false}) async {
    final queued = accepted(await picker.queue(WorkQueue.picks)).singleWhere(
      (task) =>
          task.state == 'QUEUED' &&
          (orderId == null || task.orderId == orderId),
    );
    accepted(await picker.claim(queued.id));
    final assigned = accepted(await picker.pick(queued.id));
    final allocation = assigned.allocations.single;
    expect(allocation.name, 'Cleaner');
    expect(allocation.skuCode, 'CLEANER');
    expect(allocation.binCode, 'PENDING');
    expect(allocation.batch, 'B1');
    Future<T> acceptMutation<T>(Future<Result<T>> Function() action) async {
      if (replayOnce) {
        expect((await action()).failureOrNull, isA<NetworkFailure>());
      }
      return accepted(await action());
    }

    final scan = await acceptMutation(
      () => picker.scan(
        assigned,
        allocation,
        sku: allocation.sku,
        lot: allocation.lot,
        bin: allocation.bin,
        count: 1,
      ),
    );
    final bag = accepted(await picker.createBag(queued.id));
    accepted(await picker.bagItem(queued.id, bag.id, scan, 1));
    final restarted = HttpWork(pickerApi, store);
    final recovered = accepted(await restarted.pick(queued.id));
    expect(recovered.scans.single.id, scan);
    expect(recovered.bags.single.items.single.scan, scan);
    expect(recovered.bags.single.bag.label, bag.label);
    accepted(await restarted.seal(queued.id, bag, bag.label));
    final packedInput = accepted(await restarted.pick(queued.id));
    await acceptMutation(() => restarted.pack(packedInput));
    expect(accepted(await restarted.pick(queued.id)).task.state, 'PACKED');
    final delivery = accepted(
      await manager.queue(WorkQueue.deliveries),
    ).firstWhere((task) => task.orderId == queued.orderId);
    accepted(await manager.delivery(delivery.id));
    await command(managerApi, '${deliveryPath(delivery.id)}/assignment', {
      'rider_id': riderId,
    });
    accepted(await rider.accept(delivery.id));
    accepted(await rider.bagScan(delivery.id, bag.label));
    return (
      task: delivery.id,
      bag: bag,
      allocation: allocation,
      pick: queued.id,
    );
  }

  Future<void> verifyPickingReplay(String orderId) async {
    final queued = accepted(
      await picker.queue(WorkQueue.picks),
    ).singleWhere((task) => task.orderId == orderId && task.state == 'QUEUED');
    // The workflow below is performed by pack; match only its two affected paths.
    final paths = {
      '/v1/fulfilment/stores/$store/pick-tasks/${queued.id}/scans',
      '/v1/fulfilment/stores/$store/pick-tasks/${queued.id}/pack',
    };
    final observed = <String, List<(Object?, String)>>{};
    final transport = pickerApi.dio;
    final fault = InterceptorsWrapper(
      onResponse: (response, handler) {
        final request = response.requestOptions;
        if (request.method != 'POST' || !paths.contains(request.path)) {
          handler.next(response);
          return;
        }
        final requests = observed.putIfAbsent(request.path, () => []);
        requests.add((
          request.headers['Idempotency-Key'],
          jsonEncode(request.data),
        ));
        if (requests.length == 1) {
          handler.reject(
            DioException.connectionError(
              requestOptions: request,
              reason: 'Dropped accepted Staff mutation response',
            ),
          );
          return;
        }
        handler.next(response);
      },
    );
    transport.interceptors.add(fault);
    try {
      final work = await pack(orderId: orderId, replayOnce: true);
      final persisted = accepted(await picker.pick(work.pick));
      expect(persisted.scans.single.inCustody, 1);
      expect(persisted.bags.single.items.single.quantity, 1);
      expect(observed.keys.toSet(), paths);
      for (final attempts in observed.values) {
        expect(attempts, hasLength(2));
        expect(attempts.first.$1, isA<String>());
        expect(attempts.last, attempts.first);
      }
      accepted(await rider.dispatch(accepted(await rider.delivery(work.task))));
      final challenge = accepted(await rider.requestProof(work.task));
      final otp =
          jsonObject(
                (await control.get<Object?>(
                  '/__staff_test__/otp/${challenge.id}',
                )).data,
              )['code']
              as String;
      accepted(await rider.verifyProof(work.task, challenge, otp));
    } finally {
      transport.interceptors.remove(fault);
    }
  }

  Future<Json> waitForSystem(String field) async {
    for (var retry = 0; retry < 140; retry++) {
      final state = jsonObject(
        (await control.get<Object?>('/__system__/state')).data,
      );
      if (state[field] == true) return state;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    throw StateError('Cross-client milestone did not reach $field');
  }

  Future<void> onboardProduct() async {
    final lookup = accepted(
      await receiver.lookup((
        scheme: BarcodeScheme.internal,
        barcode: 'WC-WIRE-APPROVAL',
      )),
    );
    var draft = accepted(
      await receiver.sync((
        key: commandKey(),
        query: (scheme: BarcodeScheme.internal, barcode: lookup.barcode),
        lookupId: lookup.id,
        state: DraftSyncState.local,
        server: null,
        attempts: 0,
      )),
    );
    final png = Uint8List.fromList(base64Decode(fixture['png'] as String));
    final label = accepted(await receiver.upload(png, 'image/png', 'LABEL'));
    final photo = accepted(
      await receiver.upload(png, 'image/png', 'PRODUCT_IMAGE'),
    );
    draft = accepted(await receiver.attach(draft, label));
    draft = accepted(await receiver.attach(draft, photo));
    final tax = accepted(
      await receiver.choices(ReceivingOption.tax, ''),
    ).first.id;
    final supplier = accepted(
      await receiver.choices(ReceivingOption.suppliers, ''),
    ).single.id;
    final bin = accepted(
      await receiver.choices(ReceivingOption.bins, 'PENDING'),
    ).single.id;
    draft = accepted(
      await receiver.edit(
        draft,
        supplier: supplier,
        fields: {
          'name': 'Staff wire test package',
          'brand': 'Fixture',
          'net_quantity': '250',
          'quantity_unit': 'ml',
          'mrp_paise': 5200,
          'is_packaged_food': false,
          'category_id': fixture['category'],
          'tax_classification_id': tax,
          'manufacturer': {
            'state': 'CAPTURED',
            'value': 'Fixture manufacturer',
          },
        },
      ),
    );
    for (final field in accepted(
      await receiver.comparison(draft.id),
    ).observations) {
      draft = accepted(
        await receiver.confirm(
          draft,
          field,
          label,
          'Read directly from test packaging',
        ),
      );
    }
    draft = accepted(
      await receiver.requestReview(
        draft,
        'All fixture label declarations captured',
      ),
    );
    draft = accepted(await receiver.submit(draft));
    expect(draft.state, 'SUBMITTED');
    final version = accepted(
      await receiver.choices(
        ReceivingOption.versions,
        'Staff wire test package',
      ),
    ).single;
    final approval = '/v1/manager/products/${version.id}/approval/approve';
    final body = {
      'store_id': store,
      'reason': 'Independent physical label review',
      'expected_decision_id': null,
      'evidence_ids': [label, photo],
    };
    expect(
      (await StaffCommands(
        receiverApi,
      ).send(approval, jsonObject, body: body)).isErr,
      isTrue,
    );
    if (system) {
      final source = accepted(
        await receiver.upload(png, 'image/png', 'PRODUCT'),
      );
      final lotEvidence = accepted(
        await receiver.upload(png, 'image/png', 'LOT'),
      );
      await control.post<Object?>(
        '/__system__/draft',
        data: {
          'draft': draft.id,
          'version': version.id,
          'label': label,
          'photo': photo,
          'source': source,
          'lot_evidence': lotEvidence,
        },
      );
      await waitForSystem('product_approved');
    } else {
      await command(managerApi, approval, body);
    }
    final reviewed = accepted(
      await receiver.draftHistory(),
    ).firstWhere((entry) => entry.draft.id == draft.id);
    expect(reviewed.outcome, 'APPROVED');
    final receipt = accepted(
      await receiver.receive(
        supplier: supplier,
        version: version.id,
        batch: 'WIRE-RECEIPT',
        bin: bin,
        quantity: 2,
        mrp: 5200,
        expires: '2028-08-25',
      ),
    );
    final row = accepted(
      await receiver.receiptHistory(),
    ).firstWhere((entry) => entry.id == receipt);
    expect(row.lots, 1);
    expect(row.blocked, 2);
    final received = accepted(
      await receiver.lots(),
    ).singleWhere((entry) => entry.batch == 'WIRE-RECEIPT');
    expect(received.available, 0);
    expect(received.blocked, 2);
    newReceiptLot = received.id;
    if (system) await control.post<Object?>('/__system__/lot/${received.id}');
  }

  if (system && scenario == 'E') {
    test(
      'concurrent assisted checkout shares stock, capacity and closure limits',
      () async {
        Future<CallOrder?> contendDesk(
          String ref,
          String caseName,
          String expectedLossCode,
        ) async {
          final session = accepted(await desk.lookup('+919810000001'));
          accepted(await desk.consent(session.id, ref));
          final address = accepted(await desk.addresses(session.id)).first;
          final revision = accepted(await desk.address(session.id, address.id));
          final product = accepted(
            await desk.catalogue(null),
          ).products.firstWhere((item) => item.name == 'Cleaner');
          final edited = accepted(
            await desk.change(
              session.id,
              revision,
              product.id,
              CartEdit.add,
              1,
            ),
          );
          final quote = accepted(await desk.quote(session.id, edited));
          await control.post<Object?>(
            '/__scenario_e__/barrier/$caseName?parties=2',
          );
          final key = commandKey();
          final result = await desk.place(
            session.id,
            quote,
            CallPayment.hosted,
            key: key,
          );
          if (result.isOk) {
            final won = result.valueOrNull!;
            final replay = accepted(
              await desk.place(session.id, quote, CallPayment.hosted, key: key),
            );
            expect(replay.reference, won.reference);
            await control.post<Object?>(
              '/__scenario_e__/record/$caseName/staff',
              data: {'status': 201, 'reference': won.reference},
            );
            return won;
          }
          final failure = result.failureOrNull as ServerFailure;
          expect(failure.statusCode, 409);
          expect(failure.code, expectedLossCode);
          if (caseName == 'stock') {
            final recovered = accepted(await desk.recover(session.id));
            expect(recovered.items.single.product.available, 0);
          } else {
            expect(
              (await desk.place(session.id, quote, CallPayment.hosted)).isErr,
              isTrue,
            );
          }
          await control.post<Object?>(
            '/__scenario_e__/record/$caseName/staff',
            data: {'status': failure.statusCode, 'code': failure.code},
          );
          return null;
        }

        // E1: Contend with Customer on the final 1 sellable unit.
        final e1Won = await contendDesk(
          'E1-STOCK',
          'stock',
          'STOCK_UNAVAILABLE',
        );
        await control.post<Object?>(
          '/__scenario_e__/barrier/e1_done?parties=2',
        );

        // E2: Wait for capacity narrowing and contend on 1 remaining capacity slot.
        await control.post<Object?>(
          '/__scenario_e__/barrier/prep_cap?parties=2',
        );
        final e2Won = await contendDesk(
          'E2-CAPACITY',
          'capacity',
          'CAPACITY_UNAVAILABLE',
        );
        await control.post<Object?>(
          '/__scenario_e__/barrier/prep_exp?parties=2',
        );

        // E4: Wait until Admin completes closure + sweep, then verify desk rejects.
        for (var retry = 0; retry < 160; retry++) {
          final st = jsonObject(
            (await control.get<Object?>('/__scenario_e__/state')).data,
          );
          if (jsonObject(st['closure'])['sweep_count'] != null) break;
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        final closedSession = accepted(await desk.lookup('+919810000001'));
        accepted(await desk.consent(closedSession.id, 'E4-CLOSURE'));
        final closedAddr = accepted(
          await desk.addresses(closedSession.id),
        ).first;
        final closedRev = accepted(
          await desk.address(closedSession.id, closedAddr.id),
        );
        final cleaner = accepted(
          await desk.catalogue(null),
        ).products.firstWhere((item) => item.name == 'Cleaner');
        final editedClosed = accepted(
          await desk.change(
            closedSession.id,
            closedRev,
            cleaner.id,
            CartEdit.add,
            1,
          ),
        );
        final closedQuote = await desk.quote(closedSession.id, editedClosed);
        final int deniedStatus;
        final String? deniedCode;
        if (closedQuote.isErr) {
          final err = closedQuote.failureOrNull as ServerFailure;
          deniedStatus = err.statusCode ?? 409;
          deniedCode = err.code;
        } else {
          final placeRes = await desk.place(
            closedSession.id,
            closedQuote.valueOrNull!,
            CallPayment.hosted,
          );
          expect(placeRes.isErr, isTrue);
          final err = placeRes.failureOrNull as ServerFailure;
          deniedStatus = err.statusCode ?? 409;
          deniedCode = err.code;
        }
        expect(deniedStatus, 409);
        await control.post<Object?>(
          '/__scenario_e__/record/closure/staff',
          data: {'status': deniedStatus, 'code': deniedCode},
        );

        for (var retry = 0; retry < 160; retry++) {
          final st = jsonObject(
            (await control.get<Object?>('/__scenario_e__/state')).data,
          );
          if (st['observed_admin'] == true) break;
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        final monitored = accepted(await desk.monitor());
        for (final won in [e1Won, e2Won].whereType<CallOrder>()) {
          expect(
            monitored.any((row) => row.reference == won.reference),
            isTrue,
          );
        }
      },
      timeout: const Timeout(Duration(minutes: 4)),
    );
    return;
  }

  if (system && scenario == 'F') {
    test(
      'picks and delivers recovered late capture while unrecoverable order creates no pick task',
      () async {
        Future<Json> waitF(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 160; retry++) {
            final row = jsonObject(
              (await control.get<Object?>('/__scenario_f__/state')).data,
            );
            if (predicate(row)) return row;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for Scenario F progress');
        }

        // Wait until F1 has recovered to CONFIRMED and Admin has verified Gen 2 FIRM.
        final state = await waitF(
          (row) => jsonObject(row['f1'])['admin_confirmed'] == true,
        );
        final f1Id = jsonObject(state['f1'])['id'] as String;
        final work = await pack(orderId: f1Id);
        accepted(
          await rider.dispatch(accepted(await rider.delivery(work.task))),
        );
        final challenge = accepted(await rider.requestProof(work.task));
        final code =
            jsonObject(
                  (await control.get<Object?>(
                    '/__staff_test__/otp/${challenge.id}',
                  )).data,
                )['code']
                as String;
        accepted(await rider.verifyProof(work.task, challenge, code));
        expect(
          accepted(await rider.delivery(work.task)).task.state,
          'DELIVERED',
        );

        // Wait until F2 is CANCELLED after unrecoverable late capture, then assert zero pick task.
        final f2State = await waitF(
          (row) => jsonObject(row['f2'])['state'] == 'CANCELLED',
        );
        final f2Id = jsonObject(f2State['f2'])['id'] as String;
        final pickQueue = accepted(await picker.queue(WorkQueue.picks));
        expect(pickQueue.any((task) => task.orderId == f2Id), isFalse);
        await control.post<Object?>('/__scenario_f__/staff-verified');

        await waitF(
          (row) =>
              jsonObject(row['f1'])['admin_final'] == true &&
              jsonObject(row['f2'])['admin_settled'] == true,
        );
      },
      timeout: const Timeout(Duration(minutes: 4)),
    );
    return;
  }

  if (system && scenario == 'G') {
    test(
      'short-pick leaves unallocated unit for admin partial adjustment and second zero-remaining cancellation',
      () async {
        Future<Json> waitG(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 160; retry++) {
            final row = jsonObject(
              (await control.get<Object?>('/__scenario_g__/state')).data,
            );
            if (predicate(row)) return row;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for Scenario G progress');
        }

        // G1: Wait until Customer places G1 (qty=2 across earlier + main lots) & fixture locks remaining main units.
        final state = await waitG(
          (row) => jsonObject(row['g1'])['state'] == 'CONFIRMED',
        );
        final g1Id = jsonObject(state['g1'])['id'] as String;
        final earlierLot = state['earlier_lot'] as String;
        final mainLot = state['main_lot'] as String;

        final queued1 = accepted(
          await picker.queue(WorkQueue.picks),
        ).singleWhere((task) => task.state == 'QUEUED' && task.orderId == g1Id);
        accepted(await picker.claim(queued1.id));
        var assigned1 = accepted(await picker.pick(queued1.id));
        expect(assigned1.allocations, hasLength(2));
        final mainAlloc = assigned1.allocations.singleWhere(
          (alloc) => alloc.lot == mainLot,
        );
        final shortAlloc = assigned1.allocations.singleWhere(
          (alloc) => alloc.lot == earlierLot,
        );
        final scanId = accepted(
          await picker.scan(
            assigned1,
            mainAlloc,
            sku: mainAlloc.sku,
            lot: mainAlloc.lot,
            bin: mainAlloc.bin,
            count: 1,
          ),
        );
        assigned1 = accepted(await picker.pick(queued1.id));
        final report1 = accepted(
          await picker.short(assigned1, shortAlloc, 1, 'MISSING'),
        );
        expect(report1.state, 'UNRESOLVED');
        expect(report1.unresolved, 1);

        // Role check: Picker must NOT be permitted to cancel/adjust shortage.
        expect(
          (await StaffCommands(pickerApi).send(
            '/v1/fulfilment/stores/$store/pick-tasks/${queued1.id}/short-picks/${report1.id}/cancel',
            jsonObject,
            body: {'expected_revision': assigned1.revision},
          )).isErr,
          isTrue,
        );

        await control.post<Object?>(
          '/__scenario_g__/staff-short/g1',
          data: {'task_id': queued1.id, 'report_id': report1.id},
        );

        // Wait until Admin approves G1 partial shortage cancellation, then pack & deliver the 1 unit.
        await waitG((row) => jsonObject(row['g1'])['admin_resolved'] == true);
        final adjustedWork = accepted(await picker.pick(queued1.id));
        expect(
          adjustedWork.allocations.every((alloc) => alloc.remaining == 0),
          isTrue,
        );
        final bag = accepted(await picker.createBag(queued1.id));
        accepted(await picker.bagItem(queued1.id, bag.id, scanId, 1));
        final sealed = accepted(await picker.seal(queued1.id, bag, bag.label));
        accepted(await picker.pack(accepted(await picker.pick(queued1.id))));

        final delivery1 = accepted(
          await manager.queue(WorkQueue.deliveries),
        ).firstWhere((task) => task.orderId == g1Id);
        await command(managerApi, '${deliveryPath(delivery1.id)}/assignment', {
          'rider_id': riderId,
        });
        accepted(await rider.accept(delivery1.id));
        accepted(await rider.bagScan(delivery1.id, sealed.label));
        accepted(
          await rider.dispatch(accepted(await rider.delivery(delivery1.id))),
        );
        final proof1 = accepted(await rider.requestProof(delivery1.id));
        final otp1 =
            jsonObject(
                  (await control.get<Object?>(
                    '/__staff_test__/otp/${proof1.id}',
                  )).data,
                )['code']
                as String;
        accepted(await rider.verifyProof(delivery1.id, proof1, otp1));
        expect(
          accepted(await rider.delivery(delivery1.id)).task.state,
          'DELIVERED',
        );
        await control.post<Object?>('/__scenario_g__/delivered/g1');

        // G2: Zero-remaining shortage after G1 settlement & hold release.
        final g2State = await waitG(
          (row) => jsonObject(row['g2'])['state'] == 'CONFIRMED',
        );
        final g2Id = jsonObject(g2State['g2'])['id'] as String;
        final queued2 = accepted(
          await picker.queue(WorkQueue.picks),
        ).singleWhere((task) => task.state == 'QUEUED' && task.orderId == g2Id);
        accepted(await picker.claim(queued2.id));
        final assigned2 = accepted(await picker.pick(queued2.id));
        final report2 = accepted(
          await picker.short(
            assigned2,
            assigned2.allocations.single,
            1,
            'MISSING',
          ),
        );
        expect(report2.state, 'UNRESOLVED');
        expect(report2.unresolved, 1);
        await control.post<Object?>(
          '/__scenario_g__/staff-short/g2',
          data: {'task_id': queued2.id, 'report_id': report2.id},
        );

        await waitG((row) => jsonObject(row['g2'])['settled'] == true);
        final deliveriesAfter = accepted(
          await manager.queue(WorkQueue.deliveries),
        );
        expect(deliveriesAfter.any((task) => task.orderId == g2Id), isFalse);
        await control.post<Object?>('/__scenario_g__/staff-verified');
      },
      timeout: const Timeout(Duration(minutes: 4)),
    );
    return;
  }

  if (system && scenario == 'H') {
    test(
      'recall blocks dispatch and further scanning, enforces physical unpick and cancels both orders cleanly',
      () async {
        Future<Json> waitH(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 160; retry++) {
            final row = jsonObject(
              (await control.get<Object?>('/__scenario_h__/state')).data,
            );
            if (predicate(row)) return row;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for Scenario H progress');
        }

        final state = await waitH(
          (row) =>
              jsonObject(row['h1'])['state'] == 'CONFIRMED' &&
              jsonObject(row['h2'])['state'] == 'CONFIRMED',
        );
        final h1Id = jsonObject(state['h1'])['id'] as String;
        final h2Id = jsonObject(state['h2'])['id'] as String;
        final mainLot = state['main_lot'] as String;
        final mainBin = state['main_bin'] as String;

        // Pack H1 (bagged + Rider accepted & bag-scanned, NOT dispatched); claim H2 (PICKING, 0 scans).
        final work1 = await pack(orderId: h1Id);
        final ready1 = accepted(await rider.delivery(work1.task));
        final queued2 = accepted(
          await picker.queue(WorkQueue.picks),
        ).singleWhere((task) => task.state == 'QUEUED' && task.orderId == h2Id);
        accepted(await picker.claim(queued2.id));
        final assigned2 = accepted(await picker.pick(queued2.id));

        await control.post<Object?>(
          '/__scenario_h__/staff-ready',
          data: {'h1_task': work1.pick, 'h2_task': queued2.id},
        );

        // Manager submits RECALL damage report on the shared lot -> deferred safety hold.
        final path = '/v1/staff/stores/$store/inventory';
        final lotDetail = accepted(
          await managerApi.request('GET', '$path/lots/$mainLot', jsonObject),
        );
        await command(managerApi, '$path/damage-reports', {
          'lot_id': mainLot,
          'bin_id': mainBin,
          'quantity': 1,
          'reason': 'Manufacturer safety recall notice',
          'evidence_id': jsonObject(fixture['evidence'])['LOT'],
          'expected_revision': lotDetail['revision'],
          'cause': 'RECALL',
        });

        // Verify dispatch denial on H1 and scan denial on H2.
        final dispatchTry = await rider.dispatch(ready1);
        expect(dispatchTry.isErr, isTrue);
        expect(
          (dispatchTry.failureOrNull as ServerFailure).code,
          'DISPATCH_STOCK_INELIGIBLE',
        );
        final alloc2 = assigned2.allocations.single;
        final scanTry = await picker.scan(
          assigned2,
          alloc2,
          sku: alloc2.sku,
          lot: alloc2.lot,
          bin: alloc2.bin,
          count: 1,
        );
        expect(scanTry.isErr, isTrue);
        expect(
          (scanTry.failureOrNull as ServerFailure).code,
          'PICK_STOCK_INELIGIBLE',
        );

        await control.post<Object?>('/__scenario_h__/maintain');

        // Wait for both Customer and Admin to observe safety blocks before unpicking H1.
        await waitH(
          (row) =>
              row['customer_observed_safety'] == true &&
              row['admin_observed_safety'] == true,
        );
        final unpickTasks = accepted(await picker.unpick(work1.pick));
        expect(unpickTasks, hasLength(1));
        expect(unpickTasks.single.reason, 'SAFETY_HOLD');
        accepted(
          await picker.confirmUnpick(
            work1.pick,
            unpickTasks.single,
            sku: work1.allocation.sku,
            lot: mainLot,
            bin: mainBin,
            damaged: false,
            bagLabels: [work1.bag.label],
          ),
        );
        final unpickedH1 = accepted(await picker.pick(work1.pick));
        expect(unpickedH1.task.state, 'PICKING');
        expect(unpickedH1.bags.single.bag.state, 'VOIDED');
        await control.post<Object?>('/__scenario_h__/stage/staff_unpicked');

        await waitH((row) => row['admin_settled'] == true);
        final activeDeliveries = accepted(
          await manager.queue(WorkQueue.deliveries),
        );
        expect(
          activeDeliveries.singleWhere((task) => task.orderId == h1Id).state,
          'CLOSED',
        );
        expect(activeDeliveries.any((task) => task.orderId == h2Id), isFalse);
        expect((await rider.dispatch(ready1)).isErr, isTrue);
        await control.post<Object?>('/__scenario_h__/stage/staff_verified');
      },
      timeout: const Timeout(Duration(minutes: 4)),
    );
    return;
  }

  if (system && scenario == 'I') {
    test(
      'failed delivery reattempt, blocked return, unpaid return restock and VOIDED door collection',
      () async {
        Future<Json> waitI(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 160; retry++) {
            final row = jsonObject(
              (await control.get<Object?>('/__scenario_i__/state')).data,
            );
            if (predicate(row)) return row;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for Scenario I progress');
        }

        // I1: Pack & dispatch Customer online order.
        final startState = await waitI(
          (row) => jsonObject(row['i1'])['state'] == 'CONFIRMED',
        );
        final i1Id = jsonObject(startState['i1'])['id'] as String;
        final otherStore = startState['other_store'] as String;
        final work1 = await pack(orderId: i1Id);
        accepted(
          await rider.dispatch(accepted(await rider.delivery(work1.task))),
        );
        await control.post<Object?>('/__scenario_i__/stage/i1_dispatched');

        await waitI((row) => row['customer_i1_out'] == true);
        accepted(await rider.failDelivery(work1.task, 'CUSTOMER_UNAVAILABLE'));
        expect(
          accepted(await manager.delivery(work1.task)).reattemptAvailable,
          isTrue,
        );
        await control.post<Object?>(
          '/__scenario_i__/stage/i1_failed_1',
          data: {'task_id': work1.task},
        );

        // Wait for Admin reattempt approval -> 2nd dispatch & DELIVERY_REFUSED.
        await waitI((row) => row['i1_reattempted'] == true);
        accepted(await rider.accept(work1.task));
        expect(accepted(await rider.delivery(work1.task)).attemptNumber, 2);
        accepted(await rider.bagScan(work1.task, work1.bag.label));
        accepted(
          await rider.dispatch(accepted(await rider.delivery(work1.task))),
        );
        accepted(await rider.failDelivery(work1.task, 'DELIVERY_REFUSED'));
        expect(
          accepted(await manager.delivery(work1.task)).reattemptAvailable,
          isFalse,
        );

        // Return custody handoff + cross-store / role isolation checks.
        expect(
          (await HttpReceiving(
            receiverApi,
            otherStore,
          ).returnBag(work1.bag.label)).isErr,
          isTrue,
        );
        final retBag1 = accepted(await receiver.returnBag(work1.bag.label));
        final receipt1 = accepted(
          await receiver.receiveReturn(retBag1, fixture['bin'] as String, [1]),
        );
        expect(
          (await StaffCommands(receiverApi).send(
            '${deliveryPath(work1.task)}/returns/$receipt1/items/${retBag1.lines.single.scan}/disposition',
            jsonObject,
            body: {'decision': 'KEEP_BLOCKED', 'reason': 'Unauthorized check'},
          )).isErr,
          isTrue,
        );
        await control.post<Object?>(
          '/__scenario_i__/stage/i1_returned',
          data: {'task_id': work1.task, 'receipt_id': receipt1},
        );

        await waitI((row) => row['i1_closed'] == true);

        // I2: Unpaid pay-at-door assisted order failed delivery -> intact return -> SELLABLE restock.
        final doorOrder = await assistedOrder('CALL-I-DOOR');
        await control.post<Object?>(
          '/__scenario_i__/register/i2',
          queryParameters: {'reference': doorOrder.reference},
        );
        final i2Ready = await waitI(
          (row) => jsonObject(row['i2'])['id'] != null,
        );
        final i2Id = jsonObject(i2Ready['i2'])['id'] as String;
        final work2 = await pack(orderId: i2Id);
        accepted(
          await rider.dispatch(accepted(await rider.delivery(work2.task))),
        );
        expect(accepted(await rider.delivery(work2.task)).payment, isNull);
        accepted(await rider.failDelivery(work2.task, 'CUSTOMER_UNAVAILABLE'));
        final retBag2 = accepted(await receiver.returnBag(work2.bag.label));
        final receipt2 = accepted(
          await receiver.receiveReturn(retBag2, fixture['bin'] as String, [1]),
        );
        await control.post<Object?>(
          '/__scenario_i__/stage/i2_returned',
          data: {'task_id': work2.task, 'receipt_id': receipt2},
        );

        await waitI((row) => row['i2_closed'] == true);
        final i2Final = accepted(await rider.delivery(work2.task));
        expect(i2Final.collectionState, 'VOIDED');
        expect(i2Final.orderStatus, 'CLOSED_FAILED');
        await control.post<Object?>('/__scenario_i__/stage/staff_verified');
      },
      timeout: const Timeout(Duration(minutes: 4)),
    );
    return;
  }

  if (system && scenario == 'K') {
    test(
      'offline evidence, draft and count persist across restart and replay idempotently after dropped upload/submit response',
      () async {
        final support = await Directory.systemTemp.createTemp(
          'staff-scenario-k-',
        );
        final originalPaths = PathProviderPlatform.instance;
        PathProviderPlatform.instance = _FixturePaths(support.path);
        addTearDown(() async {
          PathProviderPlatform.instance = originalPaths;
          if (support.existsSync()) await support.delete(recursive: true);
        });

        final offlineStorage = MemorySecureStore();
        final identity = accepted(
          await receiverApi.request('GET', '/v1/staff/auth/me', jsonObject),
        );
        final receiverId = identity['user_id'] as String;
        final tokenJson = await roleSessions['receiver']!.storage.read(
          'white-cloud.staff.session.${origin.origin}',
        );
        expect(tokenJson, isNotNull);
        await offlineStorage.write(
          'white-cloud.staff.session.${origin.origin}',
          tokenJson!,
        );

        final offlineDrafts = LocalDraftStore(
          offlineStorage,
          origin: origin.origin,
          staff: receiverId,
          store: store,
        );
        final offlinePhotos = OfflineEvidence(
          offlineStorage,
          origin: origin.origin,
          staff: receiverId,
          store: store,
        );
        final png = Uint8List.fromList(base64Decode(fixture['png'] as String));
        final savedDraft = (
          key: commandKey(),
          query: (scheme: BarcodeScheme.internal, barcode: 'WC-SCENARIO-K-1'),
          lookupId: null,
          state: DraftSyncState.local,
          server: null as IntakeDraft?,
          attempts: 0,
        );
        accepted(await offlineDrafts.save([savedDraft]));
        accepted(
          await offlinePhotos.capture(
            png,
            'image/png',
            savedDraft.key,
            local: true,
          ),
        );
        expect(accepted(await offlinePhotos.pending()), 1);

        // Restart #1: reconstruct brand-new Dio, StaffSession, HttpReceiving, LocalDraftStore, OfflineEvidence,
        // and drop the FIRST accepted 201 upload response after server commit.
        var dropUploadOnce = true;
        final restart1Dio = Dio(BaseOptions(baseUrl: origin.toString()));
        final restart1Api = StaffApi(restart1Dio);
        final restart1Session = StaffSession(
          restart1Api,
          offlineStorage,
          origin,
        );
        restart1Dio.interceptors.addAll([
          restart1Session,
          InterceptorsWrapper(
            onResponse: (response, handler) {
              if (dropUploadOnce &&
                  response.requestOptions.path.contains(
                    '/ingestion/evidence',
                  ) &&
                  (response.statusCode == 200 || response.statusCode == 201)) {
                dropUploadOnce = false;
                handler.reject(
                  DioException.connectionError(
                    requestOptions: response.requestOptions,
                    reason:
                        'Simulated response drop after server accepted evidence',
                  ),
                );
                return;
              }
              handler.next(response);
            },
          ),
        ]);
        addTearDown(restart1Session.dispose);
        expect(accepted(await restart1Session.restore()), isNotNull);

        final r1Receiving = HttpReceiving(
          restart1Api,
          store,
          staffId: receiverId,
        );
        final r1Drafts = LocalDraftStore(
          offlineStorage,
          origin: origin.origin,
          staff: receiverId,
          store: store,
        );
        final r1Photos = OfflineEvidence(
          offlineStorage,
          origin: origin.origin,
          staff: receiverId,
          store: store,
        );
        final restoredDrafts = accepted(await r1Drafts.read());
        expect(restoredDrafts, hasLength(1));
        expect(accepted(await r1Photos.pending()), 1);
        final createdDraft = accepted(
          await r1Receiving.sync(restoredDrafts.single),
        );
        final failedSync = await r1Photos.synchronize(r1Receiving, {
          restoredDrafts.single.key: createdDraft,
        }, () => true);
        expect(failedSync.isErr, isTrue);
        expect(accepted(await r1Photos.pending()), 1);

        // Restart #2: clean transport replays exact same durable idempotency key with zero duplicate S3/DB rows.
        final restart2Dio = Dio(BaseOptions(baseUrl: origin.toString()));
        final restart2Api = StaffApi(restart2Dio);
        final restart2Session = StaffSession(
          restart2Api,
          offlineStorage,
          origin,
        );
        restart2Dio.interceptors.add(restart2Session);
        addTearDown(restart2Session.dispose);
        expect(accepted(await restart2Session.restore()), isNotNull);
        final r2Receiving = HttpReceiving(
          restart2Api,
          store,
          staffId: receiverId,
        );
        final r2Photos = OfflineEvidence(
          offlineStorage,
          origin: origin.origin,
          staff: receiverId,
          store: store,
        );
        expect(
          accepted(
            await r2Photos.synchronize(r2Receiving, {
              restoredDrafts.single.key: createdDraft,
            }, () => true),
          ),
          1,
        );
        expect(accepted(await r2Photos.pending()), 0);
        final comparison = accepted(
          await r2Receiving.comparison(createdDraft.id),
        );
        expect(comparison.evidence, hasLength(1));
        final singleEvidenceId = comparison.evidence.single;

        // Offline count creation & submission with dropped response replay across Restart #3.
        final mainLot = fixture['lot'] as String;
        final mainBin = fixture['bin'] as String;
        final receiverCounts = HttpStockCount(receiverApi, store);
        final countSession = accepted(
          await receiverCounts.create([(lot: mainLot, bin: mainBin)]),
        );
        final countLine = countSession.lines.single;
        final pendingCount = (
          session: countSession.id,
          key: commandKey(),
          state: DraftSyncState.pending,
          attempts: 1,
          observations: [
            (
              line: countLine.id,
              revision: countLine.revision,
              quantity: countLine.expected - 1,
              at: DateTime.now().toUtc(),
              remarks: 'Offline shelf recount short by 1',
              evidence: singleEvidenceId,
            ),
          ],
          review: null as String?,
        );
        await LocalCountStore(
          offlineStorage,
          origin: origin.origin,
          staff: receiverId,
          store: store,
        ).save(pendingCount);

        var dropSubmitOnce = true;
        final dropCountDio = Dio(BaseOptions(baseUrl: origin.toString()));
        final dropCountApi = StaffApi(dropCountDio);
        final dropCountSession = StaffSession(
          dropCountApi,
          offlineStorage,
          origin,
        );
        dropCountDio.interceptors.addAll([
          dropCountSession,
          InterceptorsWrapper(
            onResponse: (response, handler) {
              if (dropSubmitOnce &&
                  response.requestOptions.path.contains('/counts/') &&
                  response.requestOptions.path.contains('/submit')) {
                dropSubmitOnce = false;
                handler.reject(
                  DioException.connectionError(
                    requestOptions: response.requestOptions,
                    reason: 'Simulated drop after accepted count submission',
                  ),
                );
                return;
              }
              handler.next(response);
            },
          ),
        ]);
        addTearDown(dropCountSession.dispose);
        expect(accepted(await dropCountSession.restore()), isNotNull);
        expect(
          (await HttpStockCount(
            dropCountApi,
            store,
          ).submit(pendingCount)).isErr,
          isTrue,
        );

        // Restart #3: read persisted PendingCount from SecureStore and replay submit idempotently.
        final restart3Dio = Dio(BaseOptions(baseUrl: origin.toString()));
        final restart3Api = StaffApi(restart3Dio);
        final restart3Session = StaffSession(
          restart3Api,
          offlineStorage,
          origin,
        );
        restart3Dio.interceptors.add(restart3Session);
        addTearDown(restart3Session.dispose);
        expect(accepted(await restart3Session.restore()), isNotNull);
        final restoredCount = accepted(
          await LocalCountStore(
            offlineStorage,
            origin: origin.origin,
            staff: receiverId,
            store: store,
          ).read(),
        )!;
        final submitted = accepted(
          await HttpStockCount(restart3Api, store).submit(restoredCount),
        );
        expect(submitted.lines.single.observed, countLine.expected - 1);

        // Self-review must reject 403 for Receiver (counter != reviewer).
        expect(
          (await StaffCommands(restart3Api).send(
            '/v1/manager/stores/$store/inventory/counts/${submitted.id}/review',
            jsonObject,
            body: {'action': 'accept', 'reason': 'Self-review check'},
          )).isErr,
          isTrue,
        );

        await control.post<Object?>(
          '/__scenario_k__/staff-synced',
          data: {
            'draft_id': createdDraft.id,
            'evidence_id': singleEvidenceId,
            'count_id': submitted.id,
            'line_id': countLine.id,
          },
        );

        Future<Json> waitK(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 160; retry++) {
            final row = jsonObject(
              (await control.get<Object?>('/__scenario_k__/state')).data,
            );
            if (predicate(row)) return row;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for Scenario K progress');
        }

        await waitK((row) => row['admin_reviewed'] == true);
        final adjReq = await command(
          restart3Api,
          '/v1/staff/stores/$store/inventory/adjustments',
          {
            'count_line_id': countLine.id,
            'expected_revision': submitted.lines.single.revision,
            'delta': -1,
            'reason': 'Adjusting physical variance after offline recount',
            'evidence_id': singleEvidenceId,
          },
        );
        final adjId = adjReq['id'] as String;
        expect(
          (await StaffCommands(restart3Api).send(
            '/v1/manager/stores/$store/inventory/requests/$adjId/decision',
            jsonObject,
            body: {
              'action': 'approve',
              'expected_revision': adjReq['revision'],
              'reason': 'Self-approval check',
            },
          )).isErr,
          isTrue,
        );

        await control.post<Object?>(
          '/__scenario_k__/adjustment-requested',
          data: {'adjustment_id': adjId},
        );

        await waitK((row) => row['admin_approved'] == true);
        final lotAfter = accepted(
          await receiver.lots(),
        ).singleWhere((lot) => lot.id == mainLot);
        expect(lotAfter.available, 11);
      },
      timeout: const Timeout(Duration(minutes: 4)),
    );
    return;
  }

  if (system && scenario == 'L') {
    test(
      'live open-session revocation and cross-client authorization enforce denial across every grant class',
      () async {
        Future<Json> waitL(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 160; retry++) {
            final row = jsonObject(
              (await control.get<Object?>('/__scenario_l__/state')).data,
            );
            if (predicate(row)) return row;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for Scenario L progress');
        }

        // Fulfil L1 so Customer has a delivered + invoiced order, and Receiver uploads private evidence.
        final orderReady = await waitL((row) => row['order_id'] != null);
        final l1Id = orderReady['order_id'] as String;
        final work = await pack(orderId: l1Id);
        accepted(
          await rider.dispatch(accepted(await rider.delivery(work.task))),
        );
        final proof = accepted(await rider.requestProof(work.task));
        final otp =
            jsonObject(
                  (await control.get<Object?>(
                    '/__staff_test__/otp/${proof.id}',
                  )).data,
                )['code']
                as String;
        accepted(await rider.verifyProof(work.task, proof, otp));

        final png = Uint8List.fromList(base64Decode(fixture['png'] as String));
        final evidenceId = accepted(
          await receiver.upload(png, 'image/png', 'LABEL'),
        );
        await control.post<Object?>(
          '/__scenario_l__/order-ready',
          data: {'evidence_id': evidenceId},
        );

        await waitL((row) => row['invoice_ready'] == true);

        // Pre-revocation cross-store & capability checks across all Staff roles + private evidence.
        final otherStore = fixture['other'] as String;
        expect(
          (await receiverApi.request(
            'GET',
            '/v1/staff/ingestion/evidence/$evidenceId?store_id=$store',
            (_) => null,
          )).isOk,
          isTrue,
        );
        expect(
          (await receiverApi.request(
            'GET',
            '/v1/staff/ingestion/evidence/$evidenceId?store_id=$otherStore',
            (_) => null,
          )).failureOrNull,
          isA<ServerFailure>().having((f) => f.statusCode, 'status', 403),
        );
        expect(
          (await pickerApi.request(
            'GET',
            '/v1/staff/ingestion/evidence/$evidenceId?store_id=$store',
            (_) => null,
          )).failureOrNull,
          isA<ServerFailure>().having((f) => f.statusCode, 'status', 403),
        );
        expect(
          (await HttpReceiving(receiverApi, otherStore).lots()).isErr,
          isTrue,
        );
        expect(
          (await HttpWork(receiverApi, store).queue(WorkQueue.picks)).isErr,
          isTrue,
        );
        expect((await HttpReceiving(pickerApi, store).lots()).isErr, isTrue);
        expect(
          (await HttpWork(deskApi, store).queue(WorkQueue.deliveries)).isErr,
          isTrue,
        );
        expect(
          (await managerApi.request(
            'GET',
            '/v1/admin/staff',
            (_) => null,
          )).failureOrNull,
          isA<ServerFailure>().having((f) => f.statusCode, 'status', 403),
        );

        await control.post<Object?>('/__scenario_l__/stage/staff_cross_done');

        // Wait until Admin revokes EVERY grant class via real Admin endpoints WITHOUT calling local logout.
        await waitL((row) => row['admin_revoked_all'] == true);

        final openCalls = <String, Future<Result<Object?>> Function()>{
          'manager': () => manager.queue(WorkQueue.picks),
          'receiver': () => receiver.lots(),
          'picker_packer': () => picker.queue(WorkQueue.picks),
          'rider': () => rider.queue(WorkQueue.deliveries),
          'call_desk_agent': () => desk.policy(),
        };
        for (final role in openCalls.keys) {
          final entry = roleSessions[role]!;
          var expiredCount = 0;
          final sub = entry.session.expiration.listen((_) => expiredCount++);
          addTearDown(sub.cancel);
          final result = await openCalls[role]!();
          expect(
            result.failureOrNull,
            isA<ServerFailure>().having((f) => f.statusCode, 'status', 401),
            reason: '$role open session must reject immediately on 401',
          );
          expect(expiredCount, greaterThanOrEqualTo(1));
          expect(accepted(await entry.session.restore()), isNull);
        }

        // Re-authenticating Receiver after revoking its sole role grant is denied cleanly (401).
        final reAuthDio = Dio(BaseOptions(baseUrl: origin.toString()));
        final reAuthApi = StaffApi(reAuthDio);
        final reAuthSession = StaffSession(
          reAuthApi,
          MemorySecureStore(),
          origin,
        );
        reAuthDio.interceptors.add(reAuthSession);
        addTearDown(reAuthSession.dispose);
        final reAuthLogin = await reAuthSession.login(
          'receiver.workflow',
          'fixture-password-for-white-cloud',
          null,
        );
        expect(
          reAuthLogin.failureOrNull,
          isA<ServerFailure>().having((f) => f.statusCode, 'status', 401),
        );
        expect(accepted(await reAuthSession.restore()), isNull);

        await control.post<Object?>(
          '/__scenario_l__/stage/staff_revocation_verified',
        );
      },
      timeout: const Timeout(Duration(minutes: 4)),
    );
    return;
  }

  if (system && scenario == 'M') {
    test(
      'live Celery worker and Beat maintain orders, expiry, assisted links, refunds and dead-letter replay on shared schema',
      () async {
        Future<Json> waitM(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 200; retry++) {
            final row = jsonObject(
              (await control.get<Object?>('/__scenario_m__/state')).data,
            );
            if (predicate(row)) return row;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for Scenario M progress');
        }

        final seeded = await waitM((row) => row['orders_seeded'] == true);
        final deliveredId = seeded['delivered_order_id'] as String;
        final expiredLotId = seeded['expired_lot'] as String;
        final mainLotId = seeded['main_lot'] as String;

        // Place a hosted assisted order whose QUEUED link will be dispatched by real Beat/worker payments.assisted_links.
        final hosted = await assistedOrder(
          'CALL-M-HOSTED',
          mode: CallPayment.hosted,
        );
        await control.post<Object?>(
          '/__scenario_m__/register-hosted',
          data: {'reference': hosted.reference},
        );

        // Deliver Customer's paid order via Staff Pick -> Dispatch -> OTP Proof.
        final work = await pack(orderId: deliveredId);
        accepted(
          await rider.dispatch(accepted(await rider.delivery(work.task))),
        );
        final proof = accepted(await rider.requestProof(work.task));
        final otp =
            jsonObject(
                  (await control.get<Object?>(
                    '/__staff_test__/otp/${proof.id}',
                  )).data,
                )['code']
                as String;
        accepted(await rider.verifyProof(work.task, proof, otp));
        await control.post<Object?>('/__scenario_m__/stage/staff_delivered');

        // Wait for real Beat + Celery Worker cycle across all jobs.
        await waitM((row) => row['worker_cycle_done'] == true);

        final hostedMonitor = accepted(
          await desk.monitor(),
        ).singleWhere((row) => row.reference == hosted.reference);
        expect(hostedMonitor.link, 'SENT');

        final lots = accepted(await receiver.lots());
        final expiredLot = lots.singleWhere((lot) => lot.id == expiredLotId);
        expect(expiredLot.status, 'EXPIRED');
        expect(expiredLot.available, 0);
        expect(expiredLot.blocked, 2);

        final mainLot = lots.singleWhere((lot) => lot.id == mainLotId);
        expect(mainLot.available, 10);
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );
    return;
  }

  if (system && scenario == 'N') {
    test(
      'controlled fault-injection matrix recovers across S3 outage, dropped HTTP responses and UPI gateway faults',
      () async {
        Future<Json> waitN(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 180; retry++) {
            final row = jsonObject(
              (await control.get<Object?>('/__scenario_n__/state')).data,
            );
            if (predicate(row)) return row;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for Scenario N progress');
        }

        final png = Uint8List.fromList(base64Decode(fixture['png'] as String));
        final e1 = accepted(await receiver.upload(png, 'image/png', 'LABEL'));
        expect(
          (await receiverApi.request(
            'GET',
            '/v1/staff/ingestion/evidence/$e1?store_id=$store',
            (_) => null,
          )).isOk,
          isTrue,
        );
        final baselineCount =
            jsonObject(
                  (await control.get<Object?>(
                    '/__scenario_n__/evidence-count',
                  )).data,
                )['count']
                as int;
        await control.post<Object?>(
          '/__scenario_n__/s3-baseline',
          data: {'baseline_count': baselineCount},
        );

        // N3a: Stopped storage-test rejects evidence upload fail-closed with zero DB orphans.
        await waitN((row) => row['s3_stopped'] == true);
        expect(
          (await receiver.upload(
            Uint8List.fromList([...png, 1]),
            'image/png',
            'LABEL',
          )).isErr,
          isTrue,
        );
        expect(
          jsonObject(
            (await control.get<Object?>('/__scenario_n__/evidence-count')).data,
          )['count'],
          baselineCount,
        );
        await control.post<Object?>('/__scenario_n__/stage/s3_outage_verified');

        // N3b: Started storage-test with missing bucket also fails closed with zero DB orphans.
        await waitN((row) => row['s3_started_empty'] == true);
        expect(
          (await receiver.upload(
            Uint8List.fromList([...png, 2]),
            'image/png',
            'LABEL',
          )).isErr,
          isTrue,
        );
        expect(
          jsonObject(
            (await control.get<Object?>('/__scenario_n__/evidence-count')).data,
          )['count'],
          baselineCount,
        );
        await control.post<Object?>(
          '/__scenario_n__/stage/s3_missing_bucket_verified',
        );

        // N3c: Restored bucket recovers private upload + signed read seamlessly.
        final stateReady = await waitN(
          (row) => row['s3_bucket_restored'] == true,
        );
        final e2 = accepted(
          await receiver.upload(
            Uint8List.fromList([...png, 3]),
            'image/png',
            'LABEL',
          ),
        );
        expect(
          (await receiverApi.request(
            'GET',
            '/v1/staff/ingestion/evidence/$e2?store_id=$store',
            (_) => null,
          )).isOk,
          isTrue,
        );
        expect(
          jsonObject(
            (await control.get<Object?>('/__scenario_n__/evidence-count')).data,
          )['count'],
          baselineCount + 1,
        );
        await control.post<Object?>('/__scenario_n__/stage/s3_recovered');

        // N7: Staff drops first committed 200/201 /v1/staff/receipts response and replays idempotently.
        final dropReceiptDio = Dio(BaseOptions(baseUrl: origin.toString()));
        final dropReceiptApi = StaffApi(dropReceiptDio);
        final dropReceiptSession = StaffSession(
          dropReceiptApi,
          MemorySecureStore(),
          origin,
        );
        var dropReceiptOnce = true;
        dropReceiptDio.interceptors.addAll([
          dropReceiptSession,
          InterceptorsWrapper(
            onResponse: (response, handler) {
              if (dropReceiptOnce &&
                  response.requestOptions.path == '/v1/staff/receipts') {
                dropReceiptOnce = false;
                handler.reject(
                  DioException.connectionError(
                    requestOptions: response.requestOptions,
                    reason:
                        'Simulated response drop after Staff receipt commit',
                  ),
                );
                return;
              }
              handler.next(response);
            },
          ),
        ]);
        addTearDown(dropReceiptSession.dispose);
        accepted(
          await dropReceiptSession.login(
            'receiver.workflow',
            'fixture-password-for-white-cloud',
            null,
          ),
        );
        final dropReceiving = HttpReceiving(dropReceiptApi, store);
        final supplierId = stateReady['supplier'] as String;
        final versionId = stateReady['version'] as String;
        final binId = stateReady['bin'] as String;
        final firstReceiptTry = await dropReceiving.receive(
          supplier: supplierId,
          version: versionId,
          batch: 'WIRE-FAULT-N7',
          bin: binId,
          quantity: 1,
          mrp: 4900,
          expires: '2028-08-25',
        );
        expect(firstReceiptTry.failureOrNull, isA<NetworkFailure>());
        final replayReceiptId = accepted(
          await dropReceiving.receive(
            supplier: supplierId,
            version: versionId,
            batch: 'WIRE-FAULT-N7',
            bin: binId,
            quantity: 1,
            mrp: 4900,
            expires: '2028-08-25',
          ),
        );
        expect(
          accepted(
            await dropReceiving.receiptHistory(),
          ).where((r) => r.id == replayReceiptId),
          hasLength(1),
        );

        // Deliver Customer n1 so Admin can invoice & test payment gateway fault N5.
        final n1Ready = await waitN((row) => row['n1_order_id'] != null);
        final n1Id = n1Ready['n1_order_id'] as String;
        await verifyPickingReplay(n1Id);

        // N10: Dynamic UPI gateway timeout + uncaptured rejection -> clear & capture -> recovery.
        final upiOrder = await assistedOrder('CALL-N-UPI');
        final upiId =
            jsonObject(
                  (await control.post<Object?>(
                    '/__scenario_n__/register-upi',
                    data: {'reference': upiOrder.reference},
                  )).data,
                )['order_id']
                as String;
        final upiWork = await pack(orderId: upiId);
        accepted(
          await rider.dispatch(accepted(await rider.delivery(upiWork.task))),
        );
        final qr = accepted(await rider.startUpi(upiWork.task));

        await control.post<Object?>('/__scenario_n__/upi-fault/timeout');
        expect((await rider.verifyUpi(upiWork.task, qr.id)).isErr, isTrue);
        expect(
          accepted(await rider.delivery(upiWork.task)).task.state,
          'OUT_FOR_DELIVERY',
        );

        await control.post<Object?>('/__scenario_n__/upi-fault/clear');
        expect((await rider.verifyUpi(upiWork.task, qr.id)).isErr, isTrue);

        await control.post<Object?>('/__scenario_n__/upi-captured/${qr.id}');
        accepted(await rider.verifyUpi(upiWork.task, qr.id));
        final upiProof = accepted(await rider.requestProof(upiWork.task));
        final upiOtp =
            jsonObject(
                  (await control.get<Object?>(
                    '/__staff_test__/otp/${upiProof.id}',
                  )).data,
                )['code']
                as String;
        accepted(await rider.verifyProof(upiWork.task, upiProof, upiOtp));
        expect(
          accepted(await rider.delivery(upiWork.task)).task.state,
          'DELIVERED',
        );

        await control.post<Object?>('/__scenario_n__/stage/staff_n_done');
        await waitN((row) => row['redis_outage_verified'] == true);
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );
    return;
  }

  if (system && assisted) {
    test(
      'assisted hosted SMS, cash and Dynamic UPI orders complete across clients',
      () async {
        expect((await desk.lookup('+919810000099')).isErr, isTrue);
        expect(
          (await HttpAssisted(
            deskApi,
            fixture['other'] as String,
          ).policy()).isErr,
          isTrue,
        );
        final hosted = await assistedOrder(
          'CALL-D-HOSTED',
          mode: CallPayment.hosted,
        );
        await control.post<Object?>(
          '/__assisted_test__/hosted/placed/${hosted.reference}',
        );
        final sentRow = accepted(
          await desk.monitor(),
        ).firstWhere((row) => row.reference == hosted.reference);
        expect(sentRow.link, 'SENT');

        final cash = await assistedOrder('CALL-D-CASH');
        await control.post<Object?>(
          '/__assisted_test__/cash/placed/${cash.reference}',
        );
        final upi = await assistedOrder('CALL-D-UPI');
        await control.post<Object?>(
          '/__assisted_test__/upi/placed/${upi.reference}',
        );

        Future<Json> waitOrders(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 160; retry++) {
            final rows = jsonObject(
              (await control.get<Object?>('/__assisted_test__/orders')).data,
            );
            if (predicate(rows)) return rows;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for assisted order state');
        }

        final orders = await waitOrders(
          (rows) =>
              jsonObject(rows['hosted'])['state'] == 'CONFIRMED' &&
              jsonObject(rows['cash'])['state'] == 'CONFIRMED' &&
              jsonObject(rows['upi'])['state'] == 'CONFIRMED',
        );
        final hostedId = jsonObject(orders['hosted'])['id'] as String;
        final cashId = jsonObject(orders['cash'])['id'] as String;
        final upiId = jsonObject(orders['upi'])['id'] as String;

        Future<String> otpFor(String challengeId) async =>
            jsonObject(
                  (await control.get<Object?>(
                    '/__staff_test__/otp/$challengeId',
                  )).data,
                )['code']
                as String;

        // 1. Hosted SMS order: already paid, no door collection due.
        final hostedWork = await pack(orderId: hostedId);
        final hostedDelivery = accepted(await rider.delivery(hostedWork.task));
        expect(hostedDelivery.amountDue, isNull);
        accepted(await rider.dispatch(hostedDelivery));
        final hostedChallenge = accepted(
          await rider.requestProof(hostedWork.task),
        );
        accepted(
          await rider.verifyProof(
            hostedWork.task,
            hostedChallenge,
            await otpFor(hostedChallenge.id),
          ),
        );
        expect(
          accepted(await rider.delivery(hostedWork.task)).task.state,
          'DELIVERED',
        );

        // 2. Pay-at-door cash order: exact cash, wrong-amount/duplicate rejections, OTP proof.
        final cashWork = await pack(orderId: cashId);
        final cashReady = accepted(await rider.delivery(cashWork.task));
        expect(cashReady.contactPhone, '+919810000001');
        accepted(await rider.dispatch(cashReady));
        final cashActive = accepted(await rider.delivery(cashWork.task));
        final cashDue = cashActive.amountDue!;
        expect((await rider.requestProof(cashWork.task)).isErr, isTrue);
        expect((await rider.cash(cashActive, cashDue - 1)).isErr, isTrue);
        accepted(await rider.cash(cashActive, cashDue));
        expect((await rider.cash(cashActive, cashDue)).isErr, isTrue);
        final cashChallenge = accepted(await rider.requestProof(cashWork.task));
        accepted(
          await rider.verifyProof(
            cashWork.task,
            cashChallenge,
            await otpFor(cashChallenge.id),
          ),
        );
        expect(
          accepted(await rider.delivery(cashWork.task)).task.state,
          'DELIVERED',
        );

        // 3. Pay-at-door Dynamic UPI order: server-verified QR capture, no cash fallback, OTP proof.
        final upiWork = await pack(orderId: upiId);
        accepted(
          await rider.dispatch(accepted(await rider.delivery(upiWork.task))),
        );
        final upiActive = accepted(await rider.delivery(upiWork.task));
        final upiDue = upiActive.amountDue!;
        expect((await rider.requestProof(upiWork.task)).isErr, isTrue);
        final qr = accepted(await rider.startUpi(upiWork.task));
        expect(qr.amount, upiDue);
        expect((await rider.verifyUpi(upiWork.task, qr.id)).isErr, isTrue);
        expect((await rider.cash(upiActive, upiDue)).isErr, isTrue);
        await control.post<Object?>('/__assisted_test__/upi/${qr.id}/captured');
        accepted(await rider.verifyUpi(upiWork.task, qr.id));
        accepted(await rider.verifyUpi(upiWork.task, qr.id));
        expect((await rider.cash(upiActive, upiDue)).isErr, isTrue);
        final upiChallenge = accepted(await rider.requestProof(upiWork.task));
        accepted(
          await rider.verifyProof(
            upiWork.task,
            upiChallenge,
            await otpFor(upiChallenge.id),
          ),
        );
        expect(
          accepted(await rider.delivery(upiWork.task)).task.state,
          'DELIVERED',
        );

        final monitored = accepted(await desk.monitor());
        for (final ref in [cash.reference, upi.reference]) {
          expect(
            monitored.firstWhere((row) => row.reference == ref).collection,
            'PAID',
          );
        }

        // Digital collections excluded from physical cash settlement.
        expect(
          (await StaffCommands(managerApi).send(
            '/v1/manager/stores/$store/cash-settlements',
            jsonObject,
            body: {
              'rider_id': riderId,
              'order_ids': [upiId],
              'received_paise': upiDue,
            },
          )).isErr,
          isTrue,
        );

        // Record cash settlement with variance, verify self-review denial, await independent Admin resolution.
        final settled = await command(
          managerApi,
          '/v1/manager/stores/$store/cash-settlements',
          {
            'rider_id': riderId,
            'order_ids': [cashId],
            'received_paise': cashDue - 100,
          },
        );
        expect(settled['state'], 'VARIANCE');
        expect(
          (await StaffCommands(managerApi).send(
            '/v1/manager/stores/$store/cash-settlements/${settled['id']}/variance-review',
            jsonObject,
            body: {'reason': 'Self review must be rejected'},
          )).isErr,
          isTrue,
        );
        final ownHistory = accepted(await rider.settlements());
        expect(ownHistory, hasLength(1));
        expect(ownHistory.single.state, 'VARIANCE');
        expect(ownHistory.single.variance, -100);

        await waitOrders(
          (rows) =>
              jsonObject(rows['hosted'])['observed'] == true &&
              jsonObject(rows['cash'])['observed'] == true &&
              jsonObject(rows['upi'])['observed'] == true &&
              jsonObject(jsonObject(rows['cash'])['settlement'])['state'] ==
                  'VARIANCE_RESOLVED',
        );
        expect(
          accepted(await rider.settlements()).single.state,
          'VARIANCE_RESOLVED',
        );
      },
      timeout: const Timeout(Duration(minutes: 4)),
    );
    return;
  }

  if (system) {
    test(
      'picks, packs and delivers the same order placed by the Customer client',
      () async {
        Object? configured;
        for (var retry = 0; retry < 140 && configured == null; retry++) {
          configured = (await control.get<Object?>('/__system__/setup')).data;
          if (configured == null) {
            await Future<void>.delayed(const Duration(seconds: 1));
          }
        }
        final setup = jsonObject(configured);
        const newLogin = 'receiver.system-new';
        const newPassword = 'fixture-new-staff-password';
        final redeemed = await control.post<Object?>(
          '/v1/staff/auth/enrollment',
          data: {
            'login_name': newLogin,
            'enrollment_code': setup['enrollment_code'],
            'password': newPassword,
          },
        );
        expect(redeemed.statusCode, 200);
        final freshDio = Dio(BaseOptions(baseUrl: origin.toString()));
        final freshApi = StaffApi(freshDio);
        final freshSession = StaffSession(
          freshApi,
          MemorySecureStore(),
          origin,
        );
        freshDio.interceptors.add(freshSession);
        clients.add((freshDio, freshSession));
        final assigned = accepted(
          await freshSession.login(newLogin, newPassword, null),
        );
        expect(assigned.grants.single.storeId, setup['store']);
        expect(assigned.stores.keys, [setup['store']]);
        expect(
          accepted(
            await HttpReceiving(
              freshApi,
              setup['store']! as String,
            ).receiptHistory(),
          ),
          isEmpty,
        );
        expect(
          (await HttpReceiving(freshApi, store).receiptHistory()).isErr,
          isTrue,
        );
        final png = Uint8List.fromList(base64Decode(fixture['png'] as String));
        final evidence = accepted(
          await receiver.upload(png, 'image/png', 'LABEL'),
        );
        await control.post<Object?>('/__system__/evidence/$evidence');
        await onboardProduct();
        await waitForSystem('product_published');
        String? orderId;
        for (var retry = 0; retry < 130 && orderId == null; retry++) {
          final state = jsonObject(
            (await control.get<Object?>('/__system__/state')).data,
          );
          if (state['observed'] == true) {
            orderId = state['order'] as String?;
          } else {
            await Future<void>.delayed(const Duration(seconds: 1));
          }
        }
        expect(
          orderId,
          isNotNull,
          reason: 'Admin must inspect the Customer order before picking',
        );
        final work = await pack(orderId: orderId);
        accepted(
          await rider.dispatch(accepted(await rider.delivery(work.task))),
        );
        final attempt = accepted(await rider.requestProof(work.task));
        final code =
            jsonObject(
                  (await control.get<Object?>(
                    '/__staff_test__/otp/${attempt.id}',
                  )).data,
                )['code']
                as String;
        accepted(await rider.verifyProof(work.task, attempt, code));
        final delivered = accepted(await rider.delivery(work.task));
        expect(delivered.task.orderId, orderId);
        expect(delivered.task.state, 'DELIVERED');
        final database = await records();
        expect(database['dispatches'], 1);
        expect(database['physical'], 11);
        expect(database['proofs'], 1);
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );
    return;
  }

  test(
    'D → B → C through Staff clients with persisted bags, exact cash and proof',
    () async {
      final order = await assistedOrder('CALL-STAFF-WIRE-ONE');
      final task = await pack();
      final ready = accepted(await rider.delivery(task.task));
      expect(ready.contactPhone, '+919810000001');
      expect(ready.outstandingBags, 0);
      expect(accepted(await manager.delivery(task.task)).contactPhone, isNull);
      accepted(await rider.dispatch(ready));
      final active = accepted(await rider.delivery(task.task));
      final due = active.amountDue!;
      expect((await rider.cash(active, due - 1)).isErr, isTrue);
      accepted(await rider.cash(active, due));
      expect((await rider.cash(active, due)).isErr, isTrue);
      final proof = accepted(await rider.requestProof(task.task));
      final otp =
          jsonObject(
                (await control.get<Object?>(
                  '/__staff_test__/otp/${proof.id}',
                )).data,
              )['code']
              as String;
      final wrong = otp == '000000' ? '111111' : '000000';
      expect((await rider.verifyProof(task.task, proof, wrong)).isErr, isTrue);
      final pending = accepted(await rider.delivery(task.task));
      expect(pending.exceptions, contains('PAYMENT_COLLECTED_PROOF_FAILED'));
      expect(pending.payment?.amount, due);
      expect(pending.amountDue, isNull);
      accepted(await rider.verifyProof(task.task, proof, otp));
      final finalState = accepted(await rider.delivery(task.task));
      expect(finalState.contactPhone, isNull);
      expect(finalState.task.state, 'DELIVERED');
      final database = await records();
      expect(jsonObject(database['orders'])[order.reference], 'DELIVERED');
      expect(database['dispatches'], 1);
      expect(database['physical'], 11);
      expect(database['payments'], 1);
      expect(database['proofs'], 1);
      final payer = finalState.task.orderId;
      await command(managerApi, '/v1/manager/stores/$store/cash-settlements', {
        'rider_id': riderId,
        'order_ids': [payer],
        'received_paise': due,
      });
      expect(accepted(await rider.settlements()).single.state, 'VERIFIED');
    },
  );

  test(
    'G failed delivery, approved reattempt and Receiver blocked handoff',
    () async {
      final order = await assistedOrder('CALL-STAFF-WIRE-TWO');
      final work = await pack();
      accepted(await rider.dispatch(accepted(await rider.delivery(work.task))));
      accepted(await rider.failDelivery(work.task, 'CUSTOMER_UNAVAILABLE'));
      expect(
        accepted(await manager.delivery(work.task)).reattemptAvailable,
        isTrue,
      );
      accepted(
        await manager.reattempt(work.task, riderId, 'CUSTOMER_RESCHEDULED'),
      );
      accepted(await rider.accept(work.task));
      accepted(await rider.bagScan(work.task, work.bag.label));
      accepted(await rider.dispatch(accepted(await rider.delivery(work.task))));
      accepted(await rider.failDelivery(work.task, 'DELIVERY_REFUSED'));
      final read = accepted(await receiver.returnBag(work.bag.label));
      expect(read.task, work.task);
      expect(
        (await HttpReceiving(
          receiverApi,
          fixture['other'] as String,
        ).returnBag(work.bag.label)).isErr,
        isTrue,
      );
      expect(
        (await receiverApi.request(
          'GET',
          deliveryPath(work.task),
          jsonObject,
        )).isErr,
        isTrue,
      );
      final receipt = accepted(
        await receiver.receiveReturn(read, fixture['bin'] as String, [1]),
      );
      expect((await receiver.returnBag(work.bag.label)).isErr, isTrue);
      final disposition =
          '${deliveryPath(work.task)}/returns/$receipt/items/${read.lines.single.scan}/disposition';
      final body = {
        'decision': 'KEEP_BLOCKED',
        'reason': 'Reviewed physical return with Receiver',
      };
      expect(
        (await StaffCommands(
          receiverApi,
        ).send(disposition, jsonObject, body: body)).isErr,
        isTrue,
      );
      final review = accepted(await manager.returnReview(work.task)).single;
      expect(review.received, 1);
      expect(review.decision, isNull);
      accepted(
        await manager.disposition(
          work.task,
          review,
          'KEEP_BLOCKED',
          'Reviewed physical return with Receiver',
        ),
      );
      expect(
        accepted(await manager.returnReview(work.task)).single.decision,
        'KEEP_BLOCKED',
      );
      accepted(
        await manager.closeReturn(
          work.task,
          'Confirmed no collection and reviewed support outcome',
        ),
      );
      expect(
        accepted(await rider.delivery(work.task)).collectionState,
        'VOIDED',
      );
      final database = await records();
      expect(jsonObject(database['orders'])[order.reference], 'CLOSED_FAILED');
      expect(database['physical'], 11);
      expect(database['blocked'], 1);
      expect(database['returns'], 1);
      expect(database['dispatches'], 2);
    },
  );

  test(
    'F recall blocks dispatch and an assigned picker returns stock to blocked custody',
    () async {
      await assistedOrder('CALL-STAFF-WIRE-RECALL');
      final work = await pack();
      final ready = accepted(await rider.delivery(work.task));
      final lot = fixture['lot'] as String;
      final bin = fixture['bin'] as String;
      final path = '/v1/staff/stores/$store/inventory';
      final detail = accepted(
        await managerApi.request('GET', '$path/lots/$lot', jsonObject),
      );
      await command(managerApi, '$path/damage-reports', {
        'lot_id': lot,
        'bin_id': bin,
        'quantity': 1,
        'reason': 'Fixture confirmed recall',
        'evidence_id': jsonObject(fixture['evidence'])['LOT'],
        'expected_revision': detail['revision'],
        'cause': 'RECALL',
      });
      expect((await rider.dispatch(ready)).isErr, isTrue);
      await control.post<Object?>('/__staff_test__/reconcile');
      final unpick = accepted(await picker.unpick(work.pick)).single;
      expect(unpick.reason, 'SAFETY_HOLD');
      accepted(
        await picker.confirmUnpick(
          work.pick,
          unpick,
          sku: work.allocation.sku,
          lot: lot,
          bin: bin,
          damaged: false,
          bagLabels: [work.bag.label],
        ),
      );
      expect((await records())['dispatches'], 2);
    },
  );

  test(
    'A Receiver intake, independent review, searchable version and blocked receipt',
    onboardProduct,
  );

  test(
    'E offline photos survive restart and exact retry, with stale count review',
    () async {
      final support = await Directory.systemTemp.createTemp(
        'staff-offline-evidence-',
      );
      final original = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _FixturePaths(support.path);
      addTearDown(() async {
        PathProviderPlatform.instance = original;
        await support.delete(recursive: true);
      });
      final storage = MemorySecureStore();
      final identity = accepted(
        await receiverApi.request('GET', '/v1/staff/auth/me', jsonObject),
      );
      final staffId = identity['user_id'] as String;
      final scoped = HttpReceiving(receiverApi, store, staffId: staffId);
      OfflineEvidence photos([String? staff]) => OfflineEvidence(
        storage,
        origin: endpoint,
        staff: staff ?? staffId,
        store: store,
      );
      final backlog = LocalDraftStore(
        storage,
        origin: endpoint,
        staff: staffId,
        store: store,
      );
      final png = base64Decode(fixture['png'] as String);
      final saved = (
        key: commandKey(),
        query: (scheme: BarcodeScheme.internal, barcode: 'WC-OFFLINE-IMAGE'),
        lookupId: null as String?,
        state: DraftSyncState.local,
        server: null as IntakeDraft?,
        attempts: 0,
      );
      accepted(await backlog.save([saved]));
      accepted(
        await photos().capture(png, 'image/png', saved.key, local: true),
      );
      final encryptedDir = Directory(
        '${support.path}${Platform.pathSeparator}staff-labels',
      );
      final encrypted = await (encryptedDir.listSync().single as File)
          .readAsBytes();
      expect(encrypted, isNot(orderedEquals(png)));
      expect(accepted(await photos(commandKey()).pending()), 0);
      final wrongStore = OfflineEvidence(
        storage,
        origin: endpoint,
        staff: staffId,
        store: commandKey(),
      );
      expect(accepted(await wrongStore.pending()), 0);
      final restored = accepted(await backlog.read()).single;
      expect(
        (await HttpReceiving(
          receiverApi,
          store,
          staffId: commandKey(),
        ).sync(restored)).isErr,
        isTrue,
      );
      final created = accepted(await scoped.sync(restored));
      expect(accepted(await scoped.sync(restored)).id, created.id);
      bool loseResponse = true;
      final replayKeys = <String>[];
      final interceptor = InterceptorsWrapper(
        onResponse: (response, handler) {
          if (response.requestOptions.path.endsWith(
            '/drafts/${created.id}/evidence',
          )) {
            replayKeys.add(
              response.requestOptions.headers['Idempotency-Key'] as String,
            );
            if (loseResponse) {
              loseResponse = false;
              handler.reject(
                DioException.connectionError(
                  requestOptions: response.requestOptions,
                  reason: 'fixture dropped accepted response',
                ),
              );
              return;
            }
          }
          handler.next(response);
        },
      );
      receiverApi.dio.interceptors.add(interceptor);
      addTearDown(() => receiverApi.dio.interceptors.remove(interceptor));
      expect(
        (await photos().synchronize(scoped, {
          restored.key: created,
        }, () => true)).isErr,
        isTrue,
      );
      expect(encryptedDir.listSync(), hasLength(1));
      expect(
        accepted(
          await photos().synchronize(scoped, {
            restored.key: created,
          }, () => true),
        ),
        1,
      );
      expect(replayKeys, hasLength(2));
      expect(replayKeys.toSet(), hasLength(1));
      expect(
        accepted(await receiver.comparison(created.id)).evidence,
        hasLength(1),
      );
      expect(encryptedDir.listSync(), isEmpty);

      final counts = HttpStockCount(receiverApi, store);
      final localCounts = LocalCountStore(
        storage,
        origin: endpoint,
        staff: staffId,
        store: store,
      );
      final bin = fixture['bin'] as String;
      final session = accepted(
        await counts.create([(lot: newReceiptLot, bin: bin)]),
      );
      final line = session.lines.single;
      final pending = (
        session: session.id,
        key: commandKey(),
        state: DraftSyncState.local,
        attempts: 0,
        observations: <CountObservation>[
          (
            line: line.id,
            revision: line.revision,
            quantity: line.expected,
            at: DateTime.now().toUtc(),
            remarks: null,
            evidence: null,
          ),
        ],
        review: null as String?,
      );
      accepted(await localCounts.save(pending));
      final path = '/v1/staff/stores/$store/inventory';
      final detail = accepted(
        await receiverApi.request(
          'GET',
          '$path/lots/$newReceiptLot',
          jsonObject,
        ),
      );
      await command(receiverApi, '$path/bin-transfers', {
        'lot_id': newReceiptLot,
        'bin_id': bin,
        'destination_bin_id': fixture['transfer_bin'],
        'cause': 'RECEIVING',
        'quantity': 1,
        'expected_revision': detail['revision'],
        'reason': 'Count fixture stock moved after capture',
      });
      final restoredCount = accepted(await localCounts.read())!;
      expect(accepted(await counts.submit(restoredCount)).review, 'STALE');
      expect(accepted(await counts.submit(restoredCount)).review, 'STALE');
      final reviewed = await command(
        managerApi,
        '/v1/manager/stores/$store/inventory/counts/${session.id}/review',
        {
          'action': 'recount',
          'reason': 'Inventory changed after offline count capture',
        },
      );
      expect(reviewed['review_status'], 'RECOUNT_REQUIRED');
    },
  );
}

class _FixturePaths extends PathProviderPlatform {
  _FixturePaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}
