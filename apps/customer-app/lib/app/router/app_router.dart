import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_customer/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_customer/features/auth/presentation/login_page.dart';
import 'package:white_cloud_customer/features/shopping/presentation/account_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/address_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/catalogue_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/checkout_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/order_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _Refresh();
  ref.listen(authControllerProvider, (_, _) => refresh.changed());
  ref.listen(hasOnboardedProvider, (_, _) => refresh.changed());
  ref.onDispose(refresh.dispose);
  final router = GoRouter(
    initialLocation: '/',
    restorationScopeId: 'customer-router',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final path = state.uri.path;
      final from = _returnPath(state.uri.queryParameters['from']);
      if (auth.isLoading || auth.hasError) {
        return path == '/splash'
            ? null
            : _redirect('/splash', state.uri.toString());
      }
      final signedIn = auth.asData?.value != null;
      if (signedIn && const {'/splash', '/login', '/welcome'}.contains(path)) {
        return from;
      }

      if (!signedIn && _needsSession(path)) {
        return _redirect('/login', state.uri.toString());
      }
      if (!signedIn && path == '/splash') {
        final onboarded = ref.read(hasOnboardedProvider);
        if (onboarded.isLoading) return null;
        return onboarded.value == true ? from : _redirect('/welcome', from);
      }
      if (!signedIn && path == '/') {
        final onboarded = ref.read(hasOnboardedProvider);
        if (onboarded.isLoading) return _redirect('/splash', '/');
        if (onboarded.value != true) return _redirect('/welcome', '/');
      }
      if (state.pathParameters.values.any((value) => !_uuid.hasMatch(value))) {
        return '/unavailable';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashPage()),
      GoRoute(
        path: '/welcome',
        builder: (_, state) => OnboardingPage(
          _redirect('/login', _returnPath(state.uri.queryParameters['from'])),
        ),
      ),
      GoRoute(path: '/login', builder: (_, _) => const LoginPage()),
      GoRoute(
        path: '/delivery',
        builder: (_, _) => const AddressSelectionPage(),
      ),
      GoRoute(
        path: '/addresses/new',
        builder: (_, _) => const AddressEditorPage(),
      ),
      GoRoute(
        path: '/addresses/:id',
        builder: (_, state) =>
            AddressEditorPage(id: state.pathParameters['id']),
      ),
      GoRoute(path: '/checkout', builder: (_, _) => const CheckoutPage()),
      GoRoute(
        path: '/products/:store/:sku',
        builder: (_, state) => ProductPage(
          store: state.pathParameters['store']!,
          sku: state.pathParameters['sku']!,
        ),
      ),
      GoRoute(
        path: '/unavailable',
        builder: (context, _) => _unavailable(context),
      ),
      StatefulShellRoute.indexedStack(
        restorationScopeId: 'customer-tabs',
        builder: (_, _, shell) => _Navigation(shell),
        branches: [
          StatefulShellBranch(
            restorationScopeId: 'home',
            routes: [
              GoRoute(path: '/', builder: (_, _) => const CataloguePage()),
            ],
          ),
          StatefulShellBranch(
            restorationScopeId: 'categories',
            routes: [
              GoRoute(
                path: '/categories',
                builder: (_, _) => const CataloguePage(categories: true),
              ),
            ],
          ),
          StatefulShellBranch(
            restorationScopeId: 'cart',
            routes: [
              GoRoute(path: '/cart', builder: (_, _) => const CartPage()),
            ],
          ),
          StatefulShellBranch(
            restorationScopeId: 'orders',
            routes: [
              GoRoute(
                path: '/orders',
                builder: (_, _) => const OrdersPage(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (_, state) =>
                        OrderPage(state.pathParameters['id']!),
                    routes: [
                      GoRoute(
                        path: 'invoice',
                        builder: (_, state) =>
                            InvoicePage(state.pathParameters['id']!),
                      ),
                      GoRoute(
                        path: 'support',
                        builder: (_, state) => SupportFormPage(
                          orderId: state.pathParameters['id'],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            restorationScopeId: 'account',
            routes: [
              GoRoute(
                path: '/account',
                builder: (_, _) => const AccountPage(),
                routes: [
                  GoRoute(path: 'about', builder: (_, _) => const AboutPage()),
                  GoRoute(
                    path: 'notifications',
                    builder: (_, _) => const PreferencePage(),
                  ),
                  GoRoute(path: 'inbox', builder: (_, _) => const InboxPage()),
                  GoRoute(
                    path: 'support',
                    builder: (_, _) => const SupportCasesPage(),
                    routes: [
                      GoRoute(
                        path: ':id',
                        builder: (_, state) =>
                            SupportFormPage(caseId: state.pathParameters['id']),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
    errorBuilder: (context, _) => _unavailable(context),
  );
  ref.onDispose(router.dispose);
  return router;
});

final _uuid = RegExp(r'^[a-fA-F0-9]{8}(?:-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12}$');

bool _needsSession(String path) => const [
  'cart',
  'checkout',
  'addresses',
  'orders',
  'account',
].any((prefix) => path == '/$prefix' || path.startsWith('/$prefix/'));

String _returnPath(String? value) {
  final uri = Uri.tryParse(value ?? '');
  if (uri == null ||
      uri.hasAuthority ||
      uri.hasScheme ||
      !uri.path.startsWith('/') ||
      uri.path.startsWith('//') ||
      uri.path.contains('\\') ||
      const {'/splash', '/login', '/welcome'}.contains(uri.path)) {
    return '/';
  }
  return uri.path;
}

String _redirect(String route, String from) =>
    Uri(path: route, queryParameters: {'from': _returnPath(from)}).toString();

Widget _unavailable(BuildContext context) => ShopPage(
  title: context.l10n.appTitle,
  child: Center(
    child: TextButton(
      onPressed: () => context.go('/'),
      child: Text(context.l10n.shopUnavailable),
    ),
  ),
);

class _Refresh extends ChangeNotifier {
  void changed() => notifyListeners();
}

class _Navigation extends ConsumerWidget {
  const _Navigation(this.shell);
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.l10n;
    final lines = ref.watch(cartProvider).value?.lines ?? const [];
    final count = lines.fold<int>(0, (sum, item) => sum + item.quantity);
    final estimated = lines.fold<int>(
      0,
      (sum, item) =>
          sum + (item.currentPrice ?? item.advisoryPrice) * item.quantity,
    );
    return Scaffold(
      body: shell,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (count > 0 && GoRouterState.of(context).uri.path == '/')
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 3, 12, 4),
                child: Material(
                  color: const Color(0xff382d87),
                  borderRadius: BorderRadius.circular(19),
                  elevation: 4,
                  child: ListTile(
                    iconColor: Colors.white,
                    textColor: Colors.white,
                    leading: Badge(
                      label: Text('$count'),
                      backgroundColor: const Color(0xff40e5d8),
                      textColor: const Color(0xff23194e),
                      child: const Icon(Icons.shopping_cart_outlined),
                    ),
                    title: Text(
                      money(estimated),
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                    subtitle: Text(strings.cartEstSubtotal),
                    trailing: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xff382d87),
                      ),
                      onPressed: () => shell.goBranch(2),
                      child: Text(strings.homeViewCart),
                    ),
                  ),
                ),
              ),
            ),
          NavigationBar(
            selectedIndex: shell.currentIndex,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            onDestinationSelected: (index) => shell.goBranch(
              index,
              initialLocation: index == shell.currentIndex,
            ),
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.home_outlined),
                selectedIcon: const Icon(Icons.home_rounded),
                label: strings.tabHome,
              ),
              NavigationDestination(
                icon: const Icon(Icons.grid_view_outlined),
                label: strings.tabCategories,
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: count > 0,
                  label: Text('$count'),
                  child: const Icon(Icons.shopping_cart_outlined),
                ),
                label: strings.tabCart,
              ),
              NavigationDestination(
                icon: const Icon(Icons.receipt_long_outlined),
                label: strings.tabOrders,
              ),
              NavigationDestination(
                icon: const Icon(Icons.person_outline_rounded),
                label: strings.tabAccount,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
