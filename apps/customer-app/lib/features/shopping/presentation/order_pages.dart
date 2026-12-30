import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:white_cloud_customer/core/config/app_config.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';
import 'package:white_cloud_customer/core/widgets/brand_mark.dart';
import 'package:white_cloud_customer/core/widgets/customer_design.dart';
import 'package:white_cloud_customer/core/widgets/error_view.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/fiscal_document.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

String _trackingStatus(BuildContext context, String status) {
  final strings = context.l10n;
  return switch (status) {
    'PENDING_PAYMENT' => strings.trackingAwaitingPayment,
    'PAYMENT_EXPIRED' => strings.trackingPaymentExpired,
    'CANCELLED' => strings.trackingCancelled,
    'CONFIRMED' => strings.orderConfirmed,
    'PICKING' => strings.trackingPicking,
    'PACKED' => strings.trackingPacked,
    'CANCEL_REQUESTED' => strings.trackingCancelRequested,
    'OUT_FOR_DELIVERY' => strings.trackingOutForDelivery,
    'DELIVERED' => strings.trackingDelivered,
    'DELIVERY_FAILED' => strings.trackingDeliveryFailed,
    'RETURN_RECEIVED' => strings.trackingReturnReceived,
    'CLOSED_FAILED' => strings.trackingClosedFailed,
    _ => context.l10n.statusLabel(status),
  };
}

const _fulfilmentStages = [
  'CONFIRMED',
  'PICKING',
  'PACKED',
  'OUT_FOR_DELIVERY',
  'DELIVERED',
];
const _trackingUpdates = {
  'CONFIRMED',
  'PICKING',
  'PACKED',
  'OUT_FOR_DELIVERY',
  'CANCEL_REQUESTED',
  'DELIVERY_FAILED',
};

const _closedOrders = {
  'DELIVERED',
  'CANCELLED',
  'PAYMENT_EXPIRED',
  'CLOSED_FAILED',
  'RETURN_RECEIVED',
};

enum _OrderFilter { all, active, completed }

class OrdersPage extends ConsumerStatefulWidget {
  const OrdersPage({this.invoices = false, super.key});
  final bool invoices;

