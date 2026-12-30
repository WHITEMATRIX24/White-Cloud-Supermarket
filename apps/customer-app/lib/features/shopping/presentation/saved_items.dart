import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';

// Only keep display names and SKU IDs. Prices and stock always come from the catalogue.
typedef SavedItems = Map<String, String>;
typedef Collections = Map<String, SavedItems>;
const favouritesKey = '';

final collectionsProvider =
    AsyncNotifierProvider.family<CollectionsController, Collections, String>(
      CollectionsController.new,
    );

class CollectionsController extends AsyncNotifier<Collections> {
  CollectionsController(this.customer);
  final String customer;
  String get _key => 'shopping_lists_v1_$customer';

  @override
  Future<Collections> build() async {
    if (ref.watch(customerIdProvider) != customer) return {favouritesKey: {}};
    final raw = await ref.watch(keyValueStoreProvider).getString(_key);
    if (raw == null) return {favouritesKey: {}};
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return {
      favouritesKey: {},
      for (final entry in decoded.entries)
        entry.key: Map<String, String>.from(entry.value as Map),
    };
  }

  Future<void> _tail = Future.value();

  Future<bool> _write(Collections Function(Collections) change) {
    final result = _tail.then((_) async {
      try {
        if (!ref.mounted || ref.read(customerIdProvider) != customer) {
          return false;
        }
        final current = await future;
        if (!ref.mounted || ref.read(customerIdProvider) != customer) {
          return false;
        }
        final next = change(current);
        if (identical(current, next)) return true;
        final saved = await ref
            .read(keyValueStoreProvider)
            .setString(_key, jsonEncode(next));
        if (saved && ref.mounted) state = AsyncData(next);
        return saved;
      } on Object {
        return false;
      }
    });
    _tail = result.then((_) {});
    return result;
  }

  Future<bool> create(String name, {Product? product}) => _write(
    (all) => name.trim().isEmpty || all.containsKey(name)
        ? all
        : {
            ...all,
            name: {if (product != null) product.id: product.name},
          },
  );
  Future<bool> delete(String name) =>
      _write((all) => name == favouritesKey ? all : ({...all}..remove(name)));
  Future<bool> setItem(
    String list,
    String id,
    String name, {
    required bool saved,
  }) => _write((all) {
    final items = all[list];
    if (items == null) throw StateError('Missing shopping list');
    if (items.containsKey(id) == saved) return all;
    final next = {...items};
    if (saved) {
      next[id] = name;
    } else {
      next.remove(id);
    }
    return {...all, list: next};
  });
}

SavedItems purchasedItems(Iterable<OrderDetail> orders) {
  final items = <String, String>{};
  for (final order in orders) {
    if (order.summary.order.status != 'DELIVERED' || order.safetyBlocked) {
      continue;
    }
    for (final line in order.lines) {
      final id = line.pack?.id ?? line.skuId;
      if (id != null &&
          (line.fulfilled ?? line.quantity - (line.cancelled ?? 0)) > 0) {
        items.putIfAbsent(id, () => line.pack?.name ?? line.name);
      }
    }
  }
  return items;
}

final purchasesProvider = FutureProvider.autoDispose.family<SavedItems, String>(
  (ref, customer) async {
    if (ref.watch(customerIdProvider) != customer) return {};
    final shop = ref.watch(shopProvider);
    final ids = <String>{};
    String? cursor;
    do {
      final page = requireResult(await shop.orders(after: cursor));
      if (!ref.mounted) return {};
      ids.addAll(
        page.items
            .where((o) => o.order.status == 'DELIVERED')
            .map((o) => o.order.id),
      );
      cursor = page.next;
    } while (cursor != null && ids.length < 5);
    final details = await Future.wait(ids.take(5).map(shop.order));
    return purchasedItems(details.map(requireResult));
  },
  retry: (_, _) => null,
);
