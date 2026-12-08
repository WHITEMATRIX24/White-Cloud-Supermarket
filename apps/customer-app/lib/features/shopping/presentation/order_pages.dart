import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:white_cloud_customer/core/config/app_config.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';
import 'package:white_cloud_customer/core/widgets/brand_mark.dart';
import 'package:white_cloud_customer/core/widgets/empty_view.dart';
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
    _ => statusLabel(status),
  };
}

final _ordersProvider = FutureProvider.autoDispose<List<OrderSummary>>((
  ref,
) async {
  ref.watch(customerIdProvider);
  final shop = ref.watch(shopProvider);
  final orders = <OrderSummary>[];
  String? cursor;
  do {
    final page = requireResult(await shop.orders(after: cursor));
    orders.addAll(page.items);
    cursor = page.next;
  } while (cursor != null && ref.mounted);
  return orders..sort((a, b) => b.createdAt.compareTo(a.createdAt));
});

class OrdersPage extends ConsumerWidget {
  const OrdersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ShopPage(
    title: context.l10n.tabOrders,
    actions: [
      IconButton(
        tooltip: context.l10n.orderRefresh,
        icon: const Icon(Icons.refresh),
        onPressed: () => ref.invalidate(_ordersProvider),
      ),
    ],
    child: ShopAsync(
      ref.watch(_ordersProvider),
      retry: () => ref.invalidate(_ordersProvider),
      builder: (orders) => orders.isEmpty
          ? EmptyView(
              message: context.l10n.orderHistoryEmpty,
              icon: Icons.receipt_long_outlined,
            )
          : ListView.builder(
              padding: const EdgeInsets.all(BrandMetrics.spacingMd),
              itemCount: orders.length,
              itemBuilder: (_, index) {
                final summary = orders[index];
                return Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.receipt_long_outlined),
                    ),
                    title: Text(summary.order.reference),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(dateLabel(summary.createdAt)),
                        const SizedBox(height: BrandMetrics.spacingXs),
                        Wrap(
                          spacing: BrandMetrics.spacingSm,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            StatusPill(
                              _trackingStatus(context, summary.order.status),
                            ),
                            Text(money(summary.payable)),
                          ],
                        ),
                      ],
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/orders/${summary.order.id}'),
                  ),
                );
              },
            ),
    ),
  );
}

class OrderPage extends ConsumerStatefulWidget {
  const OrderPage(this.id, {super.key});
  final String id;

  @override
  ConsumerState<OrderPage> createState() => _OrderPageState();
}

