part of 'catalogue_pages.dart';

enum _Section {
  again(LucideIcons.rotateCcw),
  favourites(LucideIcons.heart),
  lists(LucideIcons.listChecks),
  recent(LucideIcons.history);

  const _Section(this.icon);
  final IconData icon;
  String label(BuildContext context) => switch (this) {
    again => context.l10n.buyAgain,
    favourites => context.l10n.myFavourites,
    lists => context.l10n.shoppingLists,
    recent => context.l10n.recentViews,
  };
}

class _ShoppingLinks extends StatelessWidget {
  const _ShoppingLinks();
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      spacing: 8,
      children: [
        for (final section in _Section.values)
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              backgroundColor: context.wcTint,
              foregroundColor: context.wcPrimary,
            ),
            onPressed: () => context.push('/saved?section=${section.name}'),
            icon: Icon(section.icon, size: 17),
            label: Text(section.label(context)),
          ),
      ],
    ),
  );
}

Future<bool> _save(BuildContext context, Future<bool> operation) async {
  final ok = await operation;
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showTransientMessage(Text(context.l10n.saveItemsFailed));
  }
  return ok;
}

class _Heart extends ConsumerWidget {
  const _Heart(this.product, this.customer, {this.photo = false});
  final Product product;
  final String customer;
  final bool photo;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = collectionsProvider(customer);
    final saved = ref.watch(
      provider.select(
        (data) => data.asData?.value[favouritesKey]?.containsKey(product.id),
      ),
    );
    return IconButton(
      tooltip: saved == true
          ? context.l10n.removeFavourite
          : context.l10n.addFavourite,
      isSelected: saved == true,
      selectedIcon: const Icon(
        Icons.favorite_rounded,
        color: Color(0xffc32863),
      ),
      icon: Icon(
        LucideIcons.heart,
        color: photo ? CustomerColors.indigo : context.wcPrimary,
      ),
      iconSize: 20,
      onPressed: saved == null
          ? null
          : () => _save(
              context,
              ref
                  .read(provider.notifier)
                  .setItem(
                    favouritesKey,
                    product.id,
                    product.name,
                    saved: !saved,
                  ),
            ),
    );
  }
}

Future<String?> _newList(BuildContext context, Collections all) async {
  var name = '';
  final l = context.l10n;
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        final exists = all.keys.any(
          (key) => key.toLowerCase() == name.toLowerCase(),
        );
        final valid = name.isNotEmpty && !exists;
        return AlertDialog(
          title: Text(l.newShoppingList),
          scrollable: true,
          content: TextField(
            autofocus: true,
            maxLength: 40,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: l.listName,
              errorText: exists && name.isNotEmpty ? l.listExists : null,
            ),
            onChanged: (value) => update(() => name = value.trim()),
            onSubmitted: (_) {
              if (valid) Navigator.pop(context, name);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: valid ? () => Navigator.pop(context, name) : null,
              child: Text(l.shopSave),
            ),
          ],
        );
      },
    ),
  );
}

Future<void> _pickList(
  BuildContext context,
  String customer,
  Product product,
) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  useSafeArea: true,
  builder: (context) => Consumer(
    builder: (context, ref, _) {
      if (ref.watch(customerIdProvider) != customer) {
        return const SizedBox.shrink();
      }
      final provider = collectionsProvider(customer);
      final l = context.l10n;
      return ShopAsync(
        ref.watch(provider),
        retry: () => ref.invalidate(provider),
        builder: (all) {
          final actions = ref.read(provider.notifier);
          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              children: [
                MarketHeading(l.saveToList, LucideIcons.listPlus),
                Text(
                  context.l10n.productLabel(product.name),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                ListTile(
                  leading: const Icon(LucideIcons.plus),
                  title: Text(l.newShoppingList),
                  onTap: () async {
                    final name = await _newList(context, all);
                    if (name == null || !context.mounted) return;
                    await _save(
                      context,
                      actions.create(name, product: product),
                    );
                  },
                ),
                for (final entry in all.entries)
                  if (entry.key != favouritesKey)
                    CheckboxListTile(
                      title: Text(entry.key),
                      value: entry.value.containsKey(product.id),
                      onChanged: (checked) => _save(
                        context,
                        actions.setItem(
                          entry.key,
                          product.id,
                          product.name,
                          saved: checked == true,
                        ),
                      ),
                    ),
              ],
            ),
          );
        },
      );
    },
  ),
);

