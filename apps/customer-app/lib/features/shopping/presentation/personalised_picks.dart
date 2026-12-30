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
              return MarketHeading(
                l.feedForYou,
                LucideIcons.sparkles,
                action: box.maxWidth < 440
                    ? IconButton(
                        tooltip: l.pickTune,
                        icon: const Icon(
                          LucideIcons.slidersHorizontal,
                          size: 20,
                        ),
                        onPressed: tune,
                      )
                    : TextButton.icon(
                        icon: const Icon(
                          LucideIcons.slidersHorizontal,
                          size: 16,
                        ),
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
                final columns = _columns(
                  context,
                  box.maxWidth,
                ).clamp(1, picks.length);
                return _PickShelf(
                  key: ValueKey((columns, picks.length)),
                  width: box.maxWidth,
                  columns: picks.length == 1 ? 1 : columns,
                  cards: [
                    for (final pick in picks)
                      _PickCard(
                        key: ValueKey(pick.product.id),
                        pick: pick,
                        neighbors: [for (final choice in picks) choice.product],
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
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _PickShelf extends StatefulWidget {
  const _PickShelf({
    super.key,
    required this.width,
    required this.columns,
    required this.cards,
  });
  final double width;
  final int columns;
  final List<Widget> cards;

  @override
  State<_PickShelf> createState() => _PickShelfState();
}

class _PickShelfState extends State<_PickShelf> {
  final _scroll = ScrollController(keepScrollOffset: false);
  int _page = 0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = (widget.cards.length / widget.columns).ceil();
    const gap = 10.0;
    final cardWidth =
        (widget.width - gap * (widget.columns - 1)) / widget.columns;
    return Column(
      children: [
        NotificationListener<ScrollUpdateNotification>(
          onNotification: (event) {
            final page = (event.metrics.pixels / widget.width).round().clamp(
              0,
              count - 1,
            );
            if (page != _page) setState(() => _page = page);
            return false;
          },
          child: SingleChildScrollView(
            controller: _scroll,
            physics: const PageScrollPhysics(),
            scrollDirection: Axis.horizontal,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var page = 0; page < count; page++)
                    SizedBox(
                      width: widget.width,
                      child: Row(
                        spacing: gap,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final card
                              in widget.cards
                                  .skip(page * widget.columns)
                                  .take(widget.columns))
                            SizedBox(width: cardWidth, child: card),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (count > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < count; i++)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _scroll.animateTo(
                    i * widget.width,
                    duration: const Duration(milliseconds: 230),
                    curve: Curves.easeOut,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 10,
                    ),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      height: 6,
                      width: i == _page ? 18 : 6,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: i == _page
                            ? context.wcPrimary
                            : context.wcMuted.withValues(alpha: .35),
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _PickCard extends StatelessWidget {
  const _PickCard({
    super.key,
    required this.pick,
    required this.neighbors,
    required this.store,
    required this.onHide,
  });
  final ShoppingPick pick;
  final List<Product> neighbors;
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
    return _CompactProduct(
      product: product,
      store: store,
      neighbors: neighbors,
      photoHeight: 124,
      reason: label,
      hide: onHide,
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
                          label: Text(
                            context.l10n.categoryLabel(category.name),
                          ),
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
