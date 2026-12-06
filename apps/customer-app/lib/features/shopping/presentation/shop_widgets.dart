import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';
import 'package:white_cloud_customer/core/widgets/error_view.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

String money(int paise) =>
    NumberFormat.currency(locale: 'en_IN', symbol: '₹').format(paise / 100);

String dateLabel(DateTime value) => DateFormat(
  'd MMM, h:mm a',
).format(value.toUtc().add(const Duration(hours: 5, minutes: 30)));

String windowLabel(DeliveryWindow window) =>
    '${dateLabel(window.start)} – ${dateLabel(window.end)}';

String statusLabel(String value) => value
    .toLowerCase()
    .split('_')
    .where((word) => word.isNotEmpty)
    .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
    .join(' ');

String failureText(BuildContext context, Object? failure) {
  final strings = context.l10n;
  if (failure is NetworkFailure) return strings.shopOffline;
  if (failure case ServerFailure(:final code, :final statusCode)) {
    return switch (code) {
      'CART_REVISION_CONFLICT' ||
      'ORDER_REVISION_CONFLICT' ||
      'ADDRESS_REVISION_CONFLICT' ||
      'CHECKOUT_CART_CHANGED' => strings.shopChanged,
      'PRICE_CHANGED' || 'QUOTE_PRICE_CHANGED' => strings.priceChanged,
      'STOCK_UNAVAILABLE' ||
      'CART_ITEMS_UNAVAILABLE_AT_STORE' ||
      'PRODUCT_VERSION_CHANGED' => strings.productsUnavailable,
      'CAPACITY_UNAVAILABLE' ||
      'DELIVERY_CAPACITY_UNAVAILABLE' => strings.capacityUnavailable,
      'STORE_CLOSED' || 'STORE_UNAVAILABLE' => strings.storeClosed,
      'QUOTE_EXPIRED' => strings.quoteExpired,
      'CART_ADDRESS_CHANGED' => strings.chooseCartAddress,
      _ => switch (statusCode) {
        401 => strings.sessionExpired,
        403 => strings.shopDenied,
        409 => strings.shopChanged,
        422 => strings.shopInvalid,
        429 => strings.authThrottled,
        _ => strings.shopUnavailable,
      },
    };
  }
  return strings.shopUnavailable;
}

class ShopPage extends StatelessWidget {
  const ShopPage({
    required this.title,
    required this.child,
    this.actions,
    super.key,
  });
  final String title;
  final Widget child;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title), actions: actions),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: child,
        ),
      ),
    ),
  );
}

class ShopAsync<T> extends StatelessWidget {
  const ShopAsync(
    this.value, {
    required this.retry,
    required this.builder,
    super.key,
  });
  final AsyncValue<T> value;
  final VoidCallback retry;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) => value.when(
    skipError: false,
    skipLoadingOnRefresh: false,
    data: builder,
    error: (failure, _) =>
        ErrorView(message: failureText(context, failure), onRetry: retry),
    loading: () => Semantics(
      label: context.l10n.shopWorking,
      child: Padding(
        padding: const EdgeInsets.all(BrandMetrics.spacingMd),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(
            3,
            (_) => Container(
              height: 40,
              margin: const EdgeInsets.only(bottom: BrandMetrics.spacingSm),
              decoration: BoxDecoration(
                color: BrandColors.lavender,
                borderRadius: BorderRadius.circular(BrandMetrics.radiusControl),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.label, {this.warning = false, super.key});
  final String label;
  final bool warning;

  @override
  Widget build(BuildContext context) => Chip(
    avatar: Icon(
      warning ? Icons.info_outline_rounded : Icons.circle,
      size: warning ? 17 : 9,
      color: warning ? BrandColors.warningForeground : BrandColors.success,
    ),
    label: Text(label),
    backgroundColor: BrandColors.lavender,
    side: BorderSide.none,
  );
}

class AmountRow extends StatelessWidget {
  const AmountRow(this.label, this.paise, {this.strong = false, super.key});
  final String label;
  final int paise;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: BrandMetrics.spacingXs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label)),
        const SizedBox(width: BrandMetrics.spacingSm),
        Text(
          money(paise),
          style: strong ? Theme.of(context).textTheme.titleMedium : null,
        ),
      ],
    ),
  );
}
