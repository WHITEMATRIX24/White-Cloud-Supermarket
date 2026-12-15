import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';
import 'package:white_cloud_customer/core/widgets/brand_mark.dart';
import 'package:white_cloud_customer/core/widgets/empty_view.dart';
import 'package:white_cloud_customer/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

class AccountPage extends ConsumerWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.l10n;
    return ShopPage(
      title: strings.tabAccount,
      showAppBar: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ShopAsync(
            ref.watch(_profileProvider),
            retry: () => ref.invalidate(_profileProvider),
            builder: (profile) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ColoredBox(
                  color: CustomerColors.deep,
                  child: Column(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 490),
                        child: CloudArt.profile.image(width: double.infinity),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Text(
                          profile.name ?? strings.tabAccount,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                              ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.check_circle,
                            color: CustomerColors.teal,
                            size: 21,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              strings.redesignVerifiedMobile,
                              style: const TextStyle(
                                color: CustomerColors.teal,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 52),
                                padding: const EdgeInsets.all(10),
                              ),
                              icon: const Icon(Icons.person_outline_rounded),
                              label: Text(strings.redesignEditProfile),
                              onPressed: () => showModalBottomSheet<void>(
                                context: context,
                                isScrollControlled: true,
                                showDragHandle: true,
                                backgroundColor: Colors.white,
                                useSafeArea: true,
                                builder: (_) => _ProfileEditor(profile),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 52),
                                padding: const EdgeInsets.all(10),
                              ),
                              icon: const Icon(Icons.location_on_outlined),
                              label: Text(strings.savedAddresses),
                              onPressed: () => context.push('/delivery'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      const Divider(indent: 14, endIndent: 14),
                      _AccountLink(
                        icon: Icons.notifications_active_outlined,
                        title: strings.notificationInbox,
                        onTap: () => context.push('/account/inbox'),
                      ),
                      const Divider(indent: 14, endIndent: 14),
                      _AccountLink(
                        icon: Icons.notifications_none,
                        title: strings.accountNotifications,
                        onTap: () => context.push('/account/notifications'),
                      ),
                      const Divider(indent: 14, endIndent: 14),
                      _AccountLink(
                        icon: Icons.receipt_long_outlined,
                        title: strings.orderInvoice,
                        onTap: () => context.go('/orders?invoices=1'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                _AccountLink(
                  icon: Icons.help_outline,
                  title: strings.supportTitle,
                  mint: true,
                  onTap: () => context.push('/account/support'),
                ),
                const Divider(indent: 14, endIndent: 14),
                _AccountLink(
                  icon: Icons.info_outline,
                  title: strings.accountAbout,
                  mint: true,
                  onTap: () => context.push('/account/about'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 52),
              backgroundColor: Colors.transparent,
              foregroundColor: const Color(0xffab251d),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(17),
              ),
            ),
            onPressed: () async {
              await ref.read(authControllerProvider.notifier).logout();
              if (context.mounted) context.go('/login');
            },
            child: Text(strings.redesignLogOut),
          ),
        ],
      ),
    );
  }
}

class _AccountLink extends StatelessWidget {
  const _AccountLink({
    required this.icon,
    required this.title,
    required this.onTap,
    this.mint = false,
  });
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final bool mint;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(
      icon,
      color: mint ? CustomerColors.mintInk : CustomerColors.indigo,
    ),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}

final _profileProvider = FutureProvider.autoDispose<CustomerProfile>((
  ref,
) async {
  ref.watch(customerIdProvider);
  return requireResult(await ref.watch(shopProvider).profile());
});

class _ProfileEditor extends ConsumerStatefulWidget {
  const _ProfileEditor(this.profile);
  final CustomerProfile profile;

  @override
  ConsumerState<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends ConsumerState<_ProfileEditor> {
  late final _text = TextEditingController(text: widget.profile.name);
  Failure? _failure;
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failure = null;
    });
    final value = _text.text.trim();
    final name = value.isEmpty ? null : value;
    final profile = widget.profile;
    final result = await ref.read(commandKeysProvider).run((
      'profile',
      profile.revision,
      name,
    ), (key) => ref.read(shopProvider).saveProfile(profile, name, key));
    if (!mounted) return;
    if (result.isOk) {
      ref.invalidate(_profileProvider);
      Navigator.of(context).pop();
      return;
    }
    final failure = result.failureOrNull;
    if (failure is ServerFailure && failure.statusCode == 409) {
      ref.invalidate(_profileProvider);
    }
    setState(() {
      _saving = false;
      _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final failure = _failure;
    final changed = failure is ServerFailure && failure.statusCode == 409;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              strings.redesignEditProfile,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 6),
            Text(strings.cloudNameHint),
            const SizedBox(height: 20),
            TextField(
              controller: _text,
              enabled: !_saving && !changed,
              maxLength: 120,
              decoration: InputDecoration(
                labelText: strings.accountName,
                fillColor: CustomerColors.lavender,
              ),
            ),
            if (failure != null)
              Text(
                changed
                    ? strings.profileChanged
                    : failureText(context, failure),
              ),

            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonal(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: Text(
                      MaterialLocalizations.of(context).cancelButtonLabel,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving || changed ? null : _save,
                    child: Text(strings.shopSave),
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

final _preferencesProvider = FutureProvider.autoDispose<Map<String, bool>>((
  ref,
) async {
  ref.watch(customerIdProvider);
  return requireResult(await ref.watch(shopProvider).preferences());
});

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) => ShopPage(
    title: context.l10n.accountAbout,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(BrandMetrics.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(width: 300),
            const SizedBox(height: BrandMetrics.spacingMd),
            Text(
              context.l10n.appTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ],
        ),
      ),
    ),
  );
}

