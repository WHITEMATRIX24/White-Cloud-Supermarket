import 'package:white_cloud_customer/core/network/customer_api.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';

String string(Json data, String key) => data[key] as String;
int integer(Json data, String key) => data[key] as int;
bool flag(Json data, String key) => data[key] as bool;
Json object(Json data, String key) => jsonObject(data[key]);
DateTime date(Json data, String key) => DateTime.parse(string(data, key));
List<T> rows<T>(Object? value, T Function(Json) parse) =>
    List.unmodifiable(jsonList(value).map((row) => parse(jsonObject(row))));
ShopPageData<T> page<T>(Json data, T Function(Json) parse) =>
    (items: rows(data['items'], parse), next: data['next_after'] as String?);

Address decodeAddress(Json data) => (
  id: string(data, 'id'),
  revision: integer(data, 'revision'),
  isDefault: flag(data, 'is_default'),
  fields: (
    label: string(data, 'label'),
    recipient: string(data, 'recipient_name'),
    phone: string(data, 'contact_phone'),
    building: string(data, 'building'),
    street: string(data, 'street'),
    locality: string(data, 'locality'),
    city: string(data, 'city'),
    state: string(data, 'state'),
    postalCode: string(data, 'postal_code'),
    landmark: data['landmark'] as String?,
    instructions: data['delivery_instructions'] as String?,
    latitude: data['latitude'] as String?,
    longitude: data['longitude'] as String?,
  ),
);

DeliveryWindow _window(Json data) =>
    (start: date(data, 'starts_at'), end: date(data, 'ends_at'));

Service decodeService(Json data) {
  final window = data['delivery_window'] ?? data['next_operating_window'];
  final fee = data['fee'];
  return (
    storeId: data['store_id'] as String?,
    serviceable: flag(data, 'serviceable'),
    isOpen: flag(data, 'is_open'),
    hasCapacity: flag(data, 'has_delivery_capacity'),
    status: string(data, 'status'),
    reason: (data['pricing_unavailability'] ?? data['reason']) as String?,
    feePaise: fee == null ? null : integer(jsonObject(fee), 'fee_paise'),
    window: window == null ? null : _window(jsonObject(window)),
  );
}

String? _declarationText(Object? value) => switch (value) {
  String() => value,
  List<Object?>() =>
    value
        .map(
          (item) => switch (item) {
            String() => item,
            Json() => '${item['name']} ${item['value']} ${item['unit']}',
            _ => throw const FormatException('Declaration value'),
          },
        )
        .join(', '),
  null => null,
  _ => throw const FormatException('Declaration value'),
};

Product decodeProduct(Json data) {
  final declarations = object(object(data, 'label'), 'declarations');
  return (
    id: string(data, 'sku_id'),
    version: string(data, 'product_version_id'),
    storeId: data['store_id'] as String?,
    name: string(data, 'name'),
    brand: string(data, 'brand'),
    categoryId: string(data, 'category_id'),
    variant: data['variant'] as String?,
    productType: data['product_type'] as String? ?? 'STANDARD',
    comboContents: List<String>.unmodifiable(
      (data['combo_contents'] as List<Object?>? ?? []).whereType<String>(),
    ),
    netQuantity: string(data, 'net_quantity'),
    unit: string(data, 'quantity_unit'),
    price: integer(data, 'price_paise'),
    mrp: integer(data, 'mrp_paise'),
    available: integer(data, 'available'),
    declarations: Map.unmodifiable({
      for (final entry in declarations.entries)
        entry.key: (
          state: string(jsonObject(entry.value), 'state'),
          value: _declarationText(jsonObject(entry.value)['value']),
        ),
    }),
  );
}

