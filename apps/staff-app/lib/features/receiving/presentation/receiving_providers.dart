import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/core/providers/core_providers.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/receiving/data/http_receiving.dart';
import 'package:white_cloud_staff/features/receiving/data/offline_evidence.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';

final receivingProvider = Provider.autoDispose
    .family<ReceivingRepository, StaffScope>((ref, scope) {
      final repo = HttpReceiving(
        ref.watch(staffApiProvider),
        scope.storeId,
        staffId: scope.staffId,
      );
      ref.onDispose(repo.cancelReads);
      return repo;
    });

final offlineDraftStoreProvider = Provider.autoDispose
    .family<LocalDraftStore, StaffScope>((ref, scope) {
      final api = ref.watch(staffApiProvider);
      return LocalDraftStore(
        ref.watch(secureStoreProvider),
        origin: api.dio.options.baseUrl,
        staff: scope.staffId,
        store: scope.storeId,
      );
    });

String newDraftKey() => commandKey();

final offlineEvidenceProvider = Provider.autoDispose
    .family<OfflineEvidence, StaffScope>((ref, scope) {
      final api = ref.watch(staffApiProvider);
      return OfflineEvidence(
        ref.watch(secureStoreProvider),
        origin: api.dio.options.baseUrl,
        staff: scope.staffId,
        store: scope.storeId,
      );
    });
