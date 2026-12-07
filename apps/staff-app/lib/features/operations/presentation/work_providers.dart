import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/operations/data/http_work.dart';
import 'package:white_cloud_staff/features/operations/domain/work.dart';

final workRepositoryProvider = Provider.autoDispose
    .family<WorkRepository, StaffScope>((ref, scope) {
      final repo = HttpWork(ref.watch(staffApiProvider), scope.storeId);
      ref.onDispose(repo.cancelReads);
      return repo;
    });
