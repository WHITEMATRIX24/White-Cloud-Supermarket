import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/core/utils/read_scope.dart';
import 'package:white_cloud_customer/core/utils/result.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_repository.dart';
import 'package:white_cloud_customer/features/shopping/presentation/saved_items.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';

part 'recommendations.dart';

class FeedInterests {
  const FeedInterests({
    this.enabled = true,
    this.skus = const {},
    this.categories = const {},
    this.updated,
    this.recent = const {},
    this.preferred = const {},
    this.hidden = const {},
  });
  final bool enabled;
  final Set<String> preferred;
  final Set<String> hidden;
  final Map<String, String> recent;
  final Map<String, int> skus;
  final Map<String, int> categories;
  final DateTime? updated;

  static Map<String, int> bounded(Map<String, int> scores) {
    final entries = scores.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Map.unmodifiable({
      for (final e in entries.take(64)) e.key: e.value.clamp(0, 2000),
    });
  }

  factory FeedInterests.decode(String? raw) {
    if (raw == null) return const FeedInterests();
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final enabled = data['enabled'] != false;
      final updated = DateTime.tryParse(data['updated'] as String? ?? '');
      if (!enabled) return const FeedInterests(enabled: false);
      Set<String> ids(String key) =>
          (data[key] as List? ?? const []).whereType<String>().take(64).toSet();
      final preferred = ids('preferred');
      final hidden = ids('hidden');
      if (updated == null ||
          DateTime.now().difference(updated) > const Duration(days: 30)) {
        return FeedInterests(preferred: preferred, hidden: hidden);
      }
      Map<String, int> scores(String key) =>
          bounded(Map<String, int>.from(data[key] as Map));
      return FeedInterests(
        enabled: enabled,
        preferred: preferred,
        hidden: hidden,
        skus: scores('skus'),
        recent: Map<String, String>.from(data['recent'] as Map? ?? const {}),
        categories: scores('categories'),
        updated: updated,
      );
    } on Exception {
      return const FeedInterests();
    } on TypeError {
      return const FeedInterests();
    }
  }

  String encode() => jsonEncode({
    'enabled': enabled,
    'preferred': preferred.toList(),
    'hidden': hidden.toList(),
    'skus': skus,
    'recent': recent,
    'categories': categories,
    'updated': updated?.toIso8601String(),
  });
  FeedInterests add({
    String? sku,
    String? category,
    String? viewedName,
    required int weight,
  }) {
    if (!enabled) return this;
    final expired =
        updated != null &&
        DateTime.now().difference(updated!) > const Duration(days: 30);
    final products = <String, int>{if (!expired) ...skus};
    final groups = <String, int>{if (!expired) ...categories};
    if (sku != null) products[sku] = (products[sku] ?? 0) + weight;
    if (category != null) {
      groups[category] =
          (groups[category] ?? 0) +
          (sku == null ? weight : (weight / 3).ceil());
    }
    final history = <String, String>{
      if (sku != null && viewedName != null) sku: viewedName,
      if (!expired)
        for (final entry in recent.entries)
          if (viewedName == null || entry.key != sku) entry.key: entry.value,
    };
    return FeedInterests(
      preferred: preferred,
      hidden: hidden,
      recent: Map.fromEntries(history.entries.take(20)),
      skus: bounded(products),
      categories: bounded(groups),
      updated: DateTime.now(),
    );
  }
}

final feedInterestsProvider =
    AsyncNotifierProvider<FeedInterestsController, FeedInterests>(
      FeedInterestsController.new,
    );
final feedSettingsEpochProvider = NotifierProvider<FeedSettingsEpoch, int>(
  FeedSettingsEpoch.new,
);

class FeedSettingsEpoch extends Notifier<int> {
  @override
  int build() => 0;
  void changed() => state++;
}

class FeedInterestsController extends AsyncNotifier<FeedInterests> {
  static String storageKey(String customer) =>
      'customer_feed_interests_v1_$customer';
  @override
  Future<FeedInterests> build() async {
    final customer = ref.watch(customerIdProvider);
    if (customer == null) return const FeedInterests();
    try {
      return FeedInterests.decode(
        await ref.watch(keyValueStoreProvider).getString(storageKey(customer)),
      );
    } on Exception {
      return const FeedInterests();
    }
  }

  Future<bool> _persist(FeedInterests value, String? customer) async {
    if (customer == null) return true;
    try {
      return await ref
          .read(keyValueStoreProvider)
          .setString(storageKey(customer), value.encode());
    } on Exception {
      return false;
    }
  }

  void record({
    String? sku,
    String? category,
    String? viewedName,
    required int weight,
  }) {
    final current = state.asData?.value;
    if (current == null || !current.enabled) return;
    final customer = ref.read(customerIdProvider);
    final next = current.add(
      sku: sku,
      category: category,
      viewedName: viewedName,
      weight: weight,
    );
    state = AsyncData(next);
    unawaited(_persist(next, customer));
  }

