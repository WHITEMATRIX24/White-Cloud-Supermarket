import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_customer/core/network/customer_api.dart';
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
  bool _settingsBusy = false;
  bool _enabled = false;
  StreamSubscription<void>? _refresh;
  @override
  void initState() {
    super.initState();
    final push = ref.read(pushClientProvider);
    _refresh = push.changes.stream.listen((_) {
      if (mounted) unawaited(_load());
    });
    unawaited(_load());
    unawaited(_readPreference());
  }

  Future<void> _readPreference() async {
    try {
      final value = await ref.read(pushClientProvider).optedIn();
      if (mounted) setState(() => _enabled = value);
    } catch (_) {}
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
        _error = 'Notifications unavailable. Try again.';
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
      setState(() => _message = 'Could not mark as read. Try again.');
      return;
    }
    setState(() => item['read_at'] = DateTime.now().toIso8601String());
    if (navigate && item['resource_id'] is String) {
      context.push('/orders/${item['resource_id']}');
    }
  }

  Future<void> _toggle() async {
    setState(() => _settingsBusy = true);
    final push = ref.read(pushClientProvider);
    final message = _enabled ? await push.disable() : await push.enable();
    if (!mounted) return;
    await _readPreference();
    if (mounted) {
      setState(() {
        _settingsBusy = false;
        _message = message;
      });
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
    final push = ref.watch(pushClientProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.cloudNotifications),
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/account');
            }
          },
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _busy ? null : () => _load(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            CloudBanner(
              CloudArt.phone,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.cloudAlerts,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    push.configured
                        ? (_enabled
                              ? strings.cloudRequested
                              : strings.cloudPush)
                        : strings.cloudUnavailable,
                  ),
                  if (push.configured) ...[
                    const SizedBox(height: 14),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        shape: const StadiumBorder(),
                      ),
                      onPressed: _settingsBusy ? null : _toggle,
                      child: Text(
                        _enabled ? strings.cloudDisable : strings.cloudEnable,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_message != null)
              Padding(padding: const EdgeInsets.all(8), child: Text(_message!)),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              ListTile(
                title: Text(_error!),
                trailing: TextButton(
                  onPressed: () => _load(),
                  child: const Text('Retry'),
                ),
              ),
            if (!_busy && _error == null && _items.isEmpty)
              CloudEmpty(
                CloudArt.tray,
                strings.cloudNoAlerts,
                description: strings.cloudOrderUpdates,
              ),
            for (final item in _items)
              Card(
                child: ListTile(
                  leading: Icon(
                    item['read_at'] == null
                        ? Icons.notifications_active
                        : Icons.notifications_none,
                  ),
                  title: Text(
                    item['title'] as String? ?? 'Account update',
                    style: TextStyle(
                      fontWeight: item['read_at'] == null
                          ? FontWeight.w700
                          : FontWeight.normal,
                    ),
                  ),
                  subtitle: Text(
                    [
                      if ((item['reference'] as String? ?? '').isNotEmpty)
                        item['reference'],
                      DateTime.tryParse(
                            item['created_at'] as String? ?? '',
                          )?.toLocal().toString().split('.').first ??
                          '',
                    ].join(' / '),
                  ),
                  trailing: item['read_at'] == null
                      ? IconButton(
                          tooltip: 'Mark as read',
                          onPressed: () => _read(item),
                          icon: const Icon(Icons.done),
                        )
                      : null,
                  onTap: () => _read(item, navigate: true),
                ),
              ),
            if (_cursor != null)
              TextButton(
                onPressed: _busy ? null : () => _load(more: true),
                child: const Text('Load more'),
              ),
          ],
        ),
      ),
    );
  }
}
