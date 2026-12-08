import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart'
    show BrandShowcase, BrandShowcaseMark;
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';
import 'package:white_cloud_customer/core/utils/read_scope.dart';
import 'package:white_cloud_customer/core/widgets/brand_mark.dart';
import 'package:white_cloud_customer/core/widgets/empty_view.dart';
import 'package:white_cloud_customer/features/shopping/data/catalogue_cache.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/address_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

final _quantityTrailingZeros = RegExp(r'(\.\d*?[1-9])0+$|\.0+$');

String _packSize(Product product) {
  final quantity = product.netQuantity.replaceFirstMapped(
    _quantityTrailingZeros,
    (match) => match[1] ?? '',
  );
  return '$quantity ${product.unit}';
}

int _discountPercent(Product product) =>
    ((product.mrp - product.price) * 100 / product.mrp).round();

class CataloguePage extends ConsumerWidget {
  const CataloguePage({this.categories = false, super.key});
  final bool categories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.l10n;
    return ShopPage(
      title: categories ? strings.tabCategories : strings.catalogueHeading,
      appBar: categories
          ? null
          : AppBar(
              backgroundColor: const Color(0xff30296f),
              foregroundColor: Colors.white,
              centerTitle: true,
              toolbarHeight: 69,
              title: const BrandShowcaseMark(width: 132),
              leading: IconButton(
                tooltip: strings.tabCategories,
                onPressed: () => context.go('/categories'),
                icon: const Icon(Icons.menu_rounded),
              ),
              actions: [
                IconButton(
                  tooltip: strings.notificationInbox,
                  onPressed: () => context.push('/account/inbox'),
                  icon: const Icon(Icons.notifications_none_rounded),
                ),
              ],
            ),
      actions: [
        if (!categories)
          IconButton(
            tooltip: strings.tabCart,
            onPressed: () => context.go('/cart'),
            icon: const Icon(Icons.shopping_bag_outlined),
          ),
        Padding(
          padding: const EdgeInsets.only(right: BrandMetrics.spacingMd),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: const BrandMark(variant: BrandMarkVariant.symbol, width: 40),
          ),
        ),
      ],
      child: ShopAsync(
        ref.watch(resolvedDeliveryProvider),
        retry: () => ref.invalidate(resolvedDeliveryProvider),
        builder: (selection) {
          final store = selection?.service.storeId;
          if (store == null || selection == null) {
            return ListView(
              padding: const EdgeInsets.all(BrandMetrics.spacingMd),
              children: [
                if (!categories)
                  _GroceryBanner(onPressed: () => context.push('/delivery')),
                Card(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Padding(
                    padding: const EdgeInsets.all(BrandMetrics.spacingLg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const BrandMark(
                          variant: BrandMarkVariant.horizontal,
                          width: 192,
                        ),
                        const SizedBox(height: BrandMetrics.spacingLg),
                        Text(
                          strings.chooseDelivery,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: BrandMetrics.spacingMd),
                        FilledButton.icon(
                          onPressed: () => context.push('/delivery'),
                          icon: const Icon(Icons.location_on_outlined),
                          label: Text(strings.chooseAddress),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }
          return _CatalogueList(
            key: ValueKey(store),
            store: store,
            selection: selection,
            showHierarchy: categories,
          );
        },
      ),
    );
  }
}

typedef _Query = ({String store, String search, String? category});

final _catalogueFirstProvider = FutureProvider.autoDispose
    .family<CatalogueSnapshot, _Query>((ref, query) async {
      final scope = ReadScope();
      ref.onDispose(scope.cancel);
      final customer = ref.watch(customerIdProvider);
      final cache = CatalogueCache(ref.watch(keyValueStoreProvider));
      final apiBaseUrl = ref.watch(dioProvider).options.baseUrl;
      final cacheScope = '$apiBaseUrl/${customer ?? "public"}/${query.store}';
      final result = await ref
          .watch(shopProvider)
          .catalogue(
            query.store,
            search: query.search.isEmpty ? null : query.search,
            category: query.category,
            scope: scope,
          );
      final now = DateTime.now();
      if (result.valueOrNull case final page? when !scope.isCancelled) {
        if (query.search.isEmpty &&
            query.category == null &&
            (customer != null || ref.read(deliveryContextProvider) != null)) {
          try {
            await cache.save(cacheScope, page, now);
          } on Exception {
            // Online catalogue loading does not depend on the local cache.
          }
        }
        return (page: page, at: now, stale: false);
      }
      if (result.failureOrNull is NetworkFailure) {
        final saved = await cache.read(cacheScope, now);
        if (saved != null) {
          final search = query.search.toLowerCase();
          final products = [
            for (final item in saved.page.items)
              if ((query.category == null ||
                      item.categoryId == query.category) &&
                  '${item.name} ${item.brand} ${item.variant ?? ""}'
                      .toLowerCase()
                      .contains(search))
                item,
          ];
          return (
            page: (items: products, next: null),
            at: saved.at,
            stale: true,
          );
        }
      }
      return (page: requireResult(result), at: now, stale: false);
    }, retry: (_, _) => null);

final _categoriesProvider = FutureProvider.autoDispose
    .family<List<ProductCategory>, String>((ref, store) async {
      final scope = ReadScope();
      ref.onDispose(scope.cancel);
      return requireResult(
        await ref.watch(shopProvider).categories(store, scope: scope),
      );
    }, retry: (_, _) => null);

class _CatalogueList extends ConsumerStatefulWidget {
  const _CatalogueList({
    required this.store,
    required this.selection,
    required this.showHierarchy,
    super.key,
  });
  final String store;
  final DeliverySelection selection;
  final bool showHierarchy;

  @override
  ConsumerState<_CatalogueList> createState() => _CatalogueListState();
}

class _CatalogueListState extends ConsumerState<_CatalogueList> {
  String _search = '';
  String? _category;
  Timer? _debounce;
  _Query get _query =>
      (store: widget.store, search: _search, category: _category);
  String? _next;
  bool _advanced = false;
  bool _offersOnly = false;
  CatalogueSnapshot? _lastFetched;
  final _additional = <Product>[];
  Object? _loadError;
  bool _busy = false;
  ReadScope? _nextPage;

  @override
  void dispose() {
    _debounce?.cancel();
    _nextPage?.cancel();
    super.dispose();
  }

  void _change(String search, String? category) {
    if (_search == search && _category == category) return;
    _nextPage?.cancel();
    _nextPage = null;
    setState(() {
      _search = search;
      _category = category;
      _offersOnly = false;
      _lastFetched = null;
      _additional.clear();
      _next = null;
      _advanced = false;
      _busy = false;
      _loadError = null;
    });
  }

  void _retry() {
    _lastFetched =
        ref.read(_catalogueFirstProvider(_query)).asData?.value ?? _lastFetched;
    _nextPage?.cancel();
    _nextPage = null;
    setState(() {
      _loadError = null;
      _busy = false;
    });
    ref.invalidate(_catalogueFirstProvider(_query));
    if (widget.selection.address == null) {
      ref.invalidate(cartProvider);
      ref.invalidate(addressesProvider);
      ref.invalidate(resolvedDeliveryProvider);
    }
    ref.invalidate(_categoriesProvider(widget.store));
  }

  Future<void> _loadMore(String cursor) async {
    if (_busy) return;
    final scope = _nextPage = ReadScope();
    setState(() {
      _busy = true;
      _loadError = null;
    });
    final result = await ref
        .read(shopProvider)
        .catalogue(
          widget.store,
          after: cursor,
          search: _search.isEmpty ? null : _search,
          category: _category,
          scope: scope,
        );
    if (!mounted || _nextPage != scope) return;
    setState(() {
      _busy = false;
      _loadError = result.failureOrNull;
      if (result.valueOrNull case final page?) {
        _additional.addAll(page.items);
        _next = page.next;
        _advanced = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final selection = widget.selection;
    final provider = _catalogueFirstProvider(_query);
    final categoryReading = ref.watch(_categoriesProvider(widget.store));
    ref.listen(provider, (_, next) {
      final data = next.asData;
      if (data == null) return;
      _lastFetched = data.value;
      _additional.clear();
      _next = null;
      _advanced = false;
    });
    final reading = ref.watch(provider);
    final previous = _lastFetched;
    final refreshing = reading.isLoading && previous != null;
    final stale =
        reading.asData?.value.stale == true ||
        reading.error is NetworkFailure &&
            previous != null &&
            DateTime.now().difference(previous.at) <
                const Duration(minutes: 10);
    return Column(
      children: [
        BrandShowcase(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  BrandMetrics.spacingMd,
                  BrandMetrics.spacingSm,
                  BrandMetrics.spacingMd,
                  0,
                ),
                child: Material(
                  color: const Color(0xff574d93),
                  borderRadius: BorderRadius.circular(28),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(28),
                    onTap: () => context.push('/delivery'),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 42),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 5,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              color: Colors.white,
                              size: 20,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                strings.shopDeliverTo,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                selection.address?.fields.label ??
                                    selection.postalCode,
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                            const Icon(
                              Icons.expand_more,
                              color: Colors.white,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  BrandMetrics.spacingMd,
                  9,
                  BrandMetrics.spacingMd,
                  10,
                ),
                child: TextField(
                  decoration: InputDecoration(
                    labelText: strings.catalogueSearch,
                    prefixIcon: const Icon(Icons.search),
                    counterText: '',
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  maxLength: 100,
                  onChanged: (value) {
                    _debounce?.cancel();
                    _debounce = Timer(
                      const Duration(milliseconds: 300),
                      () => _change(value.trim(), _category),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        _CategorySelector(
          showHierarchy: widget.showHierarchy,
          value: _category,
          reading: categoryReading,
          onChange: (id) => _change(_search, id),
          retry: () => ref.invalidate(_categoriesProvider(widget.store)),
        ),
        Expanded(
          child: ShopAsync<CatalogueSnapshot>(
            previous != null && (reading.hasError && stale || refreshing)
                ? AsyncData(previous)
                : reading,
            retry: _retry,
            builder: (snapshot) {
              final first = snapshot.page;
              final all = {
                for (final product in [...first.items, ..._additional])
                  product.id: product,
              }.values;
              final offers =
                  all
                      .where(
                        (product) =>
                            product.available > 0 &&
                            product.price < product.mrp,
                      )
                      .toList()
                    ..sort((first, second) {
                      final rank = _discountPercent(
                        second,
                      ).compareTo(_discountPercent(first));
                      return rank == 0
                          ? first.name.compareTo(second.name)
                          : rank;
                    });
              final showCollections =
                  !widget.showHierarchy &&
                  _search.isEmpty &&
                  _category == null &&
                  !stale &&
                  !refreshing &&
                  offers.length >= 2;
              final featured = showCollections && !_offersOnly
                  ? offers.take(4).toList()
                  : const <Product>[];
              final featuredIds = featured.map((product) => product.id).toSet();
              final filtered = _offersOnly
                  ? offers
                  : all
                        .where((product) => !featuredIds.contains(product.id))
                        .toList();
              final rootCategories =
                  (categoryReading.value ?? const <ProductCategory>[])
                      .where((category) => category.parentId == null)
                      .toList();
              final cursor = _advanced ? _next : first.next;
              return LayoutBuilder(
                builder: (context, constraints) {
                  final largeText =
                      MediaQuery.textScalerOf(context).scale(16) > 21;
                  return RefreshIndicator(
                    onRefresh: () async {
                      _retry();
                      try {
                        await ref.read(provider.future);
                      } on Failure {
                        // The provider exposes the failure, along with any cached data.
                      }
                    },
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            BrandMetrics.spacingMd,
                            0,
                            BrandMetrics.spacingMd,
                            featured.isEmpty
                                ? BrandMetrics.spacingMd
                                : BrandMetrics.spacingXs,
                          ),
                          sliver: SliverList.list(
                            children: [
                              if (stale)
                                Semantics(
                                  liveRegion: true,
                                  child: Card(
                                    child: ListTile(
                                      title: Text(
                                        strings.catalogueCached(
                                          dateLabel(snapshot.at),
                                        ),
                                      ),
                                      trailing: IconButton(
                                        tooltip: strings.retry,
                                        onPressed: refreshing ? null : _retry,
                                        icon: const Icon(Icons.refresh),
                                      ),
                                    ),
                                  ),
                                ),
                              if (!selection.service.isOpen ||
                                  !selection.service.hasCapacity)
                                DeliverySummary(selection.service),
                              if (!_offersOnly &&
                                  !widget.showHierarchy &&
                                  _search.isEmpty &&
                                  _category == null &&
                                  !stale &&
                                  !refreshing &&
                                  !largeText &&
                                  constraints.maxHeight > 290)
                                _GroceryBanner(
                                  onPressed: () {
                                    if (offers.isEmpty) {
                                      context.go('/categories');
                                    } else {
                                      setState(() => _offersOnly = true);
                                    }
                                  },
                                ),
                              if (featured.isNotEmpty) ...[
                                const SizedBox(height: BrandMetrics.spacingSm),
                                _HomeHighlights(
                                  delivery: () => context.push('/delivery'),
                                  deals: () =>
                                      setState(() => _offersOnly = true),
                                  categories: () => context.go('/categories'),
                                ),
                                _CollectionTitle(
                                  title: strings.homeBestOffers,
                                  action: strings.homeViewAll,
                                  onTap: () =>
                                      setState(() => _offersOnly = true),
                                ),
                              ],
                              if (featured.isEmpty)
                                const SizedBox(height: BrandMetrics.spacingMd),
                              if (_offersOnly)
                                _CollectionTitle(
                                  title: strings.homeBestOffers,
                                  action: strings.catalogueAll,
                                  onTap: () =>
                                      setState(() => _offersOnly = false),
                                )
                              else if (featured.isEmpty &&
                                  !widget.showHierarchy &&
                                  _search.isEmpty)
                                Text(
                                  strings.catalogueHeading,
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w900),
                                ),
                            ],
                          ),
                        ),
                        if (featured.isNotEmpty)
                          SliverToBoxAdapter(
                            child: SizedBox(
                              height: largeText ? 355 : 276,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: BrandMetrics.spacingMd,
                                ),
                                itemCount: featured.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 5),
                                itemBuilder: (_, index) => SizedBox(
                                  width:
                                      ((constraints.maxWidth - 47) /
                                              (largeText ? 2 : 4))
                                          .clamp(111, 218),
                                  child: _ProductCard(
                                    featured[index],
                                    widget.store,
                                    compact: !largeText,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (featured.isNotEmpty && rootCategories.isNotEmpty)
                          SliverToBoxAdapter(
                            child: _HomeCategories(
                              categories: rootCategories,
                              onSelect: (id) => _change(_search, id),
                              onAll: () => context.go('/categories'),
                            ),
                          ),
                        if (featured.isNotEmpty && filtered.isNotEmpty)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: BrandMetrics.spacingMd,
                              ),
                              child: _CollectionTitle(
                                title: strings.catalogueHeading,
                              ),
                            ),
                          ),
                        if (filtered.isEmpty && featured.isEmpty)
                          SliverToBoxAdapter(
                            child: Semantics(
                              liveRegion: true,
                              child: EmptyView(message: strings.catalogueEmpty),
                            ),
                          )
                        else if (filtered.isNotEmpty &&
                            (largeText || constraints.maxWidth < 350))
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: BrandMetrics.spacingMd,
                            ),
                            sliver: SliverList.builder(
                              itemCount: filtered.length,
                              itemBuilder: (_, index) =>
                                  _ProductCard(filtered[index], widget.store),
                            ),
                          )
                        else if (filtered.isNotEmpty)
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: BrandMetrics.spacingMd,
                            ),
                            sliver: SliverGrid.builder(
                              gridDelegate:
                                  const SliverGridDelegateWithMaxCrossAxisExtent(
                                    maxCrossAxisExtent: 271,
                                    mainAxisExtent: 337,
                                    crossAxisSpacing: BrandMetrics.spacingSm,
                                    mainAxisSpacing: BrandMetrics.spacingSm,
                                  ),
                              itemCount: filtered.length,
                              itemBuilder: (_, index) =>
                                  _ProductCard(filtered[index], widget.store),
                            ),
                          ),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.all(
                              BrandMetrics.spacingMd,
                            ),
                            child: Column(
                              children: [
                                if (_loadError != null)
                                  Text(failureText(context, _loadError)),
                                if (cursor != null && !stale)
                                  OutlinedButton(
                                    onPressed: _busy || refreshing
                                        ? null
                                        : () => _loadMore(cursor),
                                    child: Text(
                                      _busy
                                          ? strings.shopWorking
                                          : strings.catalogueMore,
                                    ),
                                  ),
                              ],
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
        ),
      ],
    );
  }
}

class _GroceryBanner extends StatelessWidget {
  const _GroceryBanner({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: BrandShowcase(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 9, 10, 9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.homeHeroTitle,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 23,
                      height: 1.12,
                    ),
                  ),
                  Text(
                    context.l10n.homeHeroLine,
                    style: const TextStyle(
                      color: BrandShowcase.teal,
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.l10n.homeHeroBody,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: BrandShowcase.ink,
                    ),
                    onPressed: onPressed,
                    child: Text(context.l10n.homeShopNow),
                  ),
                ],
              ),
            ),
            Flexible(
              child: Image.asset(
                'assets/editorial/grocery-bag.webp',
                excludeFromSemantics: true,
                height: 135,
                fit: BoxFit.contain,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CollectionTitle extends StatelessWidget {
  const _CollectionTitle({required this.title, this.action, this.onTap});
  final String title;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
          ),
        ),
      ),
      if (action case final label?)
        TextButton.icon(
          onPressed: onTap,
          icon: const Icon(Icons.chevron_right),
          iconAlignment: IconAlignment.end,
          label: Text(label),
        ),
    ],
  );
}

class _HomeHighlights extends StatelessWidget {
  const _HomeHighlights({
    required this.delivery,
    required this.deals,
    required this.categories,
  });
  final VoidCallback delivery;
  final VoidCallback deals;
  final VoidCallback categories;

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.primaryContainer,
      borderRadius: BorderRadius.circular(16),
      child: Row(
        children: [
          for (final (icon, label, action) in [
            (Icons.local_shipping_outlined, strings.deliveryWindow, delivery),
            (Icons.sell_outlined, strings.homeDeals, deals),
            (Icons.grid_view_rounded, strings.homeSelection, categories),
          ])
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: action,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      Icon(icon, size: 21, color: colors.onPrimaryContainer),
                      const SizedBox(height: 3),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

IconData _categoryIcon(String name) {
  final category = name.toLowerCase();
  if (category.contains('fruit') || category.contains('veget')) {
    return Icons.eco_outlined;
  }
  if (category.contains('dairy')) return Icons.egg_alt_outlined;
  if (category.contains('snack')) return Icons.fastfood_outlined;
  if (category.contains('cook')) return Icons.rice_bowl_outlined;
  if (category.contains('clean')) return Icons.cleaning_services_outlined;
  if (category.contains('care')) return Icons.soap_outlined;
  return Icons.shopping_basket_outlined;
}

class _HomeCategories extends StatelessWidget {
  const _HomeCategories({
    required this.categories,
    required this.onSelect,
    required this.onAll,
  });
  final List<ProductCategory> categories;
  final ValueChanged<String> onSelect;
  final VoidCallback onAll;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: BrandMetrics.spacingMd),
      child: Column(
        children: [
          _CollectionTitle(
            title: context.l10n.homeCategories,
            action: context.l10n.homeViewAll,
            onTap: onAll,
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                for (final (index, category) in categories.indexed)
                  Material(
                    color: index.isEven
                        ? colors.tertiaryContainer
                        : colors.primaryContainer,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => onSelect(category.id),
                      child: SizedBox(
                        width: 87,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 10,
                          ),
                          child: Column(
                            children: [
                              Icon(
                                _categoryIcon(category.name),
                                size: 27,
                                color: index.isEven
                                    ? colors.onTertiaryContainer
                                    : colors.onPrimaryContainer,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                category.name,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: index.isEven
                                      ? colors.onTertiaryContainer
                                      : colors.onPrimaryContainer,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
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
}

class _CategorySelector extends StatelessWidget {
  const _CategorySelector({
    required this.showHierarchy,
    required this.value,
    required this.reading,
    required this.onChange,
    required this.retry,
  });
  final bool showHierarchy;
  final String? value;
  final AsyncValue<List<ProductCategory>> reading;
  final ValueChanged<String?> onChange;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) {
    final categories = reading.asData?.value ?? [];
    final byId = {for (final item in categories) item.id: item};
    String label(ProductCategory category) {
      final names = [category.name];
      final seen = {category.id};
      var parent = byId[category.parentId];
      while (parent != null && seen.add(parent.id)) {
        names.insert(0, parent.name);
        parent = byId[parent.parentId];
      }
      return names.join(' › ');
    }

    if (reading.isLoading) return const LinearProgressIndicator();
    if (reading.hasError) {
      return TextButton(
        onPressed: retry,
        child: Text('${context.l10n.tabCategories} · ${context.l10n.retry}'),
      );
    }
    if (!showHierarchy) {
      if (categories.isEmpty) return const SizedBox.shrink();
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: BrandMetrics.spacingMd),
        child: Row(
          children: [
            for (final (id, name) in [
              (null, context.l10n.catalogueAll),
              for (final category in categories.where(
                (item) => item.parentId == null,
              ))
                (category.id, category.name),
            ])
              Padding(
                padding: const EdgeInsets.only(right: BrandMetrics.spacingSm),
                child: ChoiceChip(
                  avatar: Icon(
                    id == null ? Icons.grid_view_rounded : _categoryIcon(name),
                    size: 17,
                  ),
                  label: Text(name),
                  selected: id == value,
                  onSelected: (_) => onChange(id),
                ),
              ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: BrandMetrics.spacingMd),
      child: DropdownButton<String>(
        value: byId.containsKey(value) ? value : '',
        isExpanded: true,
        items: [
          DropdownMenuItem(value: '', child: Text(context.l10n.catalogueAll)),
          for (final category in categories)
            DropdownMenuItem(
              value: category.id,
              child: Text(label(category), overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (selected) => onChange(selected == '' ? null : selected),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard(this.product, this.store, {this.compact = false});
  final Product product;
  final String store;
  final bool compact;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    elevation: 2,
    child: InkWell(
      onTap: () => context.push('/products/$store/${product.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            fit: StackFit.passthrough,
            children: [
              ProductPicture(
                store: store,
                product: product,
                height: compact ? 96 : 138,
              ),
              if (product.price < product.mrp && product.mrp > 0)
                PositionedDirectional(
                  start: 8,
                  top: 8,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xffbe1352),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(
                        context.l10n.homeDiscount(_discountPercent(product)),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: EdgeInsets.all(compact ? 8 : BrandMetrics.spacingMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  _packSize(product),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: BrandMetrics.spacingXs),
                Wrap(
                  spacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      money(product.price),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (product.price < product.mrp)
                      Text(
                        money(product.mrp),
                        semanticsLabel:
                            '${context.l10n.productMrp} ${money(product.mrp)}',
                        style: TextStyle(
                          decoration: TextDecoration.lineThrough,
                          fontSize: compact ? 10 : 12,
                        ),
                      ),
                  ],
                ),
                if (product.available <= 0)
                  Text(context.l10n.productUnavailable),
                if (product.available > 0)
                  SizedBox(
                    width: double.infinity,
                    child: _AddProductButton(
                      product: product,
                      store: store,
                      quantity: 1,
                      shortLabel: true,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class ProductPicture extends ConsumerWidget {
  const ProductPicture({
    required this.store,
    required this.product,
    required this.height,
    super.key,
  });
  final String store;
  final Product product;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final media = ref
        .watch(mediaProvider((store, product.version)))
        .value
        ?.firstOrNull;
    final placeholder = ColoredBox(
      color: BrandColors.lavender,
      child: Center(
        child: Icon(
          Icons.inventory_2_outlined,
          color: BrandColors.primary,
          size: height * .28,
        ),
      ),
    );
    return SizedBox(
      height: height,
      child: media == null
          ? placeholder
          : Image.network(
              media.url.toString(),
              semanticLabel: media.alt,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
  }
}

class ProductPage extends ConsumerStatefulWidget {
  const ProductPage({required this.store, required this.sku, super.key});
  final String store;
  final String sku;

  @override
  ConsumerState<ProductPage> createState() => _ProductPageState();
}

class _ProductPageState extends ConsumerState<ProductPage> {
  int _quantity = 1;
  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final key = (widget.store, widget.sku);
    return ShopPage(
      title: strings.productDeclarations,
      child: ShopAsync(
        ref.watch(productProvider(key)),
        retry: () => ref.invalidate(productProvider(key)),
        builder: (product) {
          final declarations = <String, String>{
            'ingredients': strings.productIngredients,
            'nutrition': strings.productNutrition,
            'nutrition_basis': strings.productNutritionBasis,
            'serving_size': strings.productServing,
            'allergens': strings.productAllergens,
            'may_contain': strings.productMayContain,
            'storage_instructions': strings.productStorage,
            'manufacturer': strings.productMaker,
            'country_of_origin': strings.productOrigin,
            'importer': strings.productImporter,
            'consumer_care': strings.productCare,
            'veg_non_veg': strings.productClassification,
            'fssai': strings.productFssai,
          };
          return ListView(
            padding: const EdgeInsets.all(BrandMetrics.spacingMd),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(BrandMetrics.radiusCard),
                child: ProductPicture(
                  store: widget.store,
                  product: product,
                  height: 260,
                ),
              ),
              const SizedBox(height: BrandMetrics.spacingMd),
              Text(
                product.name,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text(
                [
                  product.brand,
                  product.variant,
                ].whereType<String>().join(' · '),
              ),
              Text('${strings.productNetQuantity} · ${_packSize(product)}'),
              const SizedBox(height: BrandMetrics.spacingSm),
              Wrap(
                spacing: BrandMetrics.spacingMd,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    money(product.price),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  if (product.price < product.mrp)
                    Text(
                      '${strings.productMrp} ${money(product.mrp)}',
                      style: const TextStyle(
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: StatusPill(
                  product.available > 0
                      ? strings.productAvailability
                      : strings.productUnavailable,
                  warning: product.available <= 0,
                ),
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(strings.productQuantity),
                  IconButton(
                    tooltip: strings.productDecrease,
                    onPressed: _quantity > 1
                        ? () => setState(() => _quantity--)
                        : null,
                    icon: const Icon(Icons.remove),
                  ),
                  Text('$_quantity'),
                  IconButton(
                    tooltip: strings.productIncrease,
                    onPressed: _quantity < product.available
                        ? () => setState(() => _quantity++)
                        : null,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              _AddProductButton(
                product: product,
                store: widget.store,
                quantity: _quantity,
              ),
              const SizedBox(height: BrandMetrics.spacingLg),
              Semantics(
                header: true,
                child: Text(
                  strings.productDeclarations,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              for (final entry in declarations.entries)
                if (product.declarations[entry.key] case (
                  state: 'CAPTURED',
                  :final value,
                ))
                  if (value != null)
                    ListTile(title: Text(entry.value), subtitle: Text(value)),
              if (product.declarations['allergens']?.state != 'CAPTURED')
                ListTile(
                  title: Text(strings.productAllergens),
                  subtitle: Text(
                    product.declarations['allergens']?.state == 'NOT_DECLARED'
                        ? strings.productNotDeclared
                        : strings.productUnknownAllergens,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _AddProductButton extends ConsumerStatefulWidget {
  const _AddProductButton({
    required this.product,
    required this.store,
    required this.quantity,
    this.shortLabel = false,
  });

  final Product product;
  final String store;
  final int quantity;
  final bool shortLabel;

  @override
  ConsumerState<_AddProductButton> createState() => _AddProductButtonState();
}

class _AddProductButtonState extends ConsumerState<_AddProductButton>
    with AutomaticKeepAliveClientMixin<_AddProductButton> {
  (String, int)? _pendingQuantity;
  bool _busy = false;
  Object? _error;

  Future<void> _add() async {
    if (_busy) return;
    if (ref.read(customerIdProvider) == null) {
      final source = '/products/${widget.store}/${widget.product.id}';
      await context.push(
        Uri(path: '/login', queryParameters: {'from': source}).toString(),
      );
      return;
    }
    final selection = ref.read(resolvedDeliveryProvider).value;
    final address = selection?.address;
    if (address == null || selection?.service.storeId != widget.store) {
      await context.push('/delivery');
      return;
    }
    final cart = ref.read(cartProvider).value;
    final existing = cart?.lines
        .where((line) => line.sku == widget.product.id)
        .firstOrNull;
    final pending = _pendingQuantity;
    final count = pending?.$1 == address.id
        ? pending!.$2
        : (existing?.quantity ?? 0) + widget.quantity;
    setState(() {
      _busy = true;
      _error = null;
    });
    updateKeepAlive();
    final result = await ref
        .read(cartCommandsProvider)
        .quantity(address, widget.product.id, count);
    if (!mounted) return;
    final failure = result.failureOrNull;
    setState(() {
      _busy = false;
      _error = failure;
      _pendingQuantity =
          failure is NetworkFailure ||
              failure is DataFailure ||
              failure is ServerFailure && (failure.statusCode ?? 0) >= 500
          ? (address.id, count)
          : null;
    });
    updateKeepAlive();
    if (widget.shortLabel && failure != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(failureText(context, failure))));
    } else if (result.isOk) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.productAdded)));
    }
  }

  @override
  bool get wantKeepAlive => _pendingQuantity != null || _busy;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final catalogue = context.l10n;
    final delivery = ref.watch(resolvedDeliveryProvider);
    final cart = ref.watch(cartProvider);
    final button = FilledButton.icon(
      style: widget.shortLabel
          ? FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
            )
          : null,
      onPressed:
          _busy ||
              delivery.isLoading ||
              cart.isLoading ||
              widget.product.available < widget.quantity
          ? null
          : _add,
      icon: const Icon(Icons.shopping_cart_outlined, size: 16),
      label: Text(widget.shortLabel ? catalogue.homeAdd : catalogue.productAdd),
    );
    if (widget.shortLabel || _error == null) return button;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [Text(failureText(context, _error)), button],
    );
  }
}