Cart decodeCart(Json data) => (
  pendingOrderId: data['pending_order_id'] as String?,
  id: string(data, 'id'),
  addressId: string(data, 'address_id'),
  storeId: string(data, 'store_id'),
  revision: integer(data, 'revision'),
  lines: rows(
    data['items'],
    (line) => (
      sku: string(line, 'sku_id'),
      quantity: integer(line, 'quantity'),
      savedName: line['name'] as String?,
      savedCategory: line['category_id'] as String?,
      hasThumbnail: line['has_thumbnail'] == true,
      advisoryPrice: integer(line, 'advisory_price_paise'),
      currentPrice: line['current_price_paise'] as int?,
      available: integer(line, 'available'),
      status: string(line, 'status'),
    ),
  ),
);

Tax _tax(Json data) => (
  cgst: integer(data, 'cgst_paise'),
  sgst: integer(data, 'sgst_paise'),
  igst: integer(data, 'igst_paise'),
  cess: integer(data, 'cess_paise'),
  gross: integer(data, 'gross_paise'),
);

List<OrderLine> decodeShoppingLines(Json data, String key) {
  final packs = <String, OrderedPack>{};
  for (final entry in jsonList(data['packs'] ?? const [])) {
    final pack = jsonObject(entry);
    final id = string(pack, 'sku_id');
    packs[id] = (
      id: id,
      name: string(pack, 'name'),
      quantity: integer(pack, 'quantity'),
    );
  }
  return rows(data[key], (row) => _orderLine(row, packs[row['combo_sku_id']]));
}

OrderLine _orderLine(Json data, OrderedPack? pack) => (
  mrp: data['mrp_paise'] as int?,
  pack: pack,
  skuId: data['sku_id'] as String?,
  name: data['combo_name'] is String
      ? "${string(data, 'name')} (${data['combo_name']})"
      : string(data, 'name'),
  quantity: integer(data, 'quantity'),
  unitPrice: integer(data, 'unit_price_paise'),
  tax: _tax(object(data, 'tax')),
  fulfilled: data['fulfilled_quantity'] as int?,
  cancelled: data['cancelled_quantity'] as int?,
);

Quote decodeQuote(Json data) => (
  paymentModes:
      (data['payment_modes'] as List?)?.whereType<String>().toList() ??
      const ['ONLINE'],
  id: string(data, 'id'),
  addressId: string(data, 'address_id'),
  storeId: string(data, 'store_id'),
  cartRevision: integer(data, 'cart_revision'),
  expiresAt: date(data, 'expires_at'),
  window: (start: date(data, 'window_start'), end: date(data, 'window_end')),
  lines: decodeShoppingLines(data, 'lines'),
  merchandise: integer(data, 'merchandise_paise'),
  deliveryFee: integer(data, 'delivery_fee_paise'),
  deliveryTax: data['delivery'] == null
      ? null
      : _tax(object(object(data, 'delivery'), 'tax')),
  addedTax: integer(data, 'tax_added_paise'),
  totalTax: integer(data, 'tax_paise'),
  payable: integer(data, 'payable_paise'),
);

OrderRef decodeOrderRef(Json data) => (
  id: string(data, 'id'),
  reference: string(data, 'public_ref'),
  status: string(data, 'status'),
  revision: integer(data, 'revision'),
  reservationDeadline: date(data, 'reservation_deadline'),
);

OrderSummary decodeOrderSummary(Json data) => (
  order: decodeOrderRef(data),
  channel: (data['channel'] as String?) ?? 'APP',
  createdAt: date(data, 'created_at'),
  payable: integer(data, 'payable_paise'),
  window: (start: date(data, 'window_start'), end: date(data, 'window_end')),
);

OrderDetail decodeOrder(Json data) {
  final summary = decodeOrderSummary(data);
  final window = data['current_capacity_window'];
  return (
    summary: window == null
        ? summary
        : (
            order: summary.order,
            channel: summary.channel,
            createdAt: summary.createdAt,
            payable: summary.payable,
            window: _window(jsonObject(window)),
          ),
    address: decodeAddress(object(data, 'address')),
    history: rows(
      data['history'],
      (row) => (status: string(row, 'to_status'), at: date(row, 'created_at')),
    ),
    lines: decodeShoppingLines(data, 'items'),
    safetyBlocked: flag(data, 'safety_blocked'),
    deliveryFee: integer(data, 'delivery_fee_paise'),
    totalTax: integer(data, 'tax_paise'),
    merchandise: integer(data, 'merchandise_paise'),
  );
}