class _OrderPageState extends ConsumerState<OrderPage>
    with WidgetsBindingObserver {
  Timer? _poll;
  int _polls = 0;
  bool _active = true;
  bool _busy = false;
  bool _launchFailed = false;
  Object? _error;
  HostedPayment? _hosted;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _schedulePoll();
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
    if (refreshHistory) {
      ref.invalidate(_ordersProvider);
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
    return ShopPage(
      title: strings.orderTitle,
      actions: [
        IconButton(
          tooltip: strings.orderRefresh,
          onPressed: _refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
      child: ShopAsync(
        ref.watch(orderProvider(widget.id)),
        retry: _refresh,
        builder: (detail) {
          final order = detail.summary.order;
          final expired = !order.reservationDeadline.isAfter(DateTime.now());
          final canPay = order.status == 'PENDING_PAYMENT' && !expired;
          final canCancel =
              canPay ||
              const {'CONFIRMED', 'PICKING', 'PACKED'}.contains(order.status);
          final payment = ref.watch(paymentProvider(widget.id));
          return ListView(
            padding: const EdgeInsets.all(BrandMetrics.spacingMd),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(BrandMetrics.spacingMd),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (order.status == 'CONFIRMED')
                        const BrandMark(
                          variant: BrandMarkVariant.horizontal,
                          width: 155,
                        ),
                      Text(
                        order.reference,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: BrandMetrics.spacingSm),
                      StatusPill(
                        _trackingStatus(context, order.status),
                        warning:
                            detail.safetyBlocked ||
                            order.status == 'PAYMENT_EXPIRED',
                      ),
                      const SizedBox(height: BrandMetrics.spacingMd),
                      _OrderFact(
                        icon: Icons.schedule,
                        label: strings.deliveryWindow,
                        value: windowLabel(detail.summary.window),
                      ),
                      const SizedBox(height: BrandMetrics.spacingSm),
                      _OrderFact(
                        icon: Icons.location_on_outlined,
                        label: strings.shopDeliverTo,
                        value:
                            '${detail.address.fields.building}, ${detail.address.fields.street}',
                      ),
                    ],
                  ),
                ),
              ),
              if (_error != null) Text(failureText(context, _error)),
              if (_busy) const LinearProgressIndicator(),
              const SizedBox(height: BrandMetrics.spacingMd),
              Text(
                strings.paymentTitle,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              ShopAsync(
                payment,
                retry: () => ref.invalidate(paymentProvider(widget.id)),
                builder: (status) {
                  final hosted = _hosted;
                  final now = DateTime.now();
                  final usableLink =
                      hosted != null &&
                      status.status == 'PENDING' &&
                      hosted.expiresAt.isAfter(now) &&
                      status.attempts.any(
                        (attempt) =>
                            attempt.id == hosted.id &&
                            attempt.state == 'OPEN' &&
                            attempt.expiresAt.isAfter(now),
                      );
                  final expires =
                      order.status == 'PAYMENT_EXPIRED' ||
                      (order.status == 'PENDING_PAYMENT' && expired);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        expires
                            ? strings.paymentExpired
                            : switch (status.status) {
                                'PENDING' => strings.paymentPending,
                                'FAILED' => strings.paymentFailed,
                                _ =>
                                  status.doorPayment == null
                                      ? statusLabel(status.status)
                                      : '${statusLabel(status.status)} · ${statusLabel(status.doorPayment!.method)}',
                              },
                      ),
                      if (canPay) ...[
                        Text(
                          '${strings.paymentHold} · ${dateLabel(order.reservationDeadline)}',
                        ),
                        if (usableLink &&
                            hosted.url.host == 'checkout.example.invalid' &&
                            AppConfig.flavor == Flavor.dev)
                          Text(strings.paymentTest)
                        else if (usableLink)
                          FilledButton(
                            onPressed: _busy ? null : () => _open(hosted),
                            child: Text(strings.paymentOpen),
                          )
                        else
                          FilledButton(
                            onPressed: _busy ? null : _startPayment,
                            child: Text(
                              status.status == 'FAILED' || hosted != null
                                  ? strings.paymentRetry
                                  : strings.paymentOpen,
                            ),
                          ),
                        if (_launchFailed) Text(strings.paymentLaunchFailed),
                      ],
                      if (status.refunds.isNotEmpty ||
                          status.offlineRefunded > 0) ...[
                        Text(
                          strings.paymentRefunds,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        for (final refund in status.refunds)
                          AmountRow(statusLabel(refund.state), refund.amount),
                        if (status.offlineRefunded > 0)
                          AmountRow(
                            strings.paymentRefunds,
                            status.offlineRefunded,
                          ),
                      ],
                      AmountRow(
                        strings.checkoutPayable,
                        status.payable,
                        strong: true,
                      ),
                    ],
                  );
                },
              ),
              const Divider(),
              for (final line in detail.lines)
                AmountRow('${line.name} × ${line.quantity}', line.tax.gross),
              AmountRow(strings.checkoutSubtotal, detail.merchandise),
              AmountRow(strings.checkoutDelivery, detail.deliveryFee),
              AmountRow(strings.checkoutTax, detail.totalTax),
              const Divider(),
              Text(
                strings.orderTimeline,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (detail.history.isNotEmpty)
                Card(
                  child: Column(
                    children: [
                      for (final (index, event)
                          in detail.history.reversed.indexed)
                        ListTile(
                          leading: Icon(
                            index == 0
                                ? Icons.radio_button_checked
                                : Icons.check_circle_outline,
                          ),
                          title: Text(_trackingStatus(context, event.status)),
                          subtitle: Text(dateLabel(event.at)),
                        ),
                    ],
                  ),
                ),
              if (canCancel)
                OutlinedButton(
                  onPressed: _busy ? null : () => _cancel(order),
                  child: Text(strings.orderCancel),
                ),
              if (const {'DELIVERED', 'CLOSED_FAILED'}.contains(order.status))
                OutlinedButton(
                  onPressed: () => context.push('/orders/${order.id}/invoice'),
                  child: Text(strings.orderInvoice),
                ),
              TextButton(
                onPressed: () => context.push('/orders/${order.id}/support'),
                child: Text(strings.supportCreate),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _OrderFact extends StatelessWidget {
  const _OrderFact({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 20),
      const SizedBox(width: BrandMetrics.spacingSm),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelMedium),
            Text(value),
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
      child: missing
          ? ErrorView(message: strings.orderInvoicePending, onRetry: retry)
          : ShopAsync(
              result,
              retry: retry,
              builder: (document) => ListView(
                padding: const EdgeInsets.all(BrandMetrics.spacingMd),
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: BrandMark(width: 180),
                  ),
                  const SizedBox(height: BrandMetrics.spacingMd),
                  SelectableText(
                    document.number,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Text(
                    '${strings.invoiceIssued} · ${dateLabel(document.issuedAt)}',
                  ),
                  ListTile(
                    title: Text(strings.invoiceSeller),
                    subtitle: SelectableText(
                      '${document.seller}\n${document.billingAddress}\nGSTIN ${document.gstin}',
                    ),
                  ),
                  ListTile(
                    title: Text(strings.invoiceDelivery),
                    subtitle: Text(
                      '${document.recipient}\n${document.deliveryAddress}\n'
                      '${strings.invoiceSupply} · ${document.placeOfSupply}',
                    ),
                  ),
                  for (final line in document.lines)
                    AmountRow('${line.name} × ${line.quantity}', line.gross),
                  AmountRow(strings.checkoutDelivery, document.deliveryCharge),
                  AmountRow(
                    strings.checkoutPayable,
                    document.total,
                    strong: true,
                  ),
                  FiscalActions(invoice: document),
                  const Divider(),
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
                                ListTile(
                                  title: Text(credit.number),
                                  subtitle: Text(
                                    '${dateLabel(credit.issuedAt)} · ${credit.reason}',
                                  ),
                                  trailing: Text(money(credit.amount)),
                                  onTap: () => showDialog<void>(
                                    context: context,
                                    builder: (_) =>
                                        _CreditPreview(id, credit, document),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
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
