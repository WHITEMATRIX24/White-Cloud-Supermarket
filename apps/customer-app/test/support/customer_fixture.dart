import 'package:dio/dio.dart';
import 'package:white_cloud_customer/core/network/customer_api.dart';

import 'shop_test_transport.dart';

const fixtureOrigin = 'https://api.white-cloud.invalid';
const storeId = '10000000-0000-4000-8000-000000000001';
const customerId = '10000000-0000-4000-8000-000000000002';
const addressId = '10000000-0000-4000-8000-000000000003';
const skuId = '10000000-0000-4000-8000-000000000004';
const versionId = '10000000-0000-4000-8000-000000000005';
const cartId = '10000000-0000-4000-8000-000000000006';
const quoteId = '10000000-0000-4000-8000-000000000007';
const orderId = '10000000-0000-4000-8000-000000000008';
const caseId = '10000000-0000-4000-8000-000000000009';

class CustomerFixture {
  CustomerFixture() {
    adapter = RecordingAdapter(_respond);
    dio.httpClientAdapter = adapter;
  }

  final dio = Dio(BaseOptions(baseUrl: fixtureOrigin));
  late final RecordingAdapter adapter;
  bool owned = true;
  bool createdCart = false;
  bool placed = false;
  bool confirmed = false;
  bool expired = false;
  bool failedPayment = false;
  bool cancelled = false;
  bool openedCase = false;
  bool loseOrderResponse = false;
  bool loseCartResponse = false;
  bool rejectQuote = false;
  bool closed = false;
  bool catalogueOffline = false;
  bool storeResolutionOffline = false;
  int quantity = 0;
  int revision = 1;
  final List<String> messages = [];
  final List<String> placeKeys = [];
  final List<String> paymentKeys = [];
  int placements = 0;

  String get stamp => DateTime.now().toUtc().toIso8601String();
  String get future =>
      DateTime.now().toUtc().add(const Duration(minutes: 8)).toIso8601String();
  String get deadline => expired ? '2025-01-01T00:00:00Z' : future;
  String get status => cancelled
      ? 'CANCELLED'
      : confirmed
      ? 'CONFIRMED'
      : expired
      ? 'PAYMENT_EXPIRED'
      : 'PENDING_PAYMENT';

  Json get address => {
    'id': addressId,
    'revision': 1,
    'is_default': true,
    'label': 'Home address',
    'recipient_name': 'Test buyer',
    'contact_phone': '+919812345678',
    'building': '12',
    'street': 'Market Road',
    'locality': 'Central',
    'city': 'Bengaluru',
    'state': 'Karnataka',
    'postal_code': '560001',
    'landmark': null,
    'delivery_instructions': null,
    'latitude': null,
    'longitude': null,
  };

  Json get service => {
    'store_id': storeId,
    'serviceable': true,
    'is_open': !closed,
    'has_delivery_capacity': !closed,
    'status': closed ? 'STORE_CLOSED' : 'AVAILABLE',
    'reason': null,
    'fee': {'fee_paise': 1990},
    'delivery_window': {'starts_at': stamp, 'ends_at': future},
  };

  Json get product => {
    'sku_id': skuId,
    'product_version_id': versionId,
    'category_id': 'category',
    'name': 'Green tea',
    'brand': 'Verified Brand',
    'variant': null,
    'net_quantity': '125.5000',
    'quantity_unit': 'g',
    'price_paise': 9990,
    'mrp_paise': 11500,
    'available': 5,
    'label': {
      'declarations': {
        'ingredients': {'state': 'CAPTURED', 'value': 'Tea leaves'},
        'allergens': {'state': 'UNCAPTURED'},
      },
    },
  };

  Json tax(int gross) => {
    'cgst_paise': 5,
    'sgst_paise': 5,
    'igst_paise': 0,
    'cess_paise': 0,
    'gross_paise': gross,
  };
  int get payable => 9990 * quantity + 1990;
  Json get line => {
    'name': 'Green tea',
    'quantity': quantity,
    'unit_price_paise': 9990,
    'tax': tax(9990 * quantity),
  };
  Json get quote => {
    'id': quoteId,
    'address_id': addressId,
    'store_id': storeId,
    'cart_revision': revision,
    'expires_at': future,
    'window_start': stamp,
    'window_end': future,
    'lines': [line],
    'merchandise_paise': 9990 * quantity,
    'delivery_fee_paise': 1990,
    'delivery': {'tax': tax(1990)},
    'tax_added_paise': 0,
    'tax_paise': 20,
    'payable_paise': payable,
  };

  Json get order => {
    'id': orderId,
    'public_ref': 'WC-ORDER',
    'revision': 1,
    'status': status,
    'reservation_deadline': deadline,
  };

  Json get orderDetail => {
    ...order,
    'channel': 'APP',
    'created_at': stamp,
    'window_start': stamp,
    'window_end': future,
    'address': address,
    'history': [
      {'to_status': status, 'created_at': stamp},
    ],
    'items': [line],
    'safety_blocked': false,
    'delivery_fee_paise': 1990,
    'tax_paise': 20,
    'merchandise_paise': 9990 * quantity,
    'payable_paise': payable,
  };

  Json get support => {
    'id': caseId,
    'order_id': orderId,
    'category': 'PAYMENT',
    'state': 'OPEN',
    'messages': [
      for (final message in messages) {'message': message, 'created_at': stamp},
    ],
  };

