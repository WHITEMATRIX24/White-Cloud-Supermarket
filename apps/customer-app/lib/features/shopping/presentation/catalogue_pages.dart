import 'dart:async';



import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import 'package:white_cloud_brand/white_cloud_brand.dart'

    show BrandMark, BrandMarkVariant;

import 'package:white_cloud_customer/core/error/failure.dart';

import 'package:white_cloud_customer/core/providers/core_providers.dart';

import 'package:white_cloud_customer/core/theme/app_theme.dart';

import 'package:white_cloud_customer/core/theme/appearance.dart';

import 'package:white_cloud_customer/core/utils/read_scope.dart';

import 'package:white_cloud_customer/core/utils/result.dart';

import 'package:white_cloud_customer/core/widgets/customer_design.dart';

import 'package:white_cloud_customer/core/widgets/empty_view.dart';

import 'package:white_cloud_customer/features/shopping/data/catalogue_cache.dart';

import 'package:white_cloud_customer/features/shopping/data/http_shop_repository.dart' show HomeBanner;

import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';

import 'package:white_cloud_customer/features/shopping/presentation/address_pages.dart';

import 'package:white_cloud_customer/features/shopping/presentation/aurora_home.dart';

import 'package:white_cloud_customer/features/shopping/presentation/feed_preferences.dart';

import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';

import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';

import 'package:white_cloud_customer/l10n/l10n.dart';



part 'home_offers.dart';



final _quantityTrailingZeros = RegExp(r'(\.\d*?[1-9])0+$|\.0+$');



String _packSize(Product product) {

  final quantity = product.netQuantity.replaceFirstMapped(

    _quantityTrailingZeros,

    (match) => match[1] ?? '',

  );

  return '$quantity ${product.unit}';

}



String? _comboLabel(BuildContext context, Product product) =>

    switch (product.productType) {

      'MANUFACTURER_COMBO' => context.l10n.comboManufacturer,

      'CUSTOM_COMBO' => context.l10n.comboCustom,

      'PROMOTIONAL_COMBO' => context.l10n.comboPromotion,

      'PREASSEMBLED_COMBO' => context.l10n.comboPreassembled,

      _ => null,

    };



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

            key: ValueKey((store, category, ref.watch(customerIdProvider))),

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



typedef _Query = ({

  String? store,

  String search,

  String? category,

  bool ranked,

});



