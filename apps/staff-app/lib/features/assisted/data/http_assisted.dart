import 'package:dio/dio.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/core/network/staff_commands.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/features/assisted/domain/assisted.dart';

class HttpAssisted implements CallRepository {
  HttpAssisted(this._api, this._store) : _commands = StaffCommands(_api);
  final StaffApi _api;
  final String _store;
  final StaffCommands _commands;
  final _reads = CancelToken();

  String get _path => '/v1/call-desk/stores/$_store/assisted';

  @override
  Future<Result<ManagedOrder>> manage(String session) =>
      _api.request('GET', '$_path/sessions/$session/order', (body) {
        final row = jsonObject(body);
        final order = jsonObject(row['order']);
        return (
          reference: order['public_ref'] as String,
          state: order['status'] as String,
          revision: order['revision'] as int,
          total: row['payable_paise'] as int,
          payment: row['payment_mode'] as String,
          canEdit: row['can_edit'] as bool,
          canCancel: row['can_cancel'] as bool,
          canResend: row['can_resend'] as bool,
          start: DateTime.parse(row['window_start'] as String),
          end: DateTime.parse(row['window_end'] as String),
          items: jsonList(row['items'])
              .map((raw) {
                final i = jsonObject(raw);
                return (
                  name: i['name'] as String,
                  quantity: i['quantity'] as int,
                  gross: i['gross_paise'] as int,
                );
              })
              .toList(growable: false),
        );
      }, cancelToken: _reads);

  @override
  Future<Result<CallSession?>> manageAction(
    String session,
    int revision,
    ManageAction action,
    String call,
  ) => _commands.send(
    '$_path/sessions/$session/order/${action.name}',
    (body) => action == ManageAction.revise
        ? _session(jsonObject(body)['session'])
        : null,
    body: {
      'expected_revision': revision,
      'customer_confirmed': true,
      'call_ref': call,
    },
  );

  @override
  Future<Result<CallPolicy>> policy() =>
      _api.request('GET', '$_path/policy', (body) {
        final row = jsonObject(body);
        final methods = jsonList(row['payment_modes']);
        return (
          maxAmount: row['max_order_paise'] as int,
          minutes: row['session_minutes'] as int,
          methods: CallPayment.values
              .where((method) => methods.contains(method.code))
              .toSet(),
        );
      }, cancelToken: _reads);

  @override
  Future<Result<List<CallMonitor>>> monitor() =>
      _api.request('GET', '$_path/sessions', (body) {
        DateTime? instant(Object? raw) =>
            raw == null ? null : DateTime.parse(raw as String);
        return jsonList(body)
            .map((entry) {
              final data = jsonObject(entry);
              return (
                session: _session(data),
                consentedAt: instant(data['consented_at']),
                confirmedAt: instant(data['confirmed_at']),
                reference: data['order_reference'] as String?,
                status: data['order_status'] as String?,
                total: data['payable_paise'] as int?,
                link: data['payment_link_status'] as String?,
                collection: data['collection_status'] as String?,
              );
            })
            .toList(growable: false);
      }, cancelToken: _reads);

  @override
  Future<Result<CallSession>> cancelSession(String session) =>
      _commands.send('$_path/sessions/$session/cancel', _session);

  @override
  Future<Result<CallRecovery>> recover(String session) =>
      _api.request('GET', '$_path/sessions/$session', (body) {
        final row = jsonObject(body);
        final cart = row['cart'] as Json?;
        return (
          session: _session(row),
          revision: cart?['revision'] as int?,
          items: jsonList(cart?['items'] ?? const [])
              .map((entry) {
                final line = jsonObject(entry);
                final id = line['sku_id'] as String;
                return (
                  product: (
                    id: id,
                    name: id,
                    price:
                        (line['current_price_paise'] ??
                                line['advisory_price_paise'])
                            as int,
                    available: line['available'] as int,
                  ),
                  quantity: line['quantity'] as int,
                );
              })
              .toList(growable: false),
        );
      }, cancelToken: _reads);

