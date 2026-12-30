import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';
import 'package:white_cloud_customer/core/widgets/brand_mark.dart';
import 'package:white_cloud_customer/core/widgets/customer_design.dart';
import 'package:white_cloud_customer/core/widgets/empty_view.dart';
import 'package:white_cloud_customer/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_customer/features/notifications/push_client.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/feed_preferences.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';
import 'package:white_cloud_customer/l10n/language.dart';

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
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: CustomerColors.gradient,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  strings.tabAccount,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  profile.name ?? strings.tabAccount,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(color: Colors.white),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.check_circle,
                                      color: CustomerColors.teal,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        strings.redesignVerifiedMobile,
                                        style: const TextStyle(
                                          color: CustomerColors.teal,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          CloudArt.profile.image(width: 124),
                        ],
                      ),
                    ),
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
                                backgroundColor: context.wcSurface,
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
          const Divider(indent: 30, endIndent: 30),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                _AccountLink(
                  icon: Icons.favorite_border,
                  title: strings.myShopping,
                  subtitle: strings.shoppingLists,
                  onTap: () => context.push('/saved'),
                ),
                const Divider(indent: 14, endIndent: 14),
                _AccountLink(
                  icon: Icons.settings_outlined,
                  title: strings.appearancePreferences,
                  subtitle: strings.preferencesSummary,
                  onTap: () => context.push('/account/preferences'),
                ),
                const Divider(indent: 14, endIndent: 14),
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
              foregroundColor: Theme.of(context).colorScheme.error,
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
    this.subtitle,
  });
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final bool mint;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, color: mint ? context.wcMintInk : context.wcPrimary),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: subtitle == null ? null : Text(subtitle!),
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
                fillColor: context.wcTint,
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

class AccountPreferencesPage extends StatelessWidget {
  const AccountPreferencesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    return ShopPage(
      title: strings.appearancePreferences,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: LanguagePicker(),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                _AccountLink(
                  icon: Icons.settings_brightness_outlined,
                  title: strings.appearanceTitle,
                  subtitle: strings.preferencesAppearanceSummary,
                  onTap: () => context.push('/account/preferences/appearance'),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                _AccountLink(
                  icon: Icons.notifications_none_rounded,
                  title: strings.cloudNotifications,
                  subtitle: strings.preferencesNotificationsSummary,
                  onTap: () =>
                      context.push('/account/preferences/notifications'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const _FeedPreferenceCard(),
        ],
      ),
    );
  }
}