final _catalogueFirstProvider = FutureProvider.autoDispose

    .family<CatalogueSnapshot, _Query>((ref, query) async {

      final scope = ReadScope();

      ref.onDispose(scope.cancel);

      final customer = ref.watch(customerIdProvider);

      final cache = CatalogueCache(ref.watch(keyValueStoreProvider));

      final apiBaseUrl = ref.watch(dioProvider).options.baseUrl;

      final cacheScope =

          '$apiBaseUrl/${customer ?? "public"}/${query.store ?? "all"}${query.ranked ? "/ranked" : ""}';

      final shop = ref.watch(shopProvider);

      final result = query.ranked

          ? await (await ref.watch(

              feedRankingProvider(query.store).future,

            )).fetch(shop, query.store, scope: scope)

          : await shop.catalogue(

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



final catalogueCategoriesProvider = FutureProvider.autoDispose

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

  _Query get _query => (

    store: widget.store,

    search: _search,

    category: _category,

    ranked:

        widget.selectedCategory == null &&

        !_showAll &&

        _search.isEmpty &&

        _category == null,

  );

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

    if (_category != null) {

      WidgetsBinding.instance.addPostFrameCallback((_) {

        if (mounted) {

          ref

              .read(feedInterestsProvider.notifier)

              .record(category: _category, weight: 10);

        }

      });

    }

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



  void _openAll() {

    _nextPage?.cancel();

    _nextPage = null;

    setState(() {

      _showAll = true;

      _lastFetched = null;

      _additional.clear();

      _advanced = false;

      _next = null;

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

    if(widget.store case final store?) ref.invalidate(homeBannersProvider(store));

    if (_query.ranked) ref.invalidate(feedRankingProvider(widget.store));

    ref.invalidate(_catalogueFirstProvider(_query));

    if (widget.selection?.address == null) {

      ref.invalidate(cartProvider);

      ref.invalidate(addressesProvider);

      ref.invalidate(resolvedDeliveryProvider);

    }

    ref.invalidate(catalogueCategoriesProvider(widget.store));

  }



  Future<void> _loadMore(String cursor) async {

    if (_busy) return;

    final scope = _nextPage = ReadScope();

    setState(() {

      _busy = true;

      _loadError = null;

    });

    final query = _query;

    final shop = ref.read(shopProvider);

    Result<ShopPageData<Product>> result;

    try {

      result = query.ranked

          ? await (await ref.read(

              feedRankingProvider(widget.store).future,

            )).fetch(shop, widget.store, after: cursor, scope: scope)

          : await shop.catalogue(

              widget.store,

              after: cursor,

              search: query.search.isEmpty ? null : query.search,

              category: query.category,

              scope: scope,

            );

    } on Exception {

      result = const Result.err(NetworkFailure());

    }

    if (!mounted || _nextPage != scope || _query != query) return;

    setState(() {

      _busy = false;

      _loadError = result.failureOrNull;

      if (result.valueOrNull case final page?) {

        _additional.addAll(page.items);

        _next = page.next == cursor ? null : page.next;

        _advanced = true;

      }

    });

  }



  @override

  Widget build(BuildContext context) {

    final strings = context.l10n;

    final selection = widget.selection;

    final provider = _catalogueFirstProvider(_query);

    final categoryReading = ref.watch(

      catalogueCategoriesProvider(widget.store),

    );

    ref.listen(provider, (_, next) {

      final data = next.asData;

      if (data == null) return;

      _nextPage?.cancel();

      _nextPage = null;

      _busy = false;

      _loadError = null;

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

    final categories = categoryReading.value ?? const <ProductCategory>[];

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

    final showWelcome =

        front &&

        _searchController.text.isEmpty &&

        MediaQuery.viewInsetsOf(context).bottom == 0 &&

        MediaQuery.sizeOf(context).height > 560 &&

        MediaQuery.textScalerOf(context).scale(16) <= 21;

    final campaignStore=widget.store;

    final campaigns=front && campaignStore!=null

        ? ref.watch(homeBannersProvider(campaignStore)).asData?.value ?? const <HomeBanner>[]

        : const <HomeBanner>[];

    final art=campaigns.map((c)=>c.url).toList();

    final offers = <Product>[];

    if (front) {

      for (final product in _homeOffers(reading.value?.page.items ?? const <Product>[])) {

        final store = widget.store ?? product.storeId;

        if (store != null &&

            ref.watch(mediaProvider((store, product.version))).value?.isNotEmpty == true) {

          offers.add(product);

        }

        if (offers.length == 6) break;

      }

    }

    final header = Padding(

      padding: EdgeInsets.fromLTRB(16, home ? 2 : 5, 16, home ? 9 : 14),

      child: Column(

        crossAxisAlignment: CrossAxisAlignment.stretch,

        spacing: home ? 3 : 14,

        children: [

          if (home) ...[

            DecoratedBox(

              decoration: BoxDecoration(

                color: context.wcCanvas,

                borderRadius: BorderRadius.circular(16),

              ),

              child: Padding(

                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),

                child: Row(

                  children: [

                    Expanded(

                      child: Align(

                        alignment: AlignmentDirectional.centerStart,

                        child: Column(

                          crossAxisAlignment: CrossAxisAlignment.start,

                          mainAxisSize: MainAxisSize.min,

                          children: [

                            if (context.wcDark)

                              const BrandMark(

                                variant: BrandMarkVariant.horizontal,

                                transparent: true,

                                width: 119,

                              )

                            else

                              Image.asset(

                                'assets/redesign/home-brand-light.png',

                                width: 119,

                                filterQuality: FilterQuality.high,

                                semanticLabel: strings.auroraBrand,

                              ),

                            Text(

                              strings.redesignCloudSupermarket.toUpperCase(),

                              style: TextStyle(

                                color: context.wcInk,

                                fontSize: 9,

                                fontWeight: FontWeight.w600,

                                letterSpacing: 1.5,

                              ),

                            ),

                          ],

                        ),

                      ),

                    ),

                    const ThemeToggle(),

                    IconButton(

                      tooltip: strings.notificationInbox,

                      onPressed: () => context.push('/account/inbox'),

                      icon: Icon(

                        Icons.notifications_none_rounded,

                        color: context.wcInk,

                      ),

                    ),

                    IconButton(

                      tooltip: strings.tabAccount,

                      onPressed: () => context.go('/account'),

                      icon: Icon(

                        Icons.account_circle_outlined,

                        color: context.wcInk,

                        size: 29,

                      ),

                    ),

                  ],

                ),

              ),

            ),

            Row(

              children: [

                Expanded(

                  child: _DeliveryHeader(

                    selection: selection,

                    showNotification: false,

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

            key: const ValueKey('catalogue-search'),

            controller: _searchController,

            maxLength: 100,

            decoration: InputDecoration(

              hintText: home ? strings.redesignSearch : strings.catalogueSearch,

              prefixIcon: const Icon(Icons.search_rounded),

              filled: true,

              fillColor: context.wcSurface,

              counterText: '',

              contentPadding: const EdgeInsets.symmetric(

                vertical: 10,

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

        _nextPage?.cancel();

        _nextPage = null;

        setState(() {

          _showAll = false;

          _lastFetched = null;

          _additional.clear();

          _advanced = false;

          _next = null;

          _busy = false;

          _loadError = null;

        });

      },

      child: Column(

        crossAxisAlignment: CrossAxisAlignment.stretch,

        children: [

          header,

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

                      ..sort(_compareCategories);

                final listed = products;

                final banners = campaigns.isNotEmpty ? campaigns.map((c)=>c.product).toList() : offers.take(offers.length >= 6 ? 3 : offers.length >= 4 ? offers.length - 3 : 1).toList();

                final deals = offers.where((o)=>!banners.any((b)=>b.id==o.id)).take(3).toList();

                final cursor = _advanced ? _next : first.next;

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

                      child: NotificationListener<ScrollUpdateNotification>(

                        onNotification: (notice) {

                          if (notice.depth == 0 &&

                              notice.metrics.axis == Axis.vertical &&

                              notice.metrics.extentAfter < 600 &&

                              cursor != null &&

                              !_busy &&

                              _loadError == null &&

                              !refreshing &&

                              !stale) {

                            final query = _query;

                            WidgetsBinding.instance.addPostFrameCallback((_) {

                              if (mounted &&

                                  _query == query &&

                                  !_busy &&

                                  _loadError == null &&

                                  !ref.read(provider).isLoading &&

                                  ref.read(provider).asData?.value ==

                                      snapshot &&

                                  (_advanced ? _next : first.next) == cursor) {

                                unawaited(_loadMore(cursor));

                              }

                            });

                          }

                          return false;

                        },

                        child: CustomScrollView(

                          physics: const AlwaysScrollableScrollPhysics(),

                          slivers: [

                            SliverPadding(

                              padding: const EdgeInsets.symmetric(

                                horizontal: 16,

                              ),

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

                                      padding: const EdgeInsets.only(

                                        bottom: 12,

                                      ),

                                      child: DeliverySummary(selection.service),

                                    ),

                                  if (widget.store == null && !front)

                                    Padding(

                                      padding: const EdgeInsets.only(

                                        bottom: 12,

                                      ),

                                      child: CustomerNote(

                                        icon:

                                            Icons.store_mall_directory_outlined,

                                        title: strings.redesignAllStoresNote,

                                      ),

                                    ),

                                  if (front) ...[

                                    const SizedBox(height: 4),

                                    if (showWelcome && banners.isNotEmpty)

                                      _Campaigns(banners, widget.store, art, key: ValueKey(art.isEmpty ? banners.map((p) => p.id).join(',') : art.join(',')))

                                    else if (showWelcome)

                                      AuroraHero(firstName: firstName, onPressed: _openAll),

                                    if (roots.isNotEmpty) ...[

                                      Padding(

                                        padding: const EdgeInsets.symmetric(

                                          vertical: 10,

                                        ),

                                        child: Text(

                                          strings.homeCategories,

                                          style: Theme.of(

                                            context,

                                          ).textTheme.titleLarge,

                                        ),

                                      ),

                                      _CategoryShortcuts(categories: roots),

                                      const SizedBox(height: 12),

                                    ],

                                    if (deals.length == 3 && !large && constraints.maxWidth >= 350) ...[

                                      Text(strings.homeDeals, style: Theme.of(context).textTheme.titleLarge),

                                      const SizedBox(height: 10),

                                      SizedBox(height: 222, child: Row(children: [

                                        Expanded(child: _OfferTile(deals.first, widget.store, tone: 0, tall: true)),

                                        const SizedBox(width: 10),

                                        Expanded(child: Column(children: [

                                          Expanded(child: _OfferTile(deals[1], widget.store, tone: 1)),

                                          const SizedBox(height: 10),

                                          Expanded(child: _OfferTile(deals[2], widget.store, tone: 2)),

                                        ])),

                                      ])),

                                      const SizedBox(height: 10),

                                    ],

                                    Row(

                                      children: [

                                        Expanded(

                                          child: Text(

                                            strings.feedForYou,

                                            style: Theme.of(

                                              context,

                                            ).textTheme.titleLarge,

                                          ),

                                        ),

                                        TextButton(

                                          onPressed: _openAll,

                                          child: Text(strings.redesignAll),

                                        ),

                                      ],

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

                                          style: TextStyle(

                                            color: context.wcMuted,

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

                                itemBuilder: (_, index) => _ProductCard(

                                  listed[index],

                                  widget.store,

                                  fromSearch: _search.isNotEmpty,

                                  key: ValueKey((

                                    listed[index].id,

                                    listed[index].storeId,

                                  )),

                                ),

                              ),

                            ),

                            if (cursor != null || _loadError != null)

                              SliverPadding(

                                padding: const EdgeInsets.fromLTRB(

                                  20,

                                  0,

                                  20,

                                  20,

                                ),

                                sliver: SliverToBoxAdapter(

                                  child: Column(

                                    children: [

                                      if (_loadError != null)

                                        Text(failureText(context, _loadError)),

                                      if (cursor != null)

                                        OutlinedButton(

                                          onPressed:

                                              _busy || refreshing || stale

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

                            if (front &&

                                cursor == null &&

                                !_busy &&

                                _loadError == null &&

                                listed.isNotEmpty)

                              SliverToBoxAdapter(

                                child: Padding(

                                  padding: const EdgeInsets.all(24),

                                  child: Center(

                                    child: Text(

                                      strings.feedEnd,

                                      style: TextStyle(color: context.wcMuted),

                                    ),

                                  ),

                                ),

                              ),

                          ],

                        ),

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

  const _DeliveryHeader({this.selection, this.showNotification = true});

  final DeliverySelection? selection;

  final bool showNotification;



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

                    style: TextStyle(color: context.wcMuted, fontSize: 12),

                  ),

                  Row(

                    children: [

                      Icon(

                        Icons.location_on_outlined,

                        color: context.wcPrimary,

                        size: 19,

                      ),

                      const SizedBox(width: 6),

                      Flexible(

                        child: Text(

                          label,

                          style: Theme.of(context).textTheme.titleLarge

                              ?.copyWith(color: context.wcInk, fontSize: 17),

                          maxLines: 2,

                          overflow: TextOverflow.ellipsis,

                        ),

                      ),

                      const SizedBox(width: 4),

                      Icon(

                        Icons.expand_more_rounded,

                        size: 20,

                        color: context.wcInk,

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

              backgroundColor: context.wcSurface,

              side: BorderSide(color: context.wcBorder),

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



int _compareCategories(ProductCategory a, ProductCategory b) {

  final rank = (a.displayOrder ?? (10001 + _categoryRank(a.name))).compareTo(

    b.displayOrder ?? (10001 + _categoryRank(b.name)),

  );

  return rank == 0

      ? a.name.toLowerCase().compareTo(b.name.toLowerCase())

      : rank;

}



IconData _categoryIcon(ProductCategory category) => switch (category.iconKey ??

    _categoryArtwork(category.name) ??

    (RegExp(

          r'stationery|office|adhesive|writing|paper product',

        ).hasMatch(category.name.toLowerCase())

        ? 'stationery'

        : null)) {

  'produce' => Icons.eco_outlined,

  'dairy' => Icons.egg_outlined,

  'pantry' => Icons.kitchen_outlined,

  'snacks' => Icons.cookie_outlined,

  'drinks' => Icons.local_drink_outlined,

  'personal' => Icons.spa_outlined,

  'home' => Icons.home_outlined,

  'stationery' => Icons.edit_note_rounded,

  _ => Icons.shopping_basket_outlined,

};



class _CategoryPicture extends StatelessWidget {

  const _CategoryPicture(this.category);

  final ProductCategory category;



  @override

  Widget build(BuildContext context) {

    final art = _categoryArtwork(category.name);

    final fallback = art == null

        ? Center(

            child: Icon(

              _categoryIcon(category),

              color: CustomerColors.indigo,

              size: 42,

            ),

          )

        : Image.asset(

            'assets/redesign/aurora-$art.webp',

            fit: BoxFit.contain,

            excludeFromSemantics: true,

          );

    final url = category.imageUrl;

    return ClipRRect(

      borderRadius: BorderRadius.circular(13),

      child: ColoredBox(

        color: Colors.white,

        child: Padding(

          padding: const EdgeInsets.all(6),

          child: url == null

              ? fallback

              : Image.network(

                  url.toString(),

                  key: ValueKey('category-image-${category.id}'),

                  fit: BoxFit.contain,

                  cacheWidth: 512,

                  excludeFromSemantics: true,

                  errorBuilder: (_, _, _) => fallback,

                  frameBuilder: (_, child, frame, synchronous) =>

                      synchronous || frame != null ? child : fallback,

                ),

        ),

      ),

    );

  }

}



class _HomeCategoryArtwork extends StatelessWidget {

  const _HomeCategoryArtwork(this.category);

  final ProductCategory category;



  @override

  Widget build(BuildContext context) => Icon(

    _categoryIcon(category),

    key: ValueKey('home-category-symbol-${category.id}'),

    color: context.wcPrimary,

    size: 30,

  );

}



class _CategoryShortcuts extends StatefulWidget {

  const _CategoryShortcuts({required this.categories});

  final Iterable<ProductCategory> categories;



  @override

  State<_CategoryShortcuts> createState() => _CategoryShortcutsState();

}



class _CategoryShortcutsState extends State<_CategoryShortcuts> {

  final _scroll = ScrollController();



  @override

  void dispose() {

    _scroll.dispose();

    super.dispose();

  }



  @override

  Widget build(BuildContext context) => LayoutBuilder(

    builder: (context, constraints) {

      final items = widget.categories.toList();

      final large = MediaQuery.textScalerOf(context).scale(16) > 21;

      final target = large || constraints.maxWidth < 300

          ? 2.3

          : constraints.maxWidth >= 720

          ? 6.5

          : 3.6;

      final visible = items.length < target ? items.length.toDouble() : target;

      if (visible == 0) return const SizedBox.shrink();

      final width = (constraints.maxWidth - 8 * (visible - 1)) / visible;

      final overflow = items.length > target;

      return Scrollbar(

        controller: _scroll,

        thumbVisibility: overflow,

        thickness: 3,

        radius: const Radius.circular(4),

        child: SingleChildScrollView(

          key: const ValueKey('home-category-carousel'),

          controller: _scroll,

          scrollDirection: Axis.horizontal,

          padding: EdgeInsets.only(bottom: overflow ? 12 : 0),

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

                    child: Container(

                      height: large ? 166 : 116,

                      padding: const EdgeInsets.symmetric(

                        horizontal: 4,

                        vertical: 12,

                      ),

                      decoration: BoxDecoration(

                        color: context.wcSurface,

                        border: Border.all(color: context.wcBorder),

                        borderRadius: BorderRadius.circular(16),

                      ),

                      child: Column(

                        mainAxisAlignment: MainAxisAlignment.center,

                        children: [

                          _HomeCategoryArtwork(category),

                          const SizedBox(height: 9),

                          Text(

                            category.name,

                            maxLines: large ? 4 : 3,

                            overflow: TextOverflow.ellipsis,

                            textAlign: TextAlign.center,

                            style: TextStyle(

                              fontSize: large ? 14 : 12,

                              fontWeight: FontWeight.w600,

                              height: 1.2,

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

    final provider = catalogueCategoriesProvider(widget.store);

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

                    child: Text(

                      strings.redesignExplore,

                      style: Theme.of(context).textTheme.headlineMedium,

                    ),

                  ),

                  IconButton(

                    tooltip: MaterialLocalizations.of(

                      context,

                    ).refreshIndicatorSemanticLabel,

                    onPressed: () => ref.invalidate(provider),

                    icon: const Icon(Icons.refresh_rounded),

                  ),

                ],

              ),

              Text(

                strings.redesignExploreBody,

                style: TextStyle(color: context.wcMuted),

              ),

              TextField(

                onChanged: (value) =>

                    setState(() => _search = value.toLowerCase().trim()),

                decoration: InputDecoration(

                  fillColor: context.wcSurface,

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

              visible.sort(_compareCategories);

              if (visible.isEmpty) {

                return EmptyView(message: strings.catalogueEmpty);

              }

              final large = MediaQuery.textScalerOf(context).scale(16) > 21;

              return LayoutBuilder(

                builder: (context, box) {

                  final single = large || box.maxWidth < 340;

                  final width = box.maxWidth - 32;

                  return RefreshIndicator(

                    onRefresh: () async {

                      ref.invalidate(provider);

                      try {

                        await ref.read(provider.future);

                      } on Failure {

                        /* The provider exposes the failure and retry action. */

                      }

                    },

                    child: SingleChildScrollView(

                      physics: const AlwaysScrollableScrollPhysics(),

                      padding: const EdgeInsets.all(16),

                      child: Wrap(

                        spacing: 12,

                        runSpacing: 12,

                        children: [

                          for (final category in visible)

                            SizedBox(

                              width: single ? width : (width - 12) / 2,

                              child: _CategoryTile(

                                category: category,

                                horizontal: single,

                              ),

                            ),

                        ],

                      ),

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



class _CategoryTile extends StatelessWidget {

  const _CategoryTile({required this.category, required this.horizontal});

  final ProductCategory category;

  final bool horizontal;



  @override

  Widget build(BuildContext context) {

    final name = Text(

      category.name,

      maxLines: horizontal ? null : 2,

      overflow: horizontal ? null : TextOverflow.ellipsis,

      style: Theme.of(context).textTheme.titleMedium?.copyWith(

        fontWeight: FontWeight.w700,

        height: 1.25,

      ),

    );

    final arrow = Icon(

      Icons.chevron_right_rounded,

      color: context.wcPrimary,

      size: 20,

    );

    final picture = SizedBox(

      height: horizontal ? 98 : 108,

      width: horizontal ? 100 : double.infinity,

      child: _CategoryPicture(category),

    );

    return Material(

      color: context.wcSurface,

      shape: RoundedRectangleBorder(

        borderRadius: BorderRadius.circular(18),

        side: BorderSide(color: context.wcBorder),

      ),

      clipBehavior: Clip.antiAlias,

      child: InkWell(

        onTap: () => context.push('/categories/${category.id}'),

        child: Padding(

          padding: const EdgeInsets.all(10),

          child: horizontal

              ? Row(

                  children: [

                    picture,

                    const SizedBox(width: 12),

                    Expanded(child: name),

                    arrow,

                  ],

                )

              : Column(

                  crossAxisAlignment: CrossAxisAlignment.stretch,

                  children: [

                    picture,

                    const SizedBox(height: 10),

                    SizedBox(

                      height: 48,

                      child: Row(

                        children: [

                          Expanded(child: name),

                          arrow,

                        ],

                      ),

                    ),

                  ],

                ),

        ),

      ),

    );

  }

}



class _ProductCard extends ConsumerWidget {

  const _ProductCard(

    this.product,

    this.store, {

    this.fromSearch = false,

    super.key,

  });

  final Product product;

  final String? store;

  final bool fromSearch;



  @override

  Widget build(BuildContext context, WidgetRef ref) {

    final strings = context.l10n;

    final itemStore = store ?? product.storeId;

    final tint = context.wcSurface;

    return Card(

      color: tint,

      child: InkWell(

        onTap: () {

          if (itemStore == null) {

            context.push('/delivery');

            return;

          }

          if (fromSearch) {

            ref

                .read(feedInterestsProvider.notifier)

                .record(

                  sku: product.id,

                  category: product.categoryId,

                  weight: 15,

                );

          }

          context.push('/products/$itemStore/${product.id}');

        },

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

                        color: Colors.white,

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

                _comboLabel(context, product) ?? _packSize(product),

                maxLines: 1,

                overflow: TextOverflow.ellipsis,

                style: TextStyle(color: context.wcMuted, fontSize: 12),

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

                            style: TextStyle(

                              decoration: TextDecoration.lineThrough,

                              color: context.wcMuted,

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

                  style: TextStyle(color: context.wcMuted),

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
    this.tint,

    super.key,

  });

  final String? store;

  final Product product;

  final double height;
  final Color? tint;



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

      color: tint ?? Colors.white,

      child: Center(

        child: Icon(

          Icons.inventory_2_outlined,

          color: CustomerColors.indigo,

          size: height * .28,

        ),

      ),

    );

    return SizedBox(

      height: height,

      width: double.infinity,

      child: ColoredBox(

        color: tint ?? Colors.white,

        child: media == null

            ? (reading?.isLoading == true ? loading : placeholder)

            : Image.network(

                media.url.toString(),

                semanticLabel: media.alt,
                  color: tint,
                  colorBlendMode: BlendMode.modulate,

                fit: BoxFit.contain,

                frameBuilder: (_, child, frame, synchronous) =>

                    synchronous || frame != null ? child : loading,

                errorBuilder: (_, _, _) => placeholder,

                filterQuality: FilterQuality.high,

              ),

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

  String? _trackedSku;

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

          if (_trackedSku != product.id) {

            _trackedSku = product.id;

            WidgetsBinding.instance.addPostFrameCallback((_) {

              if (mounted) {

                ref

                    .read(feedInterestsProvider.notifier)

                    .record(

                      sku: product.id,

                      category: product.categoryId,

                      weight: 15,

                    );

              }

            });

          }

          final category = ref

              .watch(catalogueCategoriesProvider(selectedStore))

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

                    borderRadius: BorderRadius.circular(20),

                    child: ColoredBox(

                      color: Colors.white,

                      child: ProductPicture(

                        store: activeStore,

                        product: product,

                        height:

                            MediaQuery.sizeOf(

                              context,

                            ).width.clamp(200.0, 280.0).toDouble() *

                            .85,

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

                        color: context.wcTint,

                        borderRadius: BorderRadius.circular(14),

                      ),

                      child: Padding(

                        padding: const EdgeInsets.symmetric(

                          horizontal: 9,

                          vertical: 4,

                        ),

                        child: Text(

                          category.name,

                          style: TextStyle(

                            color: context.wcPrimary,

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

                style: Theme.of(

                  context,

                ).textTheme.headlineMedium?.copyWith(fontSize: 27),

              ),

              Text(

                [

                  _packSize(product),

                  if (product.comboContents.isEmpty) product.variant,

                  _comboLabel(context, product),

                ].whereType<String>().join(' · '),

                style: TextStyle(color: context.wcMuted),

              ),

              if (product.comboContents.isNotEmpty) ...[

                const SizedBox(height: 12),

                Card(

                  child: Padding(

                    padding: const EdgeInsets.all(12),

                    child: Column(

                      crossAxisAlignment: CrossAxisAlignment.start,

                      children: [

                        Text(

                          context.l10n.comboContents,

                          style: Theme.of(context).textTheme.titleMedium,

                        ),

                        const SizedBox(height: 8),

                        for (final content in product.comboContents)

                          Padding(

                            padding: const EdgeInsets.only(bottom: 4),

                            child: Row(

                              children: [

                                Icon(

                                  Icons.check_circle_outline,

                                  size: 18,

                                  color: context.wcPrimary,

                                ),

                                const SizedBox(width: 8),

                                Expanded(child: Text(content)),

                              ],

                            ),

                          ),

                      ],

                    ),

                  ),

                ),

              ],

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

                      style: TextStyle(

                        color: context.wcMuted,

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

              _SimilarProducts(

                key: ValueKey((

                  activeStore,

                  product.id,

                  ref.watch(customerIdProvider),

                )),

                product: product,

                store: activeStore,

              ),

            ],

            footer: [

              Row(

                children: [

                  DecoratedBox(

                    decoration: BoxDecoration(

                      color: context.wcTint,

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



class _SimilarProducts extends ConsumerStatefulWidget {

  const _SimilarProducts({

    required this.product,

    required this.store,

    super.key,

  });

  final Product product;

  final String store;



  @override

  ConsumerState<_SimilarProducts> createState() => _SimilarProductsState();

}



class _SimilarProductsState extends ConsumerState<_SimilarProducts> {

  final _scroll = ScrollController();

  SimilarFeedSession? _session;

  ReadScope? _scope;

  bool _busy = false;

  Object? _error;



  @override

  void initState() {

    super.initState();

    _scroll.addListener(_nearEnd);

    WidgetsBinding.instance.addPostFrameCallback((_) {

      if (mounted) unawaited(_load());

    });

  }



  @override

  void dispose() {

    _scope?.cancel();

    _scroll.dispose();

    super.dispose();

  }



  void _nearEnd() {

    if (_scroll.hasClients &&

        _scroll.position.extentAfter < 320 &&

        !_busy &&

        _error == null &&

        (_session?.hasMore ?? true)) {

      unawaited(_load());

    }

  }



  void _reset() {

    _scope?.cancel();

    _scope = null;

    setState(() {

      _session = null;

      _busy = false;

      _error = null;

    });

    if (_scroll.hasClients) _scroll.jumpTo(0);

    unawaited(_load());

  }



  Future<void> _load() async {

    if (_busy || _session?.hasMore == false) return;

    final scope = _scope = ReadScope();

    setState(() {

      _busy = true;

      _error = null;

    });

    try {

      final shop = ref.read(shopProvider);

      var session = _session;

      if (session == null) {

        final profile = await ref.read(

          feedRankingProvider(widget.store).future,

        );

        if (!mounted || _scope != scope || scope.isCancelled) return;

        session = SimilarFeedSession((

          store: widget.store,

          category: widget.product.categoryId,

          sku: widget.product.id,

        ), similarRanking(profile, widget.product.categoryId));

        _session = session;

      }

      final result = await session.load(shop, scope);

      if (!mounted || _scope != scope || scope.isCancelled) return;

      setState(() {

        _busy = false;

        _error = result.failureOrNull;

      });

      if (_error == null && session.hasMore && session.products.isEmpty) {

        WidgetsBinding.instance.addPostFrameCallback((_) {

          if (mounted && _scope == scope) unawaited(_load());

        });

      }

    } on Object catch (error) {

      if (!mounted || _scope != scope || scope.isCancelled) return;

      setState(() {

        _busy = false;

        _error = error;

      });

    }

  }



  @override

  Widget build(BuildContext context) {

    ref.watch(feedRankingProvider(widget.store));

    ref.listen(feedSettingsEpochProvider, (_, _) => _reset());

    final products = _session?.products ?? const <Product>[];

    final hasMore = _session?.hasMore ?? true;

    if (products.isEmpty && !_busy && _error == null && !hasMore) {

      return const SizedBox.shrink();

    }

    return Padding(

      padding: const EdgeInsets.only(top: 24, bottom: 8),

      child: Column(

        crossAxisAlignment: CrossAxisAlignment.start,

        children: [

          Text(

            context.l10n.similarProducts,

            style: Theme.of(context).textTheme.titleLarge,

          ),

          const SizedBox(height: 4),

          Text(

            context.l10n.similarProductsBody,

            style: TextStyle(color: context.wcMuted),

          ),

          const SizedBox(height: 12),

          LayoutBuilder(

            builder: (context, constraints) {

              final large = MediaQuery.textScalerOf(context).scale(16) > 21;

              final width = (constraints.maxWidth * (large ? .85 : .44))

                  .clamp(130.0, 235.0)

                  .toDouble();

              final showTail = hasMore || _error != null || _busy;

              return SizedBox(

                height: large ? 398 : 278,

                child: ListView.separated(

                  key: const ValueKey('similar-products-carousel'),

                  controller: _scroll,

                  scrollDirection: Axis.horizontal,

                  itemCount: products.length + (showTail ? 1 : 0),

                  separatorBuilder: (_, _) => const SizedBox(width: 10),

                  itemBuilder: (_, index) {

                    if (index < products.length) {

                      final item = products[index];

                      return SizedBox(

                        width: width,

                        child: _ProductCard(

                          item,

                          widget.store,

                          key: ValueKey(item.id),

                        ),

                      );

                    }

                    return SizedBox(

                      width: width,

                      child: Center(

                        child: _error != null

                            ? OutlinedButton(

                                onPressed: _busy ? null : _load,

                                child: Text(context.l10n.catalogueMore),

                              )

                            : _busy

                            ? const CircularProgressIndicator()

                            : OutlinedButton(

                                onPressed: _load,

                                child: Text(context.l10n.catalogueMore),

                              ),

                      ),

                    );

                  },

                ),

              );

            },

          ),

        ],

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

    final customer = ref.read(customerIdProvider);

    final result = await ref

        .read(cartCommandsProvider)

        .quantity(address, widget.product.id, count);

    if (mounted && result.isOk && ref.read(customerIdProvider) == customer) {

      ref

          .read(feedInterestsProvider.notifier)

          .record(

            sku: widget.product.id,

            category: widget.product.categoryId,

            weight: 20,

          );

    }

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

          side: BorderSide(color: context.wcPrimary),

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
