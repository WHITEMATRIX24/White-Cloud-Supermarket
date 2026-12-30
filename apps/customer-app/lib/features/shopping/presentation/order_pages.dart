import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:white_cloud_customer/core/config/app_config.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';
import 'package:white_cloud_customer/core/widgets/brand_mark.dart';
import 'package:white_cloud_customer/core/widgets/customer_design.dart';
import 'package:white_cloud_customer/core/widgets/error_view.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/catalogue_pages.dart';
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

// Keep operational orders available for support and invoicing.
String _historyKey(String customer) => 'orders.hidden.v1.$customer';

final _hiddenOrders = FutureProvider.autoDispose.family<Set<String>, String>((
  ref,
  customer,
) async {
  final raw = await ref
      .watch(keyValueStoreProvider)
      .getString(_historyKey(customer));
  return raw == null
      ? <String>{}
      : (jsonDecode(raw) as List).cast<String>().toSet();
}, retry: (_, _) => null);

Future<void> _removeHistory(
  BuildContext context,
  WidgetRef ref,
  List<OrderSummary> rows, {
  bool clear = false,
  bool close = false,
}) async {
  final customer = ref.read(customerIdProvider);
  final closed = rows
      .where((s) => _closedOrders.contains(s.order.status))
      .toList();
  if (customer == null || closed.isEmpty) return;
  final l = context.l10n;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(clear ? l.clearOrderHistory : l.removeOrderHistory),
      content: Text(
        '${clear ? l.redesignItems(closed.length) : compactOrderReference(closed.single.order.reference)}\n\n${l.removeHistoryPrompt}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(l.shopRemove),
        ),
      ],
    ),
  );
  if (confirmed != true ||
      !context.mounted ||
      ref.read(customerIdProvider) != customer) {
    return;
  }
  final store = ref.read(keyValueStoreProvider);
  final provider = _hiddenOrders(customer);
  try {
    final ids = await ref.read(provider.future);
    if (!context.mounted || customer != ref.read(customerIdProvider)) return;
    final saved = await store.setString(
      _historyKey(customer),
      jsonEncode({...ids, for (final s in closed) s.order.id}.toList()),
    );
    if (!saved) throw StateError('History write failed');
    if (!context.mounted) return;
    ref.invalidate(provider);
    if (close && ModalRoute.isCurrentOf(context) == true) {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/orders');
      }
    }
  } on Object {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.saveItemsFailed)));
    }
  }
}

// Only read off-screen item names during search. Share reads with visible cards.
final _orderNames = FutureProvider.autoDispose<Map<String, List<String>>>((
  ref,
) async {
  final orders = await ref.watch(orderHistoryProvider.future);
  final names = <String, List<String>>{};
  for (final summary in orders) {
    if (!ref.mounted) break;
    final detail = await ref.watch(orderProvider(summary.order.id).future);
    names[summary.order.id] = [
      for (final item in detail.lines.shoppingLines) item.name,
    ];
  }
  return names;
}, retry: (_, _) => null);

