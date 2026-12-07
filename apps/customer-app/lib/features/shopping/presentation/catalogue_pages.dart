import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';
import 'package:white_cloud_customer/core/utils/read_scope.dart';
import 'package:white_cloud_customer/core/widgets/brand_mark.dart';
import 'package:white_cloud_customer/core/widgets/empty_view.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/address_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

class CataloguePage extends ConsumerWidget {
  const CataloguePage({this.categories = false, super.key});
  final bool categories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.l10n;
    return ShopPage(
      title: categories ? strings.tabCategories : strings.catalogueHeading,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: BrandMetrics.spacingMd),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: const BrandMark(variant: BrandMarkVariant.symbol, width: 32),
          ),
        ),
      ],
      child: ShopAsync(
        ref.watch(resolvedDeliveryProvider),
        retry: () => ref.invalidate(resolvedDeliveryProvider),
        builder: (selection) {
          final store = selection?.service.storeId;
          if (store == null || selection == null) {
            return EmptyView(
              message: strings.chooseDelivery,
              icon: Icons.location_on_outlined,
              actionLabel: strings.chooseAddress,
              onAction: () => context.push('/delivery'),
            );
          }
          return _CatalogueList(
            key: ValueKey(store),
            store: store,
            selection: selection,
            categories: categories,
          );
        },
      ),
    );
  }
}

typedef _CatalogueSnapshot = ({ShopPageData<Product> page, DateTime at});

final _catalogueFirstProvider = FutureProvider.autoDispose
    .family<_CatalogueSnapshot, String>((ref, store) async {
      final scope = ReadScope();
      ref.onDispose(scope.cancel);
      final page = requireResult(
        await ref.watch(shopProvider).catalogue(store, scope: scope),
      );
      return (page: page, at: DateTime.now());
    }, retry: (_, _) => null);

class _CatalogueList extends ConsumerStatefulWidget {
  const _CatalogueList({
    required this.store,
    required this.selection,
    required this.categories,
    super.key,
  });
  final String store;
  final DeliverySelection selection;
  final bool categories;

  @override
  ConsumerState<_CatalogueList> createState() => _CatalogueListState();
}

class _CatalogueListState extends ConsumerState<_CatalogueList> {
  String _search = '';
  String? _brand;
  String? _next;
  bool _advanced = false;
  _CatalogueSnapshot? _lastFetched;
  final _additional = <Product>[];
  Object? _loadError;
  bool _busy = false;
  ReadScope? _nextPage;

  @override
  void dispose() {
    _nextPage?.cancel();
    super.dispose();
  }

