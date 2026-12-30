part of 'catalogue_pages.dart';

class _GalleryAction extends StatelessWidget {
  const _GalleryAction(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context) => Material(
    shape: const CircleBorder(),
    color: context.wcSurface,
    shadowColor: const Color(0x4426216a),
    elevation: 5,
    child: SizedBox.square(dimension: 42, child: child),
  );
}

Future<void> _shareProduct(BuildContext context, _ProductInfo info) async {
  try {
    await const MethodChannel('white_cloud/product').invokeMethod<void>(
      'share',
      '${info.l.auroraBrand} · ${info.l.productLabel(info.product.name)}\n${info.pack} · ${compactMoney(info.product.price)}',
    );
  } on PlatformException {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showTransientMessage(Text(info.l.errorUnknown));
    }
  }
}

class _ProductInfo {
  _ProductInfo(this.product, this.l, this.pack, this.category);
  final String? category;
  final Product product;
  final AppLocalizations l;
  final String pack;

  String? captured(String key) {
    final field = product.declarations[key];
    final text = field?.value?.trim();
    return field?.state == 'CAPTURED' && text != null && text.isNotEmpty
        ? l.factLabel(text)
        : null;
  }

  Map<String, String> get keyFacts => {
    l.productNetQuantity: pack,
    l.productClassification: ?captured('veg_non_veg'),
    l.productServing: ?captured('serving_size'),
    l.productOrigin: ?captured('country_of_origin'),
    if (product.brand.trim().isNotEmpty) l.productBrand: product.brand,
    if (product.comboContents.isNotEmpty)
      l.comboContents: product.comboContents.join('\n'),
  };

  Map<String, Map<String, String>> get sections => {
    l.productKeyInfo: keyFacts,
    l.redesignIngredients: {
      l.productIngredients: ?captured('ingredients'),
      l.productAllergens:
          captured('allergens') ??
          (product.declarations['allergens']?.state == 'NOT_DECLARED'
              ? l.productNotDeclared
              : l.productUnknownAllergens),
      l.productMayContain: ?captured('may_contain'),
    },
    l.redesignNutrition: {
      l.productNutritionBasis: ?captured('nutrition_basis'),
      l.productNutrition: ?captured('nutrition'),
    },
    l.redesignStorage: {
      for (final entry in {
        'storage_instructions': l.productStorage,
        'manufacturer': l.productMaker,
        'importer': l.productImporter,
        'consumer_care': l.productCare,
        'fssai': l.productFssai,
      }.entries)
        entry.value: ?captured(entry.key),
    },
  };
}

