import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:white_cloud_customer/core/network/customer_api.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_customer/features/notifications/push_client.dart';

import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

class NotificationInboxPage extends ConsumerStatefulWidget {
  const NotificationInboxPage({super.key});
  @override
  ConsumerState<NotificationInboxPage> createState() =>
      _NotificationInboxPageState();
}

class _NotificationInboxPageState extends ConsumerState<NotificationInboxPage> {
  final _items = <Json>[];
  String? _cursor;
  String? _error;
  String? _message;
  bool _busy = false;
  _InboxFilter _filter = _InboxFilter.all;
  StreamSubscription<void>? _refresh;
  @override
  void initState() {
    super.initState();
    final push = ref.read(pushClientProvider);
    _refresh = push.changes.stream.listen((_) {
      if (mounted) unawaited(_load());
    });
    unawaited(_load());
  }

  Future<void> _load({bool more = false}) async {
    if (_busy || !mounted) return;
    final user = ref.read(authControllerProvider).asData?.value;
    if (user == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(customerApiProvider)
        .request(
          'GET',
          '/v1/customer/inbox',
          jsonObject,
          query: {'limit': 25, if (more && _cursor != null) 'after': _cursor},
        );
    if (!mounted || ref.read(authControllerProvider).asData?.value != user) {
      return;
    }
    setState(() {
      _busy = false;
      final data = result.valueOrNull;
      if (data == null) {
        _error = context.l10n.shopUnavailable;
        return;
      }
      if (!more) _items.clear();
      _items.addAll(jsonList(data['items']).map(jsonObject));
      _cursor = data['next_after'] as String?;
    });
  }

  Future<void> _read(Json item, {bool navigate = false}) async {
    final user = ref.read(authControllerProvider).asData?.value;
    if (user == null) return;
    final id = item['id'] as String;
    final result = await ref
        .read(customerApiProvider)
        .request('PUT', '/v1/customer/inbox/$id/read', (_) {});
    if (!mounted || ref.read(authControllerProvider).asData?.value != user) {
      return;
    }
    if (result.isErr) {
      setState(() => _message = context.l10n.inboxReadFailed);
      return;
    }
    setState(() => item['read_at'] = DateTime.now().toIso8601String());
    if (navigate) {
      final location = notificationLocation(item);
      if (location != null) context.push(location);
    }
  }

  @override
  void dispose() {
    unawaited(_refresh?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final visible = _items
        .where(
          (item) => switch (_filter) {
            _InboxFilter.all => true,
            _InboxFilter.unread => item['read_at'] == null,
            _InboxFilter.orders => _isOrder(item),
          },
        )
        .toList();
    final groups = <String, List<Json>>{};
    for (final item in visible) {
      final created = _noticeDate(item);
      final date = created == null
          ? strings.notificationEarlier
          : DateFormat.yMMMMd(
              Localizations.localeOf(context).toLanguageTag(),
            ).format(created);
      groups.putIfAbsent(date, () => []).add(item);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.cloudNotifications),
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
        ),
        actions: [
          IconButton(
            tooltip: strings.accountNotifications,
            onPressed: () => context.push('/account/preferences/notifications'),
            icon: const Icon(Icons.settings_outlined),
          ),
          IconButton(
            tooltip: strings.notificationRefresh,
            onPressed: _busy ? null : () => _load(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final (filter, label) in [
                      (_InboxFilter.all, strings.notificationAllUpdates),
                      (_InboxFilter.unread, strings.notificationUnread),
                      (_InboxFilter.orders, strings.tabOrders),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        showCheckmark: false,
                        selected: _filter == filter,
                        onSelected: (_) => setState(() => _filter = filter),
                      ),
                  ],
                ),
              ),
            ),
            if (_busy) const LinearProgressIndicator(),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    if (_message != null)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(_message!),
                      ),
                    if (_error != null)
                      ListTile(
                        title: Text(_error!),
                        trailing: TextButton(
                          onPressed: () => _load(),
                          child: Text(strings.retry),
                        ),
                      ),
                    if (!_busy && _error == null && _items.isEmpty)
                      CloudEmpty(
                        CloudArt.tray,
                        strings.cloudNoAlerts,
                        description: strings.cloudOrderUpdates,
                      ),
                    if (!_busy &&
                        _error == null &&
                        _items.isNotEmpty &&
                        visible.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: Text(
                            strings.notificationNoMatching,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    for (final group in groups.entries) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
                        child: Text(
                          group.key,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(color: context.wcMuted),
                        ),
                      ),
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (var i = 0; i < group.value.length; i++) ...[
                              if (i > 0)
                                const Divider(
                                  height: 1,
                                  indent: 16,
                                  endIndent: 16,
                                ),
                              _NoticeRow(
                                item: group.value[i],
                                onOpen: () =>
                                    _read(group.value[i], navigate: true),
                                onRead: () => _read(group.value[i]),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (_cursor != null)
                      TextButton(
                        onPressed: _busy ? null : () => _load(more: true),
                        child: Text(strings.notificationLoadMore),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _InboxFilter { all, unread, orders }

DateTime? _noticeDate(Json item) => DateTime.tryParse(
  item['created_at'] as String? ?? '',
)?.toUtc().add(const Duration(hours: 5, minutes: 30));

String? notificationLocation(Json item) {
  final id = item['resource_id'];
  if (_isOrder(item) && id is String) return '/orders/$id';
  if ((item['event_type'] as String? ?? '').startsWith('SUPPORT_')) {
    return id is String ? '/account/support/$id' : '/account/support';
  }
  return null;
}

bool _isOrder(Json item) {
  final event = item['event_type'] as String? ?? '';
  return event.startsWith('ORDER_') ||
      event.startsWith('DELIVERY_') ||
      event.startsWith('PAYMENT_') ||
      event.startsWith('REFUND_') ||
      event == 'INVOICE_AVAILABLE';
}

class _NoticeRow extends StatelessWidget {
  const _NoticeRow({
    required this.item,
    required this.onOpen,
    required this.onRead,
  });
  final Json item;
  final VoidCallback onOpen;
  final VoidCallback onRead;

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final unread = item['read_at'] == null;
    final event = item['event_type'];
    final support = event is String && event.startsWith('SUPPORT_');
    final english = Localizations.localeOf(context).languageCode == 'en';
    final title = support && english && item['title'] is String
        ? item['title'] as String
        : strings.noticeLabel(
            event as String?,
            fallback: item['title'] as String? ?? strings.cloudNotifications,
          );
    final (icon, positive, hint) = switch (event) {
      'INVOICE_AVAILABLE' => (
        Icons.receipt_long_outlined,
        false,
        strings.notificationInvoiceHint,
      ),
      'ORDER_DELIVERED' => (
        Icons.inventory_2_outlined,
        true,
        strings.notificationDeliveredHint,
      ),
      'ORDER_DISPATCHED' => (
        Icons.local_shipping_outlined,
        false,
        strings.notificationDispatchedHint,
      ),
      'ORDER_CONFIRMED' => (
        Icons.check_circle_outline,
        true,
        strings.notificationConfirmedHint,
      ),
      'PAYMENT_PAID' => (Icons.payments_outlined, true, null),
      'REFUND_INITIATED' ||
      'REFUND_SETTLED' => (Icons.account_balance_wallet_outlined, false, null),
      'DELIVERY_FAILED' ||
      'ORDER_CANCELLED' => (Icons.info_outline, false, null),
      'DELIVERY_RESCHEDULED' => (Icons.calendar_today_outlined, false, null),
      'SUPPORT_REPLY' => (Icons.chat_bubble_outline, false, null),
      'SUPPORT_REPLY_NEEDED' => (Icons.reply, false, null),
      'SUPPORT_RESOLVED' => (Icons.check_circle_outline, true, null),
      _ when support => (Icons.support_agent, false, null),
      _ => (Icons.notifications_none_rounded, false, null),
    };
    final description =
        hint ??
        (english ? item['description'] as String? : null) ??
        (support ? strings.supportConversation : null);
    final created = _noticeDate(item);
    final reference = item['reference'] as String? ?? '';
    return Material(
      color: unread
          ? context.wcTint.withValues(alpha: .40)
          : Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 8, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: positive ? context.wcMint : context.wcTint,
                ),
                child: Icon(
                  icon,
                  color: positive ? context.wcMintInk : context.wcPrimary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: unread ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    if (description != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: context.wcMuted),
                      ),
                    ],
                    const SizedBox(height: 5),
                    Text(
                      [
                        if (created != null)
                          DateFormat.jm(
                            Localizations.localeOf(context).toLanguageTag(),
                          ).format(created),
                        if (reference.isNotEmpty)
                          compactOrderReference(reference),
                      ].join(' · '),
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: context.wcMuted),
                    ),
                  ],
                ),
              ),
              if (unread)
                IconButton(
                  tooltip: strings.notificationMarkRead,
                  onPressed: onRead,
                  icon: Icon(Icons.circle, size: 10, color: context.wcMintInk),
                )
              else
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: context.wcMuted,
                    size: 18,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
