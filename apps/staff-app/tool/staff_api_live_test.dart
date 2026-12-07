import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/features/auth/data/staff_session.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/receiving/data/http_receiving.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';

import '../test/support/recording_transport.dart';

T require<T>(Result<T> result) =>
    result.when(ok: (value) => value, err: (failure) => throw failure);

void main() {
  test(
    'real Staff login, rotating restore and durable ingestion replay',
    () async {
      const endpoint = String.fromEnvironment('STAFF_E2E_ORIGIN');
      final origin = Uri.parse(endpoint);
      expect(origin.host, '127.0.0.1');
      final dio = Dio(BaseOptions(baseUrl: origin.toString()));
      final control = Dio(BaseOptions(baseUrl: origin.toString()));
      final store = MemorySecureStore();
      final staff = StaffSession(StaffApi(dio), store, origin);
      dio.interceptors.add(staff);
      addTearDown(staff.dispose);
      addTearDown(() => dio.close(force: true));
      addTearDown(() => control.close(force: true));
      final identity = require(
        await staff.login(
          'receiving.wire',
          'fixture-password-for-white-cloud',
          null,
        ),
      );
      expect(identity.grants.single.role, StaffRole.receiver);
      final assignedStore = identity.grants.single.storeId!;
      await control.post<Object?>('/__staff_test__/expire');
      expect(require(await staff.restore())?.id, identity.id);
      final receiver = HttpReceiving(StaffApi(dio), assignedStore);
      final backlog = LocalDraftStore(
        store,
        origin: endpoint,
        staff: identity.id,
        store: assignedStore,
      );
      final saved = (
        key: commandKey(),
        query: (scheme: BarcodeScheme.internal, barcode: 'WC-WIRE'),
        lookupId: null as String?,
        state: DraftSyncState.local,
        server: null as IntakeDraft?,
        attempts: 0,
      );
      require(await backlog.save([saved]));
      final restored = require(await backlog.read()).single;
      final accepted = require(await receiver.sync(restored));
      expect(accepted.state, 'CAPTURE');
      expect(require(await receiver.sync(restored)).id, accepted.id);
      expect(
        require(await receiver.comparison(accepted.id)).draft.barcode,
        'WC-WIRE',
      );
      expect(
        (await HttpReceiving(
          StaffApi(dio),
          commandKey(),
        ).comparison(accepted.id)).isErr,
        isTrue,
      );
      require(await staff.logout());
      expect(require(await staff.restore()), isNull);
      await control.post<Object?>('/__staff_test__/completed');
    },
  );
}
