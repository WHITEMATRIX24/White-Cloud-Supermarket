import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/features/receiving/data/http_receiving.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';

import '../../support/recording_transport.dart';
import '../../support/staff_fixture.dart';

void main() {
  test('validates GTIN and controlled internal input', () {
    expect(BarcodeScheme.gtin.accepts('8901234567890'), isTrue);
    expect(BarcodeScheme.gtin.accepts('8901234567891'), isFalse);
    expect(BarcodeScheme.gtin.accepts('12345'), isFalse);
    expect(BarcodeScheme.internal.accepts('WC-0123'), isTrue);
    expect(BarcodeScheme.internal.accepts('WC\n0123'), isFalse);
  });

  test(
    'persists offline work per owner and store and replays the same command',
    () async {
      final storage = MemorySecureStore();
      final queue = LocalDraftStore(
        storage,
        origin: 'fixture',
        staff: staffUser,
        store: staffStoreA,
      );
      const saved = (
        key: staffStoreB,
        query: (barcode: 'WC-0123', scheme: BarcodeScheme.internal),
        lookupId: null as String?,
        state: DraftSyncState.pending,
        attempts: 1,
        server: null as IntakeDraft?,
      );
      expect((await queue.save([saved])).isOk, isTrue);
      final restored = (await queue.read()).valueOrNull!.single;
      expect(restored, saved);
      final other = LocalDraftStore(
        storage,
        origin: 'fixture',
        staff: staffStoreB,
        store: staffStoreA,
      );
      expect((await other.read()).valueOrNull, isEmpty);
      final otherStore = LocalDraftStore(
        storage,
        origin: 'fixture',
        staff: staffUser,
        store: staffStoreB,
      );
      expect((await otherStore.read()).valueOrNull, isEmpty);

      final dio = Dio(BaseOptions(baseUrl: 'https://fixture.invalid'));
      addTearDown(dio.close);
      late final RecordingAdapter adapter;
      adapter = RecordingAdapter((request) async {
        if (adapter.requests.length == 1) {
          throw DioException.receiveTimeout(
            timeout: const Duration(seconds: 1),
            requestOptions: request,
          );
        }
        return response({
          'id': staffUser,
          'normalized_barcode': 'WC-0123',
          'revision': 1,
          'state': 'CAPTURE',
          'trust_tier': 0,
        });
      });
      dio.httpClientAdapter = adapter;
      final repo = HttpReceiving(StaffApi(dio), staffStoreA);
      expect((await repo.sync(restored)).isErr, isTrue);
      expect((await repo.sync(restored)).valueOrNull?.revision, 1);
      expect(adapter.requests.first.data, adapter.requests.last.data);
      expect(
        adapter.requests.map((request) => request.headers['Idempotency-Key']),
        [staffStoreB, staffStoreB],
      );
      expect(adapter.requests.map((request) => request.path).toSet(), {
        '/v1/staff/ingestion/sync',
      });
    },
  );
}
