import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/theme/app_theme.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/assisted/data/http_assisted.dart';
import 'package:white_cloud_staff/features/assisted/domain/assisted.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/home/presentation/operation_dialog.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

final callRepositoryProvider = Provider.autoDispose
    .family<CallRepository, StaffScope>((ref, scope) {
      final repo = HttpAssisted(ref.watch(staffApiProvider), scope.storeId);
      ref.onDispose(repo.close);
      return repo;
    });

class CallDeskPanel extends ConsumerStatefulWidget {
  const CallDeskPanel(
    this.scope, {
    this.activeTab = 0,
    this.onTabSelected,
    super.key,
  });

  final StaffScope scope;
  final int activeTab;
  final ValueChanged<int>? onTabSelected;

  @override
  ConsumerState<CallDeskPanel> createState() => _CallDeskPanelState();
}

class _CallDeskPanelState extends ConsumerState<CallDeskPanel> {
  final _phone = TextEditingController(text: defaultCallCode);
  final _filter = TextEditingController();
  final _cart = <String, (CallProduct, int)>{};
  CallSession? _session;
  Timer? _expiry;
  int? _revision;
  List<CallAddress>? _addresses;
  final _products = <String, CallProduct>{};
  String? _after;
  CallQuote? _quote;
  CallOrder? _order;
  String? _orderSessionId;
  String? _managedSession;
  ManagedOrder? _managed;
  bool _choosingAddress = false;
  CallPolicy? _policy;
  List<CallMonitor>? _monitor;
  Failure? _failure;
  bool _busy = false;
  bool _identity = false;
  bool _consented = false;
  bool _readBackConfirmed = false;
  bool _expired = false;
  bool _catalogued = false;
  CallPayment? _uncertainPayment;
  CallPayment _selectedPayment = CallPayment.atDoor;

