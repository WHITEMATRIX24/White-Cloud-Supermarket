import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';
import 'package:white_cloud_customer/core/widgets/empty_view.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/address_pages.dart';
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
      title: strings.tabCart,
      child: ShopAsync(
        ref.watch(cartProvider),
        retry: () => ref.invalidate(cartProvider),
        builder: (cart) {
          if (cart == null || cart.lines.isEmpty) {
            return EmptyView(
              message: strings.cartEmpty,
              icon: Icons.shopping_cart_outlined,
              actionLabel: strings.shopBrowse,
              onAction: () => context.go('/'),
            );
          }
          final subtotal = cart.lines.fold<int>(
            0,
            (sum, line) =>
                sum + (line.currentPrice ?? line.advisoryPrice) * line.quantity,
          );
          final selected = ref.watch(resolvedDeliveryProvider).value?.address;
          return _PurchaseLayout(
            body: [
              Card(
                child: ListTile(
                  leading: const Icon(Icons.location_on_outlined),
                  title: Text(strings.shopAddress),
                  subtitle: Text(
                    selected?.id == cart.addressId
                        ? selected!.fields.label
                        : strings.chooseCartAddress,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/delivery'),
                ),
              ),
              if (_error != null) Text(failureText(context, _error)),
              for (final line in cart.lines)
                _CartItem(
                  cart: cart,
                  line: line,
                  busy: _busy,
                  onQuantity: (count) => _quantity(cart, line, count),
                ),
            ],
            footer: [
              AmountRow(strings.cartEstSubtotal, subtotal, strong: true),
              Text(strings.cartAvailability),
              FilledButton(
                onPressed:
                    _busy ||
                        cart.lines.any((line) => line.status == 'UNAVAILABLE')
                    ? null
                    : () => context.push('/checkout'),
                child: Text(strings.checkoutTitle),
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
    final product = ref.watch(productProvider((cart.storeId, line.sku))).value;
    final price = line.currentPrice ?? line.advisoryPrice;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(BrandMetrics.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              product?.name ?? strings.cartUnknownProduct,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(money(price)),
            if (line.status != 'AVAILABLE')
              StatusPill(
                line.status == 'PRICE_CHANGED'
                    ? strings.priceChanged
                    : strings.productUnavailable,
                warning: true,
              ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconButton(
                  tooltip: strings.productDecrease,
                  onPressed: busy || line.quantity <= 1
                      ? null
                      : () => onQuantity(line.quantity - 1),
                  icon: const Icon(Icons.remove),
                ),
                Text('${line.quantity}'),
                IconButton(
                  tooltip: strings.productIncrease,
                  onPressed: busy || line.quantity >= line.available
                      ? null
                      : () => onQuantity(line.quantity + 1),
                  icon: const Icon(Icons.add),
                ),
                TextButton(
                  onPressed: busy ? null : () => onQuantity(0),
                  child: Text(strings.shopRemove),
                ),
              ],
            ),
          ],
        ),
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
    ), (key) => shop.quote(cart, key));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _quote = response.valueOrNull;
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
    ), (key) => shop.place(quote, key));
    if (!mounted) return;
    final result = placed.valueOrNull;
    if (result != null) {
      ref.invalidate(cartProvider);
      context.go('/orders/${result.id}');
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
          final units = cart.lines.fold<int>(
            0,
            (sum, line) => sum + line.quantity,
          );
          final workload = (cart.addressId, units);
          return _PurchaseLayout(
            body: [
              Card(
                child: ListTile(
                  title: Text(strings.shopAddress),
                  subtitle: Text(
                    hasAddress
                        ? '${address!.fields.building}, ${address.fields.street}, ${address.fields.postalCode}'
                        : strings.chooseCartAddress,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/delivery'),
                ),
              ),
              if (hasAddress && quote == null)
                ShopAsync(
                  ref.watch(_workloadProvider(workload)),
                  retry: () => ref.invalidate(_workloadProvider(workload)),
                  builder: DeliverySummary.new,
                ),
              if (_error != null) Text(failureText(context, _error)),
              if (quote != null) ...[
                for (final line in quote.lines)
                  AmountRow('${line.name} × ${line.quantity}', line.tax.gross),
                const Divider(),
                AmountRow(strings.checkoutSubtotal, quote.merchandise),
                AmountRow(strings.checkoutDelivery, quote.deliveryFee),
                AmountRow(strings.checkoutTax, quote.totalTax),
                if (quote.addedTax > 0)
                  AmountRow(strings.checkoutTaxAdded, quote.addedTax),
                _Taxes(quote),
                const SizedBox(height: BrandMetrics.spacingMd),
                Text(
                  '${strings.deliveryWindow} · ${windowLabel(quote.window)}',
                ),
                Text(
                  expired
                      ? strings.quoteExpired
                      : '${strings.checkoutExpires} · ${dateLabel(quote.expiresAt)}',
                ),
              ],
            ],
            footer: [
              if (quote != null)
                AmountRow(strings.checkoutPayable, quote.payable, strong: true),
              if (quote != null && !expired)
                FilledButton(
                  onPressed: _busy ? null : () => _place(quote),
                  child: Text(strings.checkoutPlace),
                )
              else
                FilledButton(
                  onPressed: _busy || !hasAddress ? null : () => _review(cart),
                  child: Text(strings.checkoutReview),
                ),
              if (_busy) const LinearProgressIndicator(),
            ],
          );
        },
      ),
    );
  }
}

class _PurchaseLayout extends StatelessWidget {
  const _PurchaseLayout({required this.body, required this.footer});

  final List<Widget> body;
  final List<Widget> footer;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final summary = DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(BrandMetrics.spacingMd),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: BrandMetrics.spacingSm,
          children: footer,
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final useInlineFooter =
            constraints.maxHeight < 460 ||
            MediaQuery.textScalerOf(context).scale(16) > 23;
        final list = ListView(
          padding: const EdgeInsets.all(BrandMetrics.spacingMd),
          children: [...body, if (useInlineFooter) summary],
        );
        if (useInlineFooter) return list;
        return Column(
          children: [
            Expanded(child: list),
            summary,
          ],
        );
      },
    );
  }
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