  Future<bool> configure({
    required bool enabled,
    bool clear = false,
    Set<String>? preferred,
    Set<String>? hidden,
  }) async {
    final current = state.asData?.value;
    if (current == null) return false;
    final customer = ref.read(customerIdProvider);
    final next = !enabled
        ? const FeedInterests(enabled: false)
        : FeedInterests(
            skus: clear ? const {} : current.skus,
            recent: clear ? const {} : current.recent,
            categories: clear ? const {} : current.categories,
            updated: clear ? null : current.updated,
            preferred: Set.unmodifiable(preferred ?? current.preferred),
            hidden: Set.unmodifiable((hidden ?? current.hidden).take(64)),
          );
    state = AsyncData(next);
    final saved = await _persist(next, customer);
    // Hiding a pick updates the shelf immediately without resetting pagination.
    final updateFeed =
        !enabled || clear || preferred != null || current.enabled != enabled;
    if (updateFeed && ref.mounted && ref.read(customerIdProvider) == customer) {
      ref.read(feedSettingsEpochProvider.notifier).changed();
    }
    return saved;
  }
}

class FeedRanking {
  const FeedRanking(this.skus, this.categories, {this.purchased = const {}});
  final Set<String> purchased;
  final Map<String, int> skus;
  final Map<String, int> categories;

  Future<Result<ShopPageData<Product>>> fetch(
    ShopRepository shop,
    String? store, {
    String? after,
    ReadScope? scope,
  }) {
    if (shop is RankedCatalogueRepository) {
      return (shop as RankedCatalogueRepository).rankedCatalogue(
        store,
        skuScores: skus,
        categoryScores: categories,
        after: after,
        scope: scope,
      );
    }
    return shop.catalogue(store, after: after, scope: scope);
  }
}

// One frozen score snapshot per feed session; preferences are not watched here,
// so viewing another item does not reorder an already visible list.
final feedRankingProvider = FutureProvider.autoDispose
    .family<FeedRanking, String?>((ref, store) async {
      final customer = ref.watch(customerIdProvider);
      ref.watch(feedSettingsEpochProvider);
      final shop = ref.watch(shopProvider);
      final profile = await ref.read(feedInterestsProvider.future);
      if (!profile.enabled) return const FeedRanking({}, {});
      final purchased = <String, int>{};
      Collections saved = const {};

      if (customer != null) {
        if (!ref.mounted) return const FeedRanking({}, {});
        try {
          saved = await ref.read(collectionsProvider(customer).future);
        } on Object {
          // A damaged local list must not block shopping.
        }
        if (!ref.mounted) return const FeedRanking({}, {});
        try {
          final history = await shop.orders().timeout(
            const Duration(seconds: 3),
          );
          if (!ref.mounted) return const FeedRanking({}, {});
          final delivered =
              (history.valueOrNull?.items ?? const <OrderSummary>[])
                  .where(
                    (o) =>
                        o.order.status == 'DELIVERED' &&
                        DateTime.now().difference(o.createdAt) <=
                            const Duration(days: 90),
                  )
                  .take(5);
          final details = await Future.wait(
            delivered.map((o) => shop.order(o.order.id)),
          ).timeout(const Duration(seconds: 4));
          for (final result in details) {
            final detail = result.valueOrNull;
            if (detail == null) continue;
            for (final id in purchasedItems([detail]).keys) {
              purchased[id] = (purchased[id] ?? 0) + 1;
            }
          }
        } on Exception {
          // A slow history request must not prevent browsing.
        }
      }
      return personalisedRanking(profile, saved, purchased);
    }, retry: (_, _) => null);

// Contextual similarity outranks personal interests: any item from the current
// category scores above every item outside it, even with maximum history scores.
FeedRanking similarRanking(FeedRanking personal, String category) {
  final categories = <String, int>{category: 1000};
  for (final entry in personal.categories.entries) {
    if (entry.key != category && categories.length < 64) {
      categories[entry.key] = entry.value.clamp(0, 100);
    }
  }
  return FeedRanking(
    Map.unmodifiable({
      for (final entry in personal.skus.entries)
        entry.key: entry.value.clamp(0, 200),
    }),
    Map.unmodifiable(categories),
  );
}

class SimilarFeedSession {
  SimilarFeedSession(this.key, this.ranking);
  final SimilarProductsKey key;
  final FeedRanking ranking;
  final products = <Product>[];
  final _seen = <String>{};
  final _cursors = <String>{};
  String? cursor;
  bool started = false;
  bool get hasMore => !started || cursor != null;

  Future<Result<ShopPageData<Product>>> load(
    ShopRepository shop,
    ReadScope scope,
  ) async {
    final result = await ranking.fetch(
      shop,
      key.store,
      after: cursor,
      scope: scope,
    );
    if (scope.isCancelled) return result;
    if (result.valueOrNull case final page?) {
      for (final item in page.items) {
        if (item.id != key.sku &&
            item.available > 0 &&
            (item.storeId == null || item.storeId == key.store) &&
            _seen.add(item.id)) {
          products.add(item);
        }
      }
      started = true;
      final next = page.next;
      cursor = next != null && _cursors.add(next) ? next : null;
    }
    return result;
  }
}
