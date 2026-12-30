part of 'catalogue_pages.dart';

class PersonalisedPicks extends ConsumerWidget {
  const PersonalisedPicks({
    required this.store,
    required this.products,
    required this.categories,
    super.key,
  });
  final String store;
  final List<Product> products;
  final List<ProductCategory> categories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customer = ref.watch(customerIdProvider);
    final profile = ref.watch(feedInterestsProvider).asData?.value;
    if (customer == null || profile == null || !profile.enabled) {
      return const SizedBox.shrink();
    }
    final saved =
        ref.watch(collectionsProvider(customer)).asData?.value ??
        const <String, SavedItems>{};
    final ranking = ref.watch(feedRankingProvider(store)).asData?.value;
    final cart = ref.watch(cartProvider).value;
    final picks = shoppingPicks(
      products: products,
      profile: profile,
      saved: saved,
      purchased: ranking?.purchased ?? const {},
      inCart: {
        if (cart != null && cart.storeId == store)
          for (final line in cart.lines) line.sku,
      },
      store: store,
    );
    final l = context.l10n;
    if (picks.isEmpty && categories.isEmpty && profile.hidden.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              void tune() => _tunePicks(context, customer, categories, profile);
              return _HomeHeading(
                l.feedForYou,
                action: box.maxWidth < 440
                    ? IconButton(
                        tooltip: l.pickTune,
                        icon: const Icon(LucideIcons.slidersHorizontal, size: 20),
                        onPressed: tune,
                      )
                    : TextButton.icon(
                        icon: const Icon(LucideIcons.slidersHorizontal, size: 16),
                        label: Text(l.pickTune),
                        onPressed: tune,
                      ),
              );
            },
          ),
          const SizedBox(height: 10),
          if (picks.isEmpty)
            Text(l.pickIntro, style: TextStyle(color: context.wcMuted))
          else
            LayoutBuilder(
              builder: (context, box) {
                final large = MediaQuery.textScalerOf(context).scale(16) > 21;
                final width = large || box.maxWidth < 300
                    ? box.maxWidth
                    : picks.length == 1 || box.maxWidth >= 480
                    ? box.maxWidth.clamp(240.0, 380.0).toDouble()
                    : box.maxWidth - 28;
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    spacing: 12,
                    children: [
                      for (final pick in picks)
                        SizedBox(
                          key: ValueKey(pick.product.id),
                          width: width,
                          child: _PickCard(
                            pick: pick,
                            store: store,
                            onHide: () {
                              final current = ref
                                  .read(feedInterestsProvider)
                                  .asData
                                  ?.value;
                              if (current == null ||
                                  !current.enabled ||
                                  customer != ref.read(customerIdProvider)) {
                                return;
                              }
                              unawaited(
                                _save(
                                  context,
                                  ref
                                      .read(feedInterestsProvider.notifier)
                                      .configure(
                                        enabled: true,
                                        hidden: {
                                          pick.product.id,
                                          ...current.hidden,
                                        },
                                      ),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _PickCard extends StatelessWidget {
  const _PickCard({
    required this.pick,
    required this.store,
    required this.onHide,
  });
  final ShoppingPick pick;
  final String store;
  final VoidCallback onHide;
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final product = pick.product;
    final label = switch (pick.reason) {
      PickReason.favourite => l.pickFavourite,
      PickReason.shoppingList => l.pickList,
      PickReason.purchased => l.pickPurchased,
      PickReason.preferred => l.pickPreferred,
      PickReason.recent => l.pickRecent,
      PickReason.interest => l.pickInterest,
      PickReason.category => l.pickCategory,
    };
    return Card(
      elevation: 0,
      color: context.wcSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: context.wcBorder),
      ),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/products/$store/${product.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(color: context.wcMuted, fontSize: 12),
                    ),
                  ),
                  IconButton(
                    tooltip: l.pickHide,
                    onPressed: onHide,
                    icon: Icon(LucideIcons.x, size: 16, color: context.wcMuted),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Row(
                    spacing: 12,
                    children: [
                      SizedBox(
                        width: 72,
                        child: ProductPicture(
                          store: store,
                          product: product,
                          height: 80,
                          resolution: 400,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 3,
                          children: [
                            Text(
                              context.l10n.productLabel(product.name),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              _comboLabel(context, product) ??
                                  _packSize(context, product),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: context.wcMuted,
                                fontSize: 12,
                              ),
                            ),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  compactMoney(product.price),
                                  style: CustomerType.price.copyWith(
                                    color: context.wcPrimary,
                                    fontSize: 17,
                                  ),
                                ),
                                if (product.mrp > product.price)
                                  _SavingsPill(product.mrp - product.price),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  _AddProductButton(
                    product: product,
                    store: store,
                    quantity: 1,
                    shortLabel: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _tunePicks(
  BuildContext context,
  String customer,
  List<ProductCategory> categories,
  FeedInterests profile,
) {
  final selected = {...profile.preferred};
  var restore = false;
  final l = context.l10n;

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => Consumer(
      builder: (context, ref, _) {
        if (ref.watch(customerIdProvider) != customer ||
            ref.watch(feedInterestsProvider).asData?.value.enabled != true) {
          return const SizedBox.shrink();
        }
        return StatefulBuilder(
          builder: (context, update) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  MarketHeading(l.pickChoose, LucideIcons.slidersHorizontal),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final category in categories)
                        FilterChip(
                          label: Text(context.l10n.categoryLabel(category.name)),
                          selected: selected.contains(category.id),
                          onSelected:
                              selected.length >= 64 &&
                                  !selected.contains(category.id)
                              ? null
                              : (value) => update(() {
                                  final branch = categoryBranch(
                                    categories,
                                    category.id,
                                  );
                                  if (value) {
                                    selected.addAll(
                                      branch
                                          .where((id) => !selected.contains(id))
                                          .take(64 - selected.length),
                                    );
                                  } else {
                                    selected.removeAll(branch);
                                  }
                                }),
                        ),
                    ],
                  ),
                  if (profile.hidden.isNotEmpty)
                    CheckboxListTile(
                      title: Text(l.pickRestore),
                      value: restore,
                      onChanged: (v) => update(() => restore = v == true),
                    ),
                  FilledButton(
                    onPressed: () async {
                      final ok = await _save(
                        context,
                        ref
                            .read(feedInterestsProvider.notifier)
                            .configure(
                              enabled: true,
                              preferred: selected,
                              hidden: restore ? <String>{} : profile.hidden,
                            ),
                      );
                      if (context.mounted && ok) Navigator.pop(context);
                    },
                    child: Text(l.shopSave),
                  ),
                  TextButton(
                    onPressed: () {
                      final router = GoRouter.of(context);
                      Navigator.pop(context);
                      unawaited(router.push('/account/preferences'));
                    },
                    child: Text(l.pickPreferences),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
