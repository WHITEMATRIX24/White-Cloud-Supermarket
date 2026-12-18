import 'package:white_cloud_customer/core/utils/read_scope.dart';
import 'package:white_cloud_customer/core/utils/result.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';

abstract interface class ShopRepository {
  Future<Result<ShopPageData<Address>>> addresses({String? after});
  Future<Result<Address>> address(String id);
  Future<Result<String>> saveAddress(
    AddressFields fields,
    String key, {
    Address? editing,
    bool makeDefault = false,
  });
  Future<Result<void>> defaultAddress(Address address, String key);
  Future<Result<void>> archive(Address address, String key);
  Future<Result<Service>> service(String postalCode);
  Future<Result<Service>> estimate(String addressId, {int? units});
  Future<Result<ShopPageData<Product>>> catalogue(
    String? store, {
    String? after,
    String? search,
    String? category,
    ReadScope? scope,
  });
  Future<Result<List<ProductCategory>>> categories(
    String? store, {
    ReadScope? scope,
  });
  Future<Result<Product>> product(
    String? store,
    String sku, {
    ReadScope? scope,
  });
  Future<Result<List<ProductMedia>>> media(
    String store,
    String version, {
    ReadScope? scope,
  });
  Future<Result<Cart?>> cart();
  Future<Result<void>> createCart(String addressId, String key);
  Future<Result<void>> changeAddress(Cart cart, String addressId, String key);
  Future<Result<void>> updateQuantity(
    Cart cart,
    String sku,
    int count,
    String key,
  );
  Future<Result<Quote>> quote(Cart cart, String key);
  Future<Result<OrderRef>> place(
    Quote quote,
    String key, {
    String paymentMode = 'ONLINE',
  });
  Future<Result<ShopPageData<OrderSummary>>> orders({String? after});
  Future<Result<OrderDetail>> order(String id);
  Future<Result<OrderRef>> cancel(OrderRef order, String key);
  Future<Result<Payment>> payment(String orderId);
  Future<Result<HostedPayment>> startPayment(String orderId, String key);
  Future<Result<Invoice>> invoice(String orderId);
  Future<Result<List<CreditNote>>> credits(String orderId);
  Future<Result<CreditDocument>> credit(String orderId, String creditId);
  Future<Result<List<SupportCase>>> cases({String? after});
  Future<Result<SupportCase>> supportCase(String id);
  Future<Result<SupportCase>> openCase(
    String orderId,
    String category,
    String message,
    String key, {
    Map<String, int> returnItems = const {},
  });
  Future<Result<void>> reply(String caseId, String message, String key);
  Future<Result<bool>> setPreference(String channel, {required bool enabled});
  Future<Result<Map<String, bool>>> preferences();
  Future<Result<CustomerProfile>> profile();
  Future<Result<CustomerProfile>> saveProfile(
    CustomerProfile current,
    String? name,
    String key,
  );
  Future<Result<ShopPageData<CustomerNotice>>> notifications({String? after});
}

abstract interface class RankedCatalogueRepository {
  Future<Result<ShopPageData<Product>>> rankedCatalogue(
    String? store, {
    required Map<String, int> skuScores,
    required Map<String, int> categoryScores,
    String? after,
    ReadScope? scope,
  });
}
