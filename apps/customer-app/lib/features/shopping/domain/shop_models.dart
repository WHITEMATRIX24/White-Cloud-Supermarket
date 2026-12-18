typedef ShopPageData<T> = ({List<T> items, String? next});

typedef AddressFields = ({
  String label,
  String recipient,
  String phone,
  String building,
  String street,
  String locality,
  String city,
  String state,
  String postalCode,
  String? landmark,
  String? instructions,
  String? latitude,
  String? longitude,
});
typedef Address = ({
  String id,
  int revision,
  bool isDefault,
  AddressFields fields,
});
typedef DeliveryWindow = ({DateTime start, DateTime end});
typedef Service = ({
  String? storeId,
  bool serviceable,
  bool isOpen,
  bool hasCapacity,
  String status,
  String? reason,
  int? feePaise,
  DeliveryWindow? window,
});
typedef Product = ({
  String id,
  String version,
  String? storeId,
  String name,
  String brand,
  String categoryId,
  String? variant,
  String productType,
  List<String> comboContents,
  String netQuantity,
  String unit,
  int price,
  int mrp,
  int available,
  Map<String, Declaration> declarations,
});
typedef Declaration = ({String state, String? value});
typedef ProductMedia = ({Uri url, String alt});
typedef ProductCategory = ({
  String id,
  String name,
  String? parentId,
  Uri? imageUrl,
  String? iconKey,
  int? displayOrder,
});
typedef CustomerProfile = ({
  String? name,
  DateTime phoneVerifiedAt,
  int revision,
});
typedef CustomerNotice = ({
  String event,
  String reference,
  String? orderId,
  DateTime at,
});
typedef CartLine = ({
  String sku,
  int quantity,
  int advisoryPrice,
  int? currentPrice,
  int available,
  String status,
});
typedef Cart = ({
  String id,
  String addressId,
  String storeId,
  int revision,
  List<CartLine> lines,
  String? pendingOrderId,
});
typedef Tax = ({int cgst, int sgst, int igst, int cess, int gross});
typedef OrderLine = ({
  String? skuId,
  String name,
  int quantity,
  int unitPrice,
  Tax tax,
  int? fulfilled,
  int? cancelled,
});
typedef Quote = ({
  String id,
  String addressId,
  String storeId,
  int cartRevision,
  DateTime expiresAt,
  DeliveryWindow window,
  List<OrderLine> lines,
  int merchandise,
  int deliveryFee,
  Tax? deliveryTax,
  int addedTax,
  int totalTax,
  int payable,
  List<String> paymentModes,
});
typedef OrderRef = ({
  String id,
  String reference,
  String status,
  int revision,
  DateTime reservationDeadline,
});
typedef OrderSummary = ({
  OrderRef order,
  String channel,
  DateTime createdAt,
  DeliveryWindow window,
  int payable,
});
typedef OrderEvent = ({String status, DateTime at});
typedef OrderDetail = ({
  OrderSummary summary,
  Address address,
  List<OrderEvent> history,
  List<OrderLine> lines,
  bool safetyBlocked,
  int deliveryFee,
  int totalTax,
  int merchandise,
});
typedef HostedPayment = ({String id, Uri url, DateTime expiresAt});
typedef PaymentAttempt = ({String id, String state, DateTime expiresAt});
typedef DoorPaymentInfo = ({
  String method,
  int amount,
  String? reference,
  DateTime at,
});
typedef Refund = ({int amount, String state});
typedef Payment = ({
  String status,
  int payable,
  int offlineRefunded,
  List<PaymentAttempt> attempts,
  List<Refund> refunds,
  DoorPaymentInfo? doorPayment,
});
typedef SupportCase = ({
  String id,
  String orderId,
  String category,
  String state,
  List<SupportMessage> messages,
  String? returnStatus,
});
typedef SupportMessage = ({String text, DateTime at, String? sender});
typedef InvoiceLine = ({String name, int quantity, int gross, Tax tax});
typedef Invoice = ({
  String number,
  DateTime issuedAt,
  int total,
  String seller,
  String gstin,
  String billingAddress,
  String deliveryAddress,
  String recipient,
  String placeOfSupply,
  int deliveryCharge,
  Tax deliveryTax,
  List<InvoiceLine> lines,
});
typedef CreditNote = ({
  String id,
  String number,
  DateTime issuedAt,
  int amount,
  String reason,
});
typedef CreditLine = ({
  String description,
  int quantity,
  int taxable,
  int cgst,
  int sgst,
  int igst,
  int cess,
});
typedef CreditDocument = ({
  CreditNote note,
  String invoiceNumber,
  List<CreditLine> lines,
  CreditLine delivery,
});
