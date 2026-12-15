import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/notifications/push_client.dart';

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
    final user = ref.read(authControllerProvider).asData?.value?.id;
    if (user == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(staffApiProvider)
        .request(
          'GET',
          '/v1/staff/inbox',
          jsonObject,
          query: {'limit': 25, if (more && _cursor != null) 'after': _cursor},
          staffId: user,
        );
    if (!mounted ||
        ref.read(authControllerProvider).asData?.value?.id != user) {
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
    final user = ref.read(authControllerProvider).asData?.value?.id;
    if (user == null) return;
    final id = item['id'] as String;
    final result = await ref
        .read(staffApiProvider)
        .request('PUT', '/v1/staff/inbox/$id/read', (_) {}, staffId: user);
    if (!mounted ||
        ref.read(authControllerProvider).asData?.value?.id != user) {
      return;
    }
    if (result.isErr) {
      setState(() => _message = 'Could not mark as read. Try again.');
      return;
    }
    setState(() => item['read_at'] = DateTime.now().toIso8601String());
    if (navigate) {
      final identity = ref.read(authControllerProvider).asData?.value;
      final role = item['event_type'] == 'PICK_ASSIGNED'
          ? 'PICKER_PACKER'
          : 'RIDER';
      final grants =
          identity?.grants
              .where(
                (g) => g.role.code == role && g.storeId == item['store_id'],
              )
              .toList() ??
          <StaffGrant>[];
      if (grants.isNotEmpty &&
          ref.read(selectedGrantProvider.notifier).select(grants.first)) {
        context.go('/home');
      } else {
        setState(
          () => _message = 'This workspace is no longer assigned to you.',
        );
      }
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
    final push = ref.watch(pushClientProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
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
            Card(
              child: ListTile(
                leading: const Icon(Icons.notifications_active_outlined),
                title: const Text('Phone alerts'),
                subtitle: Text(
                  push.configured
                      ? (_enabled
                            ? 'Phone alerts requested on this device'
                            : 'Enable push alerts on this device')
                      : 'Firebase is not configured for this build. Your inbox still works.',
                ),
                trailing: push.configured
                    ? TextButton(
                        onPressed: _settingsBusy ? null : _toggle,
                        child: Text(_enabled ? 'Disable' : 'Enable'),
                      )
                    : null,
              ),
            ),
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
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('No notifications in this page.')),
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
