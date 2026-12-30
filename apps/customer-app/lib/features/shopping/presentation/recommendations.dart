part of 'feed_preferences.dart';

enum PickReason {
  favourite,
  shoppingList,
  purchased,
  preferred,
  recent,
  interest,
  category,
}

typedef ShoppingPick = ({Product product, PickReason reason});

Set<String> _listedItems(Collections saved) => {
  for (final entry in saved.entries)
    if (entry.key != favouritesKey) ...entry.value.keys,
};

FeedRanking personalisedRanking(
  FeedInterests profile,
  Collections saved,
  Map<String, int> purchases,
) {
  if (!profile.enabled) return const FeedRanking({}, {});
  final products = {...profile.skus};
  final categories = {...profile.categories};
  void add(String id, int points) =>
      products[id] = (products[id] ?? 0) + points;
  for (final entry in purchases.entries) {
    add(entry.key, 35 * entry.value);
  }
  for (final id in _listedItems(saved)) {
    add(id, 45);
  }
  for (final id in saved[favouritesKey]?.keys ?? const <String>[]) {
    add(id, 65);
  }
  for (final id in profile.preferred) {
    categories[id] = (categories[id] ?? 0) + 55;
  }
  products.removeWhere((id, _) => profile.hidden.contains(id));
  return FeedRanking(
    FeedInterests.bounded(products),
    FeedInterests.bounded(categories),
    purchased: purchases.keys.toSet(),
  );
}

// Rank only the live first page. Keep the server's order for ties and leave
// the main catalogue and its pagination cursor untouched.
List<ShoppingPick> shoppingPicks({
  required List<Product> products,
  required FeedInterests profile,
  required Collections saved,
  required Set<String> purchased,
  required Set<String> inCart,
  required String store,
}) {
  if (!profile.enabled) return [];
  final listed = _listedItems(saved);
  final seen = <String>{};
  final choices = <({ShoppingPick pick, int score, int index})>[];
  for (final (index, p) in products.indexed) {
    final id = p.id;
    if (p.available <= 0 ||
        p.storeId != null && p.storeId != store ||
        inCart.contains(id) ||
        profile.hidden.contains(id) ||
        !seen.add(id)) {
      continue;
    }
    final favourite = saved[favouritesKey]?.containsKey(id) ?? false;
    final preferred = profile.preferred.contains(p.categoryId);
    final interest = profile.skus[id] ?? 0;
    final category = profile.categories[p.categoryId] ?? 0;
    final reason = favourite
        ? PickReason.favourite
        : listed.contains(id)
        ? PickReason.shoppingList
        : purchased.contains(id)
        ? PickReason.purchased
        : preferred
        ? PickReason.preferred
        : profile.recent.containsKey(id)
        ? PickReason.recent
        : interest > 0
        ? PickReason.interest
        : category > 0
        ? PickReason.category
        : null;
    if (reason == null) continue;
    final score =
        (favourite ? 65 : 0) +
        (listed.contains(id) ? 45 : 0) +
        (purchased.contains(id) ? 35 : 0) +
        (preferred ? 55 : 0) +
        interest.clamp(0, 40) +
        category.clamp(0, 20) +
        (p.price < p.mrp ? 10 : 0);
    choices.add((
      pick: (product: p, reason: reason),
      score: score,
      index: index,
    ));
  }
  choices.sort(
    (a, b) => a.score == b.score
        ? a.index.compareTo(b.index)
        : b.score.compareTo(a.score),
  );
  final categories = <String>{};
  final first = <ShoppingPick>[];
  final rest = <ShoppingPick>[];
  for (final choice in choices) {
    (categories.add(choice.pick.product.categoryId) ? first : rest).add(
      choice.pick,
    );
  }
  return [...first, ...rest].take(6).toList();
}

// Selecting a department includes its subcategories. A visited set handles
// malformed parent relationships without repeating the traversal.
Set<String> categoryBranch(List<ProductCategory> categories, String root) {
  final branch = <String>{root};
  final pending = [root];
  while (pending.isNotEmpty) {
    final parent = pending.removeLast();
    for (final item in categories) {
      if (item.parentId == parent && branch.add(item.id)) pending.add(item.id);
    }
  }
  return branch;
}
