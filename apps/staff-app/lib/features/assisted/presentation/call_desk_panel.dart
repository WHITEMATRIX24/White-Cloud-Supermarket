import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/theme/app_spacing.dart';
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
  const CallDeskPanel(this.scope, {super.key});
  final StaffScope scope;

  @override
  ConsumerState<CallDeskPanel> createState() => _CallDeskPanelState();
}

class _CallDeskPanelState extends ConsumerState<CallDeskPanel> {
  final _phone = TextEditingController();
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
  CallPolicy? _policy;
  List<CallMonitor>? _monitor;
  Failure? _failure;
  bool _busy = false;
  bool _identity = false;
  bool _consented = false;
  bool _expired = false;
  bool _catalogued = false;
  CallPayment? _uncertainPayment;

  CallRepository get _repo => ref.read(callRepositoryProvider(widget.scope));
  bool get _authorized =>
      mounted &&
      ref.read(selectedGrantProvider) ==
          (role: StaffRole.callDesk, storeId: widget.scope.storeId) &&
      ref.read(authControllerProvider).asData?.value?.id ==
          widget.scope.staffId;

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
    _addresses = null;
    _revision = null;
    _cart.clear();
    _quote = null;
    _identity = false;
    _consented = false;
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
    final phone = _phone.text.trim();
    if (!RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(phone)) {
      setState(() => _failure = const ServerFailure(statusCode: 422));
      return;
    }
    _reset();
    _order = null;
    _expired = false;
    final result = await _repo.lookup(phone);
    if (mounted) _phone.clear();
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

