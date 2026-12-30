import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';
import 'package:white_cloud_customer/core/widgets/app_snack_bar.dart';
import 'package:white_cloud_customer/core/widgets/customer_design.dart';
import 'package:white_cloud_customer/core/widgets/empty_view.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/address_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/catalogue_pages.dart'
    show CartSuggestions, cartPackLabel, ProductPicture, showCartAlternatives;
import 'package:white_cloud_customer/features/shopping/presentation/saved_items.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

class CartPage extends ConsumerStatefulWidget {
  const CartPage({super.key});

  @override
  ConsumerState<CartPage> createState() => _CartPageState();
}

class _CartPageState extends ConsumerState<CartPage> {
  bool _busy = false;
  Object? _error;

  Future<void> _quantity(Cart cart, CartLine line, int count) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final shop = ref.read(shopProvider);
    final saved = await ref.read(commandKeysProvider).run((
      'quantity',
      cart.id,
      cart.revision,
      line.sku,
      count,
    ), (key) => shop.updateQuantity(cart, line.sku, count, key));
    if (!mounted) return;
    ref.invalidate(cartProvider);
    setState(() {
      _busy = false;
      _error = saved.failureOrNull;
    });
  }

  Future<void> _move(Cart cart, CartLine line, String name) async {
    final customer = ref.read(customerIdProvider);
    if (customer == null || _busy) return;
    setState(() => _busy = true);
    final saved = await ref
        .read(collectionsProvider(customer).notifier)
        .setItem(favouritesKey, line.sku, name, saved: true);
    if (!mounted) return;
    setState(() => _busy = false);
    if (customer != ref.read(customerIdProvider)) return;
    if (!saved) {
      ScaffoldMessenger.of(
        context,
      ).showTransientMessage(Text(context.l10n.saveItemsFailed));
      return;
    }
    await _quantity(cart, line, 0);
  }

  Future<void> _share(Cart cart) async {
    final l = context.l10n;
    final items = [
      for (final line in cart.lines)
        '${l.productLabel(ref.read(productProvider((cart.storeId, line.sku))).value?.name ?? line.savedName ?? l.cartUnknownProduct)} × ${line.quantity}',
    ];
    try {
      await const MethodChannel(
        'white_cloud/product',
      ).invokeMethod<void>('share', items.join('\n'));
    } on MissingPluginException {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showTransientMessage(Text(l.errorUnknown));
      }
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showTransientMessage(Text(l.errorUnknown));
      }
    }
  }

  Future<void> _search() async {
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: TextField(
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: ctx.l10n.catalogueSearch,
          ),
          onSubmitted: (value) => Navigator.pop(ctx, value.trim()),
        ),
      ),
    );
    if (mounted && result != null && result.isNotEmpty) {
      context.go(
        Uri(path: '/', queryParameters: {'search': result}).toString(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final reading = ref.watch(cartProvider);
    final current = reading.value;
    return ShopPage(
      title: strings.checkoutTitle,
      showAppBar: current != null && current.lines.isNotEmpty,
      appBar: AppBar(
        backgroundColor: context.wcSurface,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
        ),
        title: Text(
          strings.checkoutTitle,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
        ),
        actions: [
          IconButton.outlined(
            tooltip: strings.catalogueSearch,
            onPressed: _search,
            icon: const Icon(Icons.search),
          ),
          if (current != null &&
              MediaQuery.sizeOf(context).width >= 375 &&
              MediaQuery.textScalerOf(context).scale(14) < 17)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                foregroundColor: context.wcInk,
                side: BorderSide(color: context.wcBorder),
                shape: const StadiumBorder(),
              ),
              onPressed: () => _share(current),
              icon: const Icon(Icons.ios_share_outlined, size: 18),
              label: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 78),
                child: Text(
                  MaterialLocalizations.of(context).shareButtonLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
          else if (current != null)
            IconButton.outlined(
              tooltip: MaterialLocalizations.of(context).shareButtonLabel,
              onPressed: () => _share(current),
              icon: const Icon(Icons.share_outlined, size: 20),
            ),
          const SizedBox(width: 10),
        ],
      ),
      child: ShopAsync(
        reading,
        keepOnRefresh: true,
        retry: () => ref.invalidate(cartProvider),
        builder: (cart) {
          if (cart == null || cart.lines.isEmpty) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Text(
                    strings.redesignMyCart,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      child: CloudEmpty(
                        CloudArt.cart,
                        strings.cartEmpty,
                        action: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(horizontal: 28),
                          ),
                          onPressed: () => context.go('/'),
                          iconAlignment: IconAlignment.end,
                          icon: const Icon(Icons.arrow_forward),
                          label: Text(strings.shopBrowse),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }
          final pending = cart.pendingOrderId;
          final included = cart.purchasable;
          final partial = cart.excludedSkus.isNotEmpty && pending == null;
          final subtotal = included.fold<int>(
            0,
            (sum, line) =>
                sum + (line.currentPrice ?? line.advisoryPrice) * line.quantity,
          );
          final units = included.fold<int>(
            0,
            (sum, line) => sum + line.quantity,
          );
          final selected = ref.watch(resolvedDeliveryProvider).value?.address;
          final service = units > 0 && selected?.id == cart.addressId
              ? ref.watch(_workloadProvider((cart.addressId, units))).value
              : null;
          final fee = service?.feePaise;
          final saving = included.fold(0, (sum, line) {
            final product = ref
                .watch(productProvider((cart.storeId, line.sku)))
                .value;
            final price = line.currentPrice ?? line.advisoryPrice;
            return sum +
                (product != null && product.mrp > price
                    ? (product.mrp - price) * line.quantity
                    : 0);
          });
          final address = selected?.id == cart.addressId ? selected : null;
          final suggestions = pending == null && address != null && units > 0;
          final window =
              service?.serviceable == true &&
                  service!.isOpen &&
                  service.hasCapacity
              ? service.window
              : null;
          final heading = Theme.of(context).textTheme.titleLarge?.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w800,
          );
          final busy = _busy || pending != null || reading.isLoading;
          final total = subtotal + (fee ?? 0);
          final label = fee == null
              ? strings.cartEstSubtotal
              : strings.redesignEstimatedTotal;
          final action = pending != null
              ? strings.cartResumeOrder
              : partial && units > 0
              ? strings.cartCheckoutAvailable
              : strings.redesignCheckout;
          void proceed() {
            context.push(pending != null ? '/orders/$pending' : '/checkout');
          }

          Widget billLine(
            IconData icon,
            String title,
            int amount, {
            int? original,
            bool strong = false,
          }) {
            final style = TextStyle(
              fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
              fontSize: strong ? 17 : 14,
            );
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              child: Row(
                children: [
                  Icon(icon, size: 18),
                  const SizedBox(width: 9),
                  Expanded(child: Text(title, style: style)),
                  if (original != null)
                    Text(
                      '${compactMoney(original)} ',
                      style: TextStyle(
                        decoration: TextDecoration.lineThrough,
                        color: context.wcMuted,
                        fontSize: 13,
                      ),
                    ),
                  Text(compactMoney(amount), style: style),
                ],
              ),
            );
          }

          return CustomerActionLayout(
            compactFooter: true,
            bodyPadding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
            body: [
              if (partial) ...[
                CustomerNote(
                  icon: Icons.info_outline,
                  title: strings.cartCurrentlyUnavailable,
                  body: strings.cartSavedForLater,
                ),
                const SizedBox(height: 12),
              ],
              if (pending != null) ...[
                CustomerNote(
                  icon: Icons.schedule_rounded,
                  title: strings.cartPendingTitle,
                  body: strings.cartPendingBody,
                ),
                const SizedBox(height: 12),
              ],
              if (suggestions)
                AbsorbPointer(
                  absorbing: busy,
                  child: CartSuggestions(cart, deals: true),
                ),
              _CartPanel([
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: context.wcCanvas,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          LucideIcons.clock,
                          color: context.wcMintInk,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              window == null
                                  ? strings.redesignMyCart
                                  : strings.deliveryWindow,
                              style: heading,
                            ),
                            if (window != null)
                              Text(
                                windowLabel(context, window),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            Text(
                              strings.redesignItems(units),
                              style: TextStyle(
                                color: context.wcMuted,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                for (final line in cart.lines) ...[
                  const Divider(height: 1, thickness: .5),
                  _CartItem(
                    cart: cart,
                    line: line,
                    busy: busy,
                    onQuantity: (count) => _quantity(cart, line, count),
                    onMove: (name) => _move(cart, line, name),
                  ),
                ],
              ]),
              if (suggestions)
                AbsorbPointer(absorbing: busy, child: CartSuggestions(cart)),
              _CartPanel([
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 16, 14, 6),
                  child: Text(strings.redesignBill, style: heading),
                ),
                billLine(
                  LucideIcons.receiptText,
                  strings.cartEstSubtotal,
                  subtotal,
                  original: saving > 0 ? subtotal + saving : null,
                ),
                if (fee != null) ...[
                  billLine(LucideIcons.truck, strings.feeEstimate, fee),
                  const Divider(thickness: .5),
                  billLine(
                    LucideIcons.shoppingBag,
                    strings.redesignEstimatedTotal,
                    total,
                    strong: true,
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                  child: Text(
                    strings.cartAvailability,
                    style: TextStyle(color: context.wcMuted, fontSize: 12),
                  ),
                ),
                if (saving > 0)
                  ColoredBox(
                    color: context.wcTint,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.badgePercent,
                            color: context.wcPrimary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              strings.redesignSave(compactMoney(saving)),
                              style: TextStyle(
                                color: context.wcPrimary,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ]),
              if (address != null && pending == null)
                _CartPanel([
                  ListTile(
                    leading: const Icon(LucideIcons.notebookPen),
                    title: Text(strings.cloudNotes, style: heading),
                    subtitle: Text(
                      address.fields.instructions?.trim().isNotEmpty == true
                          ? address.fields.instructions!
                          : strings.cloudNotesHint,
                    ),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: busy
                        ? null
                        : () => context.push('/addresses/${address.id}'),
                  ),
                ]),
            ],
            footer: [
              if (_error != null) Text(failureText(context, _error)),
              if (pending == null)
                InkWell(
                  onTap: busy ? null : () => context.push('/delivery'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Icon(LucideIcons.house, color: context.wcPrimary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                address == null
                                    ? strings.shopAddress
                                    : '${strings.shopDeliverTo} ${address.fields.label}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                address == null
                                    ? strings.chooseCartAddress
                                    : [
                                        address.fields.building,
                                        address.fields.street,
                                        address.fields.locality,
                                        address.fields.postalCode,
                                      ].where((s) => s.isNotEmpty).join(', '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: context.wcMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                  ),
                ),
              if (pending != null || units == 0 || partial)
                CustomerPrimaryButton(
                  label: action,
                  onPressed: pending != null || (!busy && units > 0)
                      ? proceed
                      : null,
                )
              else
                FilledButton(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: busy ? null : proceed,
                  child: Row(
                    children: [
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              compactMoney(total),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(label, style: const TextStyle(fontSize: 11)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: Text(
                          action,
                          textAlign: TextAlign.end,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _CartPanel extends StatelessWidget {
  const _CartPanel(this.children);
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: context.wcSurface,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

class _CartItem extends ConsumerWidget {
  const _CartItem({
    required this.cart,
    required this.line,
    required this.busy,
    required this.onQuantity,
    required this.onMove,
  });
  final Cart cart;
  final CartLine line;
  final bool busy;
  final ValueChanged<int> onQuantity;
  final ValueChanged<String> onMove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.l10n;
    if (line.status == 'UNAVAILABLE' && cart.pendingOrderId == null) {
      final photo = line.hasThumbnail
          ? ref.watch(cartThumbnailProvider((cart.id, line.sku))).value
          : null;
      final category = line.savedCategory;
      const fallback = Icon(Icons.inventory_2_outlined);
      return Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Opacity(
                  opacity: .62,
                  child: Container(
                    width: 74,
                    height: 74,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: photo == null
                        ? fallback
                        : ColorFiltered(
                            colorFilter: const ColorFilter.mode(
                              Colors.grey,
                              BlendMode.saturation,
                            ),
                            child: Image.memory(
                              base64Decode(photo),
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                              errorBuilder: (_, _, _) => fallback,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${line.savedName ?? strings.cartUnknownProduct} x ${line.quantity}',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(color: context.wcMuted),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        strings.cartCurrentlyUnavailable,
                        style: TextStyle(color: context.wcMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: busy ? null : () => onQuantity(0),
                  child: Text(strings.shopRemove),
                ),
                if (line.available > 0)
                  TextButton(
                    onPressed: busy ? null : () => onQuantity(line.available),
                    child: Text(strings.cartUseStock(line.available)),
                  ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () {
                          if (category == null) {
                            context.go('/');
                          } else {
                            showCartAlternatives(
                              context,
                              cart.storeId,
                              line.sku,
                              category,
                            );
                          }
                        },
                  child: Text(
                    category == null ? strings.shopBrowse : strings.cartSimilar,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }
    final product = ref.watch(productProvider((cart.storeId, line.sku))).value;
    final price = line.currentPrice ?? line.advisoryPrice;
    final name = product?.name ?? line.savedName;
    final quantity = line.quantity;
    final controls = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: context.wcPrimary,
          borderRadius: BorderRadius.circular(10),
          child: IconButtonTheme(
            data: IconButtonThemeData(
              style: IconButton.styleFrom(
                foregroundColor: context.wcOnPrimary,
                disabledForegroundColor: context.wcOnPrimary.withValues(
                  alpha: .54,
                ),
                padding: EdgeInsets.zero,
                minimumSize: const Size(34, 40),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: quantity == 1
                      ? strings.shopRemove
                      : strings.productDecrease,
                  onPressed: busy ? null : () => onQuantity(quantity - 1),
                  icon: const Icon(Icons.remove, size: 17),
                ),
                Text(
                  '$quantity',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: context.wcOnPrimary,
                  ),
                ),
                IconButton(
                  tooltip: strings.productIncrease,
                  onPressed: busy || quantity >= line.available
                      ? null
                      : () => onQuantity(quantity + 1),
                  icon: const Icon(Icons.add, size: 17),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 4,
          alignment: WrapAlignment.center,
          children: [
            if (product != null && product.mrp > price)
              Text(
                compactMoney(product.mrp * quantity),
                style: TextStyle(
                  color: context.wcMuted,
                  fontSize: 12,
                  decoration: TextDecoration.lineThrough,
                ),
              ),
            Text(
              compactMoney(price * quantity),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: LayoutBuilder(
        builder: (context, c) {
          final stacked =
              c.maxWidth < 296 ||
              MediaQuery.textScalerOf(context).scale(14) > 18;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: product == null
                    ? null
                    : () =>
                          context.push('/products/${cart.storeId}/${line.sku}'),
                child: Container(
                  width: 74,
                  height: 80,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: product == null
                      ? const Icon(
                          Icons.inventory_2_outlined,
                          color: Colors.grey,
                        )
                      : ProductPicture(
                          store: cart.storeId,
                          product: product,
                          height: 80,
                          resolution: 200,
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name == null
                          ? strings.cartUnknownProduct
                          : strings.productLabel(name),
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (product != null)
                      Text(
                        cartPackLabel(context, product),
                        style: TextStyle(color: context.wcMuted, fontSize: 13),
                      ),
                    if (cart.pendingOrderId == null &&
                        line.status != 'AVAILABLE')
                      StatusPill(
                        line.status == 'PRICE_CHANGED'
                            ? strings.priceChanged
                            : strings.productUnavailable,
                        warning: true,
                      ),
                    if (cart.pendingOrderId == null && name != null)
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 34),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          foregroundColor: context.wcMuted,
                        ),
                        onPressed: busy ? null : () => onMove(name),
                        child: Text(
                          strings.cartMoveFavourite,
                          style: const TextStyle(
                            fontSize: 12,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    if (stacked) controls,
                  ],
                ),
              ),
              if (!stacked) ...[
                const SizedBox(width: 6),
                SizedBox(width: 104, child: controls),
              ],
            ],
          );
        },
      ),
    );
  }
}

final _workloadProvider = FutureProvider.autoDispose
    .family<Service, (String, int)>((ref, args) async {
      ref.watch(customerIdProvider);
      return requireResult(
        await ref.watch(shopProvider).estimate(args.$1, units: args.$2),
      );
    });

class CheckoutPage extends ConsumerStatefulWidget {
  const CheckoutPage({super.key});

  @override
  ConsumerState<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends ConsumerState<CheckoutPage> {
  Quote? _quote;
  String _paymentMode = 'ONLINE';
  Service? _addressService;
  bool _busy = false;
  bool _uncertain = false;
  Object? _error;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _review(Cart cart) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _quote = null;
      _uncertain = false;
      _error = null;
    });
    final shop = ref.read(shopProvider);
    final response = await ref.read(commandKeysProvider).run((
      'quote',
      cart.id,
      cart.revision,
      cart.excludedSkus.join(','),
    ), (key) => shop.quote(cart, key));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _quote = response.valueOrNull;
      if (!(_quote?.paymentModes.contains(_paymentMode) ?? false)) {
        _paymentMode = 'ONLINE';
      }
      _error = response.failureOrNull;
    });
    if (_quote == null) {
      ref.invalidate(cartProvider);
      return;
    }
    _timer?.cancel();
    final until = _quote!.expiresAt.difference(DateTime.now());
    _timer = Timer(until.isNegative ? Duration.zero : until, () {
      if (mounted) setState(() {});
    });
  }

  Future<void> _place(Quote quote) async {
    if (_busy || (!_uncertain && DateTime.now().isAfter(quote.expiresAt))) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final shop = ref.read(shopProvider);
    final placed = await ref.read(commandKeysProvider).run((
      'place',
      quote.id,
      quote.cartRevision,
      _paymentMode,
    ), (key) => shop.place(quote, key, paymentMode: _paymentMode));
    if (!mounted) return;
    final result = placed.valueOrNull;
    if (result != null) {
      ref.invalidate(cartProvider);
      context.go('/orders/${result.id}?placed=1');
      return;
    }
    final failure = placed.failureOrNull;
    final uncertain =
        failure is NetworkFailure ||
        failure is DataFailure ||
        failure is ServerFailure && (failure.statusCode ?? 500) >= 500;
    setState(() {
      _busy = false;
      _error = failure;
      _uncertain = uncertain;
      if (!uncertain) _quote = null;
    });
    if (!uncertain) ref.invalidate(cartProvider);
  }

  Future<void> _selectAddress(Address address) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _quote = null;
      _error = null;
      _addressService = null;
    });
    final (service, error) = await checkSavedDeliveryAddress(
      ref,
      address,
      isCurrent: () => mounted,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      _addressService = service?.serviceable == false ? service : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final value = _quote;
    if (_uncertain && value != null) {
      return ShopPage(
        title: strings.checkoutTitle,
        child: ListView(
          padding: const EdgeInsets.all(BrandMetrics.spacingMd),
          children: [
            Text(strings.checkoutUnknown),
            AmountRow(strings.checkoutPayable, value.payable, strong: true),
            FilledButton(
              onPressed: _busy ? null : () => _place(value),
              child: Text(strings.checkoutRetryOrder),
            ),
            TextButton(
              onPressed: () => context.go('/orders'),
              child: Text(strings.tabOrders),
            ),
          ],
        ),
      );
    }
    return ShopPage(
      title: strings.checkoutTitle,
      child: ShopAsync(
        ref.watch(cartProvider),
        retry: () => ref.invalidate(cartProvider),
        builder: (cart) {
          if (cart == null || cart.lines.isEmpty) {
            return EmptyView(
              message: strings.cartEmpty,
              actionLabel: strings.tabCart,
              onAction: () => context.go('/cart'),
            );
          }
          if (cart.pendingOrderId case final pending?) {
            return CustomerActionLayout(
              body: [
                CustomerNote(
                  icon: Icons.schedule_rounded,
                  title: strings.cartPendingTitle,
                  body: strings.cartPendingBody,
                ),
              ],
              footer: [
                CustomerPrimaryButton(
                  label: strings.cartResumeOrder,
                  onPressed: () => context.go('/orders/$pending'),
                ),
              ],
            );
          }
          final included = cart.purchasable;
          if (included.isEmpty) {
            return EmptyView(
              message: strings.cartCurrentlyUnavailable,
              actionLabel: strings.tabCart,
              onAction: () => context.go('/cart'),
            );
          }
          final selection = ref.watch(resolvedDeliveryProvider).value;
          final address = selection?.address;
          final hasAddress =
              address?.id == cart.addressId &&
              selection?.service.storeId == cart.storeId;
          final quote =
              value?.cartRevision == cart.revision &&
                  value?.addressId == cart.addressId &&
                  value?.storeId == cart.storeId &&
                  hasAddress
              ? value
              : null;
          final expired = quote?.expiresAt.isBefore(DateTime.now()) ?? false;
          final units = included.fold<int>(
            0,
            (sum, line) => sum + line.quantity,
          );
          final workload = (cart.addressId, units);
          final workloadRead = hasAddress
              ? ref.watch(_workloadProvider(workload))
              : null;
          final estimatedFee = workloadRead?.value?.feePaise;
          final estimatedItems = included.fold<int>(
            0,
            (value, line) =>
                value +
                (line.currentPrice ?? line.advisoryPrice) * line.quantity,
          );
          final step = quote == null || expired ? 1 : 2;
          return CustomerActionLayout(
            body: [
              CheckoutSteps(step: step),
              if (cart.excludedSkus.isNotEmpty)
                CustomerNote(
                  icon: Icons.info_outline,
                  title: strings.cartCheckoutAvailable,
                  body: strings.cartSavedForLater,
                ),
              const SizedBox(height: 13),
              Text(
                strings.redesignCheckoutStep(step),
                style: TextStyle(
                  color: context.wcMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .8,
                ),
              ),
              Text(
                step == 1 ? strings.shopAddress : strings.redesignReviewOrder,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 11),
              ShopAsync(
                ref.watch(addressesProvider),
                retry: () => ref.invalidate(addressesProvider),
                builder: (addresses) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 9,
                  children: [
                    for (final entry in addresses)
                      _CheckoutAddress(
                        address: entry,
                        selected: hasAddress && address?.id == entry.id,
                        onSelect: _busy || hasAddress && address?.id == entry.id
                            ? null
                            : () => _selectAddress(entry),
                      ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.add),
                      onPressed: _busy
                          ? null
                          : () => context.push('/addresses/new'),
                      label: Text(strings.redesignAddDeliveryAddress),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (_addressService case final service?)
                DeliverySummary(service)
              else if (workloadRead != null && quote == null)
                ShopAsync(
                  workloadRead,
                  retry: () => ref.invalidate(_workloadProvider(workload)),
                  builder: (service) =>
                      service.serviceable &&
                          service.isOpen &&
                          service.hasCapacity
                      ? CustomerNote(
                          icon: LucideIcons.truck,
                          title: strings.redesignEstimate,
                          body: service.window == null
                              ? strings.redesignEstimateBody
                              : '${windowLabel(context, service.window!)}\n${strings.redesignEstimateBody}',
                          mint: true,
                        )
                      : DeliverySummary(service),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    failureText(context, _error),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (quote != null) ...[
                const SizedBox(height: 12),
                MarketHeading(
                  strings.checkoutPaymentMethod,
                  LucideIcons.wallet,
                ),
                const SizedBox(height: 8),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const CustomerBadge(LucideIcons.creditCard),
                        title: Text(strings.redesignOnlinePayment),
                        subtitle: Text(strings.redesignPaymentOptions),
                        trailing: Icon(
                          _paymentMode == 'ONLINE'
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: context.wcPrimary,
                        ),
                        selectedTileColor: context.wcTint,
                        selected: _paymentMode == 'ONLINE',
                        onTap: _busy || expired
                            ? null
                            : () => setState(() => _paymentMode = 'ONLINE'),
                      ),
                      if (quote.paymentModes.contains('PAY_AT_DOOR')) ...[
                        const Divider(height: 1),
                        ListTile(
                          leading: const CustomerBadge(
                            LucideIcons.banknote,
                            mint: true,
                          ),
                          title: Text(strings.checkoutCashOnDelivery),
                          subtitle: Text(strings.checkoutCashOnDeliveryBody),
                          trailing: Icon(
                            _paymentMode == 'PAY_AT_DOOR'
                                ? Icons.check_circle
                                : Icons.radio_button_unchecked,
                            color: context.wcPrimary,
                          ),
                          selectedTileColor: context.wcTint,
                          selected: _paymentMode == 'PAY_AT_DOOR',
                          onTap: _busy || expired
                              ? null
                              : () => setState(
                                  () => _paymentMode = 'PAY_AT_DOOR',
                                ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MarketHeading(
                          strings.redesignBill,
                          LucideIcons.receiptText,
                        ),
                        for (final line in quote.lines.shoppingLines)
                          AmountRow(
                            '${context.l10n.productLabel(line.name)} × ${line.quantity}',
                            line.gross,
                          ),
                        const Divider(),
                        AmountRow(strings.checkoutSubtotal, quote.merchandise),
                        AmountRow(strings.checkoutDelivery, quote.deliveryFee),
                        AmountRow(strings.checkoutTax, quote.totalTax),
                        if (quote.addedTax > 0)
                          AmountRow(strings.checkoutTaxAdded, quote.addedTax),
                        _Taxes(quote),
                        const SizedBox(height: 8),
                        CustomerNote(
                          icon: LucideIcons.truck,
                          title: strings.deliveryWindow,
                          body: windowLabel(context, quote.window),
                          mint: true,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          expired
                              ? strings.quoteExpired
                              : '${strings.checkoutExpires} · ${dateLabel(context, quote.expiresAt)}',
                          style: TextStyle(
                            color: expired
                                ? Theme.of(context).colorScheme.error
                                : context.wcMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
            footer: [
              if (quote != null)
                AmountRow(strings.checkoutPayable, quote.payable, strong: true)
              else if (estimatedFee != null)
                AmountRow(
                  strings.redesignEstimatedTotal,
                  estimatedItems + estimatedFee,
                  strong: true,
                ),
              CustomerPrimaryButton(
                label: quote != null && !expired
                    ? (_paymentMode == 'PAY_AT_DOOR'
                          ? strings.checkoutPlaceCod
                          : strings.checkoutPlace)
                    : strings.redesignReviewOrder,
                onPressed: _busy || !hasAddress
                    ? null
                    : quote != null && !expired
                    ? () => _place(quote)
                    : () => _review(cart),
              ),
              if (_busy) const LinearProgressIndicator(),
            ],
          );
        },
      ),
    );
  }
}

class _CheckoutAddress extends StatelessWidget {
  const _CheckoutAddress({
    required this.address,
    required this.selected,
    required this.onSelect,
  });

  final Address address;
  final bool selected;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) => Card(
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: selected ? context.wcPrimary : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: ListTile(
        leading: const CustomerBadge(Icons.home_outlined, size: 40),
        title: Text(
          address.fields.label,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          '${address.fields.street} · ${address.fields.postalCode}',
        ),
        trailing: Icon(
          selected ? Icons.check_circle : Icons.radio_button_unchecked,
          color: context.wcPrimary,
        ),
        selected: selected,
        onTap: onSelect,
      ),
    ),
  );
}

class _Taxes extends StatelessWidget {
  const _Taxes(this.quote);
  final Quote quote;

  @override
  Widget build(BuildContext context) {
    final taxes = [
      for (final line in quote.lines) line.tax,
      if (quote.deliveryTax != null) quote.deliveryTax!,
    ];
    final cgst = taxes.fold(0, (sum, tax) => sum + tax.cgst);
    final sgst = taxes.fold(0, (sum, tax) => sum + tax.sgst);
    final igst = taxes.fold(0, (sum, tax) => sum + tax.igst);
    final cess = taxes.fold(0, (sum, tax) => sum + tax.cess);
    return Column(
      children: [
        if (cgst > 0) AmountRow('CGST', cgst),
        if (sgst > 0) AmountRow('SGST', sgst),
        if (igst > 0) AmountRow('IGST', igst),
        if (cess > 0) AmountRow('Cess', cess),
      ],
    );
  }
}
