import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart'
    show BrandStatus, BrandStatusTone;
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';
import 'package:white_cloud_customer/core/widgets/customer_design.dart';
import 'package:white_cloud_customer/core/widgets/error_view.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

String money(int paise) =>
    NumberFormat.currency(locale: 'en_IN', symbol: '₹').format(paise / 100);

String compactMoney(int paise) => NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: paise % 100 == 0 ? 0 : 2,
).format(paise / 100);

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
      'COMBO_OVERLAPPING_COMPONENTS' => strings.comboOverlap,
      'COMBO_COMPONENTS_OR_PRICE_UNAVAILABLE' ||
      'COMBO_TAX_CONFIGURATION_REQUIRED' ||
      'STOCK_UNAVAILABLE' ||
      'CART_ITEMS_UNAVAILABLE_AT_STORE' ||
      'PRODUCT_VERSION_CHANGED' => strings.productsUnavailable,
      'CAPACITY_UNAVAILABLE' ||
      'DELIVERY_CAPACITY_UNAVAILABLE' => strings.capacityUnavailable,
      'STORE_CLOSED' || 'STORE_UNAVAILABLE' => strings.storeClosed,
      'QUOTE_EXPIRED' => strings.quoteExpired,
      'CART_ADDRESS_CHANGED' => strings.chooseCartAddress,
      'CART_PAYMENT_PENDING' => strings.cartPendingBody,
      'PAY_AT_DOOR_DISABLED' => strings.checkoutCodUnavailable,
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
    this.appBar,
    this.showAppBar = true,
    super.key,
  });
  final String title;
  final Widget child;
  final List<Widget>? actions;
  final PreferredSizeWidget? appBar;
  final bool showAppBar;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: showAppBar
        ? appBar ??
              AppBar(
                title: Text(title),
                actions: actions,
                leading: Navigator.canPop(context)
                    ? const Padding(
                        padding: EdgeInsets.only(left: 12),
                        child: CustomerBackButton(),
                      )
                    : null,
              )
        : null,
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

class CustomerActionLayout extends StatelessWidget {
  const CustomerActionLayout({
    required this.body,
    required this.footer,
    this.raised = true,
    super.key,
  });

  final List<Widget> body;
  final List<Widget> footer;
  final bool raised;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final inline =
          constraints.maxHeight < 450 ||
          MediaQuery.textScalerOf(context).scale(16) > 23;
      final actions = DecoratedBox(
        decoration: !raised
            ? const BoxDecoration()
            : BoxDecoration(
                color: context.wcSurface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(26),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x2026216a),
                    blurRadius: 20,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: footer,
          ),
        ),
      );
      final scroll = ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ...body,
          if (inline) ...[const SizedBox(height: 16), actions],
        ],
      );
      return inline
          ? scroll
          : Column(
              children: [
                Expanded(child: scroll),
                actions,
              ],
            );
    },
  );
}

class CustomerNote extends StatelessWidget {
  const CustomerNote({
    required this.icon,
    required this.title,
    this.body,
    this.mint = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? body;
  final bool mint;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: mint ? context.wcMint : context.wcTint,
      borderRadius: BorderRadius.circular(20),
    ),
    padding: const EdgeInsets.all(14),
    child: Row(
      children: [
        Icon(icon, color: mint ? context.wcMintInk : context.wcPrimary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: mint ? context.wcMintInk : context.wcInk,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (body != null) Text(body!),
            ],
          ),
        ),
      ],
    ),
  );
}

class CheckoutSteps extends StatelessWidget {
  const CheckoutSteps({required this.step, super.key});

  final int step;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 5,
    children: [
      for (var index = 1; index <= 3; index++)
        Expanded(
          child: SizedBox(
            height: 4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: index <= step ? context.wcPrimary : context.wcBorder,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
    ],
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
                color: context.wcTint,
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
  Widget build(BuildContext context) => BrandStatus(
    label,
    tone: warning ? BrandStatusTone.warning : BrandStatusTone.success,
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

enum CloudArt {
  cart,
  orders,
  profile,
  scooter,
  house,
  phone,
  tray,
  peek;

  Widget image({double? width}) => Image.asset(
    'assets/redesign/cloud_$name.webp',
    width: width,
    fit: BoxFit.contain,
    filterQuality: switch (this) {
      CloudArt.cart ||
      CloudArt.orders ||
      CloudArt.profile => FilterQuality.high,
      _ => FilterQuality.medium,
    },
    excludeFromSemantics: true,
  );
}

class CloudEmpty extends StatelessWidget {
  const CloudEmpty(
    this.art,
    this.title, {
    this.action,
    this.description,
    super.key,
  });
  final CloudArt art;
  final String title;
  final Widget? action;
  final String? description;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (art == CloudArt.cart ||
              art == CloudArt.orders ||
              art == CloudArt.profile)
            art.image(width: 210)
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: art.image(width: art == CloudArt.house ? 116 : 150),
            ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: art == CloudArt.house
                ? Theme.of(context).textTheme.bodyLarge
                : Theme.of(context).textTheme.headlineSmall,
          ),
          if (description != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                description!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
          if (action != null)
            Padding(padding: const EdgeInsets.only(top: 22), child: action),
        ],
      ),
    ),
  );
}

class CloudBanner extends StatelessWidget {
  const CloudBanner(this.art, this.content, {super.key});
  final CloudArt art;
  final Widget content;
  @override
  Widget build(BuildContext context) {
    final legacy = art == CloudArt.phone || art == CloudArt.scooter;
    final background = legacy
        ? (art == CloudArt.phone
              ? const Color(0xfff4e7fe)
              : const Color(0xffefdeff))
        : context.wcTint;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: ColoredBox(
        color: background,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 10, 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow =
                  constraints.maxWidth < 265 ||
                  MediaQuery.textScalerOf(context).scale(16) > 22;
              final illustration = ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: narrow ? 100 : 116,
                  maxHeight: 132,
                ),
                child: legacy
                    ? ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (bounds) => const RadialGradient(
                          radius: .68,
                          colors: [
                            Colors.white,
                            Colors.white,
                            Colors.transparent,
                          ],
                          stops: [0, .68, 1],
                        ).createShader(bounds),
                        child: art.image(),
                      )
                    : art.image(),
              );
              final text = legacy
                  ? Theme(data: AppTheme.light(), child: content)
                  : content;
              return narrow
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Align(child: illustration),
                        const SizedBox(height: 8),
                        text,
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(child: text),
                        const SizedBox(width: 10),
                        illustration,
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }
}

String compactOrderReference(String value) {
  if (value.length <= 16) return value;
  return '${value.substring(0, 8)}…${value.substring(value.length - 5)}';
}