class _OrdersPageState extends ConsumerState<OrdersPage> {
  late _OrderFilter _filter = widget.invoices
      ? _OrderFilter.completed
      : _OrderFilter.all;
  final _search = TextEditingController();
  String _query = '';
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant OrdersPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.invoices != oldWidget.invoices) {
      _filter = widget.invoices ? _OrderFilter.completed : _OrderFilter.all;
      _search.clear();
      _query = '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final history = ref.watch(orderHistoryProvider);
    final customer = ref.watch(customerIdProvider);
    final hidden =
        customer == null || widget.invoices || history.value?.isNotEmpty != true
        ? const AsyncData(<String>{})
        : ref.watch(_hiddenOrders(customer));
    final names = _query.isEmpty ? null : ref.watch(_orderNames);
    final rows = [
      for (final s in history.value ?? const <OrderSummary>[])
        if (!_closedOrders.contains(s.order.status) ||
            hidden.value?.contains(s.order.id) == false)
          s,
    ];
    bool matches(OrderSummary s) {
      final closed = _closedOrders.contains(s.order.status);
      if (_filter == _OrderFilter.active && closed ||
          _filter == _OrderFilter.completed && !closed) {
        return false;
      }
      if (_query.isEmpty) return true;
      return [
        s.order.reference,
        _trackingStatus(context, s.order.status),
        dateLabel(context, s.createdAt),
        compactMoney(s.payable),
        for (final name in names?.value?[s.order.id] ?? const <String>[]) ...[
          name,
          l.productLabel(name),
        ],
      ].any((v) => v.toLowerCase().contains(_query));
    }

    final visible = rows.where(matches).toList();
    return ShopPage(
      title: widget.invoices ? l.orderInvoice : l.redesignMyOrders,
      appBar: AppBar(
        backgroundColor: context.wcSurface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          widget.invoices ? l.orderInvoice : l.redesignMyOrders,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
        ),
        actions: [
          if (!widget.invoices &&
              rows.any((s) => _closedOrders.contains(s.order.status)))
            IconButton(
              tooltip: l.clearOrderHistory,
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () => _removeHistory(context, ref, rows, clear: true),
            ),
        ],
      ),
      child: ShopAsync(
        history,
        retry: () => ref.invalidate(orderHistoryProvider),
        builder: (_) => ShopAsync(
          hidden,
          retry: () {
            if (customer != null) ref.invalidate(_hiddenOrders(customer));
          },
          builder: (_) {
            return RefreshIndicator(
              onRefresh: () async {
                for (final s in rows) {
                  ref.invalidate(orderProvider(s.order.id));
                }
                ref.invalidate(orderHistoryProvider);
                try {
                  await ref.read(orderHistoryProvider.future);
                } on Failure {
                  /* displayed by ShopAsync */
                }
              },
              child: ListView.builder(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                itemCount: 1 + (visible.isEmpty ? 1 : visible.length),
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _search,
                          onChanged: (s) =>
                              setState(() => _query = s.trim().toLowerCase()),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: context.wcSurface,
                            hintText: l.searchOrders,
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: _search.text.isEmpty
                                ? null
                                : IconButton(
                                    onPressed: () {
                                      _search.clear();
                                      setState(() => _query = '');
                                    },
                                    icon: const Icon(Icons.close),
                                  ),
                          ),
                        ),
                        if (!widget.invoices)
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final (tab, label) in [
                                (_OrderFilter.all, l.redesignAll),
                                (_OrderFilter.active, l.redesignActive),
                                (_OrderFilter.completed, l.redesignCompleted),
                              ])
                                ChoiceChip(
                                  showCheckmark: false,
                                  label: Text(label),
                                  selected: _filter == tab,
                                  onSelected: (_) =>
                                      setState(() => _filter = tab),
                                ),
                            ],
                          ),
                        if (names?.isLoading == true)
                          const LinearProgressIndicator(),
                        if (names?.hasError == true)
                          TextButton(
                            onPressed: () => ref.invalidate(_orderNames),
                            child: Text(l.retry),
                          ),
                        const SizedBox(height: 12),
                      ],
                    );
                  }
                  if (visible.isEmpty) {
                    return names?.isLoading == true
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(top: 24),
                            child: CloudEmpty(
                              CloudArt.orders,
                              _query.isEmpty
                                  ? l.orderHistoryEmpty
                                  : l.noOrdersFound,
                              action: OutlinedButton(
                                onPressed: () => context.go('/'),
                                child: Text(l.shopBrowse),
                              ),
                            ),
                          );
                  }
                  final summary = visible[i - 1];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _OrderSummaryCard(
                      summary: summary,
                      invoices: widget.invoices,
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

typedef _Item = ({int? mrp, String? sku, String name, int quantity, int gross});
List<_Item> _items(OrderDetail detail) {
  final seen = <String>{};
  final lines = [
    for (final line in detail.lines)
      if (line.pack == null || seen.add(line.pack!.id)) line,
  ];
  return [
    for (final (i, item) in detail.lines.shoppingLines.indexed)
      (
        sku: lines[i].pack?.id ?? lines[i].skuId,
        mrp: lines[i].pack == null && lines[i].mrp != null
            ? lines[i].mrp! * item.quantity
            : null,
        name: item.name,
        quantity: item.quantity,
        gross: item.gross,
      ),
  ];
}

class _OrderPhoto extends ConsumerWidget {
  const _OrderPhoto(this.item, {this.size = 68});
  final double size;
  final _Item item;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(resolvedDeliveryProvider).value?.service.storeId;
    final product = item.sku == null || store == null
        ? null
        : ref.watch(productProvider((store, item.sku!))).value;
    return Tooltip(
      message: context.l10n.productLabel(item.name),
      child: Container(
        height: size,
        width: size,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: context.wcCanvas,
          borderRadius: BorderRadius.circular(12),
        ),
        child: product == null
            ? Icon(Icons.shopping_bag_outlined, color: context.wcMuted)
            : ProductPicture(
                store: store,
                product: product,
                height: size - 4,
                resolution: 400,
              ),
      ),
    );
  }
}