  @override
  Future<Result<CallSession>> lookup(String phone) => _api.request(
    'POST',
    '$_path/lookup',
    _session,
    body: {'phone_e164': phone},
    key: commandKey(),
  );

  @override
  Future<Result<CallSession>> consent(String session, String call) =>
      _commands.send(
        '$_path/$session/consent',
        _session,
        body: {
          'call_ref': call,
          'customer_consented': true,
          'identity_confirmed': true,
        },
      );

  @override
  Future<Result<List<CallAddress>>> addresses(String session) => _api.request(
    'GET',
    '$_path/$session/addresses',
    (body) => jsonList(body)
        .map((item) {
          final row = jsonObject(item);
          return (
            id: row['id'] as String,
            label: row['label'] as String,
            summary: [
              row['building'],
              row['street'],
              row['locality'],
              row['city'],
              row['postal_code'],
            ].join(', '),
          );
        })
        .toList(growable: false),
    cancelToken: _reads,
  );

  @override
  Future<Result<int>> address(String session, String address) => _commands.send(
    '$_path/$session/address',
    _revision,
    body: {'address_id': address},
  );

  @override
  Future<Result<CallCatalogue>> catalogue(String? next) => _api.request(
    'GET',
    '/v1/catalogue',
    (body) {
      final page = jsonObject(body);
      return (
        next: page['next_after'] as String?,
        products: jsonList(page['items'])
            .map((item) {
              final row = jsonObject(item);
              return (
                id: row['sku_id'] as String,
                name: row['name'] as String,
                price: row['price_paise'] as int,
                available: row['available'] as int,
              );
            })
            .toList(growable: false),
      );
    },
    signedIn: false,
    query: {'store_id': _store, 'after': ?next},
    cancelToken: _reads,
  );

  @override
  Future<Result<int>> change(
    String session,
    int revision,
    String sku,
    CartEdit edit,
    int? quantity,
  ) => _commands.send(
    '$_path/$session/items/$sku',
    _revision,
    body: {
      'expected_revision': revision,
      'action': edit.name,
      'quantity': ?quantity,
    },
  );

  @override
  Future<Result<CallQuote>> quote(String session, int revision) =>
      _commands.send('$_path/$session/quote', (body) {
        final data = jsonObject(body);
        return (
          id: data['id'] as String,
          revision: data['cart_revision'] as int,
          total: data['payable_paise'] as int,
          tax: data['tax_paise'] as int,
          delivery: data['delivery_fee_paise'] as int,
          expires: DateTime.parse(data['expires_at'] as String),
          start: DateTime.parse(data['window_start'] as String),
          end: DateTime.parse(data['window_end'] as String),
          lines: jsonList(data['lines'])
              .map((item) {
                final row = jsonObject(item);
                return (
                  sku: row['sku_id'] as String,
                  name: row['name'] as String,
                  quantity: row['quantity'] as int,
                  gross: jsonObject(row['tax'])['gross_paise'] as int,
                );
              })
              .toList(growable: false),
        );
      }, body: {'expected_revision': revision});

  @override
  Future<Result<CallOrder>> place(
    String session,
    CallQuote quote,
    CallPayment mode, {
    String? key,
  }) => _commands.send(
    '$_path/$session/orders',
    (body) {
      final data = jsonObject(body);
      return (
        reference: data['public_ref'] as String,
        state: data['status'] as String,
        payment: data['payment_status'] as String,
        linkQueued: data['payment_link_queued'] as bool,
      );
    },
    body: {
      'quote_id': quote.id,
      'expected_revision': quote.revision,
      'payable_paise': quote.total,
      'customer_confirmed': true,
      'mode': mode.code,
    },
    durableKey: key,
  );

  @override
  void close() => _reads.cancel();
}

CallSession _session(Object? body) {
  final data = jsonObject(body);
  return (
    id: data['id'] as String,
    expires: DateTime.parse(data['expires_at'] as String),
    consented: data['consented_at'] != null,
  );
}

int _revision(Object? body) => jsonObject(body)['revision'] as int;
