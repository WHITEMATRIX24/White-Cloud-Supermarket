import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:white_cloud_customer/app/app.dart';
import 'package:white_cloud_customer/app/router/app_router.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/core/storage/key_value_store.dart';
import 'package:white_cloud_customer/core/utils/read_scope.dart';
import 'package:white_cloud_customer/core/utils/result.dart';
import 'package:white_cloud_customer/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_customer/features/auth/presentation/login_page.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_repository.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';

const categoryId = '00000000-0000-4000-8000-000000000001';

class _GuestAuth extends AuthController {
  @override
  Future<String?> build() async => null;
}

class _Shop implements ShopRepository {
  @override
  Future<Result<ShopPageData<Product>>> catalogue(
    String? store, {
    String? after,
    String? search,
    String? category,
    ReadScope? scope,
  }) async => const Result.ok((items: <Product>[], next: null));

  @override
  Future<Result<List<ProductCategory>>> categories(
    String? store, {
    ReadScope? scope,
  }) async => const Result.ok([
    (id: categoryId, name: 'Fresh Produce', parentId: null),
  ]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'Android Back preserves detail history and returns branch roots to Home',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'));
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_GuestAuth.new),
          hasOnboardedProvider.overrideWith((ref) async => true),
          keyValueStoreProvider.overrideWithValue(
            SharedPreferencesStore(prefs),
          ),
          dioProvider.overrideWithValue(dio),
          shopProvider.overrideWithValue(_Shop()),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(dio.close);
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const App()),
      );
      Future<void> frames() async {
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await frames();
      final router = container.read(routerProvider);
      String path() => router.routeInformationProvider.value.uri.path;
      expect(path(), '/');
      expect(find.text('Explore now'), findsOneWidget);

      await tester.ensureVisible(find.text('Explore now'));
      await frames();
      await tester.tap(find.text('Explore now'));
      await frames();
      expect(find.text('Explore now'), findsNothing);
      expect(await router.routerDelegate.popRoute(), isTrue);
      await frames();
      expect(path(), '/');
      expect(find.text('Explore now'), findsOneWidget);

      router.go('/categories/$categoryId');
      await frames();
      expect(path(), '/categories/$categoryId');
      expect(await router.routerDelegate.popRoute(), isTrue);
      await frames();
      expect(path(), '/categories');
      expect(await router.routerDelegate.popRoute(), isTrue);
      await frames();
      expect(path(), '/');
      expect(await router.routerDelegate.popRoute(), isTrue);
      await frames();
      expect(path(), '/');

      router.go('/account');
      await frames();
      expect(path(), '/login');
      expect(await router.routerDelegate.popRoute(), isTrue);
      await frames();
      expect(path(), '/');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
