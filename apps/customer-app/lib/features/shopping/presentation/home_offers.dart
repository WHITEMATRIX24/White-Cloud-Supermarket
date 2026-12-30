part of 'catalogue_pages.dart';

List<Product> _homeOffers(List<Product> items) {
  final offers = items
      .where((p) => p.available > 0 && p.price > 0 && p.mrp > p.price)
      .toList();
  int priority(Product p) => p.productType == 'PROMOTIONAL_COMBO'
      ? 2
      : p.productType == 'STANDARD'
      ? 0
      : 1;
  offers.sort((a, b) {
    final rank = priority(b).compareTo(priority(a));
    return rank != 0 ? rank : (a.price * b.mrp).compareTo(b.price * a.mrp);
  });
  return offers;
}

class _Campaigns extends StatefulWidget {
  const _Campaigns(this.items, this.store, this.art, {super.key});
  final List<Product> items;
  final List<Uri> art;
  final String? store;
  @override
  State<_Campaigns> createState() => _CampaignsState();
}

class _CampaignsState extends State<_Campaigns> {
  final controller = PageController();
  Timer? timer;
  int index = 0;
  bool paused = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    timer?.cancel();
    if (widget.items.length > 1 &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.accessibleNavigationOf(context)) {
      timer = Timer.periodic(const Duration(seconds: 7), (_) {
        if (paused ||
            !controller.hasClients ||
            controller.position.isScrollingNotifier.value ||
            ModalRoute.of(context)?.isCurrent != true ||
            !TickerMode.valuesOf(context).enabled) {
          return;
        }
        unawaited(
          controller.animateToPage(
            (index + 1) % widget.items.length,
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
          ),
        );
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.items.length;
    return Column(
      children: [
        SizedBox(
          height: MediaQuery.textScalerOf(context).scale(16) > 18 ? 228 : 194,
          child: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  onPointerDown: (_) {
                    setState(() => paused = true);
                  },
                  child: PageView.builder(
                    controller: controller,
                    itemCount: n,
                    onPageChanged: (i) => setState(() => index = i),
                    itemBuilder: (context, i) {
                      final tile = _OfferTile(
                        widget.items[i],
                        widget.store,
                        neighbors: widget.items,
                        hero: true,
                        art: widget.art.isEmpty ? null : widget.art[i],
                        tone: i,
                      );
                      if (MediaQuery.disableAnimationsOf(context) ||
                          MediaQuery.accessibleNavigationOf(context)) {
                        return tile;
                      }
                      return AnimatedBuilder(
                        animation: controller,
                        child: tile,
                        builder: (_, child) {
                          final page =
                              controller.hasClients &&
                                  controller.position.hasContentDimensions
                              ? controller.page ?? index.toDouble()
                              : index.toDouble();
                          final distance = (page - i).abs().clamp(0.0, 1.0);
                          return Transform.scale(
                            scale: 1 - .055 * distance,
                            child: child,
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
              if (n > 1)
                Positioned(
                  right: 5,
                  bottom: 4,
                  child: IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black.withValues(alpha: .32),
                      minimumSize: const Size.square(32),
                      tapTargetSize: MaterialTapTargetSize.padded,
                    ),
                    tooltip: paused ? 'Play' : 'Pause',
                    color: Colors.white,
                    iconSize: 17,
                    onPressed: () => setState(() => paused = !paused),
                    icon: Icon(
                      paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (n > 1)
          Padding(
            padding: const EdgeInsets.only(top: 9),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < n; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == index ? 20 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == index
                          ? Theme.of(context).colorScheme.primary
                          : context.wcMuted.withValues(alpha: .24),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _OfferTile extends StatelessWidget {
  const _OfferTile(
    this.p,
    this.store, {
    required this.neighbors,
    required this.tone,
    this.art,
    this.hero = false,
  });
  final Product p;
  final List<Product> neighbors;
  final String? store;
  final int tone;
  final bool hero;
  final Uri? art;
  @override
  Widget build(BuildContext context) {
    final active = store ?? p.storeId;
    void open() {
      if (active == null) {
        context.push('/delivery');
      } else {
        _openQuickView(context, active, p, neighbors);
      }
    }
    final ink = hero ? Colors.white : CustomerColors.ink;
    final accent = hero ? CustomerColors.teal : CustomerColors.indigo;
    final price = compactMoney(p.price);
    final saving = context.l10n.redesignSave(compactMoney(p.mrp - p.price));
    final colors = hero
        ? const [
            [Color(0xff28216d), Color(0xff6550d5)],
            [Color(0xff074c51), Color(0xff168075)],
            [Color(0xff40206c), Color(0xff9d4c99)],
          ][tone % 3]
        : const [
            [Color(0xffece6ff), Color(0xffd4c7ff)],
            [Color(0xffdcfaed), Color(0xffb9eddf)],
            [Color(0xfffff0da), Color(0xffffdcbe)],
          ][tone % 3];
    final title = Text(
      hero && p.productType == 'PROMOTIONAL_COMBO'
          ? context.l10n.productLabel(p.name).replaceFirst(' Buy ', '\nBuy ')
          : context.l10n.productLabel(p.name),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: hero ? CustomerType.heading : CustomerType.body,
        fontWeight: hero ? FontWeight.w800 : FontWeight.w600,
        fontSize: hero ? 24 : 14,
        height: 1.1,
        letterSpacing: hero ? -.65 : -.2,
        color: ink,
      ),
    );
    final cost = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            price,
            style: CustomerType.price.copyWith(
              color: ink,
              fontSize: hero ? 21 : 17,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            p.mrp > p.price ? compactMoney(p.mrp) : '',
            style: TextStyle(
              color: ink.withValues(alpha: .76),
              fontSize: 13,
              decoration: TextDecoration.lineThrough,
              decorationColor: ink,
            ),
          ),
        ],
      ),
    );
    final photo = Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: ProductPicture(
          store: active,
          product: p,
          height: hero ? 150 : 112,
        ),
      ),
    );
    final featured = hero
        ? Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 15),
            child: photo,
          )
        : photo;
    final artwork = art;
    if (artwork != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.network(
              artwork.toString(),
              fit: BoxFit.cover,
              filterQuality: FilterQuality.high,
              alignment: Alignment.centerRight,
              errorBuilder: (_, _, _) =>
                  _OfferTile(p, store, neighbors: neighbors, tone: tone, hero: true),
              frameBuilder: (context, image, frame, sync) {
                if (frame == null && !sync) {
                  return _OfferTile(p, store, neighbors: neighbors, tone: tone, hero: true);
                }
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    image,
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0xe0201047),
                            Color(0xae201047),
                            Color(0x0014093b),
                          ],
                          stops: [0, .38, .69],
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: .53,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 16, right: 4),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (_comboLabel(context, p) ??
                                        context.l10n.auroraPicked)
                                    .toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: CustomerColors.teal,
                                  fontSize: 11,
                                  fontFamily: CustomerType.heading,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Flexible(child: title),
                              const SizedBox(height: 6),
                              cost,
                              const SizedBox(height: 10),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: CustomerColors.teal,
                                  borderRadius: BorderRadius.circular(24),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  child: FittedBox(
                                    child: Text(
                                      context.l10n.homeShopNow,
                                      style: const TextStyle(
                                        color: CustomerColors.ink,
                                        fontFamily: CustomerType.heading,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: open,
              ),
            ),
          ],
        ),
      );
    }
    return Material(
      color: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(hero ? 23 : 18),
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: hero
                ? [
                    colors.first,
                    colors.last,
                    Color.lerp(colors.last, Colors.white, .19)!,
                  ]
                : colors,
          ),
        ),
        child: InkWell(
          onTap: open,
          child: Padding(
            padding: EdgeInsets.all(hero ? 14 : 8),
            child: !hero
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: photo),
                      const SizedBox(height: 7),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          saving,
                          maxLines: 1,
                          style: TextStyle(
                            color: accent,
                            fontFamily: CustomerType.heading,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      SizedBox(
                        height:
                            MediaQuery.textScalerOf(context).scale(14) * 2.3,
                        child: title,
                      ),
                      const SizedBox(height: 4),
                      cost,
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        flex: 53,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (hero) ...[
                              Text(
                                (_comboLabel(context, p) ?? saving)
                                    .toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 11,
                                  letterSpacing: 1,
                                  fontFamily: CustomerType.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 6),
                            ],
                            Flexible(child: title),
                            const SizedBox(height: 5),
                            cost,
                            if (hero) ...[
                              const SizedBox(height: 8),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: accent,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 13,
                                    vertical: 7,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          context.l10n.homeShopNow,
                                          style: const TextStyle(
                                            fontFamily: CustomerType.heading,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13,
                                            color: CustomerColors.ink,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        const Icon(
                                          Icons.arrow_forward_rounded,
                                          size: 16,
                                          color: CustomerColors.ink,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(flex: 47, child: featured),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
