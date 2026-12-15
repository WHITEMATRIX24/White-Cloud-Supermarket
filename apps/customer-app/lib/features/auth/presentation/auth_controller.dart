import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_customer/core/config/app_config.dart';
import 'package:white_cloud_customer/core/network/customer_api.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/core/utils/result.dart';
import 'package:white_cloud_customer/features/auth/data/customer_session.dart';
import 'package:white_cloud_customer/features/auth/domain/customer_auth.dart';
import 'package:white_cloud_customer/features/shopping/data/catalogue_cache.dart';

final customerApiProvider = Provider<CustomerApi>((ref) {
  final api = CustomerApi(ref.watch(dioProvider));
  final session = ref.watch(customerSessionProvider);
  api.dio.interceptors.add(session);
  ref.onDispose(() => api.dio.interceptors.remove(session));
  return api;
});

final customerSessionProvider = Provider<CustomerSession>((ref) {
  Uri? origin;
  try {
    // Read the validated origin once. Transport tests override the session.
    origin = AppConfig.apiOrigin;
  } on FormatException {
    origin = null;
  }
  final session = CustomerSession(
    CustomerApi(ref.watch(dioProvider)),
    ref.watch(secureStoreProvider),
    origin,
  );
  ref.onDispose(() => unawaited(session.dispose()));
  return session;
});

final customerAuthProvider = Provider<CustomerAuth>((ref) {
  ref.watch(customerApiProvider);
  return ref.watch(customerSessionProvider);
});

final authControllerProvider = AsyncNotifierProvider<AuthController, String?>(
  AuthController.new,
  retry: (_, _) => null,
);

class AuthController extends AsyncNotifier<String?> {
  @override
  Future<String?> build() async {
    final auth = ref.watch(customerAuthProvider);
    final subscription = auth.expiration.listen((_) {
      if (!state.isLoading) state = const AsyncData(null);
    });
    ref.onDispose(() => unawaited(subscription.cancel()));
    return (await auth.restore()).when(
      ok: (id) => id,
      err: (error) => throw error,
    );
  }

  Future<Result<String>> confirm(String challenge, String code) async {
    final result = await ref
        .read(customerAuthProvider)
        .confirmOtp(challenge, code);
    if (result case Ok(:final value) when ref.mounted) state = AsyncData(value);
    return result;
  }

  Future<void> logout() async {
    final customer = state.asData?.value;
    final baseUrl = ref.read(dioProvider).options.baseUrl;
    final store = ref.read(keyValueStoreProvider);
    try {
      await ref.read(customerAuthProvider).logout();
    } finally {
      if (customer != null) {
        await CatalogueCache(store).clearScope('$baseUrl/$customer');
      }
      if (ref.mounted) state = const AsyncData(null);
    }
  }
}
