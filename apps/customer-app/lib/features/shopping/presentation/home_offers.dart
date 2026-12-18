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
                    itemBuilder: (context, i) => _OfferTile(
                      widget.items[i],
                      widget.store,
                      hero: true,
                      art: widget.art.isEmpty ? null : widget.art[i],
                      tone: i,
                    ),
                  ),
                ),
              ),
              if (n > 1)
                Positioned(
                  right: 5,
                  bottom: 3,
                  child: IconButton(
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
    required this.tone,
    this.art,
    this.hero = false,
    this.tall = false,
  });
  final Product p;
  final String? store;
  final int tone;
  final bool hero, tall;
  final Uri? art;
  @override
  Widget build(BuildContext context) {
    final active = store ?? p.storeId;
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
          ? p.name.replaceFirst(' Buy ', '\nBuy ')
          : p.name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontWeight: FontWeight.w900,
        fontSize: hero
            ? 24
            : tall
            ? 19
            : 14,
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
            style: TextStyle(
              color: ink,
              fontWeight: FontWeight.w900,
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
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: ProductPicture(
            store: active,
            product: p,
            height: hero ? 140 : 90,
            tint: hero ? const Color(0xffe2ddff) : colors.first,
          ),
        ),
      ),
    );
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
              alignment: Alignment.centerRight,
              errorBuilder: (_, _, _) =>
                  _OfferTile(p, store, tone: tone, hero: true),
              frameBuilder: (context, image, frame, sync) {
                if (frame == null && !sync) {
                  return _OfferTile(p, store, tone: tone, hero: true);
                }
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    image,
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0xc014093b),
                            Color(0x9814093b),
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
                                  fontWeight: FontWeight.w800,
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
                                        fontWeight: FontWeight.w800,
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
                onTap: () => context.push(
                  active == null ? '/delivery' : '/products/$active/${p.id}',
                ),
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
            colors: colors,
          ),
        ),
        child: InkWell(
          onTap: () => context.push(
            active == null ? '/delivery' : '/products/$active/${p.id}',
          ),
          child: Padding(
            padding: EdgeInsets.all(hero ? 16 : 11),
            child: tall
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        saving,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: accent,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 5),
                      title,
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: photo,
                        ),
                      ),
                      cost,
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        flex: hero ? 55 : 60,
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
                                  fontWeight: FontWeight.w800,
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
                                            fontWeight: FontWeight.w800,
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
                      Expanded(flex: hero ? 45 : 40, child: photo),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
