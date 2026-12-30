part of 'catalogue_pages.dart';

int _columns(BuildContext context, double width) {
  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
  return ((width + 9) / (106 * scale.clamp(1, 3))).floor().clamp(1, 5);
}

class CatalogueGrid extends StatelessWidget {
  const CatalogueGrid({
    required this.products,
    required this.store,
    this.fromSearch = false,
    super.key,
  });
  final List<Product> products;
  final String? store;
  final bool fromSearch;
  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.crossAxisExtent;
      final columns = _columns(context, width);
      final tileWidth = (width - 9 * (columns - 1)) / columns;
      final photoHeight = (tileWidth * 1.12).clamp(110.0, 210.0);
      return SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: 9,
          mainAxisSpacing: 14,
          mainAxisExtent:
              photoHeight + 32 + MediaQuery.textScalerOf(context).scale(102),
        ),
        itemCount: products.length,
        itemBuilder: (_, index) => _CompactProduct(
          key: ValueKey((products[index].id, products[index].storeId)),
          product: products[index],
          store: store,
          neighbors: products,
          photoHeight: photoHeight,
          fromSearch: fromSearch,
        ),
      );
    },
  );
}

class _CompactProduct extends ConsumerWidget {
  const _CompactProduct({
    required this.product,
    required this.store,
    required this.neighbors,
    required this.photoHeight,
    this.fromSearch = false,
    this.cartLabel = false,
    this.reason,
    this.hide,
    super.key,
  });
  final Product product;
  final String? store;
  final List<Product> neighbors;
  final double photoHeight;
  final bool fromSearch;
  final bool cartLabel;
  final String? reason;
  final VoidCallback? hide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final itemStore = store ?? product.storeId;
    final viewer = ref.watch(customerIdProvider);
    final discounted = product.price < product.mrp;
    final pack = _comboLabel(context, product) ?? _packSize(context, product);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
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
          _openQuickView(context, itemStore, product, neighbors);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: photoHeight,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: context.wcBorder.withValues(alpha: .6),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(2, 5, 2, 10),
                        child: ProductPicture(
                          store: itemStore,
                          product: product,
                          height: photoHeight - 15,
                          resolution: 400,
                        ),
                      ),
                    ),
                  ),
                  if (hide != null || viewer != null)
                    PositionedDirectional(
                      end: 0,
                      top: 0,
                      child: Material(
                        color: Colors.white.withValues(alpha: .86),
                        shape: const CircleBorder(),
                        child: SizedBox.square(
                          dimension: 36,
                          child: hide != null
                              ? IconButton(
                                  tooltip: l.pickHide,
                                  onPressed: hide,
                                  icon: const Icon(
                                    LucideIcons.x,
                                    size: 16,
                                    color: CustomerColors.ink,
                                  ),
                                )
                              : _Heart(product, viewer!, photo: true),
                        ),
                      ),
                    ),
                  if (product.available > 0)
                    PositionedDirectional(
                      end: 0,
                      bottom: 0,
                      child: _AddProductButton(
                        product: product,
                        store: itemStore,
                        quantity: 1,
                        shortLabel: true,
                        iconOnly: true,
                        cartLabel: cartLabel,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 6),
              decoration: BoxDecoration(
                color: context.wcTint,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                pack,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: context.wcPrimary,
                ),
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 5,
                children: [
                  Text(
                    compactMoney(product.price),
                    style: CustomerType.price.copyWith(
                      fontSize: 17,
                      height: 1.3,
                      color: context.wcInk,
                    ),
                  ),
                  if (discounted)
                    Text(
                      compactMoney(product.mrp),
                      semanticsLabel: '${l.productMrp} ${money(product.mrp)}',
                      style: TextStyle(
                        fontSize: 12,
                        decoration: TextDecoration.lineThrough,
                        color: context.wcMuted,
                      ),
                    ),
                ],
              ),
            ),
            if (product.available <= 0 || discounted)
              Text(
                product.available <= 0
                    ? l.productUnavailable
                    : l.redesignSave(compactMoney(product.mrp - product.price)),
                style: TextStyle(
                  color: product.available <= 0
                      ? context.wcMuted
                      : context.wcMintInk,
                  fontSize: 12,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            const SizedBox(height: 4),
            Text(
              l.productLabel(product.name),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                height: 1.26,
                fontWeight: FontWeight.w700,
                color: context.wcInk,
              ),
            ),
            if (reason != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  reason!,
                  style: TextStyle(fontSize: 11, color: context.wcPrimary),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

void _openQuickView(
  BuildContext context,
  String store,
  Product product,
  List<Product> products,
) {
  FocusScope.of(context).unfocus();

  final reduced =
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context);
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: const Color(0xaa17142a),
    transitionDuration: reduced
        ? Duration.zero
        : const Duration(milliseconds: 200),
    pageBuilder: (_, _, _) => _QuickView(store, product, products),
  );
}

