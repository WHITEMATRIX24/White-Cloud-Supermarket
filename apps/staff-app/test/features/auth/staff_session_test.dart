import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/features/auth/data/staff_session.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';

import '../../support/recording_transport.dart';
import '../../support/staff_fixture.dart';

void main() {
  const origin = 'https://staff.white-cloud.invalid';
  test(
    'rotates once for concurrent 401s and keeps original command identity',
    () async {
      final dio = Dio(BaseOptions(baseUrl: origin));
      final api = StaffApi(dio);
      final storage = MemorySecureStore();
      final session = StaffSession(api, storage, Uri.parse(origin));
      addTearDown(session.dispose);
      addTearDown(dio.close);
      dio.interceptors.add(session);
      var rotations = 0;
      final adapter = RecordingAdapter((request) async {
        switch (request.path) {
          case '/v1/staff/auth/login':
            expect(request.data, {
              'login_name': 'operator',
              'password': 'fixture-password',
              'totp_code': '654321',
            });
            return response({'access_token': 'first', 'refresh_token': 'one'});
          case '/v1/staff/auth/me':
            return response({
              'user_id': staffUser,
              'display_name': 'Staff',
              'mfa_verified': true,
              'roles': [
                {'role_code': 'RECEIVER', 'store_id': staffStoreA},
              ],
            });
          case '/v1/staff/auth/refresh':
            rotations++;
            return response({'access_token': 'second', 'refresh_token': 'two'});
          case '/v1/test-command':
            return request.headers['Authorization'] == 'Bearer second'
                ? response({'ok': true})
                : response({}, status: 401);
        }
        fail('Unexpected route');
      });
      dio.httpClientAdapter = adapter;
      expect(
        (await session.login(
          'operator',
          'fixture-password',
          '654321',
        )).valueOrNull?.grants,
        [(role: StaffRole.receiver, storeId: staffStoreA)],
      );
      final outcomes = await Future.wait([
        api.request('POST', '/v1/test-command', jsonObject, key: 'original-a'),
        api.request('POST', '/v1/test-command', jsonObject, key: 'original-b'),
      ]);
      expect(outcomes.every((item) => item.isOk), isTrue);
      expect(rotations, 1);
      final keys = adapter.requests
          .where((row) => row.path == '/v1/test-command')
          .map((row) => row.headers['Idempotency-Key']);
      expect(
        keys,
        unorderedEquals([
          'original-a',
          'original-b',
          'original-a',
          'original-b',
        ]),
      );
      expect(storage.values.keys.single, 'white-cloud.staff.session.$origin');
      final foreign = await api.request(
        'GET',
        'https://foreign.invalid/v1/orders',
        jsonObject,
      );
      expect(foreign.failureOrNull, isA<NetworkFailure>());
      expect(
        adapter.requests.any((row) => row.uri.host == 'foreign.invalid'),
        isFalse,
      );
    },
  );

  test(
    'requires fresh login after a lost refresh and never replays the old token',
    () async {
      final dio = Dio(BaseOptions(baseUrl: origin));
      final storage = MemorySecureStore();
      final api = StaffApi(dio);
      final session = StaffSession(api, storage, Uri.parse(origin));
      addTearDown(session.dispose);
      addTearDown(dio.close);
      dio.interceptors.add(session);
      storage.values['white-cloud.staff.session.$origin'] =
          '{"a":"expired","r":"one"}';
      final adapter = RecordingAdapter((request) async {
        if (request.path.endsWith('/refresh')) {
          throw DioException.connectionError(
            requestOptions: request,
            reason: 'test timeout',
          );
        }
        return response({}, status: 401);
      });
      dio.httpClientAdapter = adapter;
      expect((await session.restore()).failureOrNull, isA<NetworkFailure>());
      expect(storage.values, isEmpty);
      expect((await session.restore()).valueOrNull, isNull);
      expect(
        adapter.requests.where((row) => row.path.endsWith('/refresh')),
        hasLength(1),
      );
    },
  );
}
