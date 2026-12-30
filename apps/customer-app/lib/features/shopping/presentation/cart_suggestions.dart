part of 'catalogue_pages.dart';

String cartPackLabel(BuildContext context, Product product) =>
    _comboLabel(context, product) ?? _packSize(context, product);

class CartSuggestions extends ConsumerWidget {
  const CartSuggestions(this.cart, {this.deals = false, super.key});
  final Cart cart;
  final bool deals;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref
        .watch(
          _catalogueFirstProvider((
            store: cart.storeId,
            category: null,
            search: '',
            ranked: true,
          )),
        )
        .value;
    if (snapshot == null || snapshot.stale) return const SizedBox.shrink();
    final hidden =
        ref.watch(feedInterestsProvider).value?.hidden ?? const <String>{};
    final exclude = {...hidden, for (final line in cart.lines) line.sku};
    final candidates = snapshot.page.items
        .where((p) => p.available > 0 && p.price > 0 && !exclude.contains(p.id))
        .toList();
    final gift = candidates
        .where((p) => p.productType == 'PREASSEMBLED_COMBO')
        .firstOrNull;
    if (gift != null) candidates.remove(gift);
    final offers = _homeOffers(candidates).take(4).toList();
    final picks = candidates.where((p) => !offers.contains(p)).take(6).toList();
    final l = context.l10n;
    final heading = Theme.of(
      context,
    ).textTheme.titleLarge?.copyWith(fontSize: 18, fontWeight: FontWeight.w800);
    Widget panel(Widget child) => Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(vertical: 15),
      decoration: BoxDecoration(
        color: context.wcSurface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: child,
    );
    if (deals) {
      if (offers.isEmpty) return const SizedBox.shrink();
      return panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(l.homeDeals, style: heading),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                spacing: 10,
                children: [
                  for (final p in offers)
                    SizedBox(
                      key: ValueKey(p.id),
                      width: (MediaQuery.sizeOf(context).width - 94).clamp(
                        235.0,
                        365.0,
                      ),
                      child: Material(
                        color: context.wcTint,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: () =>
                              _openQuickView(context, cart.storeId, p, offers),
                          borderRadius: BorderRadius.circular(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                margin: const EdgeInsets.all(4),
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: context.wcSurface,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 62,
                                      child: ProductPicture(
                                        store: cart.storeId,
                                        product: p,
                                        height: 72,
                                        resolution: 200,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            l.productLabel(p.name),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Wrap(
                                            spacing: 6,
                                            children: [
                                              Text(
                                                compactMoney(p.price),
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                              Text(
                                                compactMoney(p.mrp),
                                                style: TextStyle(
                                                  color: context.wcMuted,
                                                  decoration: TextDecoration
                                                      .lineThrough,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    _AddProductButton(
                                      product: p,
                                      store: cart.storeId,
                                      quantity: 1,
                                      cartLabel: true,
                                      shortLabel: true,
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  5,
                                  12,
                                  10,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      LucideIcons.badgePercent,
                                      size: 17,
                                      color: context.wcPrimary,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        l.redesignSave(
                                          compactMoney(p.mrp - p.price),
                                        ),
                                        style: TextStyle(
                                          color: context.wcPrimary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (gift != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Material(
              color: context.wcDark
                  ? const Color(0xff423214)
                  : const Color(0xffffedbf),
              borderRadius: BorderRadius.circular(18),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                leading: const Icon(LucideIcons.gift),
                title: Text(l.giftPacks, style: heading),
                subtitle: Text(
                  l.productLabel(gift.name),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    _openQuickView(context, cart.storeId, gift, [gift]),
              ),
            ),
          ),
        if (picks.isNotEmpty)
          panel(
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.feedForYou, style: heading),
                  const SizedBox(height: 14),
                  LayoutBuilder(
                    builder: (context, c) {
                      final count = _columns(
                        context,
                        c.maxWidth + 12,
                      ).clamp(1, 3);
                      final width = (c.maxWidth - 10 * (count - 1)) / count;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 16,
                        children: [
                          for (final p in picks)
                            SizedBox(
                              key: ValueKey(p.id),
                              width: width,
                              child: _CompactProduct(
                                product: p,
                                store: cart.storeId,
                                neighbors: picks,
                                cartLabel: true,
                                photoHeight: (width * 1.13).clamp(110.0, 210.0),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