// Supplement short shelves with the store's own category results. Keep the
// original listing usable if the request fails or the user is offline.
final _categoryCandidates = FutureProvider.autoDispose
    .family<List<Product>, (String, String)>((ref, key) async {
      final scope = ReadScope();
      ref.onDispose(scope.cancel);
      final shop = ref.watch(shopProvider);
      final items = <Product>[];
      String? after;
      for (var page = 0; page < 3; page++) {
        final response = await shop.catalogue(
          key.$1,
          category: key.$2,
          after: after,
          scope: scope,
        );
        final result = response.valueOrNull;
        if (scope.isCancelled || result == null) break;
        items.addAll(result.items);
        if (result.next == null || result.next == after) break;
        after = result.next;
      }
      return items;
    }, retry: (_, _) => null);

class _QuickView extends ConsumerStatefulWidget {
  const _QuickView(this.store, this.original, this.products);
  final String store;
  final Product original;
  final List<Product> products;
  @override
  ConsumerState<_QuickView> createState() => _QuickViewState();
}

class _QuickViewState extends ConsumerState<_QuickView> {
  List<Product>? frozen;
  int index = 0;
  bool expanded = false;
  double pull = 0;
  bool handleScroll(ScrollNotification event) {
    if (!expanded || event.depth != 0 || event.metrics.axis != Axis.vertical) {
      return false;
    }
    if (event is ScrollStartNotification) pull = 0;
    if (event is OverscrollNotification &&
        event.dragDetails != null &&
        event.overscroll < 0) {
      pull -= event.overscroll;
    }
    if (event is ScrollUpdateNotification && event.dragDetails != null) {
      pull = (event.metrics.minScrollExtent - event.metrics.pixels).clamp(
        0,
        120,
      );
    }
    if (pull > 70) {
      pull = 0;
      setState(() => expanded = false);
    }
    return false;
  }