  void _retry() {
    _lastFetched =
        ref.read(_catalogueFirstProvider(widget.store)).asData?.value ??
        _lastFetched;
    _nextPage?.cancel();
    _nextPage = null;
    setState(() {
      _loadError = null;
      _busy = false;
    });
    ref.invalidate(_catalogueFirstProvider(widget.store));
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
        .catalogue(widget.store, after: cursor, scope: scope);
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
    final provider = _catalogueFirstProvider(widget.store);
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
        reading.error is NetworkFailure &&
        previous != null &&
        DateTime.now().difference(previous.at) < const Duration(minutes: 10);
    return ShopAsync(
      stale || refreshing ? AsyncData(previous) : reading,
      retry: _retry,
      builder: (snapshot) {
        final first = snapshot.page;
        final all = {
          for (final product in [...first.items, ..._additional])
            product.id: product,
        }.values;
        final brands =
            all
                .map((product) => product.brand)
                .where((brand) => brand.isNotEmpty)
                .toSet()
                .toList()
              ..sort();
        final filtered = all.where((product) {
          final text =
              '${product.name} ${product.brand} ${product.variant ?? ''}'
                  .toLowerCase();
          return (_brand == null || product.brand == _brand) &&
              text.contains(_search);
        }).toList();
        final cursor = _advanced ? _next : first.next;
        return LayoutBuilder(
          builder: (context, constraints) {
            final largeText = MediaQuery.textScalerOf(context).scale(16) > 21;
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
                    padding: const EdgeInsets.fromLTRB(
                      BrandMetrics.spacingMd,
                      0,
                      BrandMetrics.spacingMd,
                      BrandMetrics.spacingMd,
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
                        Card(
                          color: BrandColors.lavender,
                          child: ListTile(
                            leading: const Icon(Icons.location_on_outlined),
                            title: Text(strings.shopDeliverTo),
                            subtitle: Text(
                              selection.address?.fields.label ??
                                  selection.postalCode,
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push('/delivery'),
                          ),
                        ),
                        if (!selection.service.isOpen ||
                            !selection.service.hasCapacity)
                          DeliverySummary(selection.service),
                        const SizedBox(height: BrandMetrics.spacingMd),
                        TextField(
                          decoration: InputDecoration(
                            labelText: strings.catalogueSearch,
                            prefixIcon: const Icon(Icons.search),
                          ),
                          onChanged: (value) => setState(
                            () => _search = value.trim().toLowerCase(),
                          ),
                        ),
                        if (widget.categories && brands.isNotEmpty) ...[
                          const SizedBox(height: BrandMetrics.spacingMd),
                          Text(
                            strings.catalogueBrands,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Wrap(
                            spacing: BrandMetrics.spacingSm,
                            children: [
                              ChoiceChip(
                                label: Text(strings.catalogueAll),
                                selected: _brand == null,
                                onSelected: (_) =>
                                    setState(() => _brand = null),
                              ),
                              for (final brand in brands)
                                ChoiceChip(
                                  label: Text(brand),
                                  selected: _brand == brand,
                                  onSelected: (_) =>
                                      setState(() => _brand = brand),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (filtered.isEmpty)
                    SliverToBoxAdapter(
                      child: EmptyView(message: strings.catalogueEmpty),
                    )
                  else if (largeText || constraints.maxWidth < 350)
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
                  else
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: BrandMetrics.spacingMd,
                      ),
                      sliver: SliverGrid.builder(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 271,
                              mainAxisExtent: 265,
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
                      padding: const EdgeInsets.all(BrandMetrics.spacingMd),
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
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard(this.product, this.store);
  final Product product;
  final String store;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => context.push('/products/$store/${product.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ProductPicture(store: store, product: product, height: 107),
          Padding(
            padding: const EdgeInsets.all(BrandMetrics.spacingSm),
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
                  '${product.netQuantity} ${product.unit}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: BrandMetrics.spacingXs),
                Text(
                  money(product.price),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (product.price < product.mrp)
                  Text(
                    '${context.l10n.productMrp} ${money(product.mrp)}',
                    style: const TextStyle(
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                if (product.available <= 0)
                  Text(context.l10n.productUnavailable),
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
  (String, int)? _pendingQuantity;
  bool _busy = false;
  Object? _error;

  Future<void> _add() async {
    if (_busy) return;
    if (ref.read(customerIdProvider) == null) {
      final source = '/products/${widget.store}/${widget.sku}';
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
        .where((line) => line.sku == widget.sku)
        .firstOrNull;
    final pending = _pendingQuantity;
    final count = pending?.$1 == address.id
        ? pending!.$2
        : (existing?.quantity ?? 0) + _quantity;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(cartCommandsProvider)
        .quantity(address, widget.sku, count);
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
    if (result.isOk) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.productAdded)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final key = (widget.store, widget.sku);
    final delivery = ref.watch(resolvedDeliveryProvider);
    final cart = ref.watch(cartProvider);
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
              ProductPicture(
                store: widget.store,
                product: product,
                height: 225,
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
              Text(
                '${strings.productNetQuantity} · ${product.netQuantity} ${product.unit}',
              ),
              const SizedBox(height: BrandMetrics.spacingSm),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      money(product.price),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  if (product.price < product.mrp)
                    Text('${strings.productMrp} ${money(product.mrp)}'),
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
              Row(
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
              if (_error != null) Text(failureText(context, _error)),
              FilledButton(
                onPressed:
                    _busy ||
                        delivery.isLoading ||
                        cart.isLoading ||
                        product.available < _quantity
                    ? null
                    : _add,
                child: Text(strings.productAdd),
              ),
              const SizedBox(height: BrandMetrics.spacingLg),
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