void _buyAgain(BuildContext context, List<_Item> items) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => FractionallySizedBox(
      heightFactor: .78,
      child: OrderShoppingList({
        for (final item in items)
          if (item.sku != null) item.sku!: item.name,
      }),
    ),
  );
}

class _OrderSummaryCard extends ConsumerWidget {
  const _OrderSummaryCard({required this.summary, required this.invoices});
  final OrderSummary summary;
  final bool invoices;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final order = summary.order;
    final active = !_closedOrders.contains(order.status);
    final delivered = order.status == 'DELIVERED';
    final detail = ref.watch(orderProvider(order.id)).value;
    final items = detail == null ? <_Item>[] : _items(detail);
    final target = '/orders/${order.id}';
    final accent = delivered
        ? (Theme.of(context).brightness == Brightness.dark
              ? Colors.greenAccent
              : Colors.green.shade800)
        : active
        ? context.wcPrimary
        : context.wcMuted;
    final arrived = detail?.history
        .where((e) => e.status == 'DELIVERED')
        .lastOrNull
        ?.at;
    final elapsed = arrived?.difference(summary.createdAt).inMinutes;
    final canBuy =
        delivered &&
        detail?.safetyBlocked == false &&
        items.any((item) => item.sku != null);
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 0,
      color: context.wcSurface,
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () => context.push(target),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 18, 6, 18),
              child: Row(
                children: [
                  Container(
                    height: 52,
                    width: 52,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      delivered
                          ? Icons.check_rounded
                          : active
                          ? Icons.local_shipping_outlined
                          : Icons.history,
                      color: accent,
                      size: 29,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          delivered &&
                                  elapsed != null &&
                                  elapsed > 0 &&
                                  elapsed < 1440
                              ? l.arrivalMinutes(elapsed)
                              : _trackingStatus(context, order.status),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        Text(
                          '${compactMoney(summary.payable)} · ${dateLabel(context, summary.createdAt)}',
                          style: TextStyle(
                            color: context.wcMuted,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (action) {
                      if (action == 'remove') {
                        _removeHistory(context, ref, [summary]);
                      } else {
                        context.push(action);
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: target, child: Text(l.orderTitle)),
                      PopupMenuItem(
                        value: '$target/support',
                        child: Text(l.supportCreate),
                      ),
                      if (!active && !invoices)
                        PopupMenuItem(
                          value: 'remove',
                          child: Text(l.removeOrderHistory),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (items.isNotEmpty) const Divider(height: 1, thickness: .4),
            if (items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 68,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, i) => _OrderPhoto(items[i]),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      items
                          .map((item) => l.productLabel(item.name))
                          .join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: context.wcMuted),
                    ),
                  ],
                ),
              ),
            const Divider(height: 1, thickness: .4),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => canBuy
                        ? _buyAgain(context, items)
                        : context.push(target),
                    child: Text(
                      canBuy
                          ? l.buyAgain
                          : active
                          ? l.redesignTrackOrder
                          : l.orderTitle,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                Container(width: 0.5, height: 42, color: context.wcBorder),
                Expanded(
                  child: TextButton(
                    onPressed: () => context.push(
                      delivered ? '$target/invoice' : '$target/support',
                    ),
                    child: Text(
                      delivered ? l.redesignViewInvoice : l.supportCreate,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummarySection extends StatelessWidget {
  const _SummarySection(this.children, {this.title});
  final List<Widget> children;
  final String? title;
  @override
  Widget build(BuildContext context) => Material(
    color: context.wcSurface,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Text(
              title!,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Divider(height: 28, thickness: .5),
          ],
          ...children,
        ],
      ),
    ),
  );
}

class _OrderedItem extends StatelessWidget {
  const _OrderedItem(this.item);
  final _Item item;
  @override
  Widget build(BuildContext context) {
    final price = Wrap(
      spacing: 6,
      alignment: WrapAlignment.end,
      children: [
        if ((item.mrp ?? 0) > item.gross)
          Text(
            compactMoney(item.mrp!),
            style: TextStyle(
              decoration: TextDecoration.lineThrough,
              color: context.wcMuted,
              fontSize: 14,
            ),
          ),
        Text(
          compactMoney(item.gross),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        children: [
          _OrderPhoto(item, size: 76),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.productLabel(item.name),
                  style: const TextStyle(
                    fontSize: 16,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      '× ${item.quantity}',
                      style: TextStyle(color: context.wcMuted),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: price),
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

class _OrderBill extends StatelessWidget {
  const _OrderBill(this.detail, this.items);
  final OrderDetail detail;
  final List<_Item> items;
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final mrp = items.fold<int>(0, (sum, i) => sum + (i.mrp ?? 0));
    final showDiscount =
        mrp > detail.merchandise &&
        items.every((i) => (i.mrp ?? -1) >= i.gross) &&
        items.fold<int>(0, (sum, i) => sum + i.gross) == detail.merchandise;
    final added =
        detail.summary.payable - detail.merchandise - detail.deliveryFee;
    Widget line(String label, int amount, {bool strong = false, Color? color}) {
      final style = TextStyle(
        fontSize: strong ? 17 : 15,
        fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
        color: color ?? context.wcInk,
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(child: Text(label, style: style)),
            const SizedBox(width: 8),
            Text(compactMoney(amount), style: style),
          ],
        ),
      );
    }

    return _SummarySection(title: l.redesignBill, [
      if (showDiscount) ...[
        line(l.productMrp, mrp),
        line(
          l.orderDiscount,
          detail.merchandise - mrp,
          color: context.wcPrimary,
        ),
      ],
      line(l.checkoutSubtotal, detail.merchandise),
      line(l.checkoutDelivery, detail.deliveryFee),
      if (added > 0 && added <= detail.totalTax)
        line(l.checkoutTaxAdded, added),
      const Divider(height: 20, thickness: .5),
      line(l.checkoutPayable, detail.summary.payable, strong: true),
      if (detail.totalTax > 0)
        Text(
          '${l.checkoutTax} · ${compactMoney(detail.totalTax)}',
          textAlign: TextAlign.end,
          style: TextStyle(color: context.wcMuted, fontSize: 13),
        ),
    ]);
  }
}

class _DetailField extends StatelessWidget {
  const _DetailField(this.label, this.value);
  final String label;
  final Widget value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: context.wcMuted, fontSize: 13)),
        const SizedBox(height: 4),
        value,
      ],
    ),
  );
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
  bool _timelineRequested = false;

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
    final closed = _closedOrders.contains(loadedStatus);
    final details = closed ? !_timelineRequested : _showDetails;
    final confirmation =
        widget.showConfirmation &&
        !_dismissedConfirmation &&
        orderRead.value?.safetyBlocked == false &&
        loadedStatus == 'CONFIRMED';
    return ShopPage(
      title: paymentStage && !details
          ? strings.paymentTitle
          : details
          ? strings.orderTitle
          : strings.redesignTrackOrder,
      showAppBar: !confirmation,
      appBar: details
          ? AppBar(
              backgroundColor: context.wcSurface,
              surfaceTintColor: Colors.transparent,
              leading: IconButton.outlined(
                style: IconButton.styleFrom(
                  side: BorderSide(color: context.wcBorder),
                ),
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/orders');
                  }
                },
              ),
              actions: [
                IconButton(
                  tooltip: strings.orderRefresh,
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                ),
                if (closed)
                  IconButton.outlined(
                    style: IconButton.styleFrom(
                      side: BorderSide(color: context.wcBorder),
                    ),
                    tooltip: strings.removeOrderHistory,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _removeHistory(context, ref, [
                      orderRead.requireValue.summary,
                    ], close: true),
                  ),
                const SizedBox(width: 10),
              ],
            )
          : null,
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
          if (paymentStage && !details) {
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
          final items = _items(detail);
          final fields = detail.address.fields;
          final delivered = detail.history
              .where((e) => e.status == 'DELIVERED')
              .lastOrNull;
          final canBuy =
              order.status == 'DELIVERED' &&
              !detail.safetyBlocked &&
              items.any((i) => i.sku != null);
          const gap = SizedBox(height: 12);
          return CustomerActionLayout(
            raised: canBuy && details,
            compactFooter: true,
            bodyPadding: details ? EdgeInsets.zero : const EdgeInsets.all(14),
            body: [
              if (!closed || !details || detail.safetyBlocked)
                OrderTrackingBanner(
                  status: order.status,
                  blocked: detail.safetyBlocked,
                  reference: order.reference,
                  window: detail.summary.window,
                ),
              if (_error != null) Text(failureText(context, _error)),
              if (_busy) const LinearProgressIndicator(),
              if (!details)
                _OrderTimeline(detail: detail)
              else ...[
                _SummarySection([
                  Text(
                    strings.orderSummaryTitle,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (closed && !detail.safetyBlocked) ...[
                    const SizedBox(height: 4),
                    Text(
                      [
                        _trackingStatus(context, order.status),
                        if (delivered != null) dateLabel(context, delivered.at),
                      ].join(' · '),
                      style: TextStyle(color: context.wcMuted, fontSize: 16),
                    ),
                  ],
                  if (order.status == 'DELIVERED')
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        onPressed: () =>
                            context.push('/orders/${order.id}/invoice'),
                        iconAlignment: IconAlignment.end,
                        icon: const Icon(Icons.receipt_long_outlined, size: 19),
                        label: Text(strings.redesignViewInvoice),
                      ),
                    ),
                  gap,
                  Text(
                    strings.redesignItems(
                      items.fold<int>(0, (n, i) => n + i.quantity),
                    ),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                  for (final item in items) _OrderedItem(item),
                ]),
                gap,
                _OrderBill(detail, items),
                gap,
                _SummarySection(title: strings.orderTitle, [
                  _DetailField(
                    strings.redesignOrderReference,
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            compactOrderReference(order.reference),
                            semanticsLabel: order.reference,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: MaterialLocalizations.of(
                            context,
                          ).copyButtonLabel,
                          onPressed: () => Clipboard.setData(
                            ClipboardData(text: order.reference),
                          ),
                          icon: const Icon(Icons.copy_outlined, size: 18),
                        ),
                      ],
                    ),
                  ),
                  ShopAsync(
                    payment,
                    retry: () => ref.invalidate(paymentProvider(widget.id)),
                    builder: (state) => _DetailField(
                      strings.paymentTitle,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            [
                              strings.statusLabel(state.status),
                              if (state.doorPayment != null)
                                strings.statusLabel(state.doorPayment!.method),
                            ].join(' · '),
                          ),
                          if (state.refunds.isNotEmpty ||
                              state.offlineRefunded > 0) ...[
                            const SizedBox(height: 8),
                            if (state.refunds.isNotEmpty)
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
                  _DetailField(
                    strings.shopDeliverTo,
                    Text(
                      [
                        fields.building,
                        fields.street,
                        fields.locality,
                        fields.city,
                        fields.state,
                        fields.postalCode,
                      ].where((s) => s.isNotEmpty).join(', '),
                    ),
                  ),
                  Text(
                    strings.orderPlacedAt,
                    style: TextStyle(color: context.wcMuted, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(dateLabel(context, detail.summary.createdAt)),
                  if (closed)
                    _OrderAction(
                      icon: Icons.history,
                      label: strings.orderTimeline,
                      onTap: () => setState(() => _timelineRequested = true),
                    ),
                ]),
                gap,
                _SummarySection(title: strings.orderHelp, [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: context.wcCanvas,
                      child: Icon(
                        Icons.chat_bubble_outline_rounded,
                        color: context.wcInk,
                      ),
                    ),
                    title: Text(strings.supportCreate),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/orders/${order.id}/support'),
                  ),
                ]),
                if (canCancel)
                  TextButton(
                    onPressed: _busy ? null : () => _cancel(order),
                    child: Text(strings.orderCancel),
                  ),
              ],
              if (!details && order.status == 'DELIVERED')
                _OrderAction(
                  icon: Icons.receipt_long_outlined,
                  label: strings.redesignViewInvoice,
                  onTap: () => context.push('/orders/${order.id}/invoice'),
                ),
              if (!details)
                _OrderAction(
                  icon: Icons.support_agent_outlined,
                  label: strings.supportCreate,
                  onTap: () => context.push('/orders/${order.id}/support'),
                ),
            ],
            footer: [
              if (canBuy && details)
                FilledButton(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => _buyAgain(context, items),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        strings.orderRepeat,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        strings.orderRepeatHint,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                )
              else if (!closed || !details)
                OutlinedButton(
                  onPressed: () => setState(() {
                    if (closed) {
                      _timelineRequested = false;
                    } else {
                      _showDetails = !_showDetails;
                    }
                  }),
                  child: Text(
                    details
                        ? (paymentStage
                              ? strings.paymentTitle
                              : strings.redesignTrackOrder)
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