class SavedShoppingPage extends ConsumerStatefulWidget {
  const SavedShoppingPage({this.section, super.key});
  final String? section;
  @override
  ConsumerState<SavedShoppingPage> createState() => _SavedShoppingPageState();
}

class _SavedShoppingPageState extends ConsumerState<SavedShoppingPage> {
  late _Section section =
      _Section.values.where((s) => s.name == widget.section).firstOrNull ??
      _Section.favourites;
  String? selected;

  @override
  Widget build(BuildContext context) {
    final customer = ref.watch(customerIdProvider);
    if (customer == null) return const SizedBox.shrink();
    final l = context.l10n;
    final provider = collectionsProvider(customer);
    final purchases = purchasesProvider(customer);
    Widget items(SavedItems entries, String empty, {String? list}) =>
        entries.isEmpty
        ? ListView(
            padding: const EdgeInsets.all(20),
            children: [
              CloudEmpty(
                CloudArt.peek,
                empty,
                action: FilledButton(
                  onPressed: () => context.go('/'),
                  child: Text(l.shopBrowse),
                ),
              ),
            ],
          )
        : ShopAsync(
            ref.watch(resolvedDeliveryProvider),
            retry: () => ref.invalidate(resolvedDeliveryProvider),
            builder: (selection) {
              final store = selection?.service.storeId;
              final rows = entries.entries.toList();
              return ListView.separated(
                key: ValueKey((customer, section, list, store)),
                padding: const EdgeInsets.all(16),
                itemCount: rows.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, index) {
                  final item = rows[index];
                  return _SavedRow(
                    key: ValueKey(item.key),
                    entry: item,
                    store: store,
                    customer: customer,
                    remove: list == null
                        ? null
                        : () => _save(
                            context,
                            ref
                                .read(provider.notifier)
                                .setItem(
                                  list,
                                  item.key,
                                  item.value,
                                  saved: false,
                                ),
                          ),
                  );
                },
              );
            },
          );
    return ShopPage(
      title: l.myShopping,
      actions: [
        IconButton(
          tooltip: l.tabCart,
          onPressed: () => context.go('/cart'),
          icon: const Icon(LucideIcons.shoppingCart),
        ),
      ],
      child: Column(
        children: [
          DefaultTabController(
            length: _Section.values.length,
            initialIndex: section.index,
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              onTap: (i) => setState(() => section = _Section.values[i]),
              tabs: [
                for (final s in _Section.values)
                  Tab(text: s.label(context), icon: Icon(s.icon, size: 19)),
              ],
            ),
          ),
          Expanded(
            child: switch (section) {
              _Section.again => ShopAsync(
                ref.watch(purchases),
                retry: () => ref.invalidate(purchases),
                builder: (entries) => items(entries, l.emptyPurchases),
              ),
              _Section.recent => ShopAsync(
                ref.watch(feedInterestsProvider),
                retry: () => ref.invalidate(feedInterestsProvider),
                builder: (profile) => items(
                  profile.recent,
                  profile.enabled ? l.emptyRecent : l.disabledRecent,
                ),
              ),
              _ => ShopAsync(
                ref.watch(provider),
                retry: () => ref.invalidate(provider),
                builder: (all) {
                  if (section == _Section.favourites) {
                    return items(
                      all[favouritesKey]!,
                      l.emptyFavourites,
                      list: favouritesKey,
                    );
                  }
                  final names = all.keys.where((name) => name != favouritesKey);
                  final list = names.contains(selected)
                      ? selected
                      : names.firstOrNull;
                  final actions = ref.read(provider.notifier);
                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                l.savedLocal,
                                style: TextStyle(color: context.wcMuted),
                              ),
                            ),
                            TextButton.icon(
                              icon: const Icon(LucideIcons.plus, size: 18),
                              label: Text(l.newShoppingList),
                              onPressed: () async {
                                final name = await _newList(context, all);
                                if (name == null || !context.mounted) return;
                                final ok = await _save(
                                  context,
                                  actions.create(name),
                                );
                                if (mounted && ok) {
                                  setState(() => selected = name);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                      if (list != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            children: [
                              Expanded(
                                child: DropdownButton<String>(
                                  isExpanded: true,
                                  value: list,
                                  items: [
                                    for (final name in names)
                                      DropdownMenuItem(
                                        value: name,
                                        child: Text(
                                          '$name (${all[name]!.length})',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                  onChanged: (name) =>
                                      setState(() => selected = name),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(LucideIcons.trash2),
                                tooltip: l.shopRemove,
                                onPressed: () async {
                                  final yes = await showDialog<bool>(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                      title: Text(list),
                                      content: Text(l.deleteListPrompt),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(context),
                                          child: Text(l.cancel),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(context, true),
                                          child: Text(l.shopRemove),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (yes == true && context.mounted) {
                                    await _save(context, actions.delete(list));
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      Expanded(
                        child: items(all[list] ?? {}, l.emptyList, list: list),
                      ),
                    ],
                  );
                },
              ),
            },
          ),
          if (ref.watch(reminderCartProvider) != null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: FloatingCart(),
            ),
        ],
      ),
    );
  }
}

class _SavedRow extends ConsumerWidget {
  const _SavedRow({
    required this.entry,
    required this.store,
    required this.customer,
    required this.remove,
    super.key,
  });
  final MapEntry<String, String> entry;
  final String? store;
  final String customer;
  final VoidCallback? remove;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final provider = productProvider((store, entry.key));
    final read = ref.watch(provider);
    final product = read.asData?.value;
    final location = store ?? product?.storeId;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: product == null
            ? null
            : () => context.push(
                location == null
                    ? '/delivery'
                    : '/products/$location/${product.id}',
              ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (product != null) ...[
                    SizedBox(
                      width: 64,
                      child: ProductPicture(
                        product: product,
                        store: location,
                        height: 64,
                        resolution: 400,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.l10n.productLabel(
                            product?.name ?? entry.value,
                          ),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (product != null)
                          Wrap(
                            spacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                compactMoney(product.price),
                                style: CustomerType.price.copyWith(
                                  color: context.wcPrimary,
                                  fontSize: 17,
                                ),
                              ),
                              Text(
                                _packSize(context, product),
                                style: TextStyle(
                                  color: context.wcMuted,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  if (remove != null)
                    IconButton(
                      tooltip: l.shopRemove,
                      onPressed: remove,
                      icon: const Icon(LucideIcons.x, size: 18),
                    )
                  else if (product != null)
                    _Heart(product, customer),
                ],
              ),
              const SizedBox(height: 8),
              if (read.isLoading)
                const LinearProgressIndicator()
              else if (product == null)
                TextButton(
                  onPressed: () => ref.invalidate(provider),
                  child: Text('${l.productUnavailable} · ${l.retry}'),
                )
              else if (product.available <= 0)
                Text(l.productUnavailable)
              else
                _AddProductButton(
                  product: product,
                  store: location,
                  quantity: 1,
                  shortLabel: true,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class OrderShoppingList extends ConsumerWidget {
  const OrderShoppingList(this.products, {super.key});
  final Map<String, String> products;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customer = ref.watch(customerIdProvider);
    if (customer == null) return const SizedBox.shrink();
    final rows = products.entries.toList();
    return ShopAsync(
      ref.watch(resolvedDeliveryProvider),
      retry: () => ref.invalidate(resolvedDeliveryProvider),
      builder: (selection) => Column(
        children: [
          Text(
            context.l10n.buyAgain,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: rows.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) => _SavedRow(
                entry: rows[i],
                store: selection?.service.storeId,
                customer: customer,
                remove: null,
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: FilledButton.icon(
                onPressed: () {
                  final router = GoRouter.of(context);
                  Navigator.pop(context);
                  router.go('/cart');
                },
                icon: const Icon(Icons.shopping_cart_outlined),
                label: Text(context.l10n.homeViewCart),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
