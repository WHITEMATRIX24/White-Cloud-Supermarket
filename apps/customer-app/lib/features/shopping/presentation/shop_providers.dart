import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/network/customer_api.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/core/utils/read_scope.dart';
import 'package:white_cloud_customer/core/utils/result.dart';
import 'package:white_cloud_customer/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_customer/features/shopping/data/catalogue_cache.dart';
import 'package:white_cloud_customer/features/shopping/data/http_shop_repository.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_repository.dart';

final shopProvider = Provider<ShopRepository>(
  (ref) => HttpShopRepository(ref.watch(customerApiProvider)),
);

T requireResult<T>(Result<T> result) =>
    result.when(ok: (value) => value, err: (failure) => throw failure);

final customerIdProvider = Provider<String?>(
  (ref) => ref.watch(authControllerProvider).asData?.value,
);

final cartThumbnailProvider = FutureProvider.autoDispose
    .family<String?, (String, String)>((ref, key) async {
      final shop = ref.watch(shopProvider);
      if (ref.watch(customerIdProvider) == null ||
          shop is! HttpShopRepository) {
        return null;
      }
      return (await shop.cartThumbnail(key.$1, key.$2)).valueOrNull;
    });

final cartProvider = FutureProvider.autoDispose<Cart?>((ref) async {
  if (ref.watch(customerIdProvider) == null) return null;
  final cart = requireResult(await ref.watch(shopProvider).cart());
  if (ref.mounted && cart?.pendingOrderId != null) {
    final timer = Timer(const Duration(seconds: 15), ref.invalidateSelf);
    ref.onDispose(timer.cancel);
  }
  return cart;
}, retry: (_, _) => null);

final addressesProvider = FutureProvider.autoDispose<List<Address>>((
  ref,
) async {
  if (ref.watch(customerIdProvider) == null) return [];
  final shop = ref.watch(shopProvider);
  final addresses = <Address>[];
  String? after;
  do {
    final page = requireResult(await shop.addresses(after: after));
    addresses.addAll(page.items);
    after = page.next;
  } while (after != null && ref.mounted);
  return addresses;
}, retry: (_, _) => null);

final deliveryContextProvider =
    NotifierProvider<DeliveryContext, DeliverySelection?>(DeliveryContext.new);

typedef DeliverySelection = ({
  Address? address,
  String postalCode,
  Service service,
});

final browseAllStoresProvider = NotifierProvider<BrowseAllStores, bool>(
  BrowseAllStores.new,
);

class BrowseAllStores extends Notifier<bool> {
  @override
  bool build() {
    ref.listen<String?>(customerIdProvider, (previous, next) {
      if (previous != null && previous != next) state = false;
    });
    return false;
  }

  void setEnabled({required bool value}) => state = value;
}

class DeliveryContext extends Notifier<DeliverySelection?> {
  @override
  DeliverySelection? build() {
    ref.listen<String?>(customerIdProvider, (previous, next) {
      if (previous != null && previous != next) state = null;
    });
    return null;
  }

  void select(DeliverySelection selection) {
    ref.read(browseAllStoresProvider.notifier).setEnabled(value: false);
    state = selection;
  }

  void clear() => state = null;
}

final resolvedDeliveryProvider = FutureProvider.autoDispose<DeliverySelection?>(
  (ref) async {
    final chosen = ref.watch(deliveryContextProvider);
    final browseAll = ref.watch(browseAllStoresProvider);
    final customer = ref.watch(customerIdProvider);
    if (browseAll) return null;
    if (customer == null) return chosen;
    final apiBaseUrl = ref.watch(dioProvider).options.baseUrl;
    final storeScope = '$apiBaseUrl/$customer';
    final cache = CatalogueCache(ref.watch(keyValueStoreProvider));
    Future<void> rememberStore(String? storeId, String postalCode) async {
      if (storeId == null || storeId.isEmpty) return;
      try {
        await cache.saveStore(
          storeScope,
          storeId: storeId,
          postalCode: postalCode,
          checked: DateTime.now(),
        );
      } on Exception {
        // Offline store cache writes never block live delivery resolution.
      }
    }

    Future<DeliverySelection?> offlineFallback() async {
      final saved = await cache.readStore(storeScope, DateTime.now());
      if (saved == null) return null;
      return (
        address: null,
        postalCode: saved.postalCode,
        service: (
          storeId: saved.storeId,
          serviceable: true,
          isOpen: true,
          hasCapacity: true,
          status: 'SERVICEABLE',
          reason: null,
          feePaise: null,
          window: null,
        ),
      );
    }

    if (chosen != null) {
      await rememberStore(chosen.service.storeId, chosen.postalCode);
      return chosen;
    }
    try {
      final shop = ref.watch(shopProvider);
      final cartFuture = ref.watch(cartProvider.future);
      final addressesFuture = ref.watch(addressesProvider.future);
      final cart = await cartFuture;
      final addresses = await addressesFuture;
      if (addresses.isEmpty) return null;
      final address = addresses.firstWhere(
        (entry) => cart?.addressId == entry.id,
        orElse: () => addresses.firstWhere(
          (entry) => entry.isDefault,
          orElse: () => addresses.first,
        ),
      );
      final estimate = requireResult(await shop.estimate(address.id));
      await rememberStore(estimate.storeId, address.fields.postalCode);
      return (
        address: address,
        postalCode: address.fields.postalCode,
        service: estimate,
      );
    } on Object catch (error) {
      if (!_isNetworkError(error)) rethrow;
      final fallback = await offlineFallback();
      if (fallback != null) return fallback;
      rethrow;
    }
  },
  retry: (_, _) => null,
);

