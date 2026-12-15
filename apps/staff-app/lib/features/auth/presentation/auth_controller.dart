import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_staff/core/config/app_config.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/core/providers/core_providers.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/features/auth/data/staff_session.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';

final _staffTransportProvider =
    Provider<({StaffApi api, StaffSession session})>((ref) {
      final dio = ref.watch(dioProvider);

      if (kDebugMode) {
        debugPrint('API flavor: ${AppConfig.flavor.name}');
        debugPrint('API configured: ${AppConfig.apiBaseUrl}');
        debugPrint('Dio base URL: ${dio.options.baseUrl}');
        debugPrint(
          'Parsed origin: ${AppConfig.parseOrigin(dio.options.baseUrl)}',
        );
      }

      final api = StaffApi(dio);

      final session = StaffSession(
        api,
        ref.watch(secureStoreProvider),
        AppConfig.parseOrigin(dio.options.baseUrl),
      );

      dio.interceptors.add(session);

      ref.onDispose(() {
        dio.interceptors.remove(session);
        unawaited(session.dispose());
      });

      return (api: api, session: session);
    });

final staffApiProvider = Provider<StaffApi>(
  (ref) => ref.watch(_staffTransportProvider).api,
);

final staffAuthProvider = Provider<StaffAuth>(
  (ref) => ref.watch(_staffTransportProvider).session,
);

final authControllerProvider =
    AsyncNotifierProvider<AuthController, StaffIdentity?>(AuthController.new);

class AuthController extends AsyncNotifier<StaffIdentity?> {
  @override
  Future<StaffIdentity?> build() async {
    final auth = ref.watch(staffAuthProvider);

    final subscription = auth.expiration.listen((_) {
      if (ref.mounted && !state.isLoading) {
        state = const AsyncData(null);
      }
    });

    ref.onDispose(subscription.cancel);

    final restored = await auth.restore();

    return restored.when(
      ok: (identity) => identity,
      err: (failure) => throw failure,
    );
  }

  Future<Failure?> login(String name, String password, String? code) async {
    final result = await ref
        .read(staffAuthProvider)
        .login(name, password, code);

    if (result case Ok(:final value) when ref.mounted) {
      state = AsyncData(value);
    }

    return result.failureOrNull;
  }

  Future<Failure?> refreshIdentity() async {
    final previous = state.asData?.value;
    final result = await ref.read(staffAuthProvider).identity();

    if (result case Ok(:final value)
        when ref.mounted &&
            previous != null &&
            identical(state.asData?.value, previous)) {
      state = AsyncData(value);
    }

    return result.failureOrNull;
  }

  Future<Failure?> logout() async {
    final result = await ref.read(staffAuthProvider).logout();

    if (ref.mounted) {
      state = const AsyncData(null);
    }

    return result.failureOrNull;
  }
}

final selectedGrantProvider = NotifierProvider<SelectedGrant, StaffGrant?>(
  SelectedGrant.new,
);

class SelectedGrant extends Notifier<StaffGrant?> {
  @override
  StaffGrant? build() {
    ref.listen(authControllerProvider, (before, after) {
      final identity = after.asData?.value;

      if (identity == null ||
          identity.id != before?.asData?.value?.id ||
          !identity.grants.contains(state)) {
        state = null;
      }
    });

    return null;
  }

  bool select(StaffGrant grant) {
    final identity = ref.read(authControllerProvider).asData?.value;

    if (identity == null || !identity.grants.contains(grant)) {
      return false;
    }

    state = grant;
    return true;
  }

  void clear() => state = null;
}
