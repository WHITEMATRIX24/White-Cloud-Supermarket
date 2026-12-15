import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart'
    show BrandMark, BrandMarkVariant;
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';
import 'package:white_cloud_customer/core/utils/read_scope.dart';
import 'package:white_cloud_customer/core/widgets/customer_design.dart';
import 'package:white_cloud_customer/core/widgets/empty_view.dart';
import 'package:white_cloud_customer/features/shopping/data/catalogue_cache.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/address_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/aurora_home.dart';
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

class CataloguePage extends ConsumerWidget {
  const CataloguePage({this.categories = false, this.category, super.key});

  final bool categories;
  final String? category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.l10n;
    return ShopPage(
      title: categories ? strings.tabCategories : strings.catalogueHeading,
      showAppBar: false,
      child: ShopAsync(
        ref.watch(resolvedDeliveryProvider),
        retry: () => ref.invalidate(resolvedDeliveryProvider),
        builder: (selection) {
          final store = selection?.service.storeId;
          if (selection != null && store == null) {
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _DeliveryHeader(selection: selection),
                const SizedBox(height: 16),
                DeliverySummary(selection.service),
                const SizedBox(height: 12),
                CustomerPrimaryButton(
                  label: strings.redesignDeliveryLocation,
                  onPressed: () => context.push('/delivery'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () {
                    ref.read(deliveryContextProvider.notifier).clear();
                    ref
                        .read(browseAllStoresProvider.notifier)
                        .setEnabled(value: true);
                  },
                  child: Text(strings.redesignBrowseAllStores),
                ),
              ],
            );
          }
          if (categories && category == null) {
            return _CategoryIndex(store: store);
          }
          return _CatalogueList(
            key: ValueKey((store, category)),
            store: store,
            selection: selection,
            selectedCategory: category,
          );
        },
      ),
    );
  }
}

final _homeProfileProvider = FutureProvider.autoDispose<CustomerProfile?>((
  ref,
) async {
  if (ref.watch(customerIdProvider) == null) return null;
  return (await ref.watch(shopProvider).profile()).valueOrNull;
});

typedef _Query = ({String? store, String search, String? category});

