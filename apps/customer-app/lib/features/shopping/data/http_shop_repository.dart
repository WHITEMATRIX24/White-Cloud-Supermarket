import 'dart:async';

import 'package:dio/dio.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/network/customer_api.dart';
import 'package:white_cloud_customer/core/utils/read_scope.dart';
import 'package:white_cloud_customer/core/utils/result.dart';
import 'package:white_cloud_customer/features/shopping/data/shop_decode.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_repository.dart';

typedef HomeBanner=({Product product, Uri url, DateTime ends});

class HttpShopRepository implements ShopRepository, RankedCatalogueRepository {
  HttpShopRepository(this._api);
  final CustomerApi _api;

  Future<Result<List<HomeBanner>>> homeBanners(String store,ReadScope scope)=>_api.request(
    'GET','$_catalogue/banners',(value)=>rows(value,(row)=>(
      product:decodeProduct(object(row,'product')),
      ends:DateTime.parse(string(row,'ends_at')),
      url:Uri.parse(_api.dio.options.baseUrl).resolve("$_catalogue/banners/${string(row,'id')}").replace(queryParameters:{'store_id':store})
    )),query:{'store_id':store},signedIn:false,cancelToken:_readToken(scope));

  Future<Result<String>> cartThumbnail(String cart, String sku) => _object(
    'GET', '$_cart/$cart/items/$sku/thumbnail', (json) => string(json, 'image'),
  );

  static const _addresses = '/v1/customer/addresses';
  static const _catalogue = '/v1/catalogue';
  static const _cart = '/v1/cart';
  static const _orders = '/v1/orders';
  static const _cases = '/v1/customer/support-cases';

  Future<Result<T>> _object<T>(
    String method,
    String path,
    T Function(Json) parse, {
    Json? query,
    Json? body,
    String? key,
    bool signedIn = true,
    ReadScope? scope,
  }) => _api.request(
    method,
    path,
    (value) => parse(jsonObject(value)),
    query: query,
    body: body,
    key: key,
    signedIn: signedIn,
    cancelToken: _readToken(scope),
  );

  CancelToken? _readToken(ReadScope? scope) {
    if (scope == null) return null;
    final token = CancelToken();
    unawaited(scope.cancelled.then((_) => token.cancel()));
    return token;
  }

  Future<Result<void>> _command(
    String method,
    String path,
    Json body,
    String key,
  ) => _api.request(method, path, (_) {}, body: body, key: key);

  Json _cursor(String? after) => {'after': ?after};
  Json _revision(int revision) => {'expected_revision': revision};

  @override
  Future<Result<ShopPageData<Address>>> addresses({String? after}) => _object(
    'GET',
    _addresses,
    (value) => page(value, decodeAddress),
    query: _cursor(after),
  );

  @override
  Future<Result<Address>> address(String id) =>
      _object('GET', '$_addresses/$id', decodeAddress);

  @override
  Future<Result<String>> saveAddress(
    AddressFields fields,
    String key, {
    Address? editing,
    bool makeDefault = false,
  }) => _object(
    editing == null ? 'POST' : 'PUT',
    editing == null ? _addresses : '$_addresses/${editing.id}',
    (data) => string(data, 'id'),
    body: {
      'label': fields.label,
      'recipient_name': fields.recipient,
      'contact_phone': fields.phone,
      'building': fields.building,
      'street': fields.street,
      'locality': fields.locality,
      'city': fields.city,
      'state': fields.state,
      'postal_code': fields.postalCode,
      'landmark': fields.landmark,
      'delivery_instructions': fields.instructions,
      'latitude': fields.latitude,
      'longitude': fields.longitude,
      if (editing == null)
        'is_default': makeDefault
      else
        ..._revision(editing.revision),
    },
    key: key,
  );

  @override
  Future<Result<void>> defaultAddress(Address address, String key) => _command(
    'POST',
    '$_addresses/${address.id}/default',
    _revision(address.revision),
    key,
  );

  @override
  Future<Result<void>> archive(Address address, String key) => _command(
    'POST',
    '$_addresses/${address.id}/archive',
    _revision(address.revision),
    key,
  );

  @override
  Future<Result<Service>> service(String postalCode) => _object(
    'GET',
    '/v1/serviceability',
    decodeService,
    query: {'postal_code': postalCode, 'operational': true},
    signedIn: false,
  );

  @override
  Future<Result<Service>> estimate(String addressId, {int? units}) => _object(
    'GET',
    '$_addresses/$addressId/delivery-estimate',
    decodeService,
    query: {if (units != null && units > 0) 'item_units': units},
  );