  CallRepository get _repo => ref.read(callRepositoryProvider(widget.scope));
  bool get _authorized =>
      mounted &&
      ref.read(selectedGrantProvider) ==
          (role: StaffRole.callDesk, storeId: widget.scope.storeId) &&
      ref.read(authControllerProvider).asData?.value?.id ==
          widget.scope.staffId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _monitorSessions();
    });
  }

  @override
  void dispose() {
    _expiry?.cancel();
    _phone.dispose();
    _filter.dispose();
    super.dispose();
  }

  void _reset() {
    _expiry?.cancel();
    _session = null;
    _managed = null;
    _managedSession = null;
    _choosingAddress = false;
    _addresses = null;
    _revision = null;
    _cart.clear();
    _filter.clear();
    _catalogued = false;
    _products.clear();
    _after = null;
    _quote = null;
    _identity = false;
    _consented = false;
    _readBackConfirmed = false;
    _uncertainPayment = null;
  }

  Future<void> _run(Future<void> Function() command) async {
    if (!_authorized || _busy) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await command();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _apply<T>(Result<T> result, ValueChanged<T> change) {
    if (!_authorized) return false;
    setState(
      () => result.when(ok: change, err: (failure) => _failure = failure),
    );
    return result.isOk;
  }

  void _begin(CallSession session) {
    _session = session;
    _expiry?.cancel();
    final remaining = session.expires.difference(DateTime.now());
    _expiry = Timer(remaining.isNegative ? Duration.zero : remaining, () {
      if (mounted) {
        setState(() {
          _reset();
          _expired = true;
        });
      }
    });
  }

  Future<void> _lookup() => _run(() async {
    final phone = callDeskPhone(_phone.text);
    if (phone == null) {
      setState(() => _failure = const ServerFailure(statusCode: 422));
      return;
    }
    _reset();
    _order = null;
    _expired = false;
    final result = await _repo.lookup(phone);
    if (mounted) _phone.text = defaultCallCode;
    if (_apply(result, _begin) && _authorized && _policy == null) {
      _apply(await _repo.policy(), (policy) => _policy = policy);
    }
  });

  Future<void> _monitorSessions() => _run(() async {
    _apply(await _repo.policy(), (policy) => _policy = policy);
    if (_authorized) {
      _apply(await _repo.monitor(), (items) => _monitor = items);
    }
  });

  Future<void> _resume(CallSession session) => _run(() => _restore(session));

  Widget _cancelButton(CallSession session) => TextButton.icon(
    icon: const Icon(Icons.call_end_outlined),
    label: Text(context.l10n.staffCancelCall),
    style: TextButton.styleFrom(
      foregroundColor: Theme.of(context).colorScheme.error,
    ),
    onPressed: _busy || _uncertainPayment != null
        ? null
        : () => _cancelCall(session),
  );

  Future<void> _cancelCall(CallSession session) async {
    if (!_authorized || _busy || _uncertainPayment != null) return;
    final s = context.l10n;
    final accepted = await showConfirmDialog(
      context,
      title: s.staffCancelCall,
      message: s.staffCancelCallMessage,
      confirmLabel: s.staffCancelCall,
      cancelLabel: s.staffKeepCall,
      isDestructive: true,
    );
    if (!accepted || !_authorized || _uncertainPayment != null) return;
    await _run(() async {
      final result = await _repo.cancelSession(session.id);
      if (!_apply(result, (_) {
        if (_session?.id == session.id) {
          _reset();
          _expired = false;
          _phone.text = defaultCallCode;
        }
        _monitor = _monitor?.where((m) => m.session.id != session.id).toList();
      })) {
        return;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.staffCallEnded),
          duration: const Duration(seconds: 2),
        ),
      );
    });
  }

  Future<void> _restore(CallSession session) async {
    _apply(await _repo.recover(session.id), (work) {
      _reset();
      _order = null;
      _expired = false;
      _begin(work.session);
      _revision = work.revision;
      for (final item in work.items) {
        final product = item.product;
        _cart[product.id] = (product, item.quantity);
      }
      widget.onTabSelected?.call(1);
    });
    if (_authorized && _policy == null) {
      _apply(await _repo.policy(), (policy) => _policy = policy);
    }
    if (_authorized && _session?.id == session.id) {
      if (_revision != null) {
        await _loadCatalogue(null);
      } else if (_session!.consented) {
        await _loadAddresses(session);
      }
    }
  }

  Future<void> _openManage(String session) => _run(() async {
    _apply(await _repo.manage(session), (order) {
      _managed = order;
      _managedSession = session;
      widget.onTabSelected?.call(1);
    });
  });

  Future<void> _manageAction(ManageAction action) async {
    final order = _managed;
    final session = _managedSession;
    if (order == null || session == null || !_authorized || _busy) return;
    final s = context.l10n;
    final label = switch (action) {
      ManageAction.revise => 'Edit order',
      ManageAction.cancel => 'Cancel order',
      ManageAction.resend => 'Resend payment link',
    };
    final message = switch (action) {
      ManageAction.revise =>
        'Confirm customer identity and request. The old order will be cancelled and its stock released. A prefilled cart opens. Confirm the revised order and payment method. The new order has a new reference. Do not pay the old link.',
      ManageAction.cancel =>
        'Confirm customer identity and cancellation request. Reserved stock will be released. Do not pay the old link.',
      ManageAction.resend =>
        'Confirm customer identity and request to resend the current payment link.',
    };
    final accepted = await showConfirmDialog(
      context,
      title: label,
      message: message,
      confirmLabel: s.staffConfirm,
      cancelLabel: s.cancel,
      isDestructive: action != ManageAction.resend,
    );
    if (!accepted || !_authorized || !mounted) return;
    final fields = await requestFields(context, label, [
      field(
        s.staffCallReference,
        error: (v) => RegExp(r'^[A-Za-z][A-Za-z0-9_-]{3,79}$').hasMatch(v)
            ? ''
            : s.staffCallReference,
      ),
    ]);
    if (fields == null || !_authorized || _managedSession != session) return;
    await _run(() async {
      final result = await _repo.manageAction(
        session,
        order.revision,
        action,
        fields.first,
      );
      CallSession? replacement;
      if (!_apply(result, (value) => replacement = value)) return;
      if (replacement != null) {
        await _restore(replacement!);
      } else {
        _apply(await _repo.manage(session), (value) => _managed = value);
      }
      if (_authorized) {
        _apply(await _repo.monitor(), (items) => _monitor = items);
      }
    });
  }

  Future<void> _consent(CallSession session) async {
    final s = context.l10n;
    final fields = await requestFields(context, s.staffConsent, [
      field(s.staffCallReference),
    ]);
    if (fields == null || !_authorized || _session?.id != session.id) return;
    await _run(() async {
      final result = await _repo.consent(session.id, fields.first);
      if (!_apply(result, _begin)) return;
      if (_authorized && _session?.id == session.id) {
        await _loadAddresses(session);
      }
    });
  }

  Future<void> _loadAddresses(CallSession session) async {
    _apply(await _repo.addresses(session.id), (addresses) {
      if (_session?.id == session.id) _addresses = addresses;
    });
  }

  Future<void> _address(CallSession session, CallAddress address) =>
      _run(() async {
        final selected = _apply(await _repo.address(session.id, address.id), (
          revision,
        ) {
          if (_session?.id != session.id) return;
          _revision = revision;
          _quote = null;
          _readBackConfirmed = false;
          _choosingAddress = false;
          _addresses = null;
        });
        if (selected && _authorized && _session?.id == session.id) {
          await _loadCatalogue(null);
        }
      });

  Future<void> _catalogue(String? next) => _run(() => _loadCatalogue(next));

  Future<void> _loadCatalogue(String? next) async {
    _apply(await _repo.catalogue(next), (page) {
      if (next == null) _products.clear();
      _products.addEntries(
        page.products.map((product) => MapEntry(product.id, product)),
      );
      _after = page.next;
      _catalogued = true;
    });
  }

  Future<void> _item(CallProduct product, {bool remove = false}) async {
    final s = context.l10n;
    final session = _session;
    final revision = _revision;
    if (session == null || revision == null || _uncertainPayment != null) {
      return;
    }
    final present = _cart[product.id];
    final edit = remove
        ? CartEdit.remove
        : present == null
        ? CartEdit.add
        : CartEdit.update;
    int? quantity;
    if (!remove) {
      final values = await requestFields(context, s.staffAddItem, [
        field(
          s.staffQuantity,
          initial: present?.$2.toString(),
          error: units(context, maximum: product.available.clamp(1, 99)),
          numeric: true,
        ),
      ]);
      if (values == null) return;
      quantity = int.parse(values.first);
    }
    if (!_authorized || _session?.id != session.id || _revision != revision) {
      return;
    }
    await _run(() async {
      final result = await _repo.change(
        session.id,
        revision,
        product.id,
        edit,
        quantity,
      );
      _apply(result, (saved) {
        if (_session?.id != session.id) return;
        _revision = saved;
        _quote = null;
        _readBackConfirmed = false;
        if (quantity == null) {
          _cart.remove(product.id);
        } else {
          _cart[product.id] = (product, quantity);
        }
      });
      _handleStale(result, session);
    });
  }

  void _handleStale<T>(Result<T> result, CallSession session) {
    if (_session?.id != session.id || !_authorized) return;
    if (result.failureOrNull case ServerFailure(
      code: 'CART_REVISION_CONFLICT' ||
          'QUOTE_EXPIRED' ||
          'CHECKOUT_CART_CHANGED' ||
          'ASSISTED_QUOTE_REQUIRED',
    )) {
      setState(() {
        _quote = null;
        _revision = null;
        _readBackConfirmed = false;
        _cart.clear();
      });
    }
  }

  Future<void> _readBack(CallSession session, int revision) => _run(() async {
    final result = await _repo.quote(session.id, revision);
    _apply(result, (quote) {
      if (_session?.id == session.id) {
        _quote = quote;
        _readBackConfirmed = false;
      }
    });
    _handleStale(result, session);
  });

  Future<void> _place(
    CallSession session,
    CallQuote quote,
    CallPayment mode,
  ) async {
    final s = context.l10n;
    if (!quote.expires.isAfter(DateTime.now()) && _uncertainPayment == null) {
      setState(() {
        _quote = null;
        _readBackConfirmed = false;
        _failure = const ServerFailure(code: 'QUOTE_EXPIRED');
      });
      return;
    }
    if (_uncertainPayment != null && _uncertainPayment != mode) return;
    final accepted = await showConfirmDialog(
      context,
      title: s.staffOrderPlace,
      message: '${_amount(quote.total)}\n${s.staffReadBack}',
      confirmLabel: s.staffConfirm,
      cancelLabel: s.cancel,
      isDestructive: true,
    );
    if (!accepted || !_authorized || _session?.id != session.id) return;
    await _run(() async {
      final result = await _repo.place(session.id, quote, mode);
      _apply(result, (order) {
        _order = order;
        _reset();
        _orderSessionId = session.id;
      });
      if (result.isOk && _authorized) {
        _apply(await _repo.monitor(), (items) => _monitor = items);
      }
      if (!_authorized || _session?.id != session.id) return;
      final failure = result.failureOrNull;
      setState(
        () => _uncertainPayment =
            failure is NetworkFailure ||
                failure is ServerFailure && (failure.statusCode ?? 500) >= 500
            ? mode
            : null,
      );
      _handleStale(result, session);
    });
  }

  String _amount(int paise) =>
      '₹${paise ~/ 100}.${(paise % 100).toString().padLeft(2, '0')}';

  String _formatWhen(BuildContext context, DateTime dt) {
    final local = dt.toLocal();
    final l10n = MaterialLocalizations.of(context);
    final date = l10n.formatMediumDate(local);
    final time = l10n.formatTimeOfDay(TimeOfDay.fromDateTime(local));
    return '$date · $time';
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(callRepositoryProvider(widget.scope));
    final s = context.l10n;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_busy)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: LinearProgressIndicator(semanticsLabel: s.staffReload),
          ),
        if (_failure case final error?) ...[
          Semantics(
            liveRegion: true,
            child: StaffNoticeBanner(
              icon: Icons.error_outline_rounded,
              title: error.localizedMessage(context),
              tone: StaffNoticeTone.danger,
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (_expired) ...[
          StaffNoticeBanner(
            icon: Icons.schedule_rounded,
            title: s.staffSessionExpired,
            tone: StaffNoticeTone.warning,
          ),
          const SizedBox(height: 12),
        ],
        if (widget.activeTab != 0 &&
            _session != null &&
            _managed == null &&
            _order == null)
          _cancelButton(_session!),
        if (widget.activeTab == 0)
          _buildHomeTab(context)
        else
          _buildSessionsTab(context),
      ],
    );
  }

  Widget _buildHomeTab(BuildContext context) {
    final s = context.l10n;
    final monitor = _monitor ?? const <CallMonitor>[];
    final activeCount = _session != null ? 1 : 0;
    final ordersCount = monitor.where((e) => e.reference != null).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StaffHeroCard(
          eyebrow: s.staffPhoneAssistedEyebrow,
          title: s.staffTakeCallOrder,
          subtitle: s.workspaceCallDesk,
          ctaLabel: s.staffStartNewSession,
          heroIcon: Icons.phone_in_talk_outlined,
          onPressed: _busy ? null : () => widget.onTabSelected?.call(1),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: StaffStatCard(
                value: '$activeCount',
                label: s.staffActiveCall,
                onTap: () => widget.onTabSelected?.call(1),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: StaffStatCard(
                value: '$ordersCount',
                label: s.staffOrdersToday,
                onTap: _busy ? null : _monitorSessions,
              ),
            ),
          ],
        ),
        if (_session case final session?) ...[
          const SizedBox(height: 18),
          SectionHeader(title: s.staffActiveCall),
          StaffActionTile(
            icon: Icons.phone_outlined,
            title: session.id,
            subtitle: _quote != null
                ? s.staffAssistedReadBack
                : '${_cart.length} · ${s.staffAssistedCart}',
            pillLabel: _quote != null ? s.staffQuote : s.staffActiveCall,
            onTap: () => widget.onTabSelected?.call(1),
          ),
          _cancelButton(session),
        ],
        const SizedBox(height: 14),
        StaffNoticeBanner(
          icon: Icons.verified_user_outlined,
          title: s.staffConsentFirst,
          body: s.staffConsentFirstBody,
        ),
        const SizedBox(height: 18),
        SectionHeader(
          title: s.staffAssistedMonitoring,
          trailing: IconButton(
            tooltip: s.staffReload,
            onPressed: _busy ? null : _monitorSessions,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
        if (_policy case final policy?) ...[
          Text(
            s.staffAssistedLimits(
              policy.minutes,
              _amount(policy.maxAmount),
              policy.methods.contains(CallPayment.atDoor)
                  ? s.staffAtDoorEnabled
                  : s.staffAtDoorDisabled,
            ),
            style: const TextStyle(color: StaffColors.muted, fontSize: 12.5),
          ),
          const SizedBox(height: 10),
        ],
        if (monitor.isEmpty)
          EmptyView(message: s.staffNoWork)
        else
          for (final entry in monitor) ...[
            StaffActionTile(
              icon: entry.reference != null
                  ? Icons.receipt_long_outlined
                  : Icons.phone_callback_outlined,
              iconTone: entry.reference != null
                  ? StaffPillTone.mint
                  : StaffPillTone.indigo,
              title: entry.reference ?? s.staffActiveCall,
              subtitle: [
                entry.status ?? s.staffActiveCall,
                if (entry.consentedAt case final at?)
                  '${s.staffConsentedLabel} · ${_formatWhen(context, at)}',
                if (entry.link case final link?)
                  '${s.staffPaymentLink} · $link',
              ].join('\n'),
              pillLabel: entry.total == null ? null : _amount(entry.total!),
              pillTone: StaffPillTone.mint,
              onTap: _busy || _uncertainPayment != null
                  ? null
                  : entry.reference != null
                  ? () => _openManage(entry.session.id)
                  : () => _resume(entry.session),
            ),
            if (entry.reference == null && entry.session.id != _session?.id)
              _cancelButton(entry.session),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  Widget _buildSessionsTab(BuildContext context) {
    final s = context.l10n;
    final session = _session;
    final revision = _revision;
    final quote = _quote;
    final uncertain = _uncertainPayment;
    final order = _order;
    final policy = _policy;

    if (_managed case final managed?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StaffSubPageHeader(
            backLabel: s.staffNavHome,
            onBack: () {
              setState(() {
                _managed = null;
                _managedSession = null;
              });
              widget.onTabSelected?.call(0);
            },
            title: 'Manage order',
            subtitle: managed.reference,
          ),
          const SizedBox(height: 12),
          StaffNoticeBanner(
            icon: Icons.receipt_long_outlined,
            title: managed.state,
            body:
                '${managed.payment == "PAY_AT_DOOR" ? s.staffPayDoor : s.staffHostedLink} | ${_amount(managed.total)}',
          ),
          const SizedBox(height: 12),
          Text(
            '${_formatWhen(context, managed.start)} - ${_formatWhen(context, managed.end)}',
          ),
          const SizedBox(height: 12),
          for (final item in managed.items)
            ListTile(
              title: Text(item.name),
              subtitle: Text('Qty: ${item.quantity}'),
              trailing: Text(_amount(item.gross)),
            ),
          const SizedBox(height: 12),
          if (managed.canEdit)
            StaffPrimaryButton(
              label: 'Edit order / payment method',
              isLoading: _busy,
              onPressed: _busy
                  ? null
                  : () => _manageAction(ManageAction.revise),
            ),
          if (managed.canResend)
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _manageAction(ManageAction.resend),
              child: const Text('Resend payment link'),
            ),
          if (managed.canCancel)
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _manageAction(ManageAction.cancel),
              child: const Text('Cancel order'),
            ),
          if (!managed.canEdit && !managed.canCancel)
            const Text(
              'Contact the Manager for paid, picking or dispatched orders.',
            ),
          OutlinedButton.icon(
            onPressed: _busy || _managedSession == null
                ? null
                : () => _openManage(_managedSession!),
            icon: const Icon(Icons.refresh),
            label: Text(s.staffReload),
          ),
        ],
      );
    }

    if (order != null && session == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StaffSubPageHeader(
            backLabel: s.staffNavHome,
            onBack: () => widget.onTabSelected?.call(0),
            title: order.reference,
            subtitle:
                '${order.state} · ${order.payment}${order.linkQueued ? ' · ${s.staffLinkQueued}' : ''}',
          ),
          const SizedBox(height: 16),
          StaffNoticeBanner(
            icon: Icons.check_circle_outline_rounded,
            title: order.reference,
            body: '${order.state} · ${order.payment}',
            tone: StaffNoticeTone.success,
          ),
          const SizedBox(height: 16),
          if (_orderSessionId != null) ...[
            StaffPrimaryButton(
              label: 'Manage order',
              onPressed: _busy ? null : () => _openManage(_orderSessionId!),
            ),
            const SizedBox(height: 12),
          ],
          StaffPrimaryButton(
            label: s.staffStartNewSession,
            onPressed: () => setState(() {
              _order = null;
              _orderSessionId = null;
            }),
          ),
        ],
      );
    }

    if (session == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StaffSubPageHeader(
            backLabel: s.staffNavHome,
            onBack: () => widget.onTabSelected?.call(0),
            title: s.staffLookupCustomer,
            subtitle: s.workspaceCallDesk,
          ),
          const SizedBox(height: 16),
          Text(
            s.staffPhone,
            style: const TextStyle(
              color: StaffColors.muted,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            enabled: !_busy,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.phone_outlined, color: StaffColors.muted),
              hintText: '9876543210',
            ),
          ),
          const SizedBox(height: 14),
          StaffNoticeBanner(
            icon: Icons.search_rounded,
            title: s.staffExactNumbersOnly,
            body: s.staffExactNumbersBody,
          ),
          const SizedBox(height: 20),
          StaffPrimaryButton(
            label: s.staffLookupCustomer,
            isLoading: _busy,
            onPressed: _busy ? null : _lookup,
          ),
        ],
      );
    }

    if (!session.consented) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StaffSubPageHeader(
            backLabel: s.staffNavHome,
            onBack: () => widget.onTabSelected?.call(0),
            title: s.staffConsent,
            subtitle: s.staffConsentFirstBody,
          ),
          const SizedBox(height: 14),
          StaffActionTile(
            icon: Icons.check_rounded,
            iconTone: StaffPillTone.mint,
            title: session.id,
            subtitle: s.staffActiveCall,
            pillLabel: 'Found',
            pillTone: StaffPillTone.mint,
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                CheckboxListTile(
                  value: _identity,
                  title: Text(s.staffConfirmIdentity),
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _identity = value ?? false),
                ),
                const Divider(),
                CheckboxListTile(
                  value: _consented,
                  title: Text(s.staffConfirmConsent),
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _consented = value ?? false),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          StaffPrimaryButton(
            label: s.staffConsent,
            isLoading: _busy,
            onPressed: _busy || !_identity || !_consented
                ? null
                : () => _consent(session),
          ),
        ],
      );
    }

    if (revision == null || _choosingAddress) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: StaffSubPageHeader(
                  backLabel: s.staffNavHome,
                  onBack: () {
                    if (_choosingAddress) {
                      setState(() => _choosingAddress = false);
                    } else {
                      widget.onTabSelected?.call(0);
                    }
                  },
                  title: s.staffChooseAddress,
                ),
              ),
              IconButton(
                tooltip: s.staffReload,
                onPressed: _busy
                    ? null
                    : () => _run(() => _loadAddresses(session)),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_addresses?.isEmpty == true)
            EmptyView(message: s.staffNoWork)
          else
            for (final address in _addresses ?? const <CallAddress>[]) ...[
              StaffActionTile(
                icon: Icons.location_on_outlined,
                title: address.label,
                subtitle: address.summary,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _busy ? null : () => _address(session, address),
              ),
              const SizedBox(height: 8),
            ],
        ],
      );
    }

    if (quote != null) {
      final supportsHosted =
          (uncertain == null || uncertain == CallPayment.hosted) &&
          (policy == null || policy.methods.contains(CallPayment.hosted));
      final supportsDoor =
          (uncertain == null || uncertain == CallPayment.atDoor) &&
          (policy?.methods.contains(CallPayment.atDoor) == true);
      final activeMode = supportsDoor && _selectedPayment == CallPayment.atDoor
          ? CallPayment.atDoor
          : supportsHosted
          ? CallPayment.hosted
          : CallPayment.atDoor;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StaffSubPageHeader(
            backLabel: s.staffAssistedReadBack,
            onBack: () => setState(() => _quote = null),
            title: s.staffReadItBack,
            subtitle: s.staffReadBack,
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final line in quote.lines) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${line.quantity} × ${line.name}',
                            style: const TextStyle(
                              color: StaffColors.ink,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          _amount(line.gross),
                          style: const TextStyle(
                            color: StaffColors.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.staffDeliveryFee,
                          style: const TextStyle(color: StaffColors.muted),
                        ),
                      ),
                      Text(
                        _amount(quote.delivery),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.staffTax,
                          style: const TextStyle(color: StaffColors.muted),
                        ),
                      ),
                      Text(
                        _amount(quote.tax),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.staffPayable,
                          style: const TextStyle(
                            color: StaffColors.ink,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        _amount(quote.total),
                        style: const TextStyle(
                          color: StaffColors.ink,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.6,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${_formatWhen(context, quote.start)} – ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(quote.end.toLocal()))}',
                    style: const TextStyle(
                      color: StaffColors.muted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (supportsDoor || supportsHosted)
            StaffRadioOptionCard<CallPayment>(
              selected: activeMode,
              onChanged: (mode) => setState(() => _selectedPayment = mode),
              options: [
                if (supportsDoor)
                  (
                    value: CallPayment.atDoor,
                    title: s.staffPayDoor,
                    subtitle: s.staffAtDoorEnabled,
                  ),
                if (supportsHosted)
                  (
                    value: CallPayment.hosted,
                    title: s.staffHostedLink,
                    subtitle: s.staffPaymentLink,
                  ),
              ],
            ),
          const SizedBox(height: 12),
          Card(
            child: CheckboxListTile(
              value: _readBackConfirmed,
              title: Text(
                s.staffReadBack,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onChanged: _busy
                  ? null
                  : (v) => setState(() => _readBackConfirmed = v ?? false),
            ),
          ),
          const SizedBox(height: 16),
          StaffPrimaryButton(
            label: s.staffOrderPlace,
            isLoading: _busy,
            onPressed: _busy || !_readBackConfirmed
                ? null
                : () => _place(session, quote, activeMode),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StaffSubPageHeader(
          backLabel: s.staffNavHome,
          onBack: () => widget.onTabSelected?.call(0),
          title: s.staffAssistedCart,
          subtitle: s.staffCatalogueSearch,
        ),
        const SizedBox(height: 12),
        if (uncertain != null) ...[
          StaffNoticeBanner(
            icon: Icons.warning_amber_rounded,
            title: s.staffRetryUncertain,
            tone: StaffNoticeTone.warning,
          ),
          const SizedBox(height: 12),
        ] else ...[
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _run(() async {
                    await _loadAddresses(session);
                    if (_authorized && _session?.id == session.id) {
                      setState(() => _choosingAddress = true);
                    }
                  }),
            icon: const Icon(Icons.location_on_outlined),
            label: const Text('Change delivery address'),
          ),
          if (!_catalogued && !_busy)
            OutlinedButton.icon(
              onPressed: () => _catalogue(null),
              icon: const Icon(Icons.storefront_outlined, size: 18),
              label: Text(s.staffGetCatalogue),
            ),
          if (_catalogued) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _filter,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                labelText: s.staffCatalogueSearch,
              ),
            ),
          ],
          const SizedBox(height: 10),
          for (final product in _products.values.where(
            (product) => product.name.toLowerCase().contains(
              _filter.text.trim().toLowerCase(),
            ),
          )) ...[
            StaffActionTile(
              icon: Icons.shopping_bag_outlined,
              iconTone: product.available > 0
                  ? StaffPillTone.mint
                  : StaffPillTone.neutral,
              title: product.name,
              subtitle: _amount(product.price),
              pillLabel: '${product.available}',
              pillTone: product.available > 0
                  ? StaffPillTone.mint
                  : StaffPillTone.amber,
              onTap: _busy || product.available <= 0
                  ? null
                  : () => _item(product),
            ),
            const SizedBox(height: 8),
          ],
          if (_after case final after?)
            OutlinedButton(
              onPressed: _busy ? null : () => _catalogue(after),
              child: Text(s.staffMore),
            ),
          if (_cart.isNotEmpty) ...[
            const SizedBox(height: 12),
            SectionHeader(title: s.staffAssistedCart),
            for (final (product, quantity) in _cart.values) ...[
              StaffActionTile(
                icon: Icons.shopping_cart_outlined,
                title: '${product.name} × $quantity',
                subtitle: _amount(product.price * quantity),
                trailing: IconButton(
                  tooltip: s.staffRemoveItem,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _busy ? null : () => _item(product, remove: true),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
          const SizedBox(height: 12),
          StaffPrimaryButton(
            label: s.staffQuote,
            isLoading: _busy,
            onPressed: _busy ? null : () => _readBack(session, revision),
          ),
        ],
      ],
    );
  }
}