  Future<void> _resume(CallSession session) => _run(() async {
    _apply(await _repo.recover(session.id), (work) {
      _reset();
      _order = null;
      _expired = false;
      _begin(work.session);
      _revision = work.revision;
      for (final item in work.items) {
        final product = item.product;
        _cart[product.id] = (_products[product.id] ?? product, item.quantity);
      }
    });
    if (_authorized && _policy == null) {
      _apply(await _repo.policy(), (policy) => _policy = policy);
    }
  });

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
        _apply(await _repo.addresses(session.id), (addresses) {
          if (_session?.id == session.id) _addresses = addresses;
        });
      }
    });
  }

  Future<void> _address(CallSession session, CallAddress address) =>
      _run(() async {
        _apply(await _repo.address(session.id, address.id), (revision) {
          if (_session?.id != session.id) return;
          _revision = revision;
          _quote = null;
          _cart.clear();
          _addresses = null;
        });
      });

  Future<void> _catalogue(String? next) => _run(() async {
    _apply(await _repo.catalogue(next), (page) {
      if (next == null) _products.clear();
      _products.addEntries(
        page.products.map((product) => MapEntry(product.id, product)),
      );
      _after = page.next;
      _catalogued = true;
    });
  });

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
        _cart.clear();
      });
    }
  }

  Future<void> _readBack(CallSession session, int revision) => _run(() async {
    final result = await _repo.quote(session.id, revision);
    _apply(result, (quote) {
      if (_session?.id == session.id) _quote = quote;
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
      setState(() => _quote = null);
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
      });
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

  @override
  Widget build(BuildContext context) {
    ref.watch(callRepositoryProvider(widget.scope));
    final s = context.l10n;
    final session = _session;
    final revision = _revision;
    final quote = _quote;
    final uncertain = _uncertainPayment;
    final order = _order;
    final policy = _policy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextButton(
          onPressed: _busy ? null : _monitorSessions,
          child: Text(s.staffAssistedMonitoring),
        ),
        if (policy != null)
          Text(
            s.staffAssistedLimits(
              policy.minutes,
              _amount(policy.maxAmount),
              policy.methods.contains(CallPayment.atDoor)
                  ? s.staffAtDoorEnabled
                  : s.staffAtDoorDisabled,
            ),
          ),
        if (_monitor case final history?)
          for (final entry in history)
            ListTile(
              title: Text(entry.reference ?? s.staffActiveCall),
              subtitle: Text(
                [
                  entry.status ?? s.staffActiveCall,
                  if (entry.consentedAt case final at?)
                    '${s.staffConsent} · ${at.toLocal()}',
                  if (entry.confirmedAt case final at?)
                    '${s.staffConfirm} · ${at.toLocal()}',
                  if (entry.link case final link?)
                    '${s.staffPaymentLink} · $link',
                  ?entry.collection,
                ].join('\n'),
              ),
              trailing: entry.total == null
                  ? null
                  : Text(_amount(entry.total!)),
              onTap: _busy || uncertain != null || entry.reference != null
                  ? null
                  : () => _resume(entry.session),
            ),
        if (_busy) LinearProgressIndicator(semanticsLabel: s.staffReload),
        if (_failure case final error?)
          Semantics(
            liveRegion: true,
            child: Text(error.localizedMessage(context)),
          ),
        if (_expired) Text(s.staffSessionExpired),
        if (order != null)
          Card(
            child: ListTile(
              title: Text(order.reference),
              subtitle: Text(
                '${order.state} · ${order.payment}${order.linkQueued ? ' · ${s.staffLinkQueued}' : ''}',
              ),
            ),
          ),
        if (session == null) ...[
          SectionHeader(title: s.staffLookupCustomer),
          AppTextField(
            label: s.staffPhone,
            controller: _phone,
            keyboardType: TextInputType.phone,
            enabled: !_busy,
          ),
          AppButton(
            label: s.staffLookupCustomer,
            onPressed: _busy ? null : _lookup,
          ),
        ] else if (!session.consented) ...[
          SectionHeader(title: s.staffConsent),
          CheckboxListTile(
            value: _identity,
            title: Text(s.staffConfirmIdentity),
            onChanged: _busy
                ? null
                : (value) => setState(() => _identity = value ?? false),
          ),
          CheckboxListTile(
            value: _consented,
            title: Text(s.staffConfirmConsent),
            onChanged: _busy
                ? null
                : (value) => setState(() => _consented = value ?? false),
          ),
          AppButton(
            label: s.staffConsent,
            onPressed: _busy || !_identity || !_consented
                ? null
                : () => _consent(session),
          ),
        ] else if (revision == null) ...[
          SectionHeader(title: s.staffChooseAddress),
          TextButton(
            onPressed: _busy
                ? null
                : () => _run(
                    () async =>
                        _apply(await _repo.addresses(session.id), (items) {
                          if (_session?.id == session.id) _addresses = items;
                        }),
                  ),
            child: Text(s.staffReload),
          ),
          if (_addresses?.isEmpty == true) EmptyView(message: s.staffNoWork),
          for (final address in _addresses ?? const <CallAddress>[])
            ListTile(
              title: Text(address.label),
              subtitle: Text(address.summary),
              onTap: _busy ? null : () => _address(session, address),
            ),
        ] else ...[
          if (uncertain == null) ...[
            SectionHeader(title: s.staffCatalogueSearch),
            TextButton(
              onPressed: _busy ? null : () => _catalogue(null),
              child: Text(s.staffGetCatalogue),
            ),
            if (_catalogued)
              AppTextField(
                label: s.staffCatalogueSearch,
                controller: _filter,
                onChanged: (_) => setState(() {}),
              ),
            for (final product in _products.values.where(
              (product) => product.name.toLowerCase().contains(
                _filter.text.trim().toLowerCase(),
              ),
            ))
              ListTile(
                title: Text(product.name),
                subtitle: Text(_amount(product.price)),
                trailing: Text('${product.available}'),
                onTap: _busy || product.available <= 0
                    ? null
                    : () => _item(product),
              ),
            if (_after case final after?)
              TextButton(
                onPressed: _busy ? null : () => _catalogue(after),
                child: Text(s.staffMore),
              ),
            if (_cart.isNotEmpty) SectionHeader(title: s.staffAssistedCart),
            for (final (product, quantity) in _cart.values)
              ListTile(
                title: Text('${product.name} × $quantity'),
                trailing: IconButton(
                  tooltip: s.staffRemoveItem,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _busy ? null : () => _item(product, remove: true),
                ),
              ),
            AppButton(
              label: s.staffQuote,
              onPressed: _busy ? null : () => _readBack(session, revision),
            ),
          ] else
            Text(s.staffRetryUncertain),
          if (quote != null) ...[
            const Gap(AppSpacing.md),
            SectionHeader(title: s.staffAssistedReadBack),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in quote.lines)
                    Text(
                      '${line.name} × ${line.quantity} · ${_amount(line.gross)}',
                    ),
                  Text('${s.staffDeliveryFee} · ${_amount(quote.delivery)}'),
                  Text('${s.staffTax} · ${_amount(quote.tax)}'),
                  Text('${s.staffPayable} · ${_amount(quote.total)}'),
                  Text('${quote.start.toLocal()} – ${quote.end.toLocal()}'),
                  Text('${s.staffQuoteExpires} · ${quote.expires.toLocal()}'),
                ],
              ),
            ),
            if ((uncertain == null || uncertain == CallPayment.hosted) &&
                (policy == null || policy.methods.contains(CallPayment.hosted)))
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _place(session, quote, CallPayment.hosted),
                child: Text(s.staffHostedLink),
              ),
            if ((uncertain == null || uncertain == CallPayment.atDoor) &&
                policy?.methods.contains(CallPayment.atDoor) == true)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _place(session, quote, CallPayment.atDoor),
                child: Text(s.staffPayDoor),
              ),
          ],
        ],
      ],
    );
  }
}