  @override
  Future<Result<ShopPageData<Product>>> catalogue(
    String? store, {
    String? after,
    String? search,
    String? category,
    ReadScope? scope,
  }) => _object(
    'GET',
    _catalogue,
    (value) => page(value, decodeProduct),
    query: {
      'store_id': ?store,
      'limit': 48,
      'q': ?search,
      'category_id': ?category,
      ..._cursor(after),
    },
    signedIn: false,
    scope: scope,
  );

  @override
  Future<Result<ShopPageData<Product>>> rankedCatalogue(
    String? store, {
    required Map<String, int> skuScores,
    required Map<String, int> categoryScores,
    String? after,
    ReadScope? scope,
  }) => _object(
    'POST',
    '$_catalogue/feed',
    (value) => page(value, decodeProduct),
    body: {
      'store_id': store,
      'sku_scores': skuScores,
      'category_scores': categoryScores,
      'after': after,
      'limit': 12,
    },
    signedIn: false,
    scope: scope,
  );

  @override
  Future<Result<List<ProductCategory>>> categories(
    String? store, {
    ReadScope? scope,
  }) => _api.request(
    'GET',
    '$_catalogue/categories',
    (data) => rows(
      data,
      (entry) => (
        id: string(entry, 'id'),
        name: string(entry, 'name'),
        parentId: entry['parent_id'] as String?,
        imageUrl: entry['image_checksum'] is String
            ? Uri.parse(_api.dio.options.baseUrl).resolve(
                '$_catalogue/categories/${string(entry, 'id')}/image/${string(entry, 'image_checksum')}',
              )
            : null,
        iconKey: entry['icon_key'] as String?,
        displayOrder: entry['display_order'] as int?,
      ),
    ),
    query: {'store_id': ?store},
    signedIn: false,
    cancelToken: _readToken(scope),
  );

  @override
  Future<Result<Product>> product(
    String? store,
    String sku, {
    ReadScope? scope,
  }) => _object(
    'GET',
    '$_catalogue/products/$sku',
    decodeProduct,
    query: {'store_id': ?store},
    signedIn: false,
    scope: scope,
  );

  @override
  Future<Result<List<ProductMedia>>> media(
    String store,
    String version, {
    ReadScope? scope,
  }) => _api.request(
    'GET',
    '$_catalogue/product-media/$version/items',
    (value) => rows(
      value,
      (row) => (
        url: Uri.parse(_api.dio.options.baseUrl)
            .resolve('$_catalogue/media/${string(row, 'id')}')
            .replace(queryParameters: {'store_id': store}),
        alt: string(row, 'alt_text'),
      ),
    ),
    query: {'store_id': store},
    signedIn: false,
    cancelToken: _readToken(scope),
  );

  @override
  Future<Result<Cart?>> cart() async {
    final result = await _object('GET', _cart, decodeCart);
    if (result.failureOrNull case ServerFailure(
      statusCode: 404,
      code: 'CART_NOT_FOUND',
    )) {
      return const Result.ok(null);
    }
    return result.map<Cart?>((cart) => cart);
  }

  @override
  Future<Result<void>> createCart(String addressId, String key) =>
      _command('POST', _cart, {'address_id': addressId}, key);

  @override
  Future<Result<void>> changeAddress(Cart cart, String addressId, String key) =>
      _command('PUT', '$_cart/${cart.id}/address', {
        'address_id': addressId,
        ..._revision(cart.revision),
      }, key);

  @override
  Future<Result<void>> updateQuantity(
    Cart cart,
    String sku,
    int count,
    String key,
  ) {
    final existing = cart.lines.any((item) => item.sku == sku);
    final path = '$_cart/${cart.id}/items';
    final body = _revision(cart.revision);
    if (count == 0) return _command('POST', '$path/$sku/remove', body, key);
    if (existing) {
      return _command('PUT', '$path/$sku', {...body, 'quantity': count}, key);
    }
    return _command('POST', path, {
      ...body,
      'sku_id': sku,
      'quantity': count,
    }, key);
  }

  @override
  Future<Result<Quote>> quote(Cart cart, String key) => _object(
    'POST',
    '/v1/checkout/quote',
    decodeQuote,
    body: {
      'cart_id': cart.id,
      ..._revision(cart.revision),
      if (cart.excludedSkus.isNotEmpty) 'excluded_sku_ids': cart.excludedSkus,
    },
    key: key,
  );