  @override
  ConsumerState<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends ConsumerState<OrdersPage> {
  late _OrderFilter _filter = widget.invoices
      ? _OrderFilter.completed
      : _OrderFilter.all;

  @override
  void didUpdateWidget(covariant OrdersPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.invoices != oldWidget.invoices) {
      _filter = widget.invoices ? _OrderFilter.completed : _OrderFilter.all;
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    return ShopPage(
      title: strings.redesignMyOrders,
      showAppBar: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  strings.redesignMyOrders,
                  style: Theme.of(
                    context,
                  ).textTheme.headlineMedium?.copyWith(color: context.wcInk),
                ),
                const SizedBox(height: 12),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.wcTint,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Row(
                      children: [
                        for (final (tab, label) in [
                          (_OrderFilter.all, strings.redesignAll),
                          (_OrderFilter.active, strings.redesignActive),
                          (_OrderFilter.completed, strings.redesignCompleted),
                        ])
                          Expanded(
                            child: Semantics(
                              selected: _filter == tab,
                              child: TextButton(
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(0, 48),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 8,
                                  ),
                                  foregroundColor: context.wcPrimary,
                                  backgroundColor: _filter == tab
                                      ? context.wcSurface
                                      : Colors.transparent,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                onPressed: () => setState(() => _filter = tab),
                                child: Text(label, textAlign: TextAlign.center),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ShopAsync(
              ref.watch(orderHistoryProvider),
              retry: () => ref.invalidate(orderHistoryProvider),
              builder: (orders) {
                final visible = orders
                    .where(
                      (summary) => switch (_filter) {
                        _OrderFilter.all => true,
                        _OrderFilter.active => !_closedOrders.contains(
                          summary.order.status,
                        ),
                        _OrderFilter.completed => _closedOrders.contains(
                          summary.order.status,
                        ),
                      },
                    )
                    .toList();
                return RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(orderHistoryProvider);
                    try {
                      await ref.read(orderHistoryProvider.future);
                    } on Failure {
                      // The order list renders the failed request.
                    }
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    children: [
                      if (visible.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 32),
                          child: CloudEmpty(
                            CloudArt.orders,
                            strings.orderHistoryEmpty,
                            action: OutlinedButton(
                              onPressed: () => context.go('/'),
                              child: Text(strings.shopBrowse),
                            ),
                          ),
                        ),
                      for (final summary in visible)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _OrderSummaryCard(summary: summary),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderSummaryCard extends ConsumerWidget {
  const _OrderSummaryCard({required this.summary});
  final OrderSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.l10n;
    final order = summary.order;
    final active = !_closedOrders.contains(order.status);
    final canViewInvoice = order.status == 'DELIVERED';
    final detail = active ? ref.watch(orderProvider(order.id)).value : null;
    final itemCount = detail?.lines.shoppingLines.fold(
      0,
      (sum, item) => sum + item.quantity,
    );
    final target = '/orders/${order.id}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!active) ...[
                  const CustomerBadge(Icons.inventory_2_outlined),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        compactOrderReference(order.reference),
                        semanticsLabel: order.reference,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '${itemCount == null ? dateLabel(context, summary.createdAt) : strings.redesignItems(itemCount)} · ${money(summary.payable)}',
                        style: TextStyle(color: context.wcMuted),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: StatusPill(
                      _trackingStatus(context, order.status),
                      warning: const {
                        'CANCELLED',
                        'PAYMENT_EXPIRED',
                        'CLOSED_FAILED',
                      }.contains(order.status),
                    ),
                  ),
                ),
              ],
            ),
            if (active) ...[
              if (detail != null && detail.lines.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final item in detail.lines.shoppingLines.take(2))
                      Chip(
                        label: Text(
                          context.l10n.productLabel(item.name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              CustomerPrimaryButton(
                label: strings.redesignTrackOrder,
                onPressed: () => context.push(target),
              ),
            ] else ...[
              const SizedBox(height: 12),
              const Divider(height: 1),
              _OrderAction(
                icon: Icons.inventory_2_outlined,
                label: strings.orderTitle,
                onTap: () => context.push(target),
              ),
              if (canViewInvoice)
                _OrderAction(
                  icon: Icons.receipt_long_outlined,
                  label: strings.redesignViewInvoice,
                  onTap: () => context.push('$target/invoice'),
                ),
              _OrderAction(
                icon: Icons.support_agent_outlined,
                label: strings.supportCreate,
                onTap: () => context.push('$target/support'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OrderAction extends StatelessWidget {
  const _OrderAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
    minTileHeight: 44,
    leading: Icon(icon, color: context.wcPrimary, size: 20),
    title: Text(label),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}

class OrderPage extends ConsumerStatefulWidget {
  const OrderPage(this.id, {this.showConfirmation = false, super.key});
  final String id;
  final bool showConfirmation;

  @override
  ConsumerState<OrderPage> createState() => _OrderPageState();
}

class _OrderPageState extends ConsumerState<OrderPage>
    with WidgetsBindingObserver {
  Timer? _poll;
  Timer? _trackingTimer;

  void _checkTracking() {
    if (!_active ||
        _busy ||
        _showDetails ||
        !TickerMode.valuesOf(context).enabled ||
        ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    final provider = orderProvider(widget.id);
    final read = ref.read(provider);
    final status = read.asData?.value.summary.order.status;
    if (read.isLoading || !_trackingUpdates.contains(status)) return;
    ref.invalidate(provider);
  }

  int _polls = 0;
  bool _active = true;
  bool _busy = false;
  bool _launchFailed = false;
  Object? _error;
  HostedPayment? _hosted;
  bool _dismissedConfirmation = false;
  bool _showDetails = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _schedulePoll();
    _trackingTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _checkTracking(),
    );
  }

  void _schedulePoll() {
    _poll?.cancel();
    if (!_active || _polls >= 9) return;
    final delay = Duration(seconds: 10 * (1 + _polls ~/ 3));
    _poll = Timer(delay, () {
      if (!mounted) return;
      final orderRead = ref.read(orderProvider(widget.id));
      final paymentRead = ref.read(paymentProvider(widget.id));
      final order = orderRead.value?.summary.order;
      if (order != null &&
          !const {
            'PENDING_PAYMENT',
            'PAYMENT_EXPIRED',
          }.contains(order.status)) {
        return;
      }
      if (!_busy && !orderRead.isLoading && !paymentRead.isLoading) {
        _polls++;
        _refresh(refreshHistory: false);
      }
      _schedulePoll();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _trackingTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (_active) {
      _refresh();
    } else {
      _poll?.cancel();
    }
  }

  void _refresh({bool refreshHistory = true}) {
    if (!mounted) return;
    ref.invalidate(orderProvider(widget.id));
    ref.invalidate(paymentProvider(widget.id));
    ref.invalidate(cartProvider);
    if (refreshHistory) {
      ref.invalidate(orderHistoryProvider);
      _polls = 0;
      _schedulePoll();
    }
  }

  Future<void> _startPayment() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _launchFailed = false;
      _error = null;
    });
    final repo = ref.read(shopProvider);
    final result = await ref.read(commandKeysProvider).run((
      'hosted-payment',
      widget.id,
    ), (key) => repo.startPayment(widget.id, key));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.failureOrNull;
      _hosted = result.valueOrNull;
    });
    _polls = 0;
    _schedulePoll();
    ref.invalidate(paymentProvider(widget.id));
  }

  Future<void> _open(HostedPayment hosted) async {
    if (_busy || !hosted.expiresAt.isAfter(DateTime.now())) return;
    final url = hosted.url;
    if (url.scheme != 'https' || url.host.isEmpty || url.userInfo.isNotEmpty) {
      setState(() => _launchFailed = true);
      return;
    }
    try {
      final opened = await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
      if (mounted) setState(() => _launchFailed = !opened);
    } on PlatformException {
      if (mounted) setState(() => _launchFailed = true);
    }
  }

  Future<void> _cancel(OrderRef order) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.orderCancel),
        content: Text(context.l10n.orderCancelPrompt),
        actions: [
          TextButton(
            onPressed: () => context.pop(false),
            child: Text(context.l10n.shopCancel),
          ),
          FilledButton(
            onPressed: () => context.pop(true),
            child: Text(context.l10n.orderCancel),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final repository = ref.read(shopProvider);
    final result = await ref.read(commandKeysProvider).run((
      'cancel',
      order.id,
      order.revision,
    ), (key) => repository.cancel(order, key));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.failureOrNull;
    });
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    ref.listen(orderProvider(widget.id), (previous, next) {
      final before = previous?.value?.summary.order.status;
      final after = next.asData?.value.summary.order.status;
      if (before != null && after != null && before != after) {
        ref.invalidate(orderHistoryProvider);
        ref.invalidate(paymentProvider(widget.id));
      }
    });
    final orderRead = ref.watch(orderProvider(widget.id));
    final loadedStatus = orderRead.value?.summary.order.status;
    final paymentStage = const {
      'PENDING_PAYMENT',
      'PAYMENT_EXPIRED',
    }.contains(loadedStatus);
    final confirmation =
        widget.showConfirmation &&
        !_dismissedConfirmation &&
        orderRead.value?.safetyBlocked == false &&
        loadedStatus == 'CONFIRMED';
    return ShopPage(
      title: paymentStage
          ? strings.paymentTitle
          : _showDetails
          ? strings.orderTitle
          : strings.redesignTrackOrder,
      showAppBar: !confirmation,
      actions: [
        IconButton(
          tooltip: strings.orderRefresh,
          onPressed: _refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
      child: ShopAsync(
        orderRead,
        keepOnRefresh: _trackingUpdates.contains(loadedStatus) && !_showDetails,
        retry: _refresh,
        builder: (detail) {
          final order = detail.summary.order;
          final payment = ref.watch(paymentProvider(widget.id));
          final expired = !order.reservationDeadline.isAfter(DateTime.now());
          final canPay = order.status == 'PENDING_PAYMENT' && !expired;
          final canCancel =
              canPay ||
              const {'CONFIRMED', 'PICKING', 'PACKED'}.contains(order.status);
          if (confirmation) {
            return _Confirmation(
              detail: detail,
              paid: payment.value?.status == 'PAID',
              collectionDue: payment.value?.status == 'COLLECTION_DUE',
              onTrack: () => setState(() => _dismissedConfirmation = true),
            );
          }
          if (paymentStage && !_showDetails) {
            return ShopAsync(
              payment,
              retry: () => ref.invalidate(paymentProvider(widget.id)),
              builder: (status) {
                final hosted = _hosted;
                final usable =
                    hosted != null &&
                    status.status == 'PENDING' &&
                    hosted.expiresAt.isAfter(DateTime.now()) &&
                    status.attempts.any(
                      (attempt) =>
                          attempt.id == hosted.id &&
                          attempt.state == 'OPEN' &&
                          attempt.expiresAt.isAfter(DateTime.now()),
                    );
                final testLink =
                    usable &&
                    hosted.url.host == 'checkout.example.invalid' &&
                    AppConfig.flavor == Flavor.dev;
                return CustomerActionLayout(
                  raised: false,
                  body: [
                    const CheckoutSteps(step: 3),
                    const SizedBox(height: 16),
                    _OrderHero(
                      icon: Icons.credit_card_outlined,
                      title: strings.redesignPaySecurely,
                      subtitle: strings.redesignPaymentPartner,
                    ),
                    const SizedBox(height: 14),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              strings.redesignAmountToPay,
                              style: TextStyle(color: context.wcMuted),
                            ),
                            Text(
                              money(status.payable),
                              style: Theme.of(context).textTheme.headlineMedium
                                  ?.copyWith(
                                    fontSize: 38,
                                    fontFeatures:
                                        CustomerType.price.fontFeatures,
                                  ),
                            ),
                            const SizedBox(height: 14),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: context.wcCanvas,
                                border: Border.all(color: context.wcPrimary),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: ListTile(
                                leading: const CustomerBadge(
                                  Icons.credit_card_outlined,
                                  size: 40,
                                ),
                                title: Text(
                                  strings.redesignOnlinePayment,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                subtitle: Text(strings.redesignPaymentOptions),
                                trailing: Icon(
                                  Icons.check_circle,
                                  color: context.wcPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    CustomerNote(
                      icon: Icons.verified_user_outlined,
                      title: strings.redesignPaymentVerification,
                      mint: true,
                    ),
                    const SizedBox(height: 10),
                    if (!canPay)
                      Text(strings.paymentExpired)
                    else if (status.status == 'FAILED')
                      Text(strings.paymentFailed)
                    else if (testLink)
                      Text(strings.paymentTest)
                    else
                      Text(
                        '${strings.paymentHold} · ${dateLabel(context, order.reservationDeadline)}',
                        style: TextStyle(color: context.wcMuted),
                      ),
                    if (_error != null) Text(failureText(context, _error)),
                    if (_launchFailed) Text(strings.paymentLaunchFailed),
                  ],
                  footer: [
                    if (canPay && !testLink)
                      CustomerPrimaryButton(
                        label: status.status == 'FAILED' && !usable
                            ? strings.paymentRetry
                            : strings.redesignSecurePage,
                        onPressed: _busy
                            ? null
                            : usable
                            ? () => _open(hosted)
                            : _startPayment,
                      ),
                    TextButton(
                      onPressed: () => setState(() => _showDetails = true),
                      child: Text(strings.orderTitle),
                    ),
                    TextButton.icon(
                      onPressed: () =>
                          context.push('/orders/${order.id}/support'),
                      icon: const Icon(Icons.support_agent_outlined),
                      label: Text(strings.supportCreate),
                    ),
                    if (_busy) const LinearProgressIndicator(),
                  ],
                );
              },
            );
          }
          return CustomerActionLayout(
            raised: false,
            body: [
              OrderTrackingBanner(
                status: order.status,
                blocked: detail.safetyBlocked,
                reference: order.reference,
                window: detail.summary.window,
              ),
              if (_error != null) Text(failureText(context, _error)),
              if (_busy) const LinearProgressIndicator(),
              const SizedBox(height: 14),
              if (!_showDetails)
                _OrderTimeline(detail: detail)
              else ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          order.reference,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${strings.shopDeliverTo} · ${detail.address.fields.building}, ${detail.address.fields.street}',
                        ),
                        const SizedBox(height: 8),
                        for (final item in detail.lines.shoppingLines)
                          AmountRow(
                            '${context.l10n.productLabel(item.name)} × ${item.quantity}',
                            item.gross,
                          ),
                        AmountRow(strings.checkoutSubtotal, detail.merchandise),
                        AmountRow(strings.checkoutDelivery, detail.deliveryFee),
                        AmountRow(strings.checkoutTax, detail.totalTax),
                        const Divider(),
                        AmountRow(
                          strings.checkoutPayable,
                          detail.summary.payable,
                          strong: true,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                ShopAsync(
                  payment,
                  retry: () => ref.invalidate(paymentProvider(widget.id)),
                  builder: (state) => Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            strings.paymentTitle,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            state.doorPayment == null
                                ? context.l10n.statusLabel(state.status)
                                : '${context.l10n.statusLabel(state.status)} · ${context.l10n.statusLabel(state.doorPayment!.method)}',
                          ),
                          if (state.refunds.isNotEmpty ||
                              state.offlineRefunded > 0) ...[
                            const SizedBox(height: 8),
                            Text(
                              strings.paymentRefunds,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            for (final refund in state.refunds)
                              AmountRow(
                                context.l10n.statusLabel(refund.state),
                                refund.amount,
                              ),
                            if (state.offlineRefunded > 0)
                              AmountRow(
                                strings.paymentRefunds,
                                state.offlineRefunded,
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                if (canCancel)
                  TextButton(
                    onPressed: _busy ? null : () => _cancel(order),
                    child: Text(strings.orderCancel),
                  ),
              ],
              if (order.status == 'DELIVERED')
                _OrderAction(
                  icon: Icons.receipt_long_outlined,
                  label: strings.redesignViewInvoice,
                  onTap: () => context.push('/orders/${order.id}/invoice'),
                ),
              _OrderAction(
                icon: Icons.support_agent_outlined,
                label: strings.supportCreate,
                onTap: () => context.push('/orders/${order.id}/support'),
              ),
            ],
            footer: [
              OutlinedButton(
                onPressed: () => setState(() => _showDetails = !_showDetails),
                child: Text(
                  _showDetails
                      ? paymentStage
                            ? strings.paymentTitle
                            : strings.redesignTrackOrder
                      : strings.orderTitle,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _OrderHero extends StatelessWidget {
  const _OrderHero({
    required this.icon,
    required this.title,
    required this.subtitle,
  });
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => CustomerHero(
    color: const Color(0xff2aa49f),
    child: Padding(
      padding: const EdgeInsets.all(19),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: CustomerBadge(icon, mint: true),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(color: Colors.white70)),
        ],
      ),
    ),
  );
}

class _Confirmation extends StatelessWidget {
  const _Confirmation({
    required this.detail,
    required this.paid,
    required this.collectionDue,
    required this.onTrack,
  });
  final OrderDetail detail;
  final bool paid;
  final bool collectionDue;
  final VoidCallback onTrack;

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final summary = detail.summary;
    final units = detail.lines.shoppingLines.fold(
      0,
      (sum, item) => sum + item.quantity,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0, .48],
          colors: [context.wcMint, context.wcCanvas],
        ),
      ),
      child: CustomerActionLayout(
        raised: false,
        body: [
          const SizedBox(height: 12),
          const Center(
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                CloudMoment(CloudArt.orders, width: 158, celebrate: true),
                CircleAvatar(
                  radius: 21,
                  backgroundColor: CustomerColors.mintInk,
                  child: Icon(LucideIcons.check, color: Colors.white),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            strings.redesignAllSet,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 6),
          Text(
            strings.redesignConfirmedBody,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.wcMuted),
          ),
          if (collectionDue) ...[
            const SizedBox(height: 12),
            CustomerNote(
              icon: Icons.payments_outlined,
              title: strings.checkoutCashOnDelivery,
              body: strings.checkoutCashOnDeliveryBody,
              mint: true,
            ),
          ],
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.redesignOrderReference,
                    style: TextStyle(color: context.wcMuted),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          summary.order.reference,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      if (paid) StatusPill(strings.redesignPaid),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Divider(),
                  const SizedBox(height: 8),
                  AmountRow(
                    strings.checkoutPayable,
                    summary.payable,
                    strong: true,
                  ),
                  Text(
                    '${strings.deliveryWindow} · ${windowLabel(context, summary.window)}',
                  ),
                  Text(strings.redesignItems(units)),
                ],
              ),
            ),
          ),
        ],
        footer: [
          CustomerPrimaryButton(
            label: strings.redesignTrackOrder,
            onPressed: onTrack,
          ),
          OutlinedButton(
            onPressed: () => context.go('/'),
            child: Text(strings.redesignContinueShopping),
          ),
        ],
      ),
    );
  }
}

class OrderTrackingBanner extends StatelessWidget {
  const OrderTrackingBanner({
    required this.status,
    required this.blocked,
    required this.reference,
    required this.window,
    super.key,
  });
  final String status;
  final bool blocked;
  final String reference;
  final DeliveryWindow window;

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final stage = _fulfilmentStages.indexOf(status);
    final art = blocked
        ? null
        : switch (status) {
            'CONFIRMED' => CloudArt.orders,
            'PICKING' => CloudArt.cart,
            'PACKED' => CloudArt.tray,
            'OUT_FOR_DELIVERY' => CloudArt.scooter,
            'DELIVERED' => CloudArt.house,
            _ => null,
          };
    final delivered = !blocked && status == 'DELIVERED';
    final accent = delivered ? context.wcMintInk : context.wcPrimary;
    final title = !blocked && status == 'OUT_FOR_DELIVERY'
        ? strings.redesignOnItsWay
        : _trackingStatus(context, status);
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              delivered ? context.wcMint : context.wcTint,
              context.wcSurface,
            ],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: context.wcBorder),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 5,
                      children: [
                        Text(
                          reference,
                          style: TextStyle(
                            color: context.wcMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          title,
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                color: accent,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ],
                    ),
                  ),
                  if (art != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: CloudMoment(
                        art,
                        key: ValueKey(status),
                        width: 88,
                        celebrate: delivered,
                      ),
                    )
                  else
                    CustomerBadge(
                      blocked
                          ? LucideIcons.pause
                          : switch (status) {
                              'CANCELLED' => LucideIcons.circleX,
                              'CANCEL_REQUESTED' ||
                              'PENDING_PAYMENT' => LucideIcons.clock,
                              'RETURN_RECEIVED' => LucideIcons.packageCheck,
                              _ => LucideIcons.info,
                            },
                    ),
                ],
              ),
              if (blocked)
                CustomerNote(
                  icon: LucideIcons.circlePause,
                  title: strings.redesignOrderHold,
                )
              else if (stage >= 0) ...[
                Row(
                  spacing: 5,
                  children: [
                    for (var i = 0; i < _fulfilmentStages.length; i++)
                      Expanded(
                        child: AnimatedContainer(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 220),
                          height: 5,
                          decoration: BoxDecoration(
                            color: i <= stage ? accent : context.wcBorder,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      ),
                  ],
                ),
                if (!delivered)
                  Row(
                    spacing: 8,
                    children: [
                      Icon(LucideIcons.clock, color: accent, size: 18),
                      Expanded(
                        child: Text(
                          '${strings.deliveryWindow} · ${windowLabel(context, window)}',
                        ),
                      ),
                    ],
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderTimeline extends StatelessWidget {
  const _OrderTimeline({required this.detail});
  final OrderDetail detail;

  @override
  Widget build(BuildContext context) {
    const stages = _fulfilmentStages;
    final current = detail.safetyBlocked
        ? -1
        : stages.indexOf(detail.summary.order.status);
    final history = [...detail.history]..sort((a, b) => a.at.compareTo(b.at));
    final entries = current >= 0
        ? stages
        : [
            for (final event in history) event.status,
            if (history.lastOrNull?.status != detail.summary.order.status)
              detail.summary.order.status,
          ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            for (final (index, stage) in entries.indexed)
              _TimelineEntry(
                title: _trackingStatus(context, stage),
                event: current < 0
                    ? (index < history.length ? history[index] : null)
                    : history
                          .where((event) => event.status == stage)
                          .lastOrNull,
                number: index + 1,
                complete: current >= 0
                    ? index < current || current == stages.length - 1
                    : index < entries.length - 1,
                active: current >= 0
                    ? index == current && current != stages.length - 1
                    : index == entries.length - 1,
                last: index == entries.length - 1,
              ),
          ],
        ),
      ),
    );
  }
}

class _TimelineEntry extends StatelessWidget {
  const _TimelineEntry({
    required this.title,
    required this.event,
    required this.number,
    required this.complete,
    required this.active,
    required this.last,
  });
  final String title;
  final OrderEvent? event;
  final int number;
  final bool complete;
  final bool active;
  final bool last;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      if (!last)
        PositionedDirectional(
          start: 15,
          top: 19,
          bottom: 0,
          child: Container(
            width: 2,
            color: complete ? context.wcMint : context.wcBorder,
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(0, 5, 0, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: active
                  ? context.wcPrimary
                  : complete
                  ? context.wcMint
                  : context.wcTint,
              foregroundColor: active
                  ? context.wcOnPrimary
                  : complete
                  ? context.wcMintInk
                  : context.wcMuted,
              child: complete
                  ? const Icon(Icons.check_rounded, size: 17)
                  : Text('$number'),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: active || complete
                            ? context.wcInk
                            : context.wcMuted,
                      ),
                    ),
                    if (event case final value?)
                      Text(
                        dateLabel(context, value.at),
                        style: TextStyle(color: context.wcMuted),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

final _invoiceProvider = FutureProvider.autoDispose.family<Invoice, String>((
  ref,
  id,
) async {
  ref.watch(customerIdProvider);
  return requireResult(await ref.watch(shopProvider).invoice(id));
});
final _creditsProvider = FutureProvider.autoDispose
    .family<List<CreditNote>, String>((ref, id) async {
      ref.watch(customerIdProvider);
      return requireResult(await ref.watch(shopProvider).credits(id));
    });

class InvoicePage extends ConsumerWidget {
  const InvoicePage(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.l10n;
    final result = ref.watch(_invoiceProvider(id));
    final missing = switch (result.error) {
      ServerFailure(statusCode: 404) => true,
      _ => false,
    };
    void retry() => ref.invalidate(_invoiceProvider(id));
    return ShopPage(
      title: strings.orderInvoice,
      actions: [
        IconButton(
          tooltip: strings.supportCreate,
          onPressed: () => context.push('/orders/$id/support'),
          icon: const Icon(Icons.support_agent_outlined),
        ),
      ],
      child: CustomerActionLayout(
        raised: false,
        footer: [
          OutlinedButton.icon(
            onPressed: () => context.push('/orders/$id/support'),
            icon: const Icon(Icons.support_agent_outlined),
            label: Text(strings.supportCreate),
          ),
          TextButton(
            onPressed: () => context.push('/account/support'),
            child: Text(strings.supportTitle),
          ),
        ],
        body: [
          if (missing)
            ErrorView(message: strings.orderInvoicePending, onRetry: retry)
          else
            ShopAsync(
              result,
              retry: retry,
              builder: (document) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: BrandMark(
                      width: 156,
                      variant: BrandMarkVariant.horizontal,
                    ),
                  ),
                  const SizedBox(height: BrandMetrics.spacingMd),
                  SelectableText(
                    document.number,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Text(
                    '${strings.invoiceIssued} · ${dateLabel(context, document.issuedAt)}',
                  ),
                  const SizedBox(height: BrandMetrics.spacingMd),
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.storefront_outlined),
                          title: Text(strings.invoiceSeller),
                          subtitle: SelectableText(
                            '${document.seller}\n${document.billingAddress}\nGSTIN ${document.gstin}',
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.location_on_outlined),
                          title: Text(strings.invoiceDelivery),
                          subtitle: Text(
                            '${document.recipient}\n${document.deliveryAddress}\n'
                            '${strings.invoiceSupply} · ${document.placeOfSupply}',
                          ),
                        ),
                      ],
                    ),
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(BrandMetrics.spacingMd),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final line in document.lines)
                            AmountRow(
                              '${context.l10n.productLabel(line.name)} × ${line.quantity}',
                              line.gross,
                            ),
                          AmountRow(
                            strings.checkoutDelivery,
                            document.deliveryCharge,
                          ),
                          const Divider(),
                          AmountRow(
                            strings.checkoutPayable,
                            document.total,
                            strong: true,
                          ),
                          FiscalActions(invoice: document),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: BrandMetrics.spacingMd),
                  Text(
                    strings.orderCredits,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  ShopAsync(
                    ref.watch(_creditsProvider(id)),
                    retry: () => ref.invalidate(_creditsProvider(id)),
                    builder: (credits) => credits.isEmpty
                        ? Text(strings.orderCreditsEmpty)
                        : Column(
                            children: [
                              for (final credit in credits)
                                Card(
                                  child: ListTile(
                                    leading: const Icon(Icons.receipt_outlined),
                                    title: Text(credit.number),
                                    subtitle: Text(
                                      '${dateLabel(context, credit.issuedAt)} · ${credit.reason}',
                                    ),
                                    trailing: Text(money(credit.amount)),
                                    onTap: () => showDialog<void>(
                                      context: context,
                                      builder: (_) =>
                                          _CreditPreview(id, credit, document),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

final _creditDocumentProvider = FutureProvider.autoDispose
    .family<CreditDocument, (String, String)>((ref, key) async {
      ref.watch(customerIdProvider);
      return requireResult(
        await ref.watch(shopProvider).credit(key.$1, key.$2),
      );
    });

class _CreditPreview extends ConsumerWidget {
  const _CreditPreview(this.orderId, this.note, this.invoice);
  final String orderId;
  final CreditNote note;
  final Invoice invoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = _creditDocumentProvider((orderId, note.id));
    return AlertDialog(
      title: Text(note.number),
      scrollable: true,
      content: ShopAsync(
        ref.watch(provider),
        retry: () => ref.invalidate(provider),
        builder: (credit) {
          final delivery = credit.delivery;
          final deliveryTotal =
              delivery.taxable +
              delivery.cgst +
              delivery.sgst +
              delivery.igst +
              delivery.cess;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(credit.note.reason),
              Text(
                '${context.l10n.creditOriginalInvoice} ${credit.invoiceNumber}',
              ),
              for (final line in credit.lines)
                AmountRow(
                  line.description,
                  line.taxable + line.cgst + line.sgst + line.igst + line.cess,
                ),
              if (deliveryTotal > 0)
                AmountRow(context.l10n.checkoutDelivery, deliveryTotal),
              AmountRow(
                context.l10n.creditTotal,
                credit.note.amount,
                strong: true,
              ),
              FiscalActions(invoice: invoice, credit: credit),
            ],
          );
        },
      ),
    );
  }
}