  Future<ResponseBody> _respond(RequestOptions request) async {
    switch ('${request.method} ${request.path}') {
      case 'POST /v1/customer/auth/otp':
        return response({
          'challenge_id': 'test-challenge',
          'expires_at': future,
        }, status: 202);
      case 'POST /v1/customer/auth/otp/confirm':
        return jsonObject(request.data)['code'] == '123456'
            ? response({'access_token': 'access', 'refresh_token': 'refresh'})
            : response({'detail': 'Rejected'}, status: 401);
      case 'GET /v1/customer/auth/me':
        return response({'user_id': customerId});
      case 'POST /v1/customer/auth/logout':
        return response(null, status: 204);
      case 'GET /v1/customer/addresses':
        if (storeResolutionOffline) {
          throw DioException.connectionError(
            requestOptions: request,
            reason: 'Offline',
          );
        }
        return response({
          'items': [address],
          'next_after': null,
        });
      case 'GET /v1/customer/addresses/$addressId':
        return owned ? response(address) : error('ADDRESS_NOT_FOUND', 404);
      case 'GET /v1/serviceability':
      case 'GET /v1/customer/addresses/$addressId/delivery-estimate':
        if (storeResolutionOffline) {
          throw DioException.connectionError(
            requestOptions: request,
            reason: 'Offline',
          );
        }
        return response(service);
      case 'GET /v1/catalogue':
        if (catalogueOffline) {
          throw DioException.connectionError(
            requestOptions: request,
            reason: 'Offline',
          );
        }
        return response({
          'items': [
            if ('${product['name']} ${product['brand']}'.toLowerCase().contains(
              (request.queryParameters['q'] as String? ?? '').toLowerCase(),
            ))
              product,
          ],
          'next_after': null,
        });
      case 'GET /v1/catalogue/categories':
        return response([
          {'id': product['category_id'], 'name': 'Pantry', 'parent_id': null},
        ]);
      case 'GET /v1/catalogue/products/$skuId':
        return response(product);
      case 'GET /v1/catalogue/product-media/$versionId/items':
        return response([]);
      case 'GET /v1/cart':
        return createdCart && !placed
            ? response({
                'id': cartId,
                'address_id': addressId,
                'store_id': storeId,
                'revision': revision,
                'items': [
                  if (quantity > 0)
                    {
                      'sku_id': skuId,
                      'quantity': quantity,
                      'advisory_price_paise': 9990,
                      'current_price_paise': 9990,
                      'available': 5,
                      'status': 'AVAILABLE',
                    },
                ],
              })
            : error('CART_NOT_FOUND', 404);
      case 'POST /v1/cart':
        createdCart = true;
        return response({'id': cartId}, status: 201);
      case 'POST /v1/cart/$cartId/items':
      case 'PUT /v1/cart/$cartId/items/$skuId':
        final body = jsonObject(request.data);
        if (body['expected_revision'] != revision) {
          return error('CART_REVISION_CONFLICT', 409);
        }
        quantity = body['quantity'] as int;
        revision++;
        if (loseCartResponse) {
          loseCartResponse = false;
          throw DioException.receiveTimeout(
            timeout: const Duration(seconds: 1),
            requestOptions: request,
          );
        }
        return response({'id': cartId}, status: 201);
      case 'POST /v1/checkout/quote':
        return rejectQuote
            ? error('CAPACITY_UNAVAILABLE', 409)
            : response(quote, status: 201);
      case 'POST /v1/orders':
        final key = request.headers['Idempotency-Key'] as String;
        if (placed && !placeKeys.contains(key)) {
          return error('QUOTE_ALREADY_ACCEPTED', 409);
        }
        placeKeys.add(key);
        if (!placed) {
          placements++;
          placed = true;
        }
        if (loseOrderResponse) {
          loseOrderResponse = false;
          throw DioException.receiveTimeout(
            timeout: const Duration(seconds: 1),
            requestOptions: request,
          );
        }
        return response(order, status: 201);
      case 'GET /v1/orders':
        return response({
          'items': [if (placed) orderDetail],
          'next_after': null,
        });
      case 'GET /v1/orders/$orderId':
        return response(orderDetail);
      case 'GET /v1/orders/$orderId/payment':
        return response({
          'status': confirmed
              ? 'PAID'
              : expired
              ? 'EXPIRED'
              : failedPayment
              ? 'FAILED'
              : 'PENDING',
          'current_payable_paise': payable,
          'offline_refunded_paise': 0,
          'captures': const <Json>[],
          'attempts': [
            for (var i = 1; i <= paymentKeys.length; i++)
              {
                'id': 'attempt-$i',
                'state': i < paymentKeys.length || failedPayment
                    ? 'FAILED'
                    : 'OPEN',
                'expires_at': future,
              },
          ],
        });
      case 'POST /v1/orders/$orderId/payment-attempts':
        final key = request.headers['Idempotency-Key'] as String;
        if (!paymentKeys.contains(key)) {
          paymentKeys.add(key);
          failedPayment = false;
        }
        return response({
          'id': 'attempt-${paymentKeys.indexOf(key) + 1}',
          'hosted_url': 'https://checkout.example.invalid/session',
          'expires_at': future,
        }, status: 201);
      case 'POST /v1/orders/$orderId/cancel':
        final body = jsonObject(request.data);
        if (body['expected_revision'] != 1) {
          return error('ORDER_REVISION_CONFLICT', 409);
        }
        cancelled = true;
        return response(order);
      case 'GET /v1/customer/support-cases':
        return response([if (openedCase) support]);
      case 'GET /v1/customer/support-cases/$caseId':
        return response(support);
      case 'POST /v1/orders/$orderId/support-cases':
      case 'POST /v1/customer/support-cases/$caseId/messages':
        openedCase = true;
        messages.add(jsonObject(request.data)['message'] as String);
        return response(support, status: 201);
      default:
        return error('NOT_FOUND', 404);
    }
  }
}

ResponseBody error(String code, int status) => response({
  'detail': {'code': code},
}, status: status);