class _Highlights extends StatelessWidget {
  const _Highlights(this.info, {this.onDetails});
  final _ProductInfo info;
  final VoidCallback? onDetails;
  @override
  Widget build(BuildContext context) {
    final sheet = onDetails == null;
    final icons = {
      info.l.productNetQuantity: LucideIcons.package,
      info.l.productOrigin: LucideIcons.globe,
      info.l.productClassification: LucideIcons.leaf,
      info.l.productServing: LucideIcons.utensils,
      info.l.productBrand: LucideIcons.tag,
    };
    final facts = info.keyFacts.entries
        .where(
          (e) =>
              e.key != info.l.comboContents &&
              (sheet || e.key != info.l.productBrand || e.value.length <= 9) &&
              e.value.length <= 35,
        )
        .take(3);
    return LayoutBuilder(
      builder: (context, box) {
        final columns =
            MediaQuery.textScalerOf(context).scale(16) > 21 ||
                box.maxWidth < 335
            ? 2
            : !sheet && box.maxWidth >= 360
            ? 4
            : 3;
        final count = (facts.length + (sheet ? 0 : 1)).clamp(1, columns);
        final width = (box.maxWidth - 8 * (count - 1)) / count;
        final tiles = <Widget>[
          for (final entry in facts.take(sheet ? 3 : count - 1))
            Container(
              width: width,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              decoration: BoxDecoration(
                color: sheet ? context.wcTint : context.wcSurface,
                boxShadow: sheet
                    ? null
                    : const [
                        BoxShadow(
                          color: Color(0x1926216a),
                          blurRadius: 14,
                          offset: Offset(0, 5),
                        ),
                      ],
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  if (sheet && width >= 108) ...[
                    Icon(icons[entry.key], size: 18, color: context.wcPrimary),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.key,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.wcMuted,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          entry.value,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (!sheet)
            SizedBox(
              width: width,
              child: TextButton(
                style: TextButton.styleFrom(
                  backgroundColor: context.wcTint,
                  side: BorderSide(
                    color: context.wcPrimary.withValues(alpha: .18),
                  ),
                  minimumSize: const Size(0, 50),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: onDetails,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        info.l.productViewDetails,
                        style: TextStyle(
                          color: context.wcPrimary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Icon(
                      LucideIcons.chevronRight,
                      size: 16,
                      color: context.wcPrimary,
                    ),
                  ],
                ),
              ),
            ),
        ];
        if (sheet && tiles.length > count) {
          return Wrap(spacing: 8, runSpacing: 8, children: tiles);
        }
        return IntrinsicHeight(
          child: Row(
            spacing: 8,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: tiles,
          ),
        );
      },
    );
  }
}

class _ProductSummary extends StatelessWidget {
  const _ProductSummary(this.info, this.open, this.viewer);
  final String? viewer;
  final _ProductInfo info;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final p = info.product;
    final l = info.l;
    final brand = p.brand.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: EdgeInsets.zero,
          color: context.wcSurface,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (brand.isNotEmpty)
                      Text(
                        brand.toUpperCase(),
                        style: TextStyle(
                          color: context.wcPrimary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    if (p.available <= 0)
                      StatusPill(l.productUnavailable, warning: true),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  l.productLabel(p.name),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 21,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    info.pack,

                    _comboLabel(context, p),
                  ].whereType<String>().join(' · '),
                  style: TextStyle(color: context.wcMuted),
                ),
                if (p.comboContents.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    l.comboContents,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final item in p.comboContents) Text('• $item'),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      compactMoney(p.price),
                      style: CustomerType.price.copyWith(
                        fontSize: 27,
                        color: context.wcInk,
                      ),
                    ),
                    if (p.mrp > p.price) ...[
                      Text(
                        '${l.productMrp} ${compactMoney(p.mrp)}',
                        style: TextStyle(
                          color: context.wcMuted,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                      _SavingsPill(p.mrp - p.price),
                    ],
                  ],
                ),
                const Divider(height: 14),
                ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(LucideIcons.fileText),
                  title: Text(
                    l.productDeclarations,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  trailing: const Icon(LucideIcons.chevronRight),
                  onTap: open,
                ),
              ],
            ),
          ),
        ),
        if (brand.isNotEmpty) ...[
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            color: context.wcSurface,
            child: ListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              leading: const Icon(LucideIcons.shoppingBag),
              title: Text(
                '${l.productMoreFrom} $brand',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              trailing: const Icon(LucideIcons.chevronRight),
              onTap: () => context.go(
                Uri(path: '/', queryParameters: {'search': brand}).toString(),
              ),
            ),
          ),
        ],
        if (viewer != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              icon: const Icon(LucideIcons.listPlus, size: 18),
              label: Text(l.saveToList),
              onPressed: () => _pickList(context, viewer!, p),
            ),
          ),
      ],
    );
  }
}

