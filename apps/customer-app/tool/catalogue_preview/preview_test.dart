// Run against preview.py --serve-only with a fresh in-memory cart.
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/core/network/customer_api.dart';
import 'package:white_cloud_customer/core/storage/secure_store.dart';
import 'package:white_cloud_customer/core/utils/read_scope.dart';
import 'package:white_cloud_customer/features/auth/data/customer_session.dart';
import 'package:white_cloud_customer/features/shopping/data/http_shop_repository.dart';

class _Memory implements SecureStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }

  @override
  Future<void> deleteAll() async => values.clear();
}

void main() {
  test('local catalogue, gallery, demo sign-in and cart', () async {
    const url = 'http://127.0.0.1:18765';
    final api = CustomerApi(Dio(BaseOptions(baseUrl: url)));
    final auth = CustomerSession(api, _Memory(), Uri.parse(url));
    api.dio.interceptors.add(auth);
    addTearDown(auth.dispose);
    addTearDown(api.dio.close);
    final challenge = (await auth.requestOtp('+919000000000')).valueOrNull!;
    expect((await auth.confirmOtp(challenge.id, '123456')).isOk, isTrue);
    expect((await auth.restore()).valueOrNull, isNotNull);
    final shop = HttpShopRepository(api);
    final address = (await shop.addresses()).valueOrNull!.items.single;
    final store = (await shop.estimate(address.id)).valueOrNull!.storeId!;
    expect((await shop.profile()).valueOrNull!.name, 'Demo Shopper');
    final cats = (await shop.categories(store)).valueOrNull!;
    expect(cats, isNotEmpty);
    final first = (await shop.catalogue(store)).valueOrNull!;
    final p = first.items.first;
    expect((await shop.product(store, p.id)).valueOrNull!.name, p.name);
    final matches = (await shop.catalogue(
      store,
      search: p.name,
      category: p.categoryId,
    )).valueOrNull!;
    expect(matches.items.map((e) => e.id), contains(p.id));
    final photos = (await shop.media(store, p.version)).valueOrNull!;
    expect(photos, isNotEmpty);
    final banners = (await shop.homeBanners(store, ReadScope())).valueOrNull!;
    for (final url in [
      photos.first.url,
      if (banners.isNotEmpty) banners.first.url,
    ]) {
      final response = await api.dio.getUri<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes),
      );
      expect(response.data, isNotEmpty);
    }
    final feed = (await shop.rankedCatalogue(
      store,
      skuScores: {p.id: 9},
      categoryScores: {},
    )).valueOrNull!;
    expect(feed.items.first.id, p.id);
    var cart = (await shop.cart()).valueOrNull!;
    expect(
      (await shop.updateQuantity(cart, p.id, 1, commandKey())).isOk,
      isTrue,
    );
    cart = (await shop.cart()).valueOrNull!;
    expect(cart.lines.single.quantity, 1);
    expect(
      (await shop.quote(cart, commandKey())).valueOrNull!.payable,
      p.price,
    );
    expect(
      (await shop.updateQuantity(cart, p.id, 0, commandKey())).isOk,
      isTrue,
    );
    expect((await shop.cart()).valueOrNull!.lines, isEmpty);
  });
}
