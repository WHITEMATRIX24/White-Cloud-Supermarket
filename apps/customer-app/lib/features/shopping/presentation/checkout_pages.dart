import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';
import 'package:white_cloud_customer/core/widgets/customer_design.dart';
import 'package:white_cloud_customer/core/widgets/empty_view.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/address_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/catalogue_pages.dart'
    show ProductPicture, showCartAlternatives;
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

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    return ShopPage(
      title: strings.redesignMyCart,
      showAppBar: false,
      child: ShopAsync(
        ref.watch(cartProvider),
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
          final fee = units > 0 && selected?.id == cart.addressId
              ? ref
                    .watch(_workloadProvider((cart.addressId, units)))
                    .value
                    ?.feePaise
              : null;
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
          return CustomerActionLayout(
            body: [
              MarketHeading(
                strings.redesignMyCart,
                LucideIcons.shoppingBag,
                action: StatusPill(strings.redesignItems(units)),
              ),
              if (saving > 0) ...[
                const SizedBox(height: 12),
                CustomerNote(
                  icon: LucideIcons.badgePercent,
                  title: strings.redesignSave(compactMoney(saving)),
                  mint: true,
                ),
              ],
              const SizedBox(height: 14),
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
              Card(
                child: Column(
                  children: [
                    for (final (index, line) in cart.lines.indexed) ...[
                      if (index > 0) const Divider(indent: 14, endIndent: 14),
                      _CartItem(
                        cart: cart,
                        line: line,
                        busy: _busy || pending != null,
                        onQuantity: (count) => _quantity(cart, line, count),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const CustomerBadge(LucideIcons.mapPin, mint: true),
                  title: Text(
                    selected?.id == cart.addressId
                        ? '${strings.shopDeliverTo} ${selected!.fields.label}'
                        : strings.shopAddress,
                  ),
                  subtitle: Text(
                    selected?.id == cart.addressId
                        ? '${selected!.fields.locality} · ${selected.fields.postalCode}'
                        : strings.chooseCartAddress,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: pending == null
                      ? () => context.push('/delivery')
                      : null,
                ),
              ),
              if (_error != null) Text(failureText(context, _error)),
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
                      const SizedBox(height: 6),
                      AmountRow(strings.cartEstSubtotal, subtotal),
                      if (fee != null) ...[
                        AmountRow(strings.feeEstimate, fee),
                        const Divider(),
                        AmountRow(
                          strings.redesignEstimatedTotal,
                          subtotal + fee,
                          strong: true,
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        strings.cartAvailability,
                        style: TextStyle(color: context.wcMuted),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            footer: [
              if (pending == null && units > 0)
                AmountRow(
                  fee == null
                      ? strings.cartEstSubtotal
                      : strings.redesignEstimatedTotal,
                  subtotal + (fee ?? 0),
                  strong: true,
                ),
              CustomerPrimaryButton(
                label: pending != null
                    ? strings.cartResumeOrder
                    : partial && units > 0
                    ? strings.cartCheckoutAvailable
                    : strings.redesignCheckout,
                onPressed: pending != null
                    ? () => context.push('/orders/$pending')
                    : _busy || units == 0
                    ? null
                    : () => context.push('/checkout'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CartItem extends ConsumerWidget {
  const _CartItem({
    required this.cart,
    required this.line,
    required this.busy,
    required this.onQuantity,
  });
  final Cart cart;
  final CartLine line;
  final bool busy;
  final ValueChanged<int> onQuantity;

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
    return Padding(
      padding: const EdgeInsets.all(13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 74,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: ColoredBox(
                color: Colors.white,
                child: product == null
                    ? const SizedBox(
                        height: 74,
                        child: Icon(Icons.inventory_2_outlined),
                      )
                    : ProductPicture(
                        store: cart.storeId,
                        product: product,
                        height: 74,
                        resolution: 200,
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
                  product == null ? strings.cartUnknownProduct : strings.productLabel(product.name),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (product != null)
                  Text(
                    '${product.netQuantity} ${context.l10n.unitLabel(product.unit)}',
                    style: TextStyle(color: context.wcMuted),
                  ),
                if (cart.pendingOrderId == null && line.status != 'AVAILABLE')
                  StatusPill(
                    line.status == 'PRICE_CHANGED'
                        ? strings.priceChanged
                        : strings.productUnavailable,
                    warning: true,
                  ),
                Wrap(
                  spacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Text(
                      compactMoney(price),
                      style: CustomerType.price.copyWith(
                        fontSize: 20,
                        color: context.wcInk,
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: context.wcTint,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: line.quantity == 1
                                ? strings.shopRemove
                                : strings.productDecrease,
                            onPressed: busy
                                ? null
                                : () => onQuantity(line.quantity - 1),
                            icon: const Icon(Icons.remove, size: 17),
                          ),
                          Text(
                            '${line.quantity}',
                            style: TextStyle(
                              color: context.wcPrimary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          IconButton(
                            tooltip: strings.productIncrease,
                            onPressed: busy || line.quantity >= line.available
                                ? null
                                : () => onQuantity(line.quantity + 1),
                            icon: const Icon(Icons.add, size: 17),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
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