bool _isNetworkError(Object error) => switch (error) {
  NetworkFailure() => true,
  ProviderException(:final exception) => _isNetworkError(exception),
  _ => false,
};

final productProvider = FutureProvider.autoDispose
    .family<Product, (String?, String)>((ref, key) async {
      final scope = ReadScope();
      ref.onDispose(scope.cancel);
      return requireResult(
        await ref.watch(shopProvider).product(key.$1, key.$2, scope: scope),
      );
    });

typedef SimilarProductsKey = ({String store, String category, String sku});

final mediaProvider = FutureProvider.autoDispose
    .family<List<ProductMedia>, (String, String)>((ref, key) async {
      final scope = ReadScope();
      ref.onDispose(scope.cancel);
      return requireResult(
        await ref.watch(shopProvider).media(key.$1, key.$2, scope: scope),
      );
    });

final orderHistoryProvider = FutureProvider.autoDispose<List<OrderSummary>>((
  ref,
) async {
  ref.watch(customerIdProvider);
  final shop = ref.watch(shopProvider);
  final orders = <OrderSummary>[];
  String? cursor;
  do {
    final page = requireResult(await shop.orders(after: cursor));
    orders.addAll(page.items);
    cursor = page.next;
  } while (cursor != null && ref.mounted);
  return orders..sort((a, b) => b.createdAt.compareTo(a.createdAt));
});

final orderProvider = FutureProvider.autoDispose.family<OrderDetail, String>((
  ref,
  id,
) async {
  ref.watch(customerIdProvider);
  return requireResult(await ref.watch(shopProvider).order(id));
});

final paymentProvider = FutureProvider.autoDispose.family<Payment, String>((
  ref,
  id,
) async {
  ref.watch(customerIdProvider);
  return requireResult(await ref.watch(shopProvider).payment(id));
});

/// Keep command identity until an authoritative response resolves the attempt.
class CommandKeys {
  final _keys = <Object, String>{};

  Future<Result<T>> run<T>(
    Object intent,
    Future<Result<T>> Function(String idempotencyKey) call,
  ) async {
    final key = _keys.putIfAbsent(intent, commandKey);
    final result = await call(key);
    final failure = result.failureOrNull;
    if (result.isOk ||
        failure is ServerFailure && (failure.statusCode ?? 500) < 500) {
      _keys.remove(intent);
    }
    return result;
  }
}

final commandKeysProvider = Provider<CommandKeys>((ref) {
  ref.watch(customerIdProvider);
  return CommandKeys();
});

final cartCommandsProvider = Provider<CartCommands>((ref) => CartCommands(ref));

class CartCommands {
  CartCommands(this.ref);
  final Ref ref;
  bool _working = false;

  Future<Result<void>> quantity(Address address, String sku, int count) async {
    if (_working) {
      return const Result.err(ServerFailure(code: 'COMMAND_IN_PROGRESS'));
    }
    _working = true;
    final shop = ref.read(shopProvider);
    final keys = ref.read(commandKeysProvider);
    try {
      final current = await shop.cart();
      if (current case Err(:final failure)) return Result.err(failure);
      var cart = current.valueOrNull;
      if (cart == null) {
        final created = await keys.run((
          'cart',
          address.id,
        ), (key) => shop.createCart(address.id, key));
        if (created.isErr) return created;
        final fresh = await shop.cart();
        if (fresh case Err(:final failure)) return Result.err(failure);
        cart = fresh.valueOrNull;
      }
      if (cart == null || cart.addressId != address.id) {
        return const Result.err(ServerFailure(code: 'CART_ADDRESS_CHANGED'));
      }
      final saved = cart;
      final existing = saved.lines.where((line) => line.sku == sku).firstOrNull;
      if (existing?.quantity == count) return const Result.ok(null);
      return await keys.run((
        'quantity',
        saved.id,
        saved.revision,
        sku,
        count,
      ), (key) => shop.updateQuantity(saved, sku, count, key));
    } finally {
      _working = false;
      if (ref.mounted) ref.invalidate(cartProvider);
    }
  }
}

final homeBannersProvider = FutureProvider.autoDispose
    .family<List<HomeBanner>, String>((ref, store) async {
      final shop = ref.watch(shopProvider);
      if (shop is! HttpShopRepository) return [];
      final scope = ReadScope();
      ref.onDispose(scope.cancel);
      final rows =
          (await shop.homeBanners(store, scope)).valueOrNull ??
          const <HomeBanner>[];
      if (!ref.mounted) return [];
      final now = DateTime.now();
      final live = rows.where((r) => r.ends.isAfter(now)).toList();
      var delay = const Duration(minutes: 1);
      for (final row in live) {
        final left = row.ends.difference(now);
        if (left < delay) delay = left;
      }
      final timer = Timer(delay, ref.invalidateSelf);
      ref.onDispose(timer.cancel);
      return live;
    }, retry: (_, _) => null);