  @override
  Future<Result<OrderRef>> place(
    Quote quote,
    String key, {
    String paymentMode = 'ONLINE',
  }) => _object(
    'POST',
    _orders,
    decodeOrderRef,
    body: {
      'quote_id': quote.id,
      'payment_mode': paymentMode,
      ..._revision(quote.cartRevision),
    },
    key: key,
  );

  @override
  Future<Result<ShopPageData<OrderSummary>>> orders({String? after}) => _object(
    'GET',
    _orders,
    (data) => page(data, decodeOrderSummary),
    query: _cursor(after),
  );

  @override
  Future<Result<OrderDetail>> order(String id) =>
      _object('GET', '$_orders/$id', decodeOrder);

  @override
  Future<Result<OrderRef>> cancel(OrderRef order, String key) => _object(
    'POST',
    '$_orders/${order.id}/cancel',
    decodeOrderRef,
    body: _revision(order.revision),
    key: key,
  );

  @override
  Future<Result<Payment>> payment(String orderId) =>
      _object('GET', '$_orders/$orderId/payment', decodePayment);

  @override
  Future<Result<HostedPayment>> startPayment(String orderId, String key) =>
      _object(
        'POST',
        '$_orders/$orderId/payment-attempts',
        (data) => (
          id: string(data, 'id'),
          url: Uri.parse(string(data, 'hosted_url')),
          expiresAt: date(data, 'expires_at'),
        ),
        key: key,
      );

  @override
  Future<Result<Invoice>> invoice(String orderId) =>
      _object('GET', '$_orders/$orderId/invoice', decodeInvoice);

  @override
  Future<Result<CreditDocument>> credit(String orderId, String creditId) =>
      _object(
        'GET',
        '$_orders/$orderId/credit-notes/$creditId',
        decodeCreditDocument,
      );

  @override
  Future<Result<List<CreditNote>>> credits(String orderId) => _object(
    'GET',
    '$_orders/$orderId/credit-notes',
    (data) => rows(data['items'], decodeCredit),
  );

  @override
  Future<Result<List<SupportCase>>> cases({String? after}) => _api.request(
    'GET',
    _cases,
    (data) => rows(data, decodeSupport),
    query: _cursor(after),
  );

  @override
  Future<Result<SupportCase>> supportCase(String id) =>
      _object('GET', '$_cases/$id', decodeSupport);

  @override
  Future<Result<SupportCase>> openCase(
    String orderId,
    String category,
    String message,
    String key, {
    Map<String, int> returnItems = const {},
  }) => _object(
    'POST',
    '$_orders/$orderId/support-cases',
    decodeSupport,
    body: {
      'category': category,
      'message': message,
      if (returnItems.isNotEmpty)
        'return_items': [
          for (final e in returnItems.entries)
            {'sku_id': e.key, 'quantity': e.value},
        ],
    },
    key: key,
  );

  @override
  Future<Result<void>> reply(String caseId, String message, String key) =>
      _command('POST', '$_cases/$caseId/messages', {'message': message}, key);

  @override
  Future<Result<bool>> setPreference(String channel, {required bool enabled}) =>
      _object(
        'PUT',
        '/v1/customer/notification-preferences/$channel',
        (data) => flag(data, 'optional_enabled'),
        body: {'optional_enabled': enabled},
      );

  @override
  Future<Result<Map<String, bool>>> preferences() => _api.request(
    'GET',
    '/v1/customer/notification-preferences',
    (data) => Map.fromEntries(
      rows(
        data,
        (entry) =>
            MapEntry(string(entry, 'channel'), flag(entry, 'optional_enabled')),
      ),
    ),
  );

  CustomerProfile _profile(Json data) => (
    name: data['display_name'] as String?,
    phoneVerifiedAt: DateTime.parse(string(data, 'phone_verified_at')),
    revision: integer(data, 'revision'),
  );

  @override
  Future<Result<CustomerProfile>> profile() =>
      _object('GET', '/v1/customer/profile', _profile);

  @override
  Future<Result<CustomerProfile>> saveProfile(
    CustomerProfile current,
    String? name,
    String key,
  ) => _object(
    'PUT',
    '/v1/customer/profile',
    _profile,
    body: {..._revision(current.revision), 'display_name': name},
    key: key,
  );

  @override
  Future<Result<ShopPageData<CustomerNotice>>> notifications({String? after}) =>
      _object(
        'GET',
        '/v1/customer/notifications',
        (data) => page(
          data,
          (entry) => (
            event: string(entry, 'event_type'),
            reference: string(entry, 'public_ref'),
            orderId: entry['order_id'] as String?,
            at: DateTime.parse(string(entry, 'created_at')),
          ),
        ),
        query: _cursor(after),
      );
}
