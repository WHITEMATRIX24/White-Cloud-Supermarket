import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/network/customer_api.dart';
import 'package:white_cloud_customer/core/utils/read_scope.dart';
import 'package:white_cloud_customer/features/shopping/data/http_shop_repository.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';

import '../../support/customer_fixture.dart';
import '../../support/shop_test_transport.dart';

void main() {
  test('cancels a catalogue read when its store context is left', () async {
    final dio = Dio(BaseOptions(baseUrl: fixtureOrigin));
    final scope = ReadScope();
    final started = Completer<void>();
    dio.httpClientAdapter = RecordingAdapter((request) async {
      started.complete();
      throw await request.cancelToken!.whenCancel;
    });
    final response = HttpShopRepository(
      CustomerApi(dio),
    ).catalogue(storeId, scope: scope);
    await started.future;
    scope.cancel();
    expect((await response).failureOrNull, isA<NetworkFailure>());
    dio.close();
  });

  test(
    'reads permitted address and serviceability; surfaces scope denial',
    () async {
      final fixture = CustomerFixture();
      final repo = HttpShopRepository(CustomerApi(fixture.dio));
      expect(
        (await repo.address(addressId)).valueOrNull!.fields.postalCode,
        '560001',
      );
      fixture.owned = false;
      expect(
        (await repo.address(addressId)).failureOrNull,
        isA<ServerFailure>().having(
          (failure) => failure.statusCode,
          'HTTP status',
          404,
        ),
      );
      fixture.closed = true;
      final service = (await repo.service('560001')).valueOrNull!;
      expect(service.isOpen, isFalse);
      expect(service.hasCapacity, isFalse);
      expect(fixture.adapter.requests.last.queryParameters, {
        'postal_code': '560001',
        'operational': true,
      });
    },
  );

  test(
    'catalogue uses only supported store filters and preserves uncaptured allergens',
    () async {
      final fixture = CustomerFixture();
      final repo = HttpShopRepository(CustomerApi(fixture.dio));
      final items = (await repo.catalogue(storeId)).valueOrNull!.items;
      expect(items.single.name, 'Green tea');
      expect(items.single.declarations['allergens'], (
        state: 'UNCAPTURED',
        value: null,
      ));
      expect(
        fixture.adapter.requests.last.queryParameters.keys,
        unorderedEquals(['store_id', 'limit']),
      );
    },
  );

  test(
    'rejects stale cart updates and capacity failure before order placement',
    () async {
      final fixture = CustomerFixture();
      final repo = HttpShopRepository(CustomerApi(fixture.dio));
      expect((await repo.createCart(addressId, commandKey())).isOk, isTrue);
      final cart = (await repo.cart()).valueOrNull!;
      expect(
        (await repo.updateQuantity(cart, skuId, 1, commandKey())).isOk,
        isTrue,
      );
      final conflict = await repo.updateQuantity(cart, skuId, 2, commandKey());
      expect(
        conflict.failureOrNull,
        isA<ServerFailure>().having(
          (failure) => failure.code,
          'code',
          'CART_REVISION_CONFLICT',
        ),
      );
      fixture.rejectQuote = true;
      final fresh = (await repo.cart()).valueOrNull!;
      expect((await repo.quote(fresh, commandKey())).isErr, isTrue);
      expect(fixture.placements, 0);
    },
  );

  test(
    'replays an uncertain order once and reads payment, tracking and support from the server',
    () async {
      final fixture = CustomerFixture()
        ..createdCart = true
        ..quantity = 1
        ..loseOrderResponse = true;
      final repo = HttpShopRepository(CustomerApi(fixture.dio));
      final keys = CommandKeys();
      final cart = (await repo.cart()).valueOrNull!;
      final quote = (await repo.quote(cart, commandKey())).valueOrNull!;
      expect(quote.payable, 11980);
      final first = await keys.run((
        'order',
        quote.id,
      ), (key) => repo.place(quote, key));
      expect(first.failureOrNull, isA<NetworkFailure>());
      final second = await keys.run((
        'order',
        quote.id,
      ), (key) => repo.place(quote, key));
      final placed = second.valueOrNull!;
      expect(fixture.placeKeys, hasLength(2));
      expect(fixture.placeKeys.toSet(), hasLength(1));
      expect(fixture.placements, 1);
      expect((await repo.payment(placed.id)).valueOrNull!.status, 'PENDING');
      expect((await repo.startPayment(placed.id, commandKey())).isOk, isTrue);
      expect((await repo.payment(placed.id)).valueOrNull!.status, 'PENDING');
      fixture.failedPayment = true;
      expect((await repo.payment(placed.id)).valueOrNull!.status, 'FAILED');
      fixture.expired = true;
      expect(
        (await repo.order(placed.id)).valueOrNull!.summary.order.status,
        'PAYMENT_EXPIRED',
      );
      fixture.confirmed = true;
      final current = (await repo.order(placed.id)).valueOrNull!;
      expect(current.history.single.status, 'CONFIRMED');
      final created = (await repo.openCase(
        placed.id,
        'PAYMENT',
        'Please check this charge',
        commandKey(),
      )).valueOrNull!;
      expect(
        (await repo.reply(created.id, 'Test follow-up', commandKey())).isOk,
        isTrue,
      );
      expect(
        (await repo.supportCase(created.id)).valueOrNull!.messages,
        hasLength(2),
      );
      expect(
        (await repo.cancel(
          current.summary.order,
          commandKey(),
        )).valueOrNull!.status,
        'CANCELLED',
      );
    },
  );
}