final _catalogueFirstProvider = FutureProvider.autoDispose
    .family<CatalogueSnapshot, _Query>((ref, query) async {
      final scope = ReadScope();
      ref.onDispose(scope.cancel);
      final customer = ref.watch(customerIdProvider);
      final cache = CatalogueCache(ref.watch(keyValueStoreProvider));
      final apiBaseUrl = ref.watch(dioProvider).options.baseUrl;
      final cacheScope =
          '$apiBaseUrl/${customer ?? "public"}/${query.store ?? "all"}';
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
        if (query.search.isEmpty && query.category == null) {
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
    .family<List<ProductCategory>, String?>((ref, store) async {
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
    this.selectedCategory,
    super.key,
  });
  final String? store;
  final DeliverySelection? selection;
  final String? selectedCategory;

  @override
  ConsumerState<_CatalogueList> createState() => _CatalogueListState();
}

class _CatalogueListState extends ConsumerState<_CatalogueList> {
  String _search = '';
  final _searchController = TextEditingController();
  String? _category;
  bool _showAll = false;
  Timer? _debounce;
  _Query get _query =>
      (store: widget.store, search: _search, category: _category);
  String? _next;
  bool _advanced = false;
  CatalogueSnapshot? _lastFetched;
  final _additional = <Product>[];
  Object? _loadError;
  bool _busy = false;
  ReadScope? _nextPage;

  @override
  void initState() {
    super.initState();
    _category = widget.selectedCategory;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _nextPage?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _change(String search, String? category) {
    if (_search == search && _category == category) return;
    _nextPage?.cancel();
    _nextPage = null;
    setState(() {
      _search = search;
      _category = category;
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
    if (widget.selection?.address == null) {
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
    final categories =
        categoryReading.asData?.value ?? const <ProductCategory>[];
    final base = categories
        .where((item) => item.id == widget.selectedCategory)
        .firstOrNull;
    final children = categories.where(
      (item) => item.parentId == widget.selectedCategory,
    );
    final home = widget.selectedCategory == null;
    final front =
        home && _search.isEmpty && _category == null && !_showAll && !stale;
    final profile = home ? ref.watch(_homeProfileProvider).value : null;
    final firstName = profile?.name?.trim().split(RegExp(r'\s+')).firstOrNull;
    final showGreeting =
        front &&
        MediaQuery.viewInsetsOf(context).bottom == 0 &&
        MediaQuery.sizeOf(context).height > 620 &&
        MediaQuery.textScalerOf(context).scale(16) <= 21;
    final header = Padding(
      padding: EdgeInsets.fromLTRB(16, home ? 6 : 5, 16, home ? 12 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: home ? 6 : 14,
        children: [
          if (home) ...[
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const BrandMark(
                          variant: BrandMarkVariant.horizontal,
                          transparent: true,
                          width: 136,
                        ),
                        Text(
                          strings.redesignCloudSupermarket.toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: strings.notificationInbox,
                  onPressed: () => context.push('/account/inbox'),
                  icon: const Icon(
                    Icons.notifications_none_rounded,
                    color: Colors.white,
                  ),
                ),
                IconButton(
                  tooltip: strings.tabAccount,
                  onPressed: () => context.go('/account'),
                  icon: const Icon(
                    Icons.account_circle_outlined,
                    color: Colors.white,
                    size: 29,
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: _DeliveryHeader(
                    selection: selection,
                    showNotification: false,
                    onDark: true,
                  ),
                ),
              ],
            ),
          ] else
            Row(
              children: [
                CustomerBackButton(onPressed: () => context.go('/categories')),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    base?.name ?? strings.tabCategories,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
          TextField(
            controller: _searchController,
            maxLength: 100,
            decoration: InputDecoration(
              hintText: home ? strings.redesignSearch : strings.catalogueSearch,
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: Colors.white,
              counterText: '',
              contentPadding: const EdgeInsets.symmetric(
                vertical: 13,
                horizontal: 14,
              ),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).deleteButtonTooltip,
                      onPressed: () {
                        _debounce?.cancel();
                        _searchController.clear();
                        _change('', _category);
                        setState(() {});
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
            onChanged: (value) {
              setState(() {});
              _debounce?.cancel();
              _debounce = Timer(
                const Duration(milliseconds: 300),
                () => _change(value.trim(), _category),
              );
            },
          ),
          if (!home && children.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                spacing: 8,
                children: [
                  ChoiceChip(
                    showCheckmark: false,
                    label: Text(strings.redesignAll),
                    selected: _category == widget.selectedCategory,
                    onSelected: (_) =>
                        _change(_search, widget.selectedCategory),
                  ),
                  for (final item in children)
                    ChoiceChip(
                      showCheckmark: false,
                      label: Text(item.name),
                      selected: _category == item.id,
                      onSelected: (_) => _change(_search, item.id),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
    return PopScope<Object?>(
      canPop: !home || (!_showAll && _search.isEmpty),
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || !home || (!_showAll && _search.isEmpty)) return;
        _debounce?.cancel();
        _searchController.clear();
        FocusScope.of(context).unfocus();
        _change('', null);
        setState(() => _showAll = false);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (home) AuroraBackdrop(hero: true, child: header) else header,
          Expanded(
            child: ShopAsync<CatalogueSnapshot>(
              previous != null && (reading.hasError && stale || refreshing)
                  ? AsyncData(previous)
                  : reading,
              retry: _retry,
              builder: (snapshot) {
                final first = snapshot.page;
                final products = {
                  for (final product in [...first.items, ..._additional])
                    product.id: product,
                }.values.toList();
                final roots =
                    categories.where((item) => item.parentId == null).toList()
                      ..sort(
                        (a, b) => _categoryRank(
                          a.name,
                        ).compareTo(_categoryRank(b.name)),
                      );
                final featured = roots
                    .map(
                      (root) => products
                          .where((p) => p.categoryId == root.id)
                          .firstOrNull,
                    )
                    .whereType<Product>()
                    .toList();
                final listed = front
                    ? {
                        for (final p in [...featured, ...products]) p.id: p,
                      }.values.take(8).toList()
                    : products;
                final cursor = _advanced ? _next : first.next;
                ProductCategory? findCategory(String art) => roots
                    .where((c) => _categoryArtwork(c.name) == art)
                    .firstOrNull;
                void openCategory(String art) {
                  final target = findCategory(art);
                  if (target != null) {
                    context.go('/categories/${target.id}');
                  } else {
                    setState(() => _showAll = true);
                  }
                }

                final daily = products
                    .where((p) => !listed.any((item) => item.id == p.id))
                    .take(6)
                    .toList();
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final large =
                        MediaQuery.textScalerOf(context).scale(16) > 21;
                    return RefreshIndicator(
                      onRefresh: () async {
                        _retry();
                        try {
                          await ref.read(provider.future);
                        } on Failure {
                          // The provider exposes the failure and cached data.
                        }
                      },
                      child: CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            sliver: SliverList.list(
                              children: [
                                if (stale)
                                  CustomerNote(
                                    icon: Icons.cloud_off_outlined,
                                    title: strings.catalogueCached(
                                      dateLabel(snapshot.at),
                                    ),
                                  ),
                                if (selection != null &&
                                    (!selection.service.isOpen ||
                                        !selection.service.hasCapacity))
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: DeliverySummary(selection.service),
                                  ),
                                if (widget.store == null && !front)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: CustomerNote(
                                      icon: Icons.store_mall_directory_outlined,
                                      title: strings.redesignAllStoresNote,
                                    ),
                                  ),
                                if (front) ...[
                                  const SizedBox(height: 4),
                                  if (showGreeting) ...[
                                    Text(
                                      firstName == null || firstName.isEmpty
                                          ? strings.auroraGreeting
                                          : strings.auroraGreetingName(
                                              firstName,
                                            ),
                                      style: const TextStyle(
                                        color: CustomerColors.ink,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 23,
                                        letterSpacing: -.45,
                                      ),
                                    ),
                                    Text(
                                      strings.auroraGreetingBody,
                                      style: const TextStyle(
                                        color: CustomerColors.muted,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                  AuroraHero(
                                    onPressed: () =>
                                        setState(() => _showAll = true),
                                  ),
                                  const SizedBox(height: 16),
                                  if (roots.isNotEmpty) ...[
                                    _CollectionTitle(
                                      title: strings.homeCategories,
                                      onTap: () => context.go('/categories'),
                                    ),
                                    _CategoryShortcuts(categories: roots),
                                    const SizedBox(height: 12),
                                  ],
                                  _CollectionTitle(
                                    title: strings.auroraPicked,
                                    onTap: () =>
                                        setState(() => _showAll = true),
                                  ),
                                ] else
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          strings.redesignProductCount(
                                            products.length,
                                          ),
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleLarge,
                                        ),
                                      ),
                                      Text(
                                        widget.store == null
                                            ? strings.redesignAllStoresShort
                                            : strings.redesignCurrentStore,
                                        style: const TextStyle(
                                          color: CustomerColors.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                if (listed.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 24,
                                    ),
                                    child: Center(
                                      child: Text(strings.catalogueEmpty),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                            sliver: SliverGrid.builder(
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: large
                                        ? 1
                                        : constraints.maxWidth >= 950
                                        ? 4
                                        : constraints.maxWidth >= 650
                                        ? 3
                                        : 2,
                                    crossAxisSpacing: 13,
                                    mainAxisSpacing: 13,
                                    mainAxisExtent: large ? 398 : 268,
                                  ),
                              itemCount: listed.length,
                              itemBuilder: (_, index) =>
                                  _ProductCard(listed[index], widget.store),
                            ),
                          ),
                          if (front) ...[
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                              sliver: SliverList.list(
                                children: [
                                  AuroraPromo(
                                    title: strings.auroraFarmTitle,
                                    body: strings.auroraFarmBody,
                                    art: 'harvest',
                                    colors: const [
                                      Color(0xffe3fbc4),
                                      Color(0xffb3e883),
                                    ],
                                    onTap: () => openCategory('produce'),
                                  ),
                                  const SizedBox(height: 12),
                                  AuroraPromo(
                                    title: strings.auroraBreakfastTitle,
                                    body: strings.auroraBreakfastBody,
                                    art: 'breakfast',
                                    colors: const [
                                      Color(0xffffd6e4),
                                      Color(0xffffecbd),
                                    ],
                                    onTap: () => openCategory('dairy'),
                                  ),
                                  const SizedBox(height: 20),
                                  const AuroraQuickActions(),
                                  const SizedBox(height: 20),
                                  if (daily.isNotEmpty)
                                    _CollectionTitle(
                                      title: strings.redesignEssentials,
                                      onTap: () =>
                                          setState(() => _showAll = true),
                                    ),
                                ],
                              ),
                            ),
                            if (daily.isNotEmpty)
                              SliverPadding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  8,
                                  16,
                                  12,
                                ),
                                sliver: SliverGrid.builder(
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: large
                                            ? 1
                                            : constraints.maxWidth >= 650
                                            ? 3
                                            : 2,
                                        mainAxisExtent: large ? 398 : 268,
                                        crossAxisSpacing: 12,
                                        mainAxisSpacing: 12,
                                      ),
                                  itemCount: daily.length,
                                  itemBuilder: (_, index) =>
                                      _ProductCard(daily[index], widget.store),
                                ),
                              ),
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                              sliver: SliverToBoxAdapter(
                                child: AuroraPromo(
                                  title: strings.auroraStockTitle,
                                  body: strings.auroraStockBody,
                                  art: 'pantry',
                                  colors: const [
                                    Color(0xffe9ddff),
                                    Color(0xffcfc7fa),
                                  ],
                                  onTap: () => openCategory('pantry'),
                                ),
                              ),
                            ),
                          ],
                          if (!front && (cursor != null || _loadError != null))
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                              sliver: SliverToBoxAdapter(
                                child: Column(
                                  children: [
                                    if (_loadError != null)
                                      Text(failureText(context, _loadError)),
                                    if (cursor != null)
                                      OutlinedButton(
                                        onPressed: _busy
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
      ),
    );
  }
}

class _DeliveryHeader extends StatelessWidget {
  const _DeliveryHeader({
    this.selection,
    this.showNotification = true,
    this.onDark = false,
  });
  final DeliverySelection? selection;
  final bool showNotification;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final selected = selection;
    final address = selected?.address;
    final label = address != null
        ? '${address.fields.label} · ${address.fields.postalCode}'
        : selected?.postalCode ?? strings.redesignAllStores;
    final caption = selected == null
        ? strings.redesignBrowsingLabel
        : strings.redesignDeliveringTo;
    return Row(
      children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(15),
            onTap: () => context.push('/delivery'),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    caption,
                    style: TextStyle(
                      color: onDark ? Colors.white70 : CustomerColors.muted,
                      fontSize: 12,
                    ),
                  ),
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        color: onDark ? Colors.white : CustomerColors.indigo,
                        size: 19,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          label,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: onDark
                                    ? Colors.white
                                    : CustomerColors.ink,
                                fontSize: 17,
                              ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.expand_more_rounded,
                        size: 20,
                        color: onDark ? Colors.white : CustomerColors.ink,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (showNotification)
          IconButton(
            tooltip: strings.notificationInbox,
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              side: const BorderSide(color: CustomerColors.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: () => context.push('/account/inbox'),
            icon: const Icon(Icons.notifications_none_rounded),
          ),
      ],
    );
  }
}

class _CollectionTitle extends StatelessWidget {
  const _CollectionTitle({required this.title, required this.onTap});
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
      TextButton(onPressed: onTap, child: Text(context.l10n.homeViewAll)),
    ],
  );
}

String? _categoryArtwork(String name) {
  final label = name.toLowerCase();
  if (label.contains('produce') ||
      label.contains('vegetable') ||
      label.contains('fruit') && !label.contains('dry')) {
    return 'produce';
  }
  if (label.contains('dairy') ||
      label.contains('bakery') ||
      label.contains('milk')) {
    return 'dairy';
  }
  if (label.contains('staple') ||
      label.contains('pantry') ||
      label.contains('grain')) {
    return 'pantry';
  }
  if (label.contains('snack') || label.contains('dry fruit')) return 'snacks';
  if (label.contains('beverage') ||
      label.contains('spread') ||
      label.contains('drink')) {
    return 'drinks';
  }
  if (label.contains('personal') || label.contains('beauty')) return 'personal';
  if (label.contains('home') ||
      label.contains('kitchen') ||
      label.contains('clean')) {
    return 'home';
  }
  return null;
}

int _categoryRank(String name) {
  final rank = const [
    'produce',
    'dairy',
    'pantry',
    'snacks',
    'drinks',
    'personal',
    'home',
  ].indexOf(_categoryArtwork(name) ?? '');
  return rank < 0 ? 99 : rank;
}

List<Color> _categoryPalette(String? art) => switch (art) {
  'produce' => const [Color(0xffeaffd7), Color(0xffc7eeb6)],
  'dairy' => const [Color(0xffeff4ff), Color(0xffd2dfff)],
  'pantry' => const [Color(0xfffff4e0), Color(0xfff7dcb6)],
  'snacks' => const [Color(0xffffeade), Color(0xffffd3be)],
  'drinks' => const [Color(0xfffff2dc), Color(0xffffd4b1)],
  'personal' => const [Color(0xfff5eaff), Color(0xffdfcbff)],
  'home' => const [Color(0xffe3f8f5), Color(0xffc5e9e8)],
  _ => const [Color(0xfff4f0ff), Color(0xffe1daf7)],
};

class _CategoryPicture extends StatelessWidget {
  const _CategoryPicture(this.category);
  final ProductCategory category;

  @override
  Widget build(BuildContext context) {
    final art = _categoryArtwork(category.name);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _categoryPalette(art),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: art == null
            ? const Center(
                child: Icon(
                  Icons.shopping_basket_outlined,
                  color: CustomerColors.indigo,
                  size: 34,
                ),
              )
            : Image.asset(
                'assets/redesign/aurora-$art.webp',
                fit: BoxFit.contain,
                excludeFromSemantics: true,
              ),
      ),
    );
  }
}

class _CategoryShortcuts extends StatelessWidget {
  const _CategoryShortcuts({required this.categories});
  final Iterable<ProductCategory> categories;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final items = categories.toList();
      final large = MediaQuery.textScalerOf(context).scale(16) > 21;
      final columns = large || constraints.maxWidth < 300
          ? 2
          : constraints.maxWidth >= 720
          ? 7
          : 4;
      final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            for (final category in items)
              SizedBox(
                width: width,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => context.go('/categories/${category.id}'),
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: SizedBox.square(
                          dimension: width.clamp(54.0, 94.0).toDouble(),
                          child: _CategoryPicture(category),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        category.name,
                        maxLines: large ? 3 : 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: large ? 14 : 12,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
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
}

class _CategoryIndex extends ConsumerStatefulWidget {
  const _CategoryIndex({required this.store});
  final String? store;

  @override
  ConsumerState<_CategoryIndex> createState() => _CategoryIndexState();
}

class _CategoryIndexState extends ConsumerState<_CategoryIndex> {
  var _search = '';

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final provider = _categoriesProvider(widget.store);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Row(
                children: [
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 185),
                      child: Text(
                        strings.redesignExplore,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                strings.redesignExploreBody,
                style: const TextStyle(color: CustomerColors.muted),
              ),
              TextField(
                onChanged: (value) =>
                    setState(() => _search = value.toLowerCase().trim()),
                decoration: InputDecoration(
                  fillColor: Colors.white,
                  hintText: strings.redesignCategorySearch,
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ShopAsync(
            ref.watch(provider),
            retry: () => ref.invalidate(provider),
            builder: (categories) {
              final visible = categories
                  .where(
                    (item) => _search.isEmpty
                        ? item.parentId == null
                        : item.name.toLowerCase().contains(_search),
                  )
                  .toList();
              visible.sort(
                (a, b) =>
                    _categoryRank(a.name).compareTo(_categoryRank(b.name)),
              );
              if (visible.isEmpty) {
                return EmptyView(message: strings.catalogueEmpty);
              }
              final large = MediaQuery.textScalerOf(context).scale(16) > 21;
              return LayoutBuilder(
                builder: (context, box) {
                  final single = large || box.maxWidth < 340;
                  final width = box.maxWidth - 32;
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final category in visible)
                          SizedBox(
                            width: single ? width : (width - 12) / 2,
                            child: Material(
                              borderRadius: BorderRadius.circular(24),
                              clipBehavior: Clip.antiAlias,
                              color: _categoryPalette(
                                _categoryArtwork(category.name),
                              ).first,
                              child: InkWell(
                                onTap: () =>
                                    context.push('/categories/${category.id}'),
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Flex(
                                    direction: single
                                        ? Axis.horizontal
                                        : Axis.vertical,
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        width: single
                                            ? (width - 28) * .48
                                            : null,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              category.name,
                                              style: Theme.of(
                                                context,
                                              ).textTheme.titleMedium,
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              strings.redesignBrowse,
                                              style: const TextStyle(
                                                color: CustomerColors.mintInk,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      SizedBox(
                                        width: single
                                            ? (width - 28) * .52
                                            : double.infinity,
                                        height: 82,
                                        child: _CategoryPicture(category),
                                      ),
                                    ],
                                  ),
                                ),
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

class _ProductCard extends StatelessWidget {
  const _ProductCard(this.product, this.store);
  final Product product;
  final String? store;

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final itemStore = store ?? product.storeId;
    const tint = Colors.white;
    return Card(
      color: tint,
      child: InkWell(
        onTap: itemStore == null
            ? () => context.push('/delivery')
            : () => context.push('/products/$itemStore/${product.id}'),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(13),
                      child: ColoredBox(
                        color: tint,
                        child: ProductPicture(
                          store: itemStore,
                          product: product,
                          height: 148,
                        ),
                      ),
                    ),
                    if (product.mrp > product.price)
                      PositionedDirectional(
                        start: 7,
                        top: 7,
                        end: 7,
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: _SavingsPill(product.mrp - product.price),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                product.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontSize: 14, height: 1.22),
              ),
              const SizedBox(height: 3),
              Text(
                _packSize(product),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: CustomerColors.muted,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          compactMoney(product.price),
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),
                        if (product.mrp > product.price)
                          Text(
                            compactMoney(product.mrp),
                            semanticsLabel:
                                '${strings.productMrp} ${money(product.mrp)}',
                            style: const TextStyle(
                              decoration: TextDecoration.lineThrough,
                              color: CustomerColors.muted,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (product.available > 0)
                SizedBox(
                  width: double.infinity,
                  child: _AddProductButton(
                    product: product,
                    store: itemStore,
                    quantity: 1,
                    shortLabel: true,
                  ),
                ),
              if (product.available <= 0)
                Text(
                  strings.productUnavailable,
                  style: const TextStyle(color: CustomerColors.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SavingsPill extends StatelessWidget {
  const _SavingsPill(this.amount);
  final int amount;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xffe3f6ed),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Text(
        context.l10n.redesignSave(compactMoney(amount)),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Color(0xff146c49),
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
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
  final String? store;
  final Product product;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeStore = store;
    final reading = activeStore == null
        ? null
        : ref.watch(mediaProvider((activeStore, product.version)));
    final media = reading?.value?.firstOrNull;
    const loading = Center(
      child: SizedBox.square(
        dimension: 22,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    );
    final placeholder = ColoredBox(
      color: Colors.transparent,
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
      width: double.infinity,
      child: media == null
          ? (reading?.isLoading == true ? loading : placeholder)
          : Image.network(
              media.url.toString(),
              semanticLabel: media.alt,
              fit: BoxFit.contain,
              frameBuilder: (_, child, frame, synchronous) =>
                  synchronous || frame != null ? child : loading,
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
    final selectedStore = ref
        .watch(resolvedDeliveryProvider)
        .asData
        ?.value
        ?.service
        .storeId;
    final key = (selectedStore, widget.sku);
    return ShopPage(
      title: strings.productDeclarations,
      showAppBar: false,
      child: ShopAsync(
        ref.watch(productProvider(key)),
        retry: () => ref.invalidate(productProvider(key)),
        builder: (product) {
          final activeStore = selectedStore ?? product.storeId ?? widget.store;
          final category = ref
              .watch(_categoriesProvider(selectedStore))
              .value
              ?.where((item) => item.id == product.categoryId)
              .firstOrNull;
          final ingredients = <String, String>{
            'ingredients': strings.productIngredients,
            'allergens': strings.productAllergens,
            'may_contain': strings.productMayContain,
          };
          final nutrition = <String, String>{
            'nutrition': strings.productNutrition,
            'nutrition_basis': strings.productNutritionBasis,
            'serving_size': strings.productServing,
          };
          final storage = <String, String>{
            'storage_instructions': strings.productStorage,
            'manufacturer': strings.productMaker,
            'country_of_origin': strings.productOrigin,
            'importer': strings.productImporter,
            'consumer_care': strings.productCare,
            'veg_non_veg': strings.productClassification,
            'fssai': strings.productFssai,
          };
          Widget facts(
            Map<String, String> labels, {
            bool includeUnknownAllergens = false,
          }) {
            final fields = <Widget>[
              for (final entry in labels.entries)
                if (product.declarations[entry.key] case (
                  state: 'CAPTURED',
                  :final value,
                ))
                  if (value != null)
                    ListTile(title: Text(entry.value), subtitle: Text(value)),
              if (includeUnknownAllergens &&
                  product.declarations['allergens']?.state != 'CAPTURED')
                ListTile(
                  title: Text(strings.productAllergens),
                  subtitle: Text(
                    product.declarations['allergens']?.state == 'NOT_DECLARED'
                        ? strings.productNotDeclared
                        : strings.productUnknownAllergens,
                  ),
                ),
            ];
            return fields.isEmpty
                ? ListTile(subtitle: Text(strings.productNotDeclared))
                : Column(children: fields);
          }

          return CustomerActionLayout(
            body: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(32),
                    child: ColoredBox(
                      color: Colors.white,
                      child: ProductPicture(
                        store: activeStore,
                        product: product,
                        height: MediaQuery.sizeOf(
                          context,
                        ).width.clamp(260.0, 410.0).toDouble(),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    start: 9,
                    top: 9,
                    child: CustomerBackButton(
                      onPressed: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/');
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 7,
                runSpacing: 5,
                children: [
                  StatusPill(
                    product.available > 0
                        ? strings.productAvailability
                        : strings.productUnavailable,
                    warning: product.available <= 0,
                  ),
                  if (category != null)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: CustomerColors.lavender,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        child: Text(
                          category.name,
                          style: const TextStyle(
                            color: CustomerColors.indigo,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                product.name,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontFamily: 'serif',
                  fontSize: 34,
                ),
              ),
              Text(
                [
                  _packSize(product),
                  product.variant,
                ].whereType<String>().join(' · '),
                style: const TextStyle(color: CustomerColors.muted),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    compactMoney(product.price),
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  if (product.mrp > product.price) ...[
                    Text(
                      '${strings.productMrp} ${compactMoney(product.mrp)}',
                      style: const TextStyle(
                        color: CustomerColors.muted,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                    _SavingsPill(product.mrp - product.price),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              Card(
                child: Column(
                  children: [
                    _ProductDisclosure(
                      icon: Icons.description_outlined,
                      title: strings.redesignIngredients,
                      subtitle: strings.redesignIngredientsBody,
                      child: facts(ingredients, includeUnknownAllergens: true),
                    ),
                    const Divider(),
                    _ProductDisclosure(
                      icon: Icons.description_outlined,
                      title: strings.redesignNutrition,
                      subtitle:
                          product.declarations['nutrition_basis']?.value ??
                          strings.productNutritionBasis,
                      child: facts(nutrition),
                    ),
                    const Divider(),
                    _ProductDisclosure(
                      icon: Icons.inventory_2_outlined,
                      title: strings.redesignStorage,
                      subtitle: strings.redesignStorageBody,
                      child: facts(storage),
                    ),
                  ],
                ),
              ),
            ],
            footer: [
              Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: CustomerColors.lavender,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: strings.productDecrease,
                          onPressed: _quantity > 1
                              ? () => setState(() => _quantity--)
                              : null,
                          icon: const Icon(Icons.remove, size: 18),
                        ),
                        Text(
                          '$_quantity',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        IconButton(
                          tooltip: strings.productIncrease,
                          onPressed: _quantity < product.available
                              ? () => setState(() => _quantity++)
                              : null,
                          icon: const Icon(Icons.add, size: 18),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _AddProductButton(
                      product: product,
                      store: activeStore,
                      quantity: _quantity,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ProductDisclosure extends StatelessWidget {
  const _ProductDisclosure({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.child,
  });
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    shape: const Border(),
    collapsedShape: const Border(),
    leading: CustomerBadge(icon, size: 42),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
    subtitle: Text(subtitle),
    children: [child],
  );
}

class _AddProductButton extends ConsumerStatefulWidget {
  const _AddProductButton({
    required this.product,
    required this.store,
    required this.quantity,
    this.shortLabel = false,
  });

  final Product product;
  final String? store;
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
    final routeStore = widget.store ?? widget.product.storeId;
    if (ref.read(customerIdProvider) == null) {
      final source = routeStore == null
          ? '/'
          : '/products/$routeStore/${widget.product.id}';
      await context.push(
        Uri(path: '/login', queryParameters: {'from': source}).toString(),
      );
      return;
    }
    final selection = ref.read(resolvedDeliveryProvider).value;
    final address = selection?.address;
    if (routeStore == null ||
        address == null ||
        selection?.service.storeId != routeStore) {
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
    final enabled =
        !_busy &&
        !delivery.isLoading &&
        !cart.isLoading &&
        cart.value?.pendingOrderId == null &&
        widget.product.available >= widget.quantity;
    if (widget.shortLabel) {
      return OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          side: const BorderSide(color: CustomerColors.indigo),
          backgroundColor: Colors.transparent,
        ),
        onPressed: enabled ? _add : null,
        iconAlignment: IconAlignment.end,
        icon: _busy
            ? const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.add, size: 18),
        label: Text(
          catalogue.productAdd,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }
    final button = CustomerPrimaryButton(
      label:
          '${catalogue.productAdd} · ${compactMoney(widget.product.price * widget.quantity)}',
      onPressed: enabled ? _add : null,
    );
    if (_error == null) return button;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [Text(failureText(context, _error)), button],
    );
  }
}