class _FeedPreferenceCard extends ConsumerWidget {
  const _FeedPreferenceCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reading = ref.watch(feedInterestsProvider);
    final strings = context.l10n;
    final value = reading.asData?.value;
    Future<void> change(bool enabled, {bool clear = false}) async {
      final saved = await ref
          .read(feedInterestsProvider.notifier)
          .configure(enabled: enabled, clear: clear);
      if (context.mounted && !saved) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(strings.appearanceSaveFailed)));
      }
    }

    return Card(
      child: Column(
        children: [
          SwitchListTile(
            title: Text(strings.feedPersonalization),
            subtitle: Text(strings.feedPrivacyBody),
            value: value?.enabled ?? false,
            onChanged: value == null ? null : (enabled) => change(enabled),
          ),
          const Divider(),
          ListTile(
            title: Text(strings.feedClear),
            subtitle: Text(strings.feedClearBody),
            enabled: value?.enabled == true,
            onTap: value?.enabled == true
                ? () => change(true, clear: true)
                : null,
            trailing: const Icon(Icons.restart_alt_rounded),
          ),
        ],
      ),
    );
  }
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
    if (result.isOk) ref.invalidate(_preferencesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final preferences = ref.watch(_preferencesProvider);
    return ShopPage(
      title: strings.accountNotifications,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            strings.notificationStayConnected,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            strings.notificationOptionalIntro,
            style: TextStyle(color: context.wcMuted),
          ),
          const SizedBox(height: 16),
          ShopAsync(
            preferences,
            retry: () => ref.invalidate(_preferencesProvider),
            builder: (stored) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_failure != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      failureText(context, _failure),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (_busy) const LinearProgressIndicator(),
                Card(
                  child: Column(
                    children: [
                      for (final (channel, icon, label, description) in [
                        (
                          'PUSH',
                          Icons.notifications_none_rounded,
                          strings.notificationPushLabel,
                          strings.notificationPushHint,
                        ),
                        (
                          'SMS',
                          Icons.sms_outlined,
                          strings.notificationSmsLabel,
                          strings.notificationSmsHint,
                        ),
                        (
                          'EMAIL',
                          Icons.mail_outline_rounded,
                          strings.notificationEmailLabel,
                          strings.notificationEmailHint,
                        ),
                      ]) ...[
                        if (channel != 'PUSH')
                          const Divider(height: 1, indent: 16, endIndent: 16),
                        SwitchListTile(
                          secondary: CustomerBadge(icon),
                          title: Text(
                            label,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            description,
                            style: TextStyle(color: context.wcMuted),
                          ),
                          value: _saved[channel] ?? stored[channel] ?? false,
                          onChanged: _busy
                              ? null
                              : (value) => _save(channel, enabled: value),
                          activeThumbColor: context.wcMintInk,
                          activeTrackColor: context.wcMint,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, color: context.wcPrimary, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strings.notificationInfo,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: context.wcMuted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            strings.notificationDeviceSection,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          const _DeviceAlertSettings(),
        ],
      ),
    );
  }
}

class _DeviceAlertSettings extends ConsumerStatefulWidget {
  const _DeviceAlertSettings();

  @override
  ConsumerState<_DeviceAlertSettings> createState() =>
      _DeviceAlertSettingsState();
}

class _DeviceAlertSettingsState extends ConsumerState<_DeviceAlertSettings> {
  bool? _enabled;
  bool _busy = false;
  AlertResult? _message;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read() async {
    try {
      final value = await ref.read(pushClientProvider).optedIn();
      if (mounted) setState(() => _enabled = value);
    } on Exception {
      if (mounted) setState(() => _message = AlertResult.failed);
    }
  }

  Future<void> _toggle(bool enabled) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final push = ref.read(pushClientProvider);
    final message = enabled ? await push.enable() : await push.disable();
    if (!mounted) return;
    await _read();
    if (mounted) {
      setState(() {
        _busy = false;
        _message = message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final push = ref.watch(pushClientProvider);
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            secondary: const CustomerBadge(Icons.phone_android_outlined),
            title: Text(strings.cloudAlerts),
            subtitle: Text(
              push.configured
                  ? strings.notificationDeviceHint
                  : strings.cloudUnavailable,
              style: TextStyle(color: context.wcMuted),
            ),
            value: _enabled ?? false,
            onChanged: push.configured && !_busy && _enabled != null
                ? _toggle
                : null,
            activeThumbColor: context.wcMintInk,
            activeTrackColor: context.wcMint,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 7,
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (push.configured && _enabled == null && !_busy)
            TextButton(onPressed: _read, child: Text(strings.retry)),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(switch (_message!) {
                AlertResult.denied => strings.alertsPermissionDenied,
                AlertResult.signIn => strings.alertsSignIn,
                AlertResult.enabled => strings.alertsEnabled,
                AlertResult.disabled => strings.alertsDisabled,
                AlertResult.unavailable => strings.cloudUnavailable,
                AlertResult.failed => strings.alertsUpdateFailed,
              }),
            ),
        ],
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
                    title: Text(strings.noticeLabel(item.event)),
                    subtitle: Text(
                      '${item.reference} · ${dateLabel(context, item.at)}',
                    ),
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
  const finished = {'RESOLVED', 'CLOSED'};
  return [
    ...cases.where((item) => !finished.contains(item.state)),
    ...cases.where((item) => finished.contains(item.state)),
  ];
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

  Future<void> _chooseOrder(BuildContext context) async {
    final orderId = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => Consumer(
        builder: (context, ref, _) => ShopAsync(
          ref.watch(orderHistoryProvider),
          retry: () => ref.invalidate(orderHistoryProvider),
          builder: (orders) => orders.isEmpty
              ? EmptyView(
                  message: context.l10n.orderHistoryEmpty,
                  icon: Icons.receipt_long,
                )
              : ListView(
                  children: [
                    ListTile(
                      title: Text(
                        context.l10n.redesignMyOrders,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    for (final summary in orders)
                      ListTile(
                        leading: const Icon(Icons.receipt_long_outlined),
                        title: Text(
                          compactOrderReference(summary.order.reference),
                        ),
                        subtitle: Text(
                          '${dateLabel(context, summary.createdAt)} · ${money(summary.payable)}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.pop(context, summary.order.id),
                      ),
                  ],
                ),
        ),
      ),
    );
    if (orderId != null && context.mounted) {
      await context.push('/orders/$orderId/support');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cases = ref.watch(_casesProvider);
    final orders = {
      if (cases.value?.isNotEmpty ?? false)
        for (final item
            in ref.watch(orderHistoryProvider).value ?? const <OrderSummary>[])
          item.order.id: item,
    };
    return ShopPage(
      title: context.l10n.supportTitle,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(BrandMetrics.spacingMd),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _chooseOrder(context),
                icon: const Icon(Icons.support_agent),
                label: Text(context.l10n.supportCreate),
              ),
            ),
          ),
          Expanded(
            child: ShopAsync(
              cases,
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
                        final order = orders[record.orderId];
                        return Card(
                          child: ListTile(
                            leading: const Icon(Icons.support_agent_outlined),
                            title: Text(
                              context.l10n.statusLabel(record.category),
                            ),
                            isThreeLine: order != null,
                            subtitle: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (order != null)
                                    Text(
                                      '${compactOrderReference(order.order.reference)} · ${dateLabel(context, order.createdAt)}',
                                    ),
                                  StatusPill(
                                    context.l10n.statusLabel(record.state),
                                  ),
                                ],
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () =>
                                context.push('/account/support/${record.id}'),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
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
                    context.l10n.statusLabel(record.category),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                StatusPill(context.l10n.statusLabel(record.state)),
              ],
            ),
          ),
          if (record.orderReference case final reference?)
            TextButton.icon(
              icon: const Icon(Icons.receipt_long_outlined),
              label: Text(compactOrderReference(reference)),
              onPressed: () => context.push('/orders/${record.orderId}'),
            ),
          if (record.refundStatus case final refund?)
            Text(
              [
                strings.statusLabel('REFUND'),
                if (record.refundAmount case final amount?) money(amount),
                strings.statusLabel(
                  refund == 'PAYOUT_REQUIRED' ? 'REFUND_PENDING' : refund,
                ),
              ].join(' · '),
            ),
          if (record.returnStatus case final status?)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                '${context.l10n.stateProductReturn} - ${context.l10n.statusLabel(status)}',
              ),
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
                            : context.wcSurface,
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
                                  : context.wcMuted,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            message.text,
                            style: TextStyle(
                              color: message.sender == 'CUSTOMER'
                                  ? Colors.white
                                  : context.wcInk,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            dateLabel(context, message.at),
                            style: TextStyle(
                              fontSize: 11,
                              color: message.sender == 'CUSTOMER'
                                  ? Colors.white70
                                  : context.wcMuted,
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
                  Text(
                    strings.supportCategory,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final category in _categories)
                        ChoiceChip(
                          selected: _category == category,
                          label: Text(strings.statusLabel(category)),
                          onSelected: _busy
                              ? null
                              : (selected) {
                                  if (!selected) return;
                                  setState(() {
                                    _category = category;
                                    _returnItems.clear();
                                    _error = null;
                                  });
                                },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_category == 'RETURN' && widget.orderId != null)
                    ShopAsync(
                      ref.watch(orderProvider(widget.orderId!)),
                      retry: () =>
                          ref.invalidate(orderProvider(widget.orderId!)),
                      builder: (order) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            context
                                .l10n
                                .displayChooseProductsAndReturnQuantities,
                          ),
                          if (order.summary.order.status != 'DELIVERED')
                            Text(
                              context
                                  .l10n
                                  .displayReturnsAreAvailableAfterDelivery,
                            ),
                          if (order.summary.order.status == 'DELIVERED')
                            for (final line in order.lines.where(
                              (l) => l.skuId != null && (l.fulfilled ?? 0) > 0,
                            ))
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      context.l10n.productLabel(line.name),
                                    ),
                                  ),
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
