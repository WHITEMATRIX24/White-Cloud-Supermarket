import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/core/network/customer_api.dart';
import 'package:white_cloud_customer/features/auth/data/customer_session.dart';

import '../../support/shop_test_transport.dart';

const _origin = 'https://test.white-cloud.invalid';
const _storage = 'white-cloud.customer.session.$_origin';
const _otp = '/v1/customer/auth/otp';
const _confirm = '/v1/customer/auth/otp/confirm';
const _refresh = '/v1/customer/auth/refresh';
const _identity = '/v1/customer/auth/me';

void main() {
  test(
    'uses server challenge and restores the protected identity from secure storage',
    () async {
      final store = TestSecureStore();
      final dio = Dio(BaseOptions(baseUrl: _origin));
      final api = CustomerApi(dio);
      final session = CustomerSession(api, store, Uri.parse(_origin));
      dio.interceptors.add(session);
      final adapter = RecordingAdapter(
        (request) async => switch (request.path) {
          _otp => response({
            'challenge_id': 'challenge',
            'expires_at': '2027-01-01T00:05:00Z',
          }, status: 202),
          _confirm => response({
            'access_token': 'signed-access',
            'refresh_token': 'signed-refresh',
          }),
          _identity => response({'user_id': 'buyer'}),
          _ => throw StateError(request.path),
        },
      );
      dio.httpClientAdapter = adapter;
      addTearDown(session.dispose);
      expect((await session.restore()).valueOrNull, isNull);
      final challenge = (await session.requestOtp(
        '+919812345678',
      )).valueOrNull!;
      expect(challenge.id, 'challenge');
      expect(
        (await session.confirmOtp(challenge.id, '112233')).valueOrNull,
        'buyer',
      );
      expect(store.values[_storage], contains('signed-refresh'));
      expect((await session.restore()).valueOrNull, 'buyer');
      expect(adapter.requests[0].headers['Authorization'], isNull);
      expect(adapter.requests[1].headers['Authorization'], isNull);
      expect(
        adapter.requests.last.headers['Authorization'],
        'Bearer signed-access',
      );
    },
  );

  test(
    'coalesces rotating refresh and preserves the original business command key',
    () async {
      final store = TestSecureStore()
        ..values[_storage] = '{"a":"old","r":"first"}';
      final dio = Dio(BaseOptions(baseUrl: _origin));
      final api = CustomerApi(dio);
      final session = CustomerSession(api, store, Uri.parse(_origin));
      dio.interceptors.add(session);
      addTearDown(session.dispose);
      final rotation = Completer<void>();
      var rejected = 0;
      var refreshes = 0;
      final adapter = RecordingAdapter((request) async {
        if (request.path == _identity) return response({'user_id': 'buyer'});
        if (request.path == _refresh) {
          refreshes++;
          expect(request.data, {'refresh_token': 'first'});
          expect(request.headers['Authorization'], isNull);
          await rotation.future;
          return response({'access_token': 'new', 'refresh_token': 'second'});
        }
        if (request.headers['Authorization'] == 'Bearer old') {
          rejected++;
          if (rejected == 2) rotation.complete();
          return response({'detail': 'Invalid session'}, status: 401);
        }
        expect(request.headers['Authorization'], 'Bearer new');
        return response({'ok': true});
      });
      dio.httpClientAdapter = adapter;
      expect((await session.restore()).valueOrNull, 'buyer');
      final results = await Future.wait([
        api.request(
          'POST',
          '/v1/orders',
          jsonObject,
          key: 'unchanged-order-key',
          body: {'quote_id': 'same'},
        ),
        api.request('GET', '/v1/cart', jsonObject),
      ]);
      expect(results.every((result) => result.isOk), isTrue);
      expect(refreshes, 1);
      expect(store.values[_storage], contains('second'));
      final writes = adapter.requests.where(
        (request) => request.path == '/v1/orders',
      );
      expect(writes.length, 2);
      for (final request in writes) {
        expect(request.headers['Idempotency-Key'], 'unchanged-order-key');
        expect(request.data, {'quote_id': 'same'});
      }
    },
  );

  test(
    'revocation clears saved credentials and signals route guards',
    () async {
      final store = TestSecureStore()
        ..values[_storage] = '{"a":"expired","r":"revoked"}';
      final dio = Dio(BaseOptions(baseUrl: _origin));
      final session = CustomerSession(
        CustomerApi(dio),
        store,
        Uri.parse(_origin),
      );
      dio.interceptors.add(session);
      dio.httpClientAdapter = RecordingAdapter(
        (request) async => response(null, status: 401),
      );
      addTearDown(session.dispose);
      final ended = session.expiration.first;
      expect((await session.restore()).valueOrNull, isNull);
      await ended;
      expect(store.values, isEmpty);
    },
  );

  test('never sends a protected request to a different origin', () async {
    final dio = Dio(BaseOptions(baseUrl: _origin));
    final api = CustomerApi(dio);
    final session = CustomerSession(api, TestSecureStore(), Uri.parse(_origin));
    dio.interceptors.add(session);
    final adapter = RecordingAdapter((_) async => response(null));
    dio.httpClientAdapter = adapter;
    addTearDown(session.dispose);
    expect(
      (await api.request(
        'GET',
        'https://other.invalid/v1/orders',
        jsonObject,
      )).isErr,
      isTrue,
    );
    expect(adapter.requests, isEmpty);
  });
}