class PreferencePage extends ConsumerStatefulWidget {
  const PreferencePage({super.key});

  @override
  ConsumerState<PreferencePage> createState() => _PreferencePageState();
}

class _PreferencePageState extends ConsumerState<PreferencePage> {
  final _saved = <String, bool>{};
  Object? _failure;
  bool _busy = false;

  Future<void> _save(String channel, {required bool enabled}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    final result = await ref
        .read(shopProvider)
        .setPreference(channel, enabled: enabled);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failure = result.failureOrNull;
      if (result.valueOrNull case final value?) _saved[channel] = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final preferences = ref.watch(_preferencesProvider);
    return ShopPage(
      title: strings.accountNotifications,
      child: ShopAsync(
        preferences,
        retry: () => ref.invalidate(_preferencesProvider),
        builder: (stored) => ListView(
          padding: const EdgeInsets.all(BrandMetrics.spacingMd),
          children: [
            Text(strings.notificationInfo),
            const SizedBox(height: BrandMetrics.spacingMd),
            if (_failure != null) Text(failureText(context, _failure)),
            for (final channel in const ['SMS', 'PUSH', 'EMAIL'])
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(BrandMetrics.spacingMd),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        channel,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (_saved[channel] != null || stored[channel] != null)
                        Text(
                          (_saved[channel] ?? stored[channel] ?? false)
                              ? strings.preferenceEnabled
                              : strings.preferenceDisabled,
                        ),
                      Wrap(
                        spacing: BrandMetrics.spacingSm,
                        children: [
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => _save(channel, enabled: true),
                            child: Text(strings.notificationEnable),
                          ),
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => _save(channel, enabled: false),
                            child: Text(strings.notificationDisable),
                          ),
                        ],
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

final _inboxProvider = FutureProvider.autoDispose<List<CustomerNotice>>((
  ref,
) async {
  ref.watch(customerIdProvider);
  final repo = ref.watch(shopProvider);
  final notices = <CustomerNotice>[];
  String? after;
  do {
    final page = requireResult(await repo.notifications(after: after));
    notices.addAll(page.items);
    after = page.next;
  } while (after != null && notices.length < 100 && ref.mounted);
  return notices;
});

class InboxPage extends ConsumerWidget {
  const InboxPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.l10n;
    String title(String event) => switch (event) {
      'DELIVERY_RESCHEDULED' => strings.noticeDeliveryRescheduled,
      'ORDER_CONFIRMED' => strings.noticeOrderConfirmed,
      'ORDER_DISPATCHED' => strings.noticeDispatched,
      'DELIVERY_FAILED' => strings.noticeDeliveryFailed,
      'ORDER_CANCELLED' => strings.noticeCancelled,
      'PAYMENT_PAID' => strings.noticePaid,
      'REFUND_INITIATED' => strings.noticeRefundStarted,
      'REFUND_SETTLED' => strings.noticeRefundSettled,
      _ => strings.notificationInbox,
    };
    return ShopPage(
      title: strings.notificationInbox,
      child: ShopAsync(
        ref.watch(_inboxProvider),
        retry: () => ref.invalidate(_inboxProvider),
        builder: (items) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(_inboxProvider);
            try {
              await ref.read(_inboxProvider.future);
            } on Failure {
              /* rendered by ShopAsync */
            }
          },
          child: ListView(
            padding: const EdgeInsets.all(BrandMetrics.spacingMd),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (items.isEmpty) EmptyView(message: strings.notificationEmpty),
              for (final item in items)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.notifications_none),
                    title: Text(title(item.event)),
                    subtitle: Text('${item.reference} · ${dateLabel(item.at)}'),
                    trailing: item.orderId == null
                        ? null
                        : const Icon(Icons.chevron_right),
                    onTap: item.orderId == null
                        ? null
                        : () => context.push('/orders/${item.orderId}'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

final _casesProvider = FutureProvider.autoDispose<List<SupportCase>>((
  ref,
) async {
  ref.watch(customerIdProvider);
  final repo = ref.watch(shopProvider);
  final cases = <SupportCase>[];
  String? after;
  do {
    final page = requireResult(await repo.cases(after: after));
    cases.addAll(page);
    after = page.length == 25 ? page.last.id : null;
  } while (after != null && ref.mounted);
  return cases;
});

final _caseProvider = FutureProvider.autoDispose.family<SupportCase, String>((
  ref,
  id,
) async {
  ref.watch(customerIdProvider);
  final repo = ref.watch(shopProvider);
  Timer? timer;
  ref.onDispose(() => timer?.cancel());
  try {
    return await requireResult(await repo.supportCase(id));
  } finally {
    if (ref.mounted) {
      timer = Timer(const Duration(seconds: 4), () {
        if (ref.mounted) ref.invalidateSelf();
      });
    }
  }
});

class SupportCasesPage extends ConsumerWidget {
  const SupportCasesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ShopPage(
    title: context.l10n.supportTitle,
    child: ShopAsync(
      ref.watch(_casesProvider),
      retry: () => ref.invalidate(_casesProvider),
      builder: (cases) => cases.isEmpty
          ? EmptyView(
              message: context.l10n.supportEmpty,
              icon: Icons.support_agent,
            )
          : ListView.builder(
              padding: const EdgeInsets.all(BrandMetrics.spacingMd),
              itemCount: cases.length,
              itemBuilder: (context, index) {
                final record = cases[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.support_agent_outlined),
                    title: Text(statusLabel(record.category)),
                    subtitle: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: StatusPill(statusLabel(record.state)),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/account/support/${record.id}'),
                  ),
                );
              },
            ),
    ),
  );
}

class SupportFormPage extends ConsumerStatefulWidget {
  const SupportFormPage({this.orderId, this.caseId, super.key})
    : assert((orderId == null) != (caseId == null));

  final String? orderId;
  final String? caseId;

  @override
  ConsumerState<SupportFormPage> createState() => _SupportFormPageState();
}

class _SupportFormPageState extends ConsumerState<SupportFormPage> {
  static const _categories = [
    'MISSING_PRODUCT',
    'INCORRECT_PRODUCT',
    'DAMAGED_GOODS',
    'PAYMENT',
    'DELIVERY',
    'CANCELLATION',
    'REFUND',
    'RETURN',
  ];
  String _category = _categories.first;
  final _returnItems = <String, int>{};
  final _message = TextEditingController();
  final _form = GlobalKey<FormState>();
  Object? _error;
  bool _busy = false;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    if (widget.caseId == null &&
        _category == 'RETURN' &&
        _returnItems.isEmpty) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(shopProvider);
    final message = _message.text.trim();
    final keys = ref.read(commandKeysProvider);
    final caseId = widget.caseId;
    if (caseId == null) {
      final order = widget.orderId!;
      final result = await keys.run(
        (
          'open-case',
          order,
          _category,
          message,
          _returnItems.entries.map((e) => '${e.key}:${e.value}').join(','),
        ),
        (key) => repo.openCase(
          order,
          _category,
          message,
          key,
          returnItems: _category == 'RETURN' ? Map.of(_returnItems) : const {},
        ),
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = result.failureOrNull;
      });
      if (result.valueOrNull case final record?) {
        ref.invalidate(_casesProvider);
        context.pushReplacement('/account/support/${record.id}');
      }
    } else {
      final result = await keys.run((
        'reply',
        caseId,
        message,
      ), (key) => repo.reply(caseId, message, key));
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = result.failureOrNull;
      });
      if (result.isOk) {
        _message.clear();
        ref.invalidate(_caseProvider(caseId));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final caseId = widget.caseId;
    return ShopPage(
      title: caseId == null
          ? strings.supportCreate
          : strings.supportConversation,
      child: caseId == null
          ? _content(context)
          : ref
                .watch(_caseProvider(caseId))
                .when(
                  skipLoadingOnRefresh: true,
                  skipError: false,
                  data: (record) => _content(context, record: record),
                  error: (error, _) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(failureText(context, error)),
                        TextButton(
                          onPressed: () =>
                              ref.invalidate(_caseProvider(caseId)),
                          child: Text(strings.retry),
                        ),
                      ],
                    ),
                  ),
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                ),
    );
  }

  Widget _content(BuildContext context, {SupportCase? record}) {
    final strings = context.l10n;
    if (record != null) {
      final closed = const {'RESOLVED', 'CLOSED'}.contains(record.state);
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    statusLabel(record.category),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                StatusPill(statusLabel(record.state)),
              ],
            ),
          ),
          if (record.returnStatus case final status?)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text('Return: ${statusLabel(status)}'),
            ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              key: ValueKey(record.id),
              reverse: true,
              padding: const EdgeInsets.all(16),
              children: [
                for (final message in record.messages.reversed)
                  Align(
                    alignment: message.sender == 'CUSTOMER'
                        ? AlignmentDirectional.centerEnd
                        : AlignmentDirectional.centerStart,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 5),
                      padding: const EdgeInsets.all(14),
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * .78,
                      ),
                      decoration: BoxDecoration(
                        color: message.sender == 'CUSTOMER'
                            ? CustomerColors.indigo
                            : Colors.white,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            message.sender == 'CUSTOMER'
                                ? strings.supportChatYou
                                : strings.supportChatTeam,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: message.sender == 'CUSTOMER'
                                  ? Colors.white70
                                  : Colors.black54,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            message.text,
                            style: TextStyle(
                              color: message.sender == 'CUSTOMER'
                                  ? Colors.white
                                  : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            dateLabel(message.at),
                            style: TextStyle(
                              fontSize: 11,
                              color: message.sender == 'CUSTOMER'
                                  ? Colors.white70
                                  : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (record.messages.isEmpty) Text(strings.supportNoMessages),
              ],
            ),
          ),
          if (!closed)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Form(
                key: _form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: _message,
                      enabled: !_busy,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 2000,
                      decoration: InputDecoration(
                        labelText: strings.supportMessage,
                      ),
                      validator: (value) => (value?.trim().length ?? 0) < 3
                          ? strings.supportInvalid
                          : null,
                    ),
                    if (_error != null) Text(failureText(context, _error)),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: Text(strings.supportSend),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(BrandMetrics.spacingMd),
      children: [
        if (record == null ||
            !const {'RESOLVED', 'CLOSED'}.contains(record.state))
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (record == null) ...[
                  DropdownButtonFormField<String>(
                    initialValue: _category,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: strings.supportCategory,
                    ),
                    items: [
                      for (final category in _categories)
                        DropdownMenuItem(
                          value: category,
                          child: Text(statusLabel(category)),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() {
                                _category = value;
                                _returnItems.clear();
                              });
                            }
                          },
                  ),
                  if (_category == 'RETURN' && widget.orderId != null)
                    ShopAsync(
                      ref.watch(orderProvider(widget.orderId!)),
                      retry: () =>
                          ref.invalidate(orderProvider(widget.orderId!)),
                      builder: (order) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('Choose products and return quantities'),
                          if (order.summary.order.status != 'DELIVERED')
                            const Text('Returns are available after delivery.'),
                          if (order.summary.order.status == 'DELIVERED')
                            for (final line in order.lines.where(
                              (l) => l.skuId != null && (l.fulfilled ?? 0) > 0,
                            ))
                              Row(
                                children: [
                                  Expanded(child: Text(line.name)),
                                  IconButton(
                                    onPressed:
                                        _busy ||
                                            (_returnItems[line.skuId] ?? 0) == 0
                                        ? null
                                        : () => setState(() {
                                            final count =
                                                (_returnItems[line.skuId] ??
                                                    0) -
                                                1;
                                            if (count == 0) {
                                              _returnItems.remove(line.skuId);
                                            } else {
                                              _returnItems[line.skuId!] = count;
                                            }
                                          }),
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                    ),
                                  ),
                                  Text(
                                    '${_returnItems[line.skuId] ?? 0} / ${line.fulfilled}',
                                  ),
                                  IconButton(
                                    onPressed:
                                        _busy ||
                                            (_returnItems[line.skuId] ?? 0) >=
                                                (line.fulfilled ?? 0)
                                        ? null
                                        : () => setState(() {
                                            _returnItems[line.skuId!] =
                                                (_returnItems[line.skuId] ??
                                                    0) +
                                                1;
                                          }),
                                    icon: const Icon(Icons.add_circle_outline),
                                  ),
                                ],
                              ),
                        ],
                      ),
                    ),
                  const SizedBox(height: BrandMetrics.spacingMd),
                ],
                TextFormField(
                  controller: _message,
                  enabled: !_busy,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 2000,
                  decoration: InputDecoration(
                    labelText: strings.supportMessage,
                  ),
                  validator: (value) => (value?.trim().length ?? 0) < 3
                      ? strings.supportInvalid
                      : null,
                ),
                if (_error != null) Text(failureText(context, _error)),
                FilledButton(
                  onPressed:
                      _busy || (_category == 'RETURN' && _returnItems.isEmpty)
                      ? null
                      : _submit,
                  child: Text(
                    record == null ? strings.supportOpen : strings.supportSend,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
