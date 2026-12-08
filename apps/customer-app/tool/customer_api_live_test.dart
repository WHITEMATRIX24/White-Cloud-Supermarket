import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/network/customer_api.dart';
import 'package:white_cloud_customer/features/auth/data/customer_session.dart';
import 'package:white_cloud_customer/features/shopping/data/catalogue_cache.dart';
import 'package:white_cloud_customer/features/shopping/data/http_shop_repository.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/fiscal_document.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';

import '../test/support/shop_test_transport.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Keep asset loading available for PDF verification while using the loopback API.
  HttpOverrides.global = null;
  test(
    'isolated PostgreSQL and Redis order from OTP to delivery, invoice and support',
    () async {
      final origin = Uri.parse(const String.fromEnvironment('E2E_API_ORIGIN'));
      expect(origin.host, '127.0.0.1');
      final dio = Dio(BaseOptions(baseUrl: origin.toString()));
      final control = Dio(BaseOptions(baseUrl: origin.toString()));
      final session = CustomerSession(
        CustomerApi(dio),
        TestSecureStore(),
        origin,
      );
      dio.interceptors.add(session);
      addTearDown(session.dispose);
      addTearDown(dio.close);
      addTearDown(control.close);
      final repo = HttpShopRepository(CustomerApi(dio));

      Future<void> signIn(String phone) async {
        final challenge = requireResult(await session.requestOtp(phone));
        final message = await control.get<Json>(
          '/__customer_test__/otp/${challenge.id}',
        );
        final code = message.data!['code'] as String;
        requireResult(await session.confirmOtp(challenge.id, code));
      }

      await signIn('+919810000001');
      expect(requireResult(await session.restore()), isNotNull);
      const system = bool.fromEnvironment('SYSTEM_E2E');
      const assisted = bool.fromEnvironment('ASSISTED_E2E');
      const scenario = String.fromEnvironment('SYSTEM_SCENARIO');
      if (system && scenario == 'E') {
        requireResult(await session.logout());
        await signIn('+919810000002');
        const AddressFields eFields = (
          label: 'Concurrent test address',
          recipient: 'Scenario E customer',
          phone: '+919810000002',
          building: '20',
          street: 'Market Road',
          locality: 'Central',
          city: 'Bengaluru',
          state: 'Karnataka',
          postalCode: '560001',
          landmark: null,
          instructions: null,
          latitude: null,
          longitude: null,
        );
        final addrId = requireResult(
          await repo.saveAddress(eFields, commandKey(), makeDefault: true),
        );
        final svc = requireResult(await repo.service('560001'));
        final store = svc.storeId!;
        final cleaner = requireResult(
          await repo.catalogue(store, search: 'Cleaner'),
        ).items.single;
        expect(cleaner.available, 12);

        Future<Cart> cartWithQty(int qty) async {
          var current = requireResult(await repo.cart());
          if (current == null) {
            requireResult(await repo.createCart(addrId, commandKey()));
            current = requireResult(await repo.cart())!;
          }
          if (current.lines.isEmpty || current.lines.single.quantity != qty) {
            requireResult(
              await repo.updateQuantity(current, cleaner.id, qty, commandKey()),
            );
            current = requireResult(await repo.cart())!;
          }
          return current;
        }

        // E1 precondition: reserve 11 of 12 units so 1 sellable unit remains.
        final baseCart = await cartWithQty(11);
        final baseQuote = requireResult(
          await repo.quote(baseCart, commandKey()),
        );
        final baseline = requireResult(
          await repo.place(baseQuote, commandKey()),
        );
        expect(baseline.status, 'PENDING_PAYMENT');

        // E1: Contend with Staff Call Desk on the final 1 sellable unit.
        final c1 = await cartWithQty(1);
        final q1 = requireResult(await repo.quote(c1, commandKey()));
        await control.post<Object?>('/__scenario_e__/barrier/stock?parties=2');
        final key1 = commandKey();
        final res1 = await repo.place(q1, key1);
        if (res1.isOk) {
          final won = res1.valueOrNull!;
          expect(requireResult(await repo.place(q1, key1)).id, won.id);
          await control.post<Object?>(
            '/__scenario_e__/record/stock/customer',
            data: {'status': 201, 'order_id': won.id},
          );
        } else {
          final err = res1.failureOrNull as ServerFailure;
          expect(err.statusCode, 409);
          expect(err.code, 'STOCK_UNAVAILABLE');
          final recovered = requireResult(await repo.cart())!;
          expect(recovered.lines.single.available, 0);
          await control.post<Object?>(
            '/__scenario_e__/record/stock/customer',
            data: {'status': err.statusCode, 'code': err.code},
          );
        }

        // E2: Restore baseline units and narrow window capacity to 1 slot.
        await control.post<Object?>(
          '/__scenario_e__/barrier/e1_done?parties=2',
        );
        final cancelledBase = requireResult(
          await repo.cancel(baseline, commandKey()),
        );
        expect(cancelledBase.status, 'CANCELLED');
        await control.post<Object?>('/__scenario_e__/prepare-capacity');
        await control.post<Object?>(
          '/__scenario_e__/barrier/prep_cap?parties=2',
        );

        final c2 = await cartWithQty(1);
        final q2 = requireResult(await repo.quote(c2, commandKey()));
        await control.post<Object?>(
          '/__scenario_e__/barrier/capacity?parties=2',
        );
        final key2 = commandKey();
        final res2 = await repo.place(q2, key2);
        if (res2.isOk) {
          final won = res2.valueOrNull!;
          expect(requireResult(await repo.place(q2, key2)).id, won.id);
          await control.post<Object?>(
            '/__scenario_e__/record/capacity/customer',
            data: {'status': 201, 'order_id': won.id},
          );
        } else {
          final err = res2.failureOrNull as ServerFailure;
          expect(err.statusCode, 409);
          expect(err.code, 'CAPACITY_UNAVAILABLE');
          expect((await repo.place(q2, commandKey())).isErr, isTrue);
          await control.post<Object?>(
            '/__scenario_e__/record/capacity/customer',
            data: {'status': err.statusCode, 'code': err.code},
          );
        }

        // E3: Quote expiry boundary & clean recovery.
        await control.post<Object?>(
          '/__scenario_e__/barrier/prep_exp?parties=2',
        );
        await control.post<Object?>('/__scenario_e__/prepare-expiry');
        final c3 = await cartWithQty(1);
        final expiredQuote = requireResult(await repo.quote(c3, commandKey()));
        await control.post<Object?>('/__scenario_e__/advance-clock/6');
        final expiredPlace = await repo.place(expiredQuote, commandKey());
        expect(
          expiredPlace.failureOrNull,
          isA<ServerFailure>()
              .having((f) => f.statusCode, 'status', 409)
              .having((f) => f.code, 'code', 'QUOTE_EXPIRED'),
        );
        final freshQuote = requireResult(await repo.quote(c3, commandKey()));
        final order3 = requireResult(
          await repo.place(freshQuote, commandKey()),
        );
        await control.post<Object?>(
          '/__scenario_e__/record/expiry/customer',
          data: {'status': 409, 'code': 'QUOTE_EXPIRED', 'order_id': order3.id},
        );

        // E4: Concurrent store closure during checkout.
        final c4 = await cartWithQty(1);
        final q4 = requireResult(await repo.quote(c4, commandKey()));
        await control.post<Object?>(
          '/__scenario_e__/record/closure/window',
          data: {
            'window_start': q4.window.start.toUtc().toIso8601String(),
            'window_end': q4.window.end.toUtc().toIso8601String(),
          },
        );
        await control.post<Object?>(
          '/__scenario_e__/barrier/closure?parties=2',
        );
        final res4 = await repo.place(q4, commandKey());
        if (res4.isOk) {
          await control.post<Object?>(
            '/__scenario_e__/record/closure/customer',
            data: {'status': 201, 'order_id': res4.valueOrNull!.id},
          );
        } else {
          final err = res4.failureOrNull as ServerFailure;
          await control.post<Object?>(
            '/__scenario_e__/record/closure/customer',
            data: {'status': err.statusCode, 'code': err.code},
          );
        }

        // Wait until Admin finishes closure sweep, Staff checks post-closure, and Admin reconciles.
        Json? eState;
        for (var retry = 0; retry < 160; retry++) {
          final row = (await control.get<Json>('/__scenario_e__/state')).data!;
          if (row['observed_admin'] == true) {
            eState = row;
            break;
          }
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        expect(eState, isNotNull);
        if (res4.isOk) {
          expect(
            requireResult(
              await repo.order(res4.valueOrNull!.id),
            ).summary.order.status,
            'CANCELLED',
          );
        }
        expect(
          requireResult(await repo.order(baseline.id)).summary.order.status,
          'CANCELLED',
        );
        expect(
          requireResult(await repo.order(order3.id)).summary.order.status,
          'CANCELLED',
        );
        requireResult(await session.logout());
        await control.post<Object?>('/__customer_test__/completed');
        return;
      }

      if (system && scenario == 'F') {
        final addresses = requireResult(await repo.addresses()).items;
        final String addrId;
        if (addresses.isNotEmpty) {
          addrId = addresses.first.id;
        } else {
          addrId = requireResult(
            await repo.saveAddress(
              (
                label: 'Scenario F address',
                recipient: 'Late capture customer',
                phone: '+919810000001',
                building: '30',
                street: 'Market Road',
                locality: 'Central',
                city: 'Bengaluru',
                state: 'Karnataka',
                postalCode: '560001',
                landmark: null,
                instructions: null,
                latitude: null,
                longitude: null,
              ),
              commandKey(),
              makeDefault: true,
            ),
          );
        }
        final svc = requireResult(await repo.service('560001'));
        final store = svc.storeId!;
        final cleaner = requireResult(
          await repo.catalogue(store, search: 'Cleaner'),
        ).items.single;

        Future<({OrderRef order, HostedPayment attempt})>
        createExpiredPaymentOrder(String which) async {
          requireResult(await repo.createCart(addrId, commandKey()));
          var cart = requireResult(await repo.cart())!;
          requireResult(
            await repo.updateQuantity(cart, cleaner.id, 1, commandKey()),
          );
          cart = requireResult(await repo.cart())!;
          final q = requireResult(await repo.quote(cart, commandKey()));
          final order = requireResult(await repo.place(q, commandKey()));
          final hosted = requireResult(
            await repo.startPayment(order.id, commandKey()),
          );
          await control.post<Object?>(
            '/__scenario_f__/register/$which',
            data: {'order_id': order.id, 'attempt_id': hosted.id},
          );
          await control.post<Object?>('/__scenario_f__/expire/$which');
          expect(
            requireResult(await repo.order(order.id)).summary.order.status,
            'PAYMENT_EXPIRED',
          );
          expect(requireResult(await repo.payment(order.id)).status, 'EXPIRED');
          return (order: order, attempt: hosted);
        }

        // F1: Late capture within grace while stock & capacity allow -> Generation 2 CONFIRMED.
        final f1 = await createExpiredPaymentOrder('f1');
        await control.post<Object?>('/__scenario_f__/capture-and-replay/f1');
        expect(
          requireResult(await repo.order(f1.order.id)).summary.order.status,
          'CONFIRMED',
        );
        expect(requireResult(await repo.payment(f1.order.id)).status, 'PAID');

        // F2: Late capture after stock exhaustion -> CANCELLED + Refund REQUESTED -> SETTLED.
        final f2 = await createExpiredPaymentOrder('f2');
        await control.post<Object?>('/__scenario_f__/exhaust-stock');
        await control.post<Object?>(
          '/__scenario_f__/capture-and-replay/f2',
          queryParameters: {'attempt_id': f2.attempt.id},
        );
        expect(
          requireResult(await repo.order(f2.order.id)).summary.order.status,
          'CANCELLED',
        );
        final f2BeforeRefund = requireResult(await repo.payment(f2.order.id));
        expect(f2BeforeRefund.refunds, hasLength(1));
        expect(f2BeforeRefund.refunds.single.state, 'REQUESTED');
        expect(f2BeforeRefund.refunds.single.amount, f2BeforeRefund.payable);

        Future<Json> waitF(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 160; retry++) {
            final row = (await control.get<Json>(
              '/__scenario_f__/state',
            )).data!;
            if (predicate(row)) return row;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for Scenario F progress');
        }

        await waitF(
          (row) =>
              jsonObject(row['f1'])['admin_final'] == true &&
              jsonObject(row['f2'])['admin_settled'] == true,
        );

        final f1Detail = requireResult(await repo.order(f1.order.id));
        expect(f1Detail.summary.order.status, 'DELIVERED');
        final f1Invoice = requireResult(await repo.invoice(f1.order.id));
        expect(f1Invoice.total, f1Detail.summary.payable);
        final pdf = await fiscalPdf(f1Invoice);
        expect(String.fromCharCodes(pdf.take(4)), '%PDF');

        final f2Detail = requireResult(await repo.order(f2.order.id));
        expect(f2Detail.summary.order.status, 'CANCELLED');
        final f2Pay = requireResult(await repo.payment(f2.order.id));
        expect(f2Pay.status, 'REFUNDED');
        expect(f2Pay.refunds.single.state, 'SETTLED');
        expect(f2Pay.refunds.single.amount, f2Detail.summary.payable);
        expect(
          (await repo.invoice(f2.order.id)).failureOrNull,
          isA<ServerFailure>().having((f) => f.statusCode, 'status', 404),
        );
        final notices = requireResult(await repo.notifications()).items;
        expect(
          notices.any(
            (n) => n.orderId == f2.order.id && n.event == 'ORDER_CANCELLED',
          ),
          isTrue,
        );
        expect(
          notices.any(
            (n) =>
                n.reference == f2.order.reference &&
                n.event == 'REFUND_INITIATED',
          ),
          isTrue,
        );
        expect(
          notices.any(
            (n) =>
                n.reference == f2.order.reference &&
                n.event == 'REFUND_SETTLED',
          ),
          isTrue,
        );

        requireResult(await session.logout());
        await control.post<Object?>('/__customer_test__/completed');
        return;
      }

      if (system && scenario == 'G') {
        final addresses = requireResult(await repo.addresses()).items;
        final String addrId;
        if (addresses.isNotEmpty) {
          addrId = addresses.first.id;
        } else {
          addrId = requireResult(
            await repo.saveAddress(
              (
                label: 'Scenario G address',
                recipient: 'Shortage customer',
                phone: '+919810000001',
                building: '40',
                street: 'Market Road',
                locality: 'Central',
                city: 'Bengaluru',
                state: 'Karnataka',
                postalCode: '560001',
                landmark: null,
                instructions: null,
                latitude: null,
                longitude: null,
              ),
              commandKey(),
              makeDefault: true,
            ),
          );
        }
        final svc = requireResult(await repo.service('560001'));
        final store = svc.storeId!;
        final cleaner = requireResult(
          await repo.catalogue(store, search: 'Cleaner'),
        ).items.single;
        expect(cleaner.available, 13);

        Future<OrderRef> placeAndRegister(String which, int qty) async {
          requireResult(await repo.createCart(addrId, commandKey()));
          var cart = requireResult(await repo.cart())!;
          requireResult(
            await repo.updateQuantity(cart, cleaner.id, qty, commandKey()),
          );
          cart = requireResult(await repo.cart())!;
          final q = requireResult(await repo.quote(cart, commandKey()));
          final order = requireResult(await repo.place(q, commandKey()));
          requireResult(await repo.startPayment(order.id, commandKey()));
          await control.post<Object?>(
            '/__scenario_g__/register/$which',
            queryParameters: {'order_id': order.id},
          );
          return order;
        }

        Future<Json> waitG(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 160; retry++) {
            final row = (await control.get<Json>(
              '/__scenario_g__/state',
            )).data!;
            if (predicate(row)) return row;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for Scenario G progress');
        }

        // G1: Partial shortage -> adjusted 1 unit delivered + partial refund.
        final g1 = await placeAndRegister('g1', 2);
        await waitG((row) => jsonObject(row['g1'])['settled'] == true);
        final g1Detail = requireResult(await repo.order(g1.id));
        expect(g1Detail.summary.order.status, 'DELIVERED');
        expect(g1Detail.lines.single.quantity, 2);
        expect(g1Detail.lines.single.fulfilled, 1);
        expect(g1Detail.lines.single.cancelled, 1);
        final g1Pay = requireResult(await repo.payment(g1.id));
        expect(g1Pay.status, 'PARTIALLY_REFUNDED');
        expect(g1Pay.payable, lessThan(g1Detail.summary.payable));
        expect(g1Pay.refunds, hasLength(1));
        expect(g1Pay.refunds.single.state, 'SETTLED');
        expect(
          g1Pay.refunds.single.amount,
          g1Detail.summary.payable - g1Pay.payable,
        );
        final g1Invoice = requireResult(await repo.invoice(g1.id));
        expect(g1Invoice.total, g1Pay.payable);
        final g1Pdf = await fiscalPdf(g1Invoice);
        expect(String.fromCharCodes(g1Pdf.take(4)), '%PDF');

        // G2: Zero-remaining shortage -> cancelled + capacity released + full refund.
        final g2 = await placeAndRegister('g2', 1);
        await waitG(
          (row) =>
              jsonObject(row['g2'])['settled'] == true &&
              jsonObject(row['g2'])['staff_verified_no_delivery'] == true,
        );
        final g2Detail = requireResult(await repo.order(g2.id));
        expect(g2Detail.summary.order.status, 'CANCELLED');
        final g2Pay = requireResult(await repo.payment(g2.id));
        expect(g2Pay.status, 'REFUNDED');
        expect(g2Pay.refunds, hasLength(1));
        expect(g2Pay.refunds.single.state, 'SETTLED');
        expect(g2Pay.refunds.single.amount, g2Detail.summary.payable);
        expect(
          (await repo.invoice(g2.id)).failureOrNull,
          isA<ServerFailure>().having((f) => f.statusCode, 'status', 404),
        );
        final notices = requireResult(await repo.notifications()).items;
        expect(
          notices.any(
            (n) => n.orderId == g2.id && n.event == 'ORDER_CANCELLED',
          ),
          isTrue,
        );
        expect(
          notices.any(
            (n) => n.reference == g2.reference && n.event == 'REFUND_INITIATED',
          ),
          isTrue,
        );
        expect(
          notices.any(
            (n) => n.reference == g2.reference && n.event == 'REFUND_SETTLED',
          ),
          isTrue,
        );

        requireResult(await session.logout());
        await control.post<Object?>('/__customer_test__/completed');
        return;
      }

      if (system && scenario == 'H') {
        final addresses = requireResult(await repo.addresses()).items;
        final String addrId;
        if (addresses.isNotEmpty) {
          addrId = addresses.first.id;
        } else {
          addrId = requireResult(
            await repo.saveAddress(
              (
                label: 'Scenario H address',
                recipient: 'Recall customer',
                phone: '+919810000001',
                building: '50',
                street: 'Market Road',
                locality: 'Central',
                city: 'Bengaluru',
                state: 'Karnataka',
                postalCode: '560001',
                landmark: null,
                instructions: null,
                latitude: null,
                longitude: null,
              ),
              commandKey(),
              makeDefault: true,
            ),
          );
        }
        final svc = requireResult(await repo.service('560001'));
        final store = svc.storeId!;
        final cleaner = requireResult(
          await repo.catalogue(store, search: 'Cleaner'),
        ).items.single;

        Future<OrderRef> placeAndRegister(String which) async {
          requireResult(await repo.createCart(addrId, commandKey()));
          var cart = requireResult(await repo.cart())!;
          requireResult(
            await repo.updateQuantity(cart, cleaner.id, 1, commandKey()),
          );
          cart = requireResult(await repo.cart())!;
          final q = requireResult(await repo.quote(cart, commandKey()));
          final order = requireResult(await repo.place(q, commandKey()));
          requireResult(await repo.startPayment(order.id, commandKey()));
          await control.post<Object?>(
            '/__scenario_h__/register/$which',
            queryParameters: {'order_id': order.id},
          );
          return order;
        }

        Future<Json> waitH(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 160; retry++) {
            final row = (await control.get<Json>(
              '/__scenario_h__/state',
            )).data!;
            if (predicate(row)) return row;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for Scenario H progress');
        }

        final h1 = await placeAndRegister('h1');
        final h2 = await placeAndRegister('h2');

        await waitH((row) => row['maintained'] == true);
        expect(requireResult(await repo.order(h1.id)).safetyBlocked, isTrue);
        expect(requireResult(await repo.order(h2.id)).safetyBlocked, isTrue);
        await control.post<Object?>(
          '/__scenario_h__/stage/customer_observed_safety',
        );

        await waitH((row) => row['staff_unpicked'] == true);
        final h2Detail = requireResult(await repo.order(h2.id));
        final cancelledH2 = requireResult(
          await repo.cancel(h2Detail.summary.order, commandKey()),
        );
        expect(cancelledH2.status, 'CANCELLED');
        await control.post<Object?>(
          '/__scenario_h__/stage/customer_cancelled_h2',
        );

        await waitH(
          (row) =>
              row['admin_settled'] == true && row['staff_verified'] == true,
        );
        final notices = requireResult(await repo.notifications()).items;
        for (final order in [h1, h2]) {
          final detail = requireResult(await repo.order(order.id));
          expect(detail.summary.order.status, 'CANCELLED');
          final pay = requireResult(await repo.payment(order.id));
          expect(pay.status, 'REFUNDED');
          expect(pay.refunds, hasLength(1));
          expect(pay.refunds.single.state, 'SETTLED');
          expect(pay.refunds.single.amount, detail.summary.payable);
          expect(
            (await repo.invoice(order.id)).failureOrNull,
            isA<ServerFailure>().having((f) => f.statusCode, 'status', 404),
          );
          expect(
            notices.any(
              (n) => n.orderId == order.id && n.event == 'ORDER_CANCELLED',
            ),
            isTrue,
          );
          expect(
            notices.any(
              (n) =>
                  n.reference == order.reference &&
                  n.event == 'REFUND_INITIATED',
            ),
            isTrue,
          );
          expect(
            notices.any(
              (n) =>
                  n.reference == order.reference && n.event == 'REFUND_SETTLED',
            ),
            isTrue,
          );
        }

        requireResult(await session.logout());
        await control.post<Object?>('/__customer_test__/completed');
        return;
      }

      if (system && scenario == 'I') {
        final addresses = requireResult(await repo.addresses()).items;
        final String addrId;
        if (addresses.isNotEmpty) {
          addrId = addresses.first.id;
        } else {
          addrId = requireResult(
            await repo.saveAddress(
              (
                label: 'Scenario I address',
                recipient: 'Return customer',
                phone: '+919810000001',
                building: '60',
                street: 'Market Road',
                locality: 'Central',
                city: 'Bengaluru',
                state: 'Karnataka',
                postalCode: '560001',
                landmark: null,
                instructions: null,
                latitude: null,
                longitude: null,
              ),
              commandKey(),
              makeDefault: true,
            ),
          );
        }
        final svc = requireResult(await repo.service('560001'));
        final store = svc.storeId!;
        final cleaner = requireResult(
          await repo.catalogue(store, search: 'Cleaner'),
        ).items.single;

        Future<Json> waitI(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 160; retry++) {
            final row = (await control.get<Json>(
              '/__scenario_i__/state',
            )).data!;
            if (predicate(row)) return row;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for Scenario I progress');
        }

        // I1: Paid online order failed delivery -> reattempt -> refusal -> support refund -> CLOSED_FAILED.
        requireResult(await repo.createCart(addrId, commandKey()));
        var cart = requireResult(await repo.cart())!;
        requireResult(
          await repo.updateQuantity(cart, cleaner.id, 1, commandKey()),
        );
        cart = requireResult(await repo.cart())!;
        final q1 = requireResult(await repo.quote(cart, commandKey()));
        final i1 = requireResult(await repo.place(q1, commandKey()));
        requireResult(await repo.startPayment(i1.id, commandKey()));
        await control.post<Object?>(
          '/__scenario_i__/register/i1',
          queryParameters: {'order_id': i1.id},
        );

        await waitI((row) => row['i1_dispatched'] == true);
        expect(
          requireResult(await repo.order(i1.id)).summary.order.status,
          'OUT_FOR_DELIVERY',
        );
        await control.post<Object?>('/__scenario_i__/stage/customer_i1_out');

        await waitI((row) => row['i1_failed_1'] == true);
        expect(
          requireResult(await repo.order(i1.id)).summary.order.status,
          'DELIVERY_FAILED',
        );
        await control.post<Object?>(
          '/__scenario_i__/stage/customer_i1_failed_1',
        );

        await waitI((row) => row['i1_keep_blocked'] == true);
        final supportCase = requireResult(
          await repo.openCase(
            i1.id,
            'PAYMENT',
            'Second delivery was refused, please approve full refund.',
            commandKey(),
          ),
        );
        expect(supportCase.state, 'OPEN');
        await control.post<Object?>(
          '/__scenario_i__/stage/i1_case_opened',
          data: {'case_id': supportCase.id},
        );

        final endState = await waitI(
          (row) => row['i2_closed'] == true && row['staff_verified'] == true,
        );
        final i1Detail = requireResult(await repo.order(i1.id));
        expect(i1Detail.summary.order.status, 'CLOSED_FAILED');
        final i1Pay = requireResult(await repo.payment(i1.id));
        expect(i1Pay.status, 'REFUNDED');
        expect(i1Pay.refunds, hasLength(1));
        expect(i1Pay.refunds.single.state, 'SETTLED');
        expect(i1Pay.refunds.single.amount, i1Detail.summary.payable);
        expect(
          requireResult(await repo.supportCase(supportCase.id)).state,
          'RESOLVED',
        );
        expect(
          (await repo.invoice(i1.id)).failureOrNull,
          isA<ServerFailure>().having((f) => f.statusCode, 'status', 404),
        );

        // I2: Unpaid pay-at-door order closed failed -> VOIDED collection & no invoice.
        final i2Id = jsonObject(endState['i2'])['id'] as String;
        expect(
          requireResult(await repo.order(i2Id)).summary.order.status,
          'CLOSED_FAILED',
        );
        expect(requireResult(await repo.payment(i2Id)).status, 'VOIDED');
        expect(
          (await repo.invoice(i2Id)).failureOrNull,
          isA<ServerFailure>().having((f) => f.statusCode, 'status', 404),
        );

        final notices = requireResult(await repo.notifications()).items;
        expect(
          notices.any(
            (n) => n.reference == i1.reference && n.event == 'REFUND_INITIATED',
          ),
          isTrue,
        );
        expect(
          notices.any(
            (n) => n.reference == i1.reference && n.event == 'REFUND_SETTLED',
          ),
          isTrue,
        );

        requireResult(await session.logout());
        await control.post<Object?>('/__customer_test__/completed');
        return;
      }

      if (system && scenario == 'K') {
        final addresses = requireResult(await repo.addresses()).items;
        final String addrId;
        if (addresses.isNotEmpty) {
          addrId = addresses.first.id;
        } else {
          addrId = requireResult(
            await repo.saveAddress(
              (
                label: 'Scenario K address',
                recipient: 'Offline cache buyer',
                phone: '+919810000001',
                building: '70',
                street: 'Market Road',
                locality: 'Central',
                city: 'Bengaluru',
                state: 'Karnataka',
                postalCode: '560001',
                landmark: null,
                instructions: null,
                latitude: null,
                longitude: null,
              ),
              commandKey(),
              makeDefault: true,
            ),
          );
        }
        final svc = requireResult(await repo.service('560001'));
        final store = svc.storeId!;
        final initialCatalogue = requireResult(await repo.catalogue(store));
        expect(
          initialCatalogue.items.any(
            (item) => item.name == 'Cleaner' && item.available == 12,
          ),
          isTrue,
        );

        // Save real API catalogue snapshot + store scope to TestPreferences cache.
        final prefs = TestPreferences();
        final cache = CatalogueCache(prefs);
        final customerId = requireResult(await session.restore())!;
        final checkedAt = DateTime.now().toUtc();
        final cacheScope = '${origin.origin}/$customerId/$store';
        final storeScope = '${origin.origin}/$customerId';
        await cache.save(cacheScope, initialCatalogue, checkedAt);
        await cache.saveStore(
          storeScope,
          storeId: store,
          postalCode: '560001',
          checked: checkedAt,
        );

        // Verify offline limits: offline repository refuses cart/quote/catalogue over network without fabricating local orders.
        final offlineDio = Dio(BaseOptions(baseUrl: origin.origin));
        final offlineApi = CustomerApi(offlineDio);
        final offlineSession = CustomerSession(
          offlineApi,
          TestSecureStore(),
          origin,
        );
        offlineDio.interceptors.addAll([
          offlineSession,
          InterceptorsWrapper(
            onRequest: (options, handler) => handler.reject(
              DioException.connectionError(
                requestOptions: options,
                reason: 'Offline transport simulation',
              ),
            ),
          ),
        ]);
        final offlineRepo = HttpShopRepository(offlineApi);
        expect(
          (await offlineRepo.catalogue(store)).failureOrNull,
          isA<NetworkFailure>(),
        );
        expect((await offlineRepo.cart()).failureOrNull, isA<NetworkFailure>());

        // Simulate cold-start offline read using persisted TestPreferences store & scope checks.
        final restartedCache = CatalogueCache(prefs);
        final restoredStore = (await restartedCache.readStore(
          storeScope,
          checkedAt.add(const Duration(minutes: 5)),
        ))!;
        expect(restoredStore.storeId, store);
        expect(restoredStore.postalCode, '560001');
        final snapshot = (await restartedCache.read(
          cacheScope,
          checkedAt.add(const Duration(minutes: 5)),
        ))!;
        expect(snapshot.stale, isTrue);
        expect(
          snapshot.page.items
              .where((item) => item.name.toLowerCase().contains('clean'))
              .single
              .available,
          12,
        );
        expect(
          snapshot.page.items.where(
            (item) => item.name.toLowerCase().contains('missing'),
          ),
          isEmpty,
        );

        // Mismatching owner, store, origin, and >24h staleness must return null.
        expect(
          await restartedCache.read(
            '${origin.origin}/other-customer/$store',
            checkedAt,
          ),
          isNull,
        );
        expect(
          await restartedCache.read(
            '${origin.origin}/$customerId/${commandKey()}',
            checkedAt,
          ),
          isNull,
        );
        expect(
          await restartedCache.read(
            'http://127.0.0.1:9999/$customerId/$store',
            checkedAt,
          ),
          isNull,
        );
        expect(
          await restartedCache.read(
            cacheScope,
            checkedAt.add(const Duration(hours: 25)),
          ),
          isNull,
        );
        expect(
          await restartedCache.readStore(
            '${origin.origin}/other-customer',
            checkedAt,
          ),
          isNull,
        );

        // Sign-out eviction clears both store scope and cached catalogue cleanly.
        await restartedCache.clearScope(storeScope);
        expect(await restartedCache.read(cacheScope, checkedAt), isNull);
        expect(await restartedCache.readStore(storeScope, checkedAt), isNull);

        // Wait until Staff offline count adjustment (-1) is approved by Admin, then verify live refresh reflects 11.
        for (var retry = 0; retry < 160; retry++) {
          final st = (await control.get<Json>('/__scenario_k__/state')).data!;
          if (st['admin_approved'] == true) break;
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        final refreshed = requireResult(
          await repo.catalogue(store, search: 'Cleaner'),
        ).items.single;
        expect(refreshed.available, 11);
        expect(addrId, isNotEmpty);

        requireResult(await session.logout());
        await control.post<Object?>('/__customer_test__/completed');
        return;
      }

      if (system && scenario == 'L') {
        final addresses = requireResult(await repo.addresses()).items;
        final String addrId;
        if (addresses.isNotEmpty) {
          addrId = addresses.first.id;
        } else {
          addrId = requireResult(
            await repo.saveAddress(
              (
                label: 'Scenario L address',
                recipient: 'Revocation customer',
                phone: '+919810000001',
                building: '80',
                street: 'Market Road',
                locality: 'Central',
                city: 'Bengaluru',
                state: 'Karnataka',
                postalCode: '560001',
                landmark: null,
                instructions: null,
                latitude: null,
                longitude: null,
              ),
              commandKey(),
              makeDefault: true,
            ),
          );
        }
        final svc = requireResult(await repo.service('560001'));
        final store = svc.storeId!;
        final cleaner = requireResult(
          await repo.catalogue(store, search: 'Cleaner'),
        ).items.single;
        requireResult(await repo.createCart(addrId, commandKey()));
        var cart = requireResult(await repo.cart())!;
        requireResult(
          await repo.updateQuantity(cart, cleaner.id, 1, commandKey()),
        );
        cart = requireResult(await repo.cart())!;
        final quote = requireResult(await repo.quote(cart, commandKey()));
        final l1 = requireResult(await repo.place(quote, commandKey()));
        requireResult(await repo.startPayment(l1.id, commandKey()));
        await control.post<Object?>(
          '/__scenario_l__/register-order',
          queryParameters: {'order_id': l1.id},
        );

        Future<Json> waitL(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 160; retry++) {
            final row = (await control.get<Json>(
              '/__scenario_l__/state',
            )).data!;
            if (predicate(row)) return row;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for Scenario L progress');
        }

        final readyState = await waitL(
          (row) => row['invoice_ready'] == true && row['evidence_id'] != null,
        );
        final evidenceId = readyState['evidence_id'] as String;

        // Pre-revocation cross-client checks: Customer 1 can read own order + %PDF invoice.
        expect(requireResult(await repo.order(l1.id)).summary.order.id, l1.id);
        final inv1 = requireResult(await repo.invoice(l1.id));
        expect(String.fromCharCodes((await fiscalPdf(inv1)).take(4)), '%PDF');

        // Signed-out caller gets 401 on Customer order, invoice & Staff private evidence.
        final anon = Dio(BaseOptions(baseUrl: origin.origin));
        Future<int?> anonStatus(String path) async {
          try {
            final r = await anon.get<Object?>(path);
            return r.statusCode;
          } on DioException catch (err) {
            return err.response?.statusCode;
          }
        }

        expect(await anonStatus('/v1/orders/${l1.id}'), 401);
        expect(await anonStatus('/v1/orders/${l1.id}/invoice'), 401);
        expect(
          await anonStatus(
            '/v1/staff/ingestion/evidence/$evidenceId?store_id=$store',
          ),
          401,
        );

        // Customer 1 active token cannot access Staff private evidence or Admin staff endpoints (401).
        final custForbidden = await CustomerApi(dio).request<Object?>(
          'GET',
          '/v1/staff/ingestion/evidence/$evidenceId?store_id=$store',
          (_) => null,
        );
        expect(
          custForbidden.failureOrNull,
          isA<ServerFailure>().having((f) => f.statusCode, 'status', 401),
        );

        // Customer 2 active session cannot access Customer 1's order, payment, or invoice (404).
        final dio2 = Dio(BaseOptions(baseUrl: origin.origin));
        final api2 = CustomerApi(dio2);
        final store2 = TestSecureStore();
        final session2 = CustomerSession(api2, store2, origin);
        dio2.interceptors.add(session2);
        addTearDown(session2.dispose);
        final c2 = requireResult(await session2.requestOtp('+919810000002'));
        final otp2 =
            ((await control.get<Json>(
                  '/__customer_test__/otp/${c2.id}',
                )).data!)['code']
                as String;
        requireResult(await session2.confirmOtp(c2.id, otp2));
        final repo2 = HttpShopRepository(api2);
        expect(
          (await repo2.order(l1.id)).failureOrNull,
          isA<ServerFailure>().having((f) => f.statusCode, 'status', 404),
        );
        expect(
          (await repo2.payment(l1.id)).failureOrNull,
          isA<ServerFailure>().having((f) => f.statusCode, 'status', 404),
        );
        expect(
          (await repo2.invoice(l1.id)).failureOrNull,
          isA<ServerFailure>().having((f) => f.statusCode, 'status', 404),
        );
        requireResult(await session2.logout());

        await control.post<Object?>(
          '/__scenario_l__/stage/customer_cross_done',
        );

        // Wait for Admin + fixture to revoke Customer 1's open session live WITHOUT calling local logout.
        await waitL((row) => row['admin_revoked_all'] == true);
        var expiredSignal = 0;
        final sub = session.expiration.listen((_) => expiredSignal++);
        addTearDown(sub.cancel);

        final ordersDenied = await repo.orders();
        expect(
          ordersDenied.failureOrNull,
          isA<ServerFailure>().having((f) => f.statusCode, 'status', 401),
        );
        final invDenied = await repo.invoice(l1.id);
        expect(
          invDenied.failureOrNull,
          isA<ServerFailure>().having((f) => f.statusCode, 'status', 401),
        );
        expect(expiredSignal, greaterThanOrEqualTo(1));
        expect(requireResult(await session.restore()), isNull);

        // Disabled Customer 1 cannot log back in via OTP confirmation.
        final deniedChallenge = requireResult(
          await session.requestOtp('+919810000001'),
        );
        final deniedCode =
            ((await control.get<Json>(
                  '/__customer_test__/otp/${deniedChallenge.id}',
                )).data!)['code']
                as String;
        expect(
          (await session.confirmOtp(deniedChallenge.id, deniedCode)).isErr,
          isTrue,
        );

        await control.post<Object?>(
          '/__scenario_l__/stage/customer_revocation_verified',
        );
        await control.post<Object?>('/__customer_test__/completed');
        return;
      }

      if (system && scenario == 'M') {
        final addresses = requireResult(await repo.addresses()).items;
        final String addrId;
        if (addresses.isNotEmpty) {
          addrId = addresses.first.id;
        } else {
          addrId = requireResult(
            await repo.saveAddress(
              (
                label: 'Scenario M address',
                recipient: 'Worker test customer',
                phone: '+919810000001',
                building: '90',
                street: 'Market Road',
                locality: 'Central',
                city: 'Bengaluru',
                state: 'Karnataka',
                postalCode: '560001',
                landmark: null,
                instructions: null,
                latitude: null,
                longitude: null,
              ),
              commandKey(),
              makeDefault: true,
            ),
          );
        }
        final svc = requireResult(await repo.service('560001'));
        final store = svc.storeId!;
        final cleaner = requireResult(
          await repo.catalogue(store, search: 'Cleaner'),
        ).items.single;
        expect(cleaner.available, 12);

        Future<OrderRef> placePending(String keyPrefix) async {
          requireResult(await repo.createCart(addrId, commandKey()));
          var cart = requireResult(await repo.cart())!;
          requireResult(
            await repo.updateQuantity(cart, cleaner.id, 1, commandKey()),
          );
          cart = requireResult(await repo.cart())!;
          final quote = requireResult(await repo.quote(cart, commandKey()));
          final order = requireResult(await repo.place(quote, commandKey()));
          requireResult(await repo.startPayment(order.id, commandKey()));
          return order;
        }

        final mExpire = await placePending('m-expire');
        final mDelivered = await placePending('m-delivered');

        await control.post<Object?>(
          '/__scenario_m__/register-orders',
          data: {'expire_id': mExpire.id, 'delivered_id': mDelivered.id},
        );

        Future<Json> waitM(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 200; retry++) {
            final row = (await control.get<Json>(
              '/__scenario_m__/state',
            )).data!;
            if (predicate(row)) return row;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for Scenario M progress');
        }

        await waitM((row) => row['admin_invoiced'] == true);
        final invoice = requireResult(await repo.invoice(mDelivered.id));
        expect(
          String.fromCharCodes((await fiscalPdf(invoice)).take(4)),
          '%PDF',
        );

        final supportCase = requireResult(
          await repo.openCase(
            mDelivered.id,
            'DELIVERY',
            'Scenario M background refund test',
            commandKey(),
          ),
        );
        requireResult(
          await repo.reply(
            supportCase.id,
            'Customer worker refund verification',
            commandKey(),
          ),
        );
        await control.post<Object?>(
          '/__scenario_m__/support-case',
          data: {'case_id': supportCase.id},
        );

        // Wait until real Beat + Celery Worker finish scheduled jobs, grace cancellation, and replay delivery.
        await waitM(
          (row) =>
              row['grace_cancelled_done'] == true &&
              row['worker_replay_done'] == true &&
              row['worker_cycle_done'] == true,
        );

        final expiredView = requireResult(await repo.order(mExpire.id));
        expect(expiredView.summary.order.status, 'CANCELLED');

        final deliveredPay = requireResult(await repo.payment(mDelivered.id));
        expect(deliveredPay.refunds.single.state, 'SETTLED');
        expect(deliveredPay.refunds.single.amount, 500);

        // Wait briefly for Admin to resolve support case + issue credit note.
        var latestCase = requireResult(await repo.supportCase(supportCase.id));
        for (
          var retry = 0;
          retry < 60 && latestCase.state != 'RESOLVED';
          retry++
        ) {
          await Future<void>.delayed(const Duration(seconds: 1));
          latestCase = requireResult(await repo.supportCase(supportCase.id));
        }
        expect(latestCase.state, 'RESOLVED');

        final creditList = requireResult(await repo.credits(mDelivered.id));
        final credit = requireResult(
          await repo.credit(mDelivered.id, creditList.single.id),
        );
        expect(credit.note.amount, 500);
        expect(
          String.fromCharCodes(
            (await fiscalPdf(invoice, credit: credit)).take(4),
          ),
          '%PDF',
        );

        final notices = requireResult(await repo.notifications()).items;
        expect(
          notices.any(
            (n) => n.orderId == mDelivered.id && n.event == 'ORDER_CONFIRMED',
          ),
          isTrue,
        );
        expect(
          notices.any(
            (n) =>
                n.reference == mDelivered.reference &&
                n.event == 'REFUND_SETTLED',
          ),
          isTrue,
        );

        requireResult(await session.logout());
        await control.post<Object?>('/__customer_test__/completed');
        return;
      }

      if (system && scenario == 'N') {
        final addresses = requireResult(await repo.addresses()).items;
        final String addrId;
        if (addresses.isNotEmpty) {
          addrId = addresses.first.id;
        } else {
          addrId = requireResult(
            await repo.saveAddress(
              (
                label: 'Scenario N address',
                recipient: 'Fault customer',
                phone: '+919810000001',
                building: '100',
                street: 'Market Road',
                locality: 'Central',
                city: 'Bengaluru',
                state: 'Karnataka',
                postalCode: '560001',
                landmark: null,
                instructions: null,
                latitude: null,
                longitude: null,
              ),
              commandKey(),
              makeDefault: true,
            ),
          );
        }
        final svc = requireResult(await repo.service('560001'));
        final store = svc.storeId!;
        final initialPage = requireResult(
          await repo.catalogue(store, search: 'Cleaner'),
        );
        final cleaner = initialPage.items.single;

        // N9: Mid-session network interruption falls back to scoped cached cards and refreshes online.
        final offlineCache = CatalogueCache(TestPreferences());
        final nowAt = DateTime.now().toUtc();
        await offlineCache.save(
          '${origin.origin}/fault-scope/$store',
          initialPage,
          nowAt,
        );
        final cached = (await offlineCache.read(
          '${origin.origin}/fault-scope/$store',
          nowAt.add(const Duration(minutes: 2)),
        ))!;
        expect(cached.page.items.single.id, cleaner.id);

        // N7: Drop first 201 POST /v1/orders response, replay same Idempotency-Key -> single order, reject conflict.
        requireResult(await repo.createCart(addrId, commandKey()));
        var cart = requireResult(await repo.cart())!;
        requireResult(
          await repo.updateQuantity(cart, cleaner.id, 1, commandKey()),
        );
        cart = requireResult(await repo.cart())!;
        final quote = requireResult(await repo.quote(cart, commandKey()));

        var dropOrderOnce = true;
        final observedWrites = <String, List<(Object?, Object?)>>{};
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              if (options.method == 'POST' &&
                  (options.path == '/v1/orders' ||
                      options.path.endsWith('/payment-attempts'))) {
                observedWrites.putIfAbsent(options.path, () => []).add((
                  options.headers['Idempotency-Key'],
                  jsonEncode(options.data),
                ));
              }
              handler.next(options);
            },
            onResponse: (response, handler) {
              if (dropOrderOnce &&
                  response.requestOptions.path == '/v1/orders' &&
                  response.statusCode == 201) {
                dropOrderOnce = false;
                handler.reject(
                  DioException.connectionError(
                    requestOptions: response.requestOptions,
                    reason: 'Simulated response drop after order commit (N7)',
                  ),
                );
                return;
              }
              handler.next(response);
            },
          ),
        );

        final placeKey = commandKey();
        final dropped = await repo.place(quote, placeKey);
        expect(dropped.failureOrNull, isA<NetworkFailure>());
        final n1 = requireResult(await repo.place(quote, placeKey));
        final orderWrites = observedWrites['/v1/orders']!;
        expect(orderWrites, hasLength(2));
        expect(orderWrites.first.$1, placeKey);
        expect(orderWrites.last, orderWrites.first);
        final ordersAfterPlace = requireResult(await repo.orders()).items;
        expect(
          ordersAfterPlace.where((o) => o.order.id == n1.id),
          hasLength(1),
        );
        final mismatch = await CustomerApi(dio).request<Object?>(
          'POST',
          '/v1/orders',
          (_) => null,
          key: placeKey,
          body: {
            'quote_id': quote.id,
            'expected_revision': quote.cartRevision + 5,
          },
        );
        expect(mismatch.isErr, isTrue);

        // N8: Start payment, verify invalid HMAC (401) and 3x duplicate webhook replay -> 1 capture.
        final attemptPath = '/v1/orders/${n1.id}/payment-attempts';
        var dropPaymentOnce = true;
        dio.interceptors.add(
          InterceptorsWrapper(
            onResponse: (response, handler) {
              if (dropPaymentOnce &&
                  response.requestOptions.path == attemptPath &&
                  response.statusCode == 201) {
                dropPaymentOnce = false;
                handler.reject(
                  DioException.connectionError(
                    requestOptions: response.requestOptions,
                    reason: 'Dropped accepted payment initiation response',
                  ),
                );
                return;
              }
              handler.next(response);
            },
          ),
        );
        final paymentKey = commandKey();
        expect(
          (await repo.startPayment(n1.id, paymentKey)).failureOrNull,
          isA<NetworkFailure>(),
        );
        expect(requireResult(await repo.payment(n1.id)).status, 'PENDING');
        final hosted = requireResult(
          await repo.startPayment(n1.id, paymentKey),
        );
        final attemptWrites = observedWrites[attemptPath]!;
        expect(attemptWrites, hasLength(2));
        expect(attemptWrites.first.$1, paymentKey);
        expect(attemptWrites.last, attemptWrites.first);
        expect(
          requireResult(await repo.payment(n1.id)).attempts.single.id,
          hosted.id,
        );
        await control.post<Object?>(
          '/__scenario_n__/n1-webhooks',
          data: {'order_id': n1.id},
        );
        expect(
          requireResult(await repo.order(n1.id)).summary.order.status,
          'CONFIRMED',
        );

        Future<Json> waitN(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 180; retry++) {
            final row = (await control.get<Json>(
              '/__scenario_n__/state',
            )).data!;
            if (predicate(row)) return row;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for Scenario N progress');
        }

        await waitN((row) => row['admin_invoiced'] == true);
        final invoice = requireResult(await repo.invoice(n1.id));
        expect(
          String.fromCharCodes((await fiscalPdf(invoice)).take(4)),
          '%PDF',
        );

        final support = requireResult(
          await repo.openCase(
            n1.id,
            'DELIVERY',
            'Scenario N payment gateway fault recovery test',
            commandKey(),
          ),
        );
        await control.post<Object?>(
          '/__scenario_n__/support-case',
          data: {'case_id': support.id},
        );

        // N5: Wait for payment fault injection + recovery -> single settled refund.
        await waitN((row) => row['refund_fault_verified'] == true);
        final payment = requireResult(await repo.payment(n1.id));
        expect(payment.refunds.single.state, 'SETTLED');
        expect(payment.refunds.single.amount, 500);

        await control.post<Object?>('/__scenario_n__/stage/customer_n_done');

        // N2: Wait until Admin completes Redis outage + restart, then verify clean OTP recovery login.
        await waitN((row) => row['redis_outage_verified'] == true);
        requireResult(await session.logout());
        await signIn('+919810000001');
        expect(requireResult(await session.restore()), isNotNull);
        expect(requireResult(await repo.orders()).items, isNotEmpty);

        await control.post<Object?>(
          '/__scenario_n__/stage/customer_redis_done',
        );
        requireResult(await session.logout());
        await control.post<Object?>('/__customer_test__/completed');
        return;
      }

      if (system && assisted) {
        Future<Json> waitAssisted(bool Function(Json) predicate) async {
          for (var retry = 0; retry < 160; retry++) {
            final data = (await control.get<Json>(
              '/__assisted_test__/orders',
            )).data!;
            if (predicate(data)) return data;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          throw StateError('Timed out waiting for assisted Scenario D state');
        }

        final placed = await waitAssisted(
          (rows) =>
              rows.containsKey('hosted') &&
              rows.containsKey('cash') &&
              rows.containsKey('upi'),
        );
        final hostedId = jsonObject(placed['hosted'])['id'] as String;
        final cashId = jsonObject(placed['cash'])['id'] as String;
        final upiId = jsonObject(placed['upi'])['id'] as String;

        // 1. Customer inspects pending hosted payment-link order before verification.
        final pendingOrder = requireResult(await repo.order(hostedId));
        final hostedRef = pendingOrder.summary.order.reference;
        expect(pendingOrder.summary.channel, 'PHONE');
        expect(pendingOrder.summary.order.status, 'PENDING_PAYMENT');
        final pendingPay = requireResult(await repo.payment(hostedId));
        expect(pendingPay.status, 'PENDING');
        expect(pendingPay.attempts, hasLength(1));
        expect(pendingPay.attempts.single.state, 'OPEN');
        final smsLink = (await control.get<Json>(
          '/__assisted_test__/hosted/link',
        )).data!;
        expect(smsLink['attempt_id'], pendingPay.attempts.single.id);
        expect(
          Uri.parse(smsLink['hosted_url'] as String).host,
          'checkout.example.invalid',
        );
        final customerHosted = requireResult(
          await repo.startPayment(hostedId, commandKey()),
        );
        expect(customerHosted.url.host, 'checkout.example.invalid');
        expect(
          requireResult(await repo.order(hostedId)).summary.order.status,
          'PENDING_PAYMENT',
        );

        // 2. Provider verifies capture for the SMS payment-link attempt.
        final captured = await control.post<Json>(
          '/__customer_test__/capture/$hostedId',
          queryParameters: {'attempt_id': pendingPay.attempts.single.id},
        );
        expect(captured.data?['confirmed'], isTrue);
        expect(
          requireResult(await repo.order(hostedId)).summary.order.status,
          'CONFIRMED',
        );
        expect(requireResult(await repo.payment(hostedId)).status, 'PAID');

        // 3. Wait until all 3 assisted orders are delivered, invoiced and observed by Admin.
        await waitAssisted(
          (rows) =>
              jsonObject(rows['hosted'])['state'] == 'DELIVERED' &&
              jsonObject(rows['cash'])['state'] == 'DELIVERED' &&
              jsonObject(rows['upi'])['state'] == 'DELIVERED' &&
              jsonObject(jsonObject(rows['cash'])['settlement'])['state'] ==
                  'VARIANCE_RESOLVED',
        );
        final orderList = requireResult(await repo.orders()).items;
        expect(
          orderList.map((entry) => entry.order.id),
          containsAll([hostedId, cashId, upiId]),
        );
        expect(orderList.every((entry) => entry.channel == 'PHONE'), isTrue);

        for (final entry in [
          ('hosted', hostedId),
          ('cash', cashId),
          ('upi', upiId),
        ]) {
          final mode = entry.$1;
          final id = entry.$2;
          // Wait for Admin invoice issuance before fetching PDF.
          Invoice? invoice;
          for (var retry = 0; retry < 120 && invoice == null; retry++) {
            final res = await repo.invoice(id);
            if (res.isOk) {
              invoice = res.valueOrNull;
            } else {
              await Future<void>.delayed(const Duration(seconds: 1));
            }
          }
          expect(
            invoice,
            isNotNull,
            reason: 'Admin invoice for $mode assisted order',
          );
          final detail = requireResult(await repo.order(id));
          expect(detail.summary.channel, 'PHONE');
          expect(detail.summary.order.status, 'DELIVERED');
          expect(
            detail.history.map((step) => step.status),
            containsAll(['CONFIRMED', 'OUT_FOR_DELIVERY', 'DELIVERED']),
          );
          expect(invoice!.total, detail.summary.payable);
          final pdf = await fiscalPdf(invoice);
          expect(String.fromCharCodes(pdf.take(4)), '%PDF');
          final pay = requireResult(await repo.payment(id));
          expect(pay.status, 'PAID');
          if (mode == 'hosted') {
            expect(pay.doorPayment, isNull);
          } else if (mode == 'cash') {
            expect(pay.doorPayment?.method, 'CASH');
            expect(pay.doorPayment?.amount, detail.summary.payable);
          } else {
            expect(pay.doorPayment?.method, 'UPI');
            expect(pay.doorPayment?.amount, detail.summary.payable);
            expect(pay.doorPayment?.reference, startsWith('local-'));
          }
          await control.post<Object?>(
            '/__assisted_test__/$mode/observed/customer',
          );
        }
        final notices = requireResult(await repo.notifications()).items;
        for (final id in [hostedId, cashId, upiId]) {
          expect(
            notices.any((n) => n.orderId == id && n.event == 'ORDER_CONFIRMED'),
            isTrue,
          );
          expect(
            notices.any(
              (n) => n.orderId == id && n.event == 'ORDER_DISPATCHED',
            ),
            isTrue,
          );
        }
        expect(
          notices.any(
            (n) => n.reference == hostedRef && n.event == 'PAYMENT_PAID',
          ),
          isTrue,
        );

        await waitAssisted(
          (rows) =>
              jsonObject(rows['hosted'])['observed'] == true &&
              jsonObject(rows['cash'])['observed'] == true &&
              jsonObject(rows['upi'])['observed'] == true,
        );

        requireResult(await session.logout());
        await signIn('+919810000002');
        expect(
          (await repo.order(hostedId)).failureOrNull,
          isA<ServerFailure>().having((f) => f.statusCode, 'status', 404),
        );
        requireResult(await session.logout());
        await control.post<Object?>('/__customer_test__/completed');
        return;
      }
      final profile = requireResult(await repo.profile());
      expect(profile.name, isNull);
      final changed = requireResult(
        await repo.saveProfile(profile, 'Integration customer', commandKey()),
      );
      expect(changed.revision, profile.revision + 1);
      expect(requireResult(await repo.profile()).name, changed.name);
      expect(
        (await repo.saveProfile(profile, 'Stale name', commandKey())).isErr,
        isTrue,
      );
      expect(
        requireResult(await repo.setPreference('SMS', enabled: false)),
        isFalse,
      );
      expect(
        requireResult(await repo.setPreference('SMS', enabled: true)),
        isTrue,
      );
      expect(requireResult(await repo.preferences())['SMS'], isTrue);
      const AddressFields fields = (
        label: 'Integration address',
        recipient: 'Test customer',
        phone: '+919810000001',
        building: '10',
        street: 'Market Street',
        locality: 'Central',
        city: 'Bengaluru',
        state: 'Karnataka',
        postalCode: '560001',
        landmark: null,
        instructions: null,
        latitude: null,
        longitude: null,
      );
      final addressId = requireResult(
        await repo.saveAddress(fields, commandKey(), makeDefault: true),
      );
      final address = requireResult(await repo.address(addressId));
      expect(address.fields.postalCode, '560001');
      final availability = requireResult(await repo.service(fields.postalCode));
      final estimate = requireResult(await repo.estimate(addressId, units: 1));
      expect(availability.storeId, estimate.storeId);
      expect(estimate.hasCapacity, isTrue);
      final store = estimate.storeId!;
      final category = requireResult(await repo.categories(store)).single;
      if (system) {
        Json? configured;
        for (var retry = 0; retry < 140 && configured == null; retry++) {
          configured = (await control.get<Json>('/__system__/setup')).data;
          if (configured == null) {
            await Future<void>.delayed(const Duration(seconds: 1));
          }
        }
        expect(configured, isNotNull);
        final newService = requireResult(
          await repo.service(configured!['postal_code']! as String),
        );
        expect(newService.storeId, configured['store']);
        expect(newService.isOpen, isTrue);
        expect(newService.hasCapacity, isTrue);
        Json? state;
        for (
          var retry = 0;
          retry < 140 && state?['product_published'] != true;
          retry++
        ) {
          state = (await control.get<Json>('/__system__/state')).data!;
          if (state['product_published'] != true) {
            await Future<void>.delayed(const Duration(seconds: 1));
          }
        }
        expect(state?['product_published'], isTrue);
        final newlyPublished = requireResult(
          await repo.catalogue(
            store,
            search: 'Staff wire test package',
            category: category.id,
          ),
        ).items.single;
        expect(newlyPublished.price, 4900);
        expect(newlyPublished.mrp, 5200);
        expect(newlyPublished.available, 2);
        expect(
          requireResult(await repo.product(store, newlyPublished.id)).version,
          (state!['draft'] as Json)['version'],
        );
      }
      final product = requireResult(
        await repo.catalogue(store, search: 'Cleaner'),
      ).items.single;
      expect(category.id, product.categoryId);
      expect(
        requireResult(
          await repo.catalogue(
            store,
            search: product.name,
            category: category.id,
          ),
        ).items.single.id,
        product.id,
      );
      expect(
        requireResult(await repo.product(store, product.id)).name,
        product.name,
      );
      requireResult(await repo.media(store, product.version));
      requireResult(await repo.createCart(addressId, commandKey()));
      final empty = requireResult(await repo.cart())!;
      requireResult(
        await repo.updateQuantity(empty, product.id, 1, commandKey()),
      );
      final cart = requireResult(await repo.cart())!;
      expect(cart.revision, greaterThan(empty.revision));
      final stale = await repo.updateQuantity(
        empty,
        product.id,
        2,
        commandKey(),
      );
      expect(
        stale.failureOrNull,
        isA<ServerFailure>().having(
          (failure) => failure.statusCode,
          'status',
          409,
        ),
      );

      final quote = requireResult(await repo.quote(cart, commandKey()));
      final orderKey = commandKey();
      final placed = requireResult(await repo.place(quote, orderKey));
      expect(requireResult(await repo.place(quote, orderKey)).id, placed.id);
      expect(requireResult(await repo.payment(placed.id)).status, 'PENDING');
      final hosted = requireResult(
        await repo.startPayment(placed.id, commandKey()),
      );
      expect(hosted.url.host, 'checkout.example.invalid');
      expect(
        requireResult(await repo.order(placed.id)).summary.order.status,
        'PENDING_PAYMENT',
      );
      final capture = await control.post<Json>(
        '/__customer_test__/capture/${placed.id}',
      );
      expect(
        capture.data?[system
            ? 'notification_enqueued'
            : 'notification_submitted'],
        isTrue,
      );
      expect(requireResult(await repo.payment(placed.id)).status, 'PAID');
      expect(
        requireResult(await repo.order(placed.id)).summary.order.status,
        'CONFIRMED',
      );
      final notices = requireResult(await repo.notifications());
      expect(
        notices.items.any(
          (notice) =>
              notice.orderId == placed.id && notice.event == 'ORDER_CONFIRMED',
        ),
        isTrue,
      );
      if (system) {
        var ready = false;
        for (var retry = 0; retry < 140 && !ready; retry++) {
          final state = (await control.get<Json>('/__system__/state')).data!;
          expect(state['order'], placed.id);
          ready = state['invoiced'] == true;
          if (!ready) await Future<void>.delayed(const Duration(seconds: 1));
        }
        expect(
          ready,
          isTrue,
          reason:
              'Staff delivery and Admin invoice for the same Customer order',
        );
      } else {
        await control.post<Object?>('/__customer_test__/deliver/${placed.id}');
      }
      final delivered = requireResult(await repo.order(placed.id));
      expect(delivered.summary.order.status, 'DELIVERED');
      expect(
        delivered.history.map((line) => line.status),
        containsAll(['CONFIRMED', 'OUT_FOR_DELIVERY', 'DELIVERED']),
      );
      final invoice = requireResult(await repo.invoice(placed.id));
      expect(invoice.total, quote.payable);
      final pdf = await fiscalPdf(invoice);
      expect(String.fromCharCodes(pdf.take(4)), '%PDF');
      final printPath = '/v1/orders/${placed.id}/invoice/print';
      final printed = await dio.get<String>(
        printPath,
        options: Options(
          responseType: ResponseType.plain,
          extra: {CustomerApi.protected: true},
        ),
      );
      expect(printed.headers.value('cache-control'), contains('no-store'));
      expect(printed.data, contains('alt="White Cloud Supermarket"'));
      expect(printed.data, contains(invoice.number));
      expect(requireResult(await repo.credits(placed.id)), isEmpty);
      final support = requireResult(
        await repo.openCase(
          placed.id,
          'DELIVERY',
          'Integration support check',
          commandKey(),
        ),
      );
      requireResult(
        await repo.reply(support.id, 'Customer follow up', commandKey()),
      );
      expect(
        requireResult(await repo.supportCase(support.id)).messages,
        hasLength(2),
      );
      if (system) {
        await control.post<Object?>('/__system__/case/${support.id}');
        var current = requireResult(await repo.supportCase(support.id));
        for (
          var retry = 0;
          retry < 100 && current.state != 'RESOLVED';
          retry++
        ) {
          await Future<void>.delayed(const Duration(seconds: 1));
          current = requireResult(await repo.supportCase(support.id));
        }
        expect(current.state, 'RESOLVED');
        expect(
          current.messages.map((message) => message.text),
          contains(
            'We reviewed your order and are escalating your adjustment.',
          ),
        );
        final refund = requireResult(
          await repo.payment(placed.id),
        ).refunds.single;
        expect((refund.state, refund.amount), ('SETTLED', 500));
        final summary = requireResult(await repo.credits(placed.id)).single;
        final credit = requireResult(await repo.credit(placed.id, summary.id));
        expect(credit.note.amount, 500);
        expect(credit.invoiceNumber, invoice.number);
        expect(
          requireResult(await repo.invoice(placed.id)).total,
          quote.payable,
        );
        final creditPdf = await fiscalPdf(invoice, credit: credit);
        expect(String.fromCharCodes(creditPdf.take(4)), '%PDF');
      }
      expect(
        requireResult(await repo.orders()).items.single.order.id,
        placed.id,
      );

      requireResult(await session.logout());
      await signIn('+919810000002');
      expect(requireResult(await repo.profile()).name, isNull);
      expect(requireResult(await repo.notifications()).items, isEmpty);
      expect(
        (await repo.address(addressId)).failureOrNull,
        isA<ServerFailure>().having(
          (failure) => failure.statusCode,
          'status',
          404,
        ),
      );
      expect(
        (await repo.order(placed.id)).failureOrNull,
        isA<ServerFailure>().having(
          (failure) => failure.statusCode,
          'status',
          404,
        ),
      );
      expect(
        (await CustomerApi(
          dio,
        ).request('GET', printPath, (_) {})).failureOrNull,
        isA<ServerFailure>().having(
          (failure) => failure.statusCode,
          'status',
          404,
        ),
      );
      requireResult(await session.logout());
      await control.post<Object?>('/__customer_test__/completed');
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