  void expand() => setState(() => expanded = true);
  void close() => Navigator.of(context).pop();
  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(feedInterestsProvider).value;
    final ranking = ref.watch(feedRankingProvider(widget.store)).value;
    final extra = ref
        .watch(_categoryCandidates((widget.store, widget.original.categoryId)))
        .value;
    final products =
        frozen ??
        relatedProducts(
          widget.original,
          [...?extra, ...widget.products],
          widget.store,
          preferences: profile?.enabled == true
              ? ranking?.skus ?? profile!.skus
              : const {},
          hidden: profile?.hidden ?? const {},
        );
    final product = products[index];
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final full =
        expanded ||
        MediaQuery.sizeOf(context).height -
                MediaQuery.paddingOf(context).vertical <
            590 ||
        MediaQuery.textScalerOf(context).scale(16) > 21;
    // In full view the page paints behind the system bars and protects its
    // controls with its own SafeArea. Only the preview needs outer insets.
    return SafeArea(
      top: !full,
      bottom: !full,
      left: !full,
      right: !full,
      child: Builder(
        builder: (context) {
          final rail = products.length > 1;
          final gap = rail ? 112.0 : 20.0;
          return Stack(
            children: [
              if (!full && rail)
                Positioned(
                  bottom: 2,
                  left: 0,
                  right: 0,
                  height: 106,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Listener(
                        onPointerDown: (_) => frozen ??= products,
                        child: _ProductArc(
                          store: widget.store,
                          products: products,
                          selected: index,
                          onExpand: expand,
                          onSelected: (i) => setState(() {
                            frozen ??= products;
                            index = i;
                          }),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned.fill(
                key: const ValueKey('quick-product-panel'),
                child: AnimatedPadding(
                  duration: reduced
                      ? Duration.zero
                      : const Duration(milliseconds: 230),
                  curve: Curves.easeOutCubic,
                  padding: full
                      ? EdgeInsets.zero
                      : EdgeInsets.fromLTRB(14, 18, 14, gap),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: full ? double.infinity : 540,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(full ? 0 : 24),
                        child: NotificationListener<ScrollNotification>(
                          onNotification: handleScroll,
                          child: ProductPage(
                            key: ValueKey(product.id),
                            store: widget.store,
                            sku: product.id,
                            candidates: products,
                            onExpand: full ? null : expand,
                            onClose: close,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ProductArc extends StatefulWidget {
  const _ProductArc({
    required this.store,
    required this.products,
    required this.selected,
    required this.onExpand,
    required this.onSelected,
  });
  final String store;
  final List<Product> products;
  final int selected;
  final VoidCallback onExpand;
  final ValueChanged<int> onSelected;

  @override
  State<_ProductArc> createState() => _ProductArcState();
}

class _ProductArcState extends State<_ProductArc> {
  double verticalDrag = 0;
  late final controller = PageController(
    initialPage: widget.selected,
    viewportFraction: .196,
    keepPage: false,
  );

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void choose(int page) {
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)) {
      controller.jumpToPage(page);
    } else {
      controller.animateToPage(
        page,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollEndNotification>(
      onNotification: (event) {
        if (event.depth == 0 && controller.hasClients) {
          final selected = controller.page!.round().clamp(
            0,
            widget.products.length - 1,
          );
          if (selected != widget.selected) widget.onSelected(selected);
        }
        return false;
      },
      child: GestureDetector(
        onVerticalDragStart: (_) => verticalDrag = 0,
        onVerticalDragUpdate: (drag) => verticalDrag += drag.primaryDelta ?? 0,
        onVerticalDragEnd: (drag) {
          if (verticalDrag < -38 || (drag.primaryVelocity ?? 0) < -150) {
            widget.onExpand();
          }
        },
        child: PageView.builder(
          key: const ValueKey('product-arc'),
          controller: controller,
          physics: const ClampingScrollPhysics(),
          itemCount: widget.products.length,
          itemBuilder: (context, i) {
            final item = widget.products[i];
            return AnimatedBuilder(
              animation: controller,
              child: ClipOval(
                child: ColoredBox(
                  color: Colors.white,
                  child: ProductPicture(
                    store: widget.store,
                    product: item,
                    height: 68,
                    resolution: 200,
                  ),
                ),
              ),
              builder: (context, child) {
                final current =
                    controller.hasClients &&
                        controller.position.hasContentDimensions
                    ? controller.page!
                    : controller.initialPage.toDouble();
                final distance = (i - current).abs().clamp(0.0, 3.0);
                final focus = (1 - distance).clamp(0.0, 1.0);
                final slot =
                    controller.position.viewportDimension *
                    controller.viewportFraction;
                final size = (74 - distance.clamp(0.0, 2.0) * 11).clamp(
                  0.0,
                  slot,
                );
                final drop = distance * (5 + distance * 3);
                return Center(
                  child: Transform.translate(
                    offset: Offset(0, -8 + drop),
                    child: Semantics(
                      button: true,
                      selected: distance < .5,
                      label: context.l10n.productLabel(item.name),
                      child: GestureDetector(
                        key: ValueKey('preview-${item.id}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: i == widget.selected
                            ? widget.onExpand
                            : () => choose(i),
                        child: Container(
                          width: size,
                          height: size,
                          padding: EdgeInsets.all(3 * focus),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x4420163a),
                                blurRadius: 7,
                                offset: Offset(0, 3),
                              ),
                            ],
                            border: Border.all(
                              color: Colors.white.withValues(alpha: focus),
                              width: 2.5 * focus,
                            ),
                          ),
                          child: Opacity(
                            opacity: 1 - .1 * distance,
                            child: child,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _QuickBody extends StatelessWidget {
  const _QuickBody({
    required this.info,
    required this.gallery,
    required this.purchase,
    required this.expand,
    required this.close,
  });
  final _ProductInfo info;
  final Widget gallery;
  final Widget purchase;
  final VoidCallback expand;
  final VoidCallback close;

  @override
  Widget build(BuildContext context) {
    var distance = 0.0;
    final p = info.product;
    final l = info.l;
    return Listener(
      onPointerSignal: (event) {
        if (event is PointerScrollEvent && event.scrollDelta.dy > 0) expand();
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (_) => distance = 0,
        onVerticalDragUpdate: (d) => distance += d.primaryDelta ?? 0,
        onVerticalDragEnd: (d) {
          final speed = d.primaryVelocity ?? 0;
          if (speed > 150 || distance > 38) {
            close();
          } else if (speed < -150 || distance < -38) {
            expand();
          }
        },
        child: Column(
          children: [
            Expanded(child: gallery),
            Container(
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.wcSurface,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (p.brand.isNotEmpty)
                    Text(
                      p.brand.toUpperCase(),
                      style: TextStyle(
                        color: context.wcPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  const SizedBox(height: 5),
                  Text(
                    l.productLabel(p.name),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      info.pack,
                      _comboLabel(context, p),
                      if (p.available <= 0) l.productUnavailable,
                    ].whereType<String>().join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.wcMuted),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Text(
                        compactMoney(p.price),
                        style: CustomerType.price.copyWith(fontSize: 22),
                      ),
                      if (p.mrp > p.price) ...[
                        Text(
                          compactMoney(p.mrp),
                          style: TextStyle(
                            color: context.wcMuted,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                        _SavingsPill(p.mrp - p.price),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            TextButton.icon(
              key: const ValueKey('expand-product'),
              onPressed: expand,
              icon: const Icon(LucideIcons.chevronUp, size: 18),
              label: Text(l.productSwipeUp),
            ),
            ColoredBox(
              color: context.wcSurface,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: purchase,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
