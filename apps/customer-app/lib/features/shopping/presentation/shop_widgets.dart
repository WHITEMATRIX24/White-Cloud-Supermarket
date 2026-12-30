import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart' hide ShimmerEffect;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lottie/lottie.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:skeletonizer/skeletonizer.dart';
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

String dateLabel(BuildContext context, DateTime value) => DateFormat(
  'd MMM, h:mm a',
  Localizations.localeOf(context).languageCode,
).format(value.toUtc().add(const Duration(hours: 5, minutes: 30)));

String windowLabel(BuildContext context, DeliveryWindow window) =>
    '${dateLabel(context, window.start)} – ${dateLabel(context, window.end)}';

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
    this.floatingAction,
    super.key,
  });
  final String title;
  final Widget child;
  final List<Widget>? actions;
  final PreferredSizeWidget? appBar;
  final bool showAppBar;
  final Widget? floatingAction;

  @override
  Widget build(BuildContext context) => Scaffold(
    floatingActionButton: floatingAction,
    floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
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
    this.bodyPadding = const EdgeInsets.all(20),
    this.floating,
    this.compactFooter = false,
    this.raised = true,
    super.key,
  });

  final List<Widget> body;
  final List<Widget> footer;
  final EdgeInsets bodyPadding;
  final Widget? floating;
  final bool compactFooter;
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
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(compactFooter ? 8 : 26),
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
          padding: compactFooter
              ? const EdgeInsets.symmetric(horizontal: 16, vertical: 10)
              : const EdgeInsets.fromLTRB(20, 14, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: footer,
          ),
        ),
      );
      final scroll = ListView(
        padding: bodyPadding,
        children: [
          ...body,
          if (floating != null && !inline) const SizedBox(height: 90),
          if (inline) ?floating,
          if (inline) ...[const SizedBox(height: 16), actions],
        ],
      );
      return inline
          ? scroll
          : Column(
              children: [
                Expanded(
                  child: floating == null
                      ? scroll
                      : Stack(
                          children: [
                            Positioned.fill(child: scroll),
                            Positioned(
                              left: 12,
                              right: 12,
                              bottom: 10,
                              child: floating!,
                            ),
                          ],
                        ),
                ),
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
  Widget build(BuildContext context) {
    final labels = [
      context.l10n.shopAddress,
      context.l10n.redesignReviewOrder,
      context.l10n.paymentTitle,
    ];
    const icons = [
      LucideIcons.mapPin,
      LucideIcons.clipboardList,
      LucideIcons.wallet,
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        for (final (i, label) in labels.indexed)
          Expanded(
            child: Semantics(
              selected: i + 1 == step,
              child: Column(
                spacing: 6,
                children: [
                  AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: i + 1 < step
                          ? context.wcMint
                          : i + 1 == step
                          ? context.wcPrimary
                          : context.wcTint,
                    ),
                    child: Icon(
                      i + 1 < step ? LucideIcons.check : icons[i],
                      size: 19,
                      color: i + 1 < step
                          ? context.wcMintInk
                          : i + 1 == step
                          ? context.wcOnPrimary
                          : context.wcPrimary,
                    ),
                  ),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: i + 1 == step
                          ? FontWeight.w800
                          : FontWeight.w500,
                      color: i + 1 == step ? context.wcPrimary : context.wcInk,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class ShopAsync<T> extends StatelessWidget {
  const ShopAsync(
    this.value, {
    required this.retry,
    required this.builder,
    this.keepOnRefresh = false,
    super.key,
  });
  final AsyncValue<T> value;
  final bool keepOnRefresh;
  final VoidCallback retry;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) => value.when(
    skipError: false,
    skipLoadingOnRefresh: keepOnRefresh,
    data: builder,
    error: (failure, _) =>
        ErrorView(message: failureText(context, failure), onRetry: retry),
    loading: () => const _ShopLoading(),
  );
}

class _ShopLoading extends StatelessWidget {
  const _ShopLoading();

  @override
  Widget build(BuildContext context) {
    final base = context.wcBorder;
    return Semantics(
      label: context.l10n.shopWorking,
      excludeSemantics: true,
      child: Skeletonizer.zone(
        effect: MediaQuery.disableAnimationsOf(context)
            ? SolidColorEffect(color: base)
            : ShimmerEffect(baseColor: base, highlightColor: context.wcTint),
        child: const SingleChildScrollView(
          physics: NeverScrollableScrollPhysics(),
          padding: EdgeInsets.all(BrandMetrics.spacingMd),
          child: Column(
            spacing: BrandMetrics.spacingMd,
            children: [_LoadingRow(), _LoadingRow(), _LoadingRow()],
          ),
        ),
      ),
    );
  }
}

class _LoadingRow extends StatelessWidget {
  const _LoadingRow();

  @override
  Widget build(BuildContext context) => const Row(
    spacing: 12,
    children: [
      Bone.square(size: 48, uniRadius: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            FractionallySizedBox(
              widthFactor: .78,
              child: Bone(height: 12, uniRadius: 6),
            ),
            FractionallySizedBox(
              widthFactor: .44,
              child: Bone(height: 10, uniRadius: 5),
            ),
          ],
        ),
      ),
    ],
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
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: CustomerType.body,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: BrandMetrics.spacingSm),
        Text(
          money(paise),
          style: strong
              ? CustomerType.price.copyWith(fontSize: 17, color: context.wcInk)
              : const TextStyle(
                  fontFamily: CustomerType.body,
                  fontWeight: FontWeight.w500,
                ),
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

class CloudMoment extends StatelessWidget {
  const CloudMoment(
    this.art, {
    required this.width,
    this.celebrate = false,
    super.key,
  });

  final CloudArt art;
  final double width;
  final bool celebrate;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final picture = Stack(
      children: [
        art.image(width: width),
        if (celebrate && !reduced)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Lottie.asset(
                  'assets/redesign/cloud_sparkles.json',
                  repeat: false,
                  fit: BoxFit.fill,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
      ],
    );
    if (reduced || !celebrate && art != CloudArt.scooter) return picture;
    return picture.animate().move(
      begin: art == CloudArt.scooter ? const Offset(-9, 0) : const Offset(0, 5),
      end: Offset.zero,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }
}

class CartAddedMessage extends StatelessWidget {
  const CartAddedMessage(this.productName, {super.key});
  final String productName;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    children: [
      const CloudMoment(CloudArt.cart, width: 46, celebrate: true),
      Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.productAdded,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            Text(productName, maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    ],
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
            CloudMoment(art, width: 210, celebrate: true)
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

InputDecoration marketSearchDecoration(BuildContext context, String hint) =>
    InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: context.wcSurface,
      prefixIcon: Icon(LucideIcons.search, size: 21, color: context.wcPrimary),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: context.wcBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: context.wcPrimary, width: 1.6),
      ),
    );

class MarketHeading extends StatelessWidget {
  const MarketHeading(
    this.label,
    this.icon, {
    this.action,
    this.mint = false,
    super.key,
  });
  final String label;
  final IconData icon;
  final Widget? action;
  final bool mint;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final stacked =
          action != null &&
          (bounds.maxWidth < 300 ||
              MediaQuery.textScalerOf(context).scale(16) > 20);
      final heading = Row(
        spacing: 10,
        children: [
          CustomerBadge(icon, mint: mint, size: 34),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                label,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.4,
                ),
              ),
            ),
          ),
          if (!stacked && action != null) action!,
        ],
      );
      if (!stacked) return heading;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [heading, action!],
      );
    },
  );
}