Future<void> _showProductInfo(
  BuildContext context,
  _ProductInfo info,
  String store,
  Widget purchase,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: context.wcSurface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
  ),
  builder: (context) => FractionallySizedBox(
    heightFactor: .8,
    child: SafeArea(
      top: false,
      child: Column(
        children: [
          Container(
            width: 42,
            height: 4,
            margin: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: context.wcBorder,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: 16,
              end: 6,
              bottom: 10,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 54,
                  child: Consumer(
                    builder: (_, ref, _) => _ProductPhoto(
                      media: ref
                          .watch(mediaProvider((store, info.product.version)))
                          .value
                          ?.firstOrNull,
                      height: 54,
                      resolution: 200,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        info.l.productLabel(info.product.name),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      if (info.category != null || info.product.variant != null)
                        Text(
                          [
                            if (info.category != null)
                              info.l.categoryLabel(info.category!),
                            if (info.product.variant != null &&
                                info.product.comboContents.isEmpty)
                              info.l.factLabel(info.product.variant!),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.wcMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                const CloseButton(),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: CustomerActionLayout(
              compactFooter: true,
              bodyPadding: const EdgeInsets.all(16),
              body: [
                Text(
                  info.l.productHighlights,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                _Highlights(info),
                const SizedBox(height: 18),
                for (final section in info.sections.entries)
                  if (section.value.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Material(
                        color: context.wcSurface,
                        borderRadius: BorderRadius.circular(16),
                        clipBehavior: Clip.antiAlias,
                        child: ExpansionTile(
                          backgroundColor: context.wcCanvas,
                          collapsedBackgroundColor: context.wcSurface,
                          initiallyExpanded:
                              section.key == info.l.productKeyInfo,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          collapsedShape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: context.wcBorder),
                          ),
                          title: Text(
                            section.key,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            16,
                            0,
                            16,
                            12,
                          ),
                          children: [
                            const Divider(),
                            for (final entry in section.value.entries)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 7,
                                ),
                                child: LayoutBuilder(
                                  builder: (context, box) {
                                    final label = Text(
                                      entry.key,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    );
                                    final value = Text(
                                      entry.value,
                                      style: TextStyle(color: context.wcMuted),
                                    );
                                    if (box.maxWidth < 270 ||
                                        entry.value.length > 60 ||
                                        MediaQuery.textScalerOf(
                                              context,
                                            ).scale(16) >
                                            20) {
                                      return SizedBox(
                                        width: double.infinity,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          spacing: 4,
                                          children: [label, value],
                                        ),
                                      );
                                    }
                                    return Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(flex: 4, child: label),
                                        const SizedBox(width: 10),
                                        Expanded(flex: 6, child: value),
                                      ],
                                    );
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
              ],
              footer: [purchase],
            ),
          ),
        ],
      ),
    ),
  ),
);

class _PurchaseBar extends ConsumerWidget {
  const _PurchaseBar(this.product, this.activeStore, this.quantity);
  final Product product;
  final String? activeStore;
  final ValueNotifier<int> quantity;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.l10n;
    final cart = ref.watch(cartProvider);
    final delivery = ref.watch(resolvedDeliveryProvider);
    final address = delivery.value?.address;
    final basket = cart.value;
    final line = basket?.lines
        .where((item) => item.sku == product.id)
        .firstOrNull;
    if (basket != null &&
        line != null &&
        address != null &&
        basket.addressId == address.id &&
        basket.storeId == activeStore &&
        delivery.value?.service.storeId == activeStore) {
      return _CartQuantity(
        product: product,
        count: line.quantity,
        address: address,
        enabled:
            !cart.isLoading &&
            !delivery.isLoading &&
            basket.pendingOrderId == null,
      );
    }
    return ValueListenableBuilder<int>(
      valueListenable: quantity,
      builder: (_, count, _) => Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  compactMoney(product.price * count),
                  style: CustomerType.price.copyWith(fontSize: 20),
                ),
                Text(
                  [
                    if (count > 1) '$count ×',
                    _packSize(context, product),
                  ].join(' '),
                  style: TextStyle(color: context.wcMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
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
                  onPressed: count > 1 ? () => quantity.value-- : null,
                  icon: const Icon(Icons.remove, size: 18),
                ),
                Text(
                  '$count',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                IconButton(
                  tooltip: strings.productIncrease,
                  onPressed: count < product.available
                      ? () => quantity.value++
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
              quantity: count,
            ),
          ),
        ],
      ),
    );
  }
}

class _CartQuantity extends ConsumerStatefulWidget {
  const _CartQuantity({
    required this.product,
    required this.count,
    required this.address,
    required this.enabled,
  });
  final Product product;
  final int count;
  final Address address;
  final bool enabled;
  @override
  ConsumerState<_CartQuantity> createState() => _CartQuantityState();
}

class _CartQuantityState extends ConsumerState<_CartQuantity> {
  bool busy = false;
  Failure? error;
  Future<void> change(int delta) async {
    if (busy || !widget.enabled) return;
    setState(() {
      busy = true;
      error = null;
    });
    final result = await ref
        .read(cartCommandsProvider)
        .quantity(widget.address, widget.product.id, widget.count + delta);
    if (!mounted) return;
    setState(() {
      busy = false;
      error = result.failureOrNull;
    });
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled && !busy;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (error != null) Text(failureText(context, error)),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    compactMoney(widget.product.price),
                    style: CustomerType.price.copyWith(fontSize: 21),
                  ),
                  Text(
                    _packSize(context, widget.product),
                    style: TextStyle(color: context.wcMuted, fontSize: 13),
                  ),
                ],
              ),
            ),
            Material(
              color: CustomerColors.indigo,
              borderRadius: BorderRadius.circular(12),
              child: IconTheme(
                data: const IconThemeData(color: Colors.white),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: context.l10n.productDecrease,
                      color: Colors.white,
                      disabledColor: Colors.white54,
                      onPressed: enabled ? () => change(-1) : null,
                      icon: const Icon(Icons.remove),
                    ),
                    SizedBox(
                      width: 44,
                      child: Center(
                        child: Text(
                          '${widget.count}',
                          style: const TextStyle(
                            fontSize: 17,
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: context.l10n.productIncrease,
                      color: Colors.white,
                      disabledColor: Colors.white54,
                      onPressed:
                          enabled && widget.count < widget.product.available
                          ? () => change(1)
                          : null,
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
