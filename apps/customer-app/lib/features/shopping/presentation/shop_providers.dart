import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/network/customer_api.dart';
import 'package:white_cloud_customer/core/utils/read_scope.dart';
import 'package:white_cloud_customer/core/utils/result.dart';
import 'package:white_cloud_customer/features/auth/presentation/auth_controller.dart';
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

final cartProvider = FutureProvider.autoDispose<Cart?>((ref) async {
  if (ref.watch(customerIdProvider) == null) return null;
  return requireResult(await ref.watch(shopProvider).cart());
});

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
});

final deliveryContextProvider =
    NotifierProvider<DeliveryContext, DeliverySelection?>(DeliveryContext.new);

typedef DeliverySelection = ({
  Address? address,
  String postalCode,
  Service service,
});

class DeliveryContext extends Notifier<DeliverySelection?> {
  @override
  DeliverySelection? build() {
    ref.watch(customerIdProvider);
    return null;
  }

  void select(DeliverySelection selection) => state = selection;
  void clear() => state = null;
}

final resolvedDeliveryProvider = FutureProvider.autoDispose<DeliverySelection?>(
  (ref) async {
    final chosen = ref.watch(deliveryContextProvider);
    if (chosen != null) return chosen;
    if (ref.watch(customerIdProvider) == null) return null;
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
    return (
      address: address,
      postalCode: address.fields.postalCode,
      service: estimate,
    );
  },
);

final productProvider = FutureProvider.autoDispose
    .family<Product, (String, String)>((ref, key) async {
      final scope = ReadScope();
      ref.onDispose(scope.cancel);
      return requireResult(
        await ref.watch(shopProvider).product(key.$1, key.$2, scope: scope),
      );
    });

final mediaProvider = FutureProvider.autoDispose
    .family<List<ProductMedia>, (String, String)>((ref, key) async {
      final scope = ReadScope();
      ref.onDispose(scope.cancel);
      return requireResult(
        await ref.watch(shopProvider).media(key.$1, key.$2, scope: scope),
      );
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
