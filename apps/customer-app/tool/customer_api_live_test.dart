import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/network/customer_api.dart';
import 'package:white_cloud_customer/features/auth/data/customer_session.dart';
import 'package:white_cloud_customer/features/shopping/data/http_shop_repository.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';

import '../test/support/shop_test_transport.dart';

void main() {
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
      expect(
        requireResult(await repo.setPreference('SMS', enabled: false)),
        isFalse,
      );
      expect(
        requireResult(await repo.setPreference('SMS', enabled: true)),
        isTrue,
      );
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
      final product = requireResult(await repo.catalogue(store)).items.single;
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
      expect(capture.data?['notification_submitted'], isTrue);
      expect(requireResult(await repo.payment(placed.id)).status, 'PAID');
      expect(
        requireResult(await repo.order(placed.id)).summary.order.status,
        'CONFIRMED',
      );
      await control.post<Object?>('/__customer_test__/deliver/${placed.id}');
      final delivered = requireResult(await repo.order(placed.id));
      expect(delivered.summary.order.status, 'DELIVERED');
      expect(
        delivered.history.map((line) => line.status),
        containsAll(['CONFIRMED', 'OUT_FOR_DELIVERY', 'DELIVERED']),
      );
      final invoice = requireResult(await repo.invoice(placed.id));
      expect(invoice.total, quote.payable);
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
      expect(
        requireResult(await repo.orders()).items.single.order.id,
        placed.id,
      );

      requireResult(await session.logout());
      await signIn('+919810000002');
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
  );
}