Payment decodePayment(Json data) {
  final door = data['door_payment'] as Json?;
  return (
    status: string(data, 'status'),
    payable: integer(data, 'current_payable_paise'),
    offlineRefunded: (data['offline_refunded_paise'] as int?) ?? 0,
    attempts: rows(
      data['attempts'],
      (row) => (
        id: string(row, 'id'),
        state: string(row, 'state'),
        expiresAt: date(row, 'expires_at'),
      ),
    ),
    refunds: List.unmodifiable(
      jsonList(data['captures']).expand(
        (capture) => rows(
          jsonObject(capture)['refunds'],
          (row) => (
            amount: integer(row, 'amount_paise'),
            state: string(row, 'state'),
          ),
        ),
      ),
    ),
    doorPayment: door == null
        ? null
        : (
            method: string(door, 'method'),
            amount: integer(door, 'amount_paise'),
            reference: door['provider_reference'] as String?,
            at: date(door, 'collected_at'),
          ),
  );
}

SupportCase decodeSupport(Json data) => (
  id: string(data, 'id'),
  orderId: string(data, 'order_id'),
  category: string(data, 'category'),
  state: string(data, 'state'),
  returnStatus: data['return_status'] as String?,
  orderReference: data['order_reference'] as String?,
  refundStatus: data['refund_status'] as String?,
  refundAmount: data['refund_amount_paise'] as int?,
  messages: rows(
    data['messages'] ?? const <Object?>[],
    (message) => (
      text: string(message, 'message'),
      at: date(message, 'created_at'),
      sender: message['sender'] as String?,
    ),
  ),
);

Invoice decodeInvoice(Json data) {
  final seller = object(data, 'seller_snapshot');
  final buyer = object(data, 'address_snapshot');
  final delivery = object(data, 'delivery_snapshot');
  final supply = object(data, 'supply_snapshot');
  return (
    number: string(data, 'number'),
    issuedAt: date(data, 'issued_at'),
    total: integer(data, 'total_paise'),
    seller: string(seller, 'name'),
    gstin: string(seller, 'gstin'),
    billingAddress: string(seller, 'address'),
    recipient: string(buyer, 'recipient_name'),
    deliveryAddress: [
      for (final key in [
        'building',
        'street',
        'locality',
        'city',
        'state',
        'postal_code',
      ])
        buyer[key],
    ].join(', '),
    placeOfSupply: (supply['destination_state'] ?? buyer['state']) as String,
    deliveryCharge: integer(delivery, 'fee_paise'),
    deliveryTax: _tax(object(delivery, 'tax')),
    lines: rows(
      data['lines'],
      (line) => (
        name: string(line, 'description'),
        quantity: integer(line, 'quantity'),
        gross: integer(line, 'gross_paise'),
        tax: _tax(object(line, 'tax_snapshot')),
      ),
    ),
  );
}

CreditNote decodeCredit(Json data) => (
  id: string(data, 'id'),
  number: string(data, 'number'),
  issuedAt: date(data, 'issued_at'),
  amount: integer(data, 'amount_paise'),
  reason: string(data, 'reason'),
);

CreditDocument decodeCreditDocument(Json data) {
  CreditLine line(String name, int count, Json tax) => (
    description: name,
    quantity: count,
    taxable: integer(tax, 'taxable_paise'),
    cgst: integer(tax, 'cgst_paise'),
    sgst: integer(tax, 'sgst_paise'),
    igst: integer(tax, 'igst_paise'),
    cess: integer(tax, 'cess_paise'),
  );
  return (
    note: decodeCredit(data),
    invoiceNumber: string(data, 'invoice_number'),
    delivery: line('Delivery', 1, object(data, 'delivery')),
    lines: rows(
      data['lines'],
      (entry) => line(
        string(entry, 'description'),
        integer(entry, 'quantity'),
        object(entry, 'tax'),
      ),
    ),
  );
}
