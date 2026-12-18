import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/core/theme/appearance.dart';
import 'package:white_cloud_customer/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_customer/features/auth/presentation/login_page.dart';
import 'package:white_cloud_customer/features/notifications/notification_inbox_page.dart';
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
      if (signedIn &&
          const {'/splash', '/login', '/welcome', '/launch'}.contains(path)) {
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
      GoRoute(
        path: '/launch',
        builder: (_, state) => OnboardingPage(
          _redirect('/login', _returnPath(state.uri.queryParameters['from'])),
        ),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) =>
            const _StandaloneBack(fallback: '/', child: LoginPage()),
      ),
      GoRoute(
        path: '/delivery',
        builder: (_, _) =>
            const _StandaloneBack(fallback: '/', child: AddressSelectionPage()),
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
      GoRoute(
        path: '/checkout',
        builder: (_, _) =>
            const _StandaloneBack(fallback: '/cart', child: CheckoutPage()),
      ),
      GoRoute(
        path: '/products/:store/:sku',
        builder: (_, state) => _StandaloneBack(
          fallback: '/',
          child: ProductPage(
            store: state.pathParameters['store']!,
            sku: state.pathParameters['sku']!,
          ),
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
                routes: [
                  GoRoute(
                    path: ':category',
                    builder: (_, state) => CataloguePage(
                      categories: true,
                      category: state.pathParameters['category'],
                    ),
                  ),
                ],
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
                builder: (_, state) => OrdersPage(
                  invoices: state.uri.queryParameters['invoices'] == '1',
                ),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (_, state) => OrderPage(
                      state.pathParameters['id']!,
                      showConfirmation:
                          state.uri.queryParameters['placed'] == '1',
                    ),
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
                  GoRoute(
                    path: 'preferences',
                    builder: (_, _) => const AccountPreferencesPage(),
                    routes: [
                      GoRoute(
                        path: 'appearance',
                        builder: (_, _) => const AppearancePage(),
                      ),
                      GoRoute(
                        path: 'notifications',
                        builder: (_, _) => const PreferencePage(),
                      ),
                    ],
                  ),
                  GoRoute(path: 'about', builder: (_, _) => const AboutPage()),
                  GoRoute(
                    path: 'notifications',
                    builder: (_, _) => const PreferencePage(),
                  ),
                  GoRoute(
                    path: 'inbox',
                    builder: (_, _) => const NotificationInboxPage(),
                  ),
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
      const {'/splash', '/login', '/welcome', '/launch'}.contains(uri.path)) {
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

// Redirected pages can become the root of the stack. A pushed page can
// still pop naturally; only a root entry uses its safe fallback.
class _StandaloneBack extends StatelessWidget {
  const _StandaloneBack({required this.fallback, required this.child});
  final String fallback;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hasHistory = context.canPop();
    return PopScope<Object?>(
      canPop: hasHistory,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !hasHistory && context.mounted) {
          context.go(fallback);
        }
      },
      child: child,
    );
  }
}

class _Refresh extends ChangeNotifier {
  void changed() => notifyListeners();
}

class _Navigation extends ConsumerStatefulWidget {
  const _Navigation(this.shell);
  final StatefulNavigationShell shell;
  @override
  ConsumerState<_Navigation> createState() => _NavigationState();
}

class _NavigationState extends ConsumerState<_Navigation>
    with WidgetsBindingObserver {
  StatefulNavigationShell get shell => widget.shell;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(catalogueCategoriesProvider);
    }
  }

  void _goBranch(int index, {required bool initialLocation}) {
    if (index < 2) ref.invalidate(catalogueCategoriesProvider);
    shell.goBranch(index, initialLocation: initialLocation);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final lines = ref.watch(cartProvider).value?.lines ?? const [];
    final count = lines.fold<int>(0, (sum, item) => sum + item.quantity);
    final path = GoRouterState.of(context).uri.path;
    final showTabs =
        !path.startsWith('/orders/') && !path.startsWith('/account/');
    final items = [
      (Icons.home_outlined, strings.tabHome),
      (Icons.grid_view_rounded, strings.tabCategories),
      (Icons.shopping_cart_outlined, strings.tabCart),
      (Icons.inventory_2_outlined, strings.tabOrders),
      (Icons.person_outline_rounded, strings.tabAccount),
    ];
    // A branch root has no route to pop. Keep Android Back inside the
    // application; nested detail pages retain normal navigator pop behavior.
    final branchRoot = const {
      '/',
      '/categories',
      '/cart',
      '/orders',
      '/account',
    }.contains(path);
    return PopScope<Object?>(
      canPop: !branchRoot,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && branchRoot && shell.currentIndex != 0) {
          _goBranch(0, initialLocation: true);
        }
      },
      child: Scaffold(
        body: shell,
        bottomNavigationBar: !showTabs
            ? null
            : SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(6, 4, 6, 8),
                child: Align(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: context.wcSurface,
                        borderRadius: BorderRadius.circular(36),
                        border: Border.all(color: context.wcBorder),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1026216a),
                            blurRadius: 12,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: Row(
                          children: [
                            for (final (index, item) in items.indexed)
                              Expanded(
                                child: Semantics(
                                  selected: shell.currentIndex == index,
                                  button: true,
                                  child: Material(
                                    color: shell.currentIndex == index
                                        ? context.wcTint
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(22),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(22),
                                      onTap: () => _goBranch(
                                        index,
                                        initialLocation:
                                            index == shell.currentIndex,
                                      ),
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          minHeight: 55,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 6,
                                            horizontal: 2,
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            spacing: 3,
                                            children: [
                                              Badge(
                                                isLabelVisible:
                                                    index == 2 && count > 0,
                                                label: Text('$count'),
                                                child: Icon(
                                                  item.$1,
                                                  size: 23,
                                                  color:
                                                      shell.currentIndex ==
                                                          index
                                                      ? context.wcPrimary
                                                      : context.wcMuted,
                                                ),
                                              ),
                                              Text(
                                                item.$2,
                                                textAlign: TextAlign.center,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  height: 1.1,
                                                  color:
                                                      shell.currentIndex ==
                                                          index
                                                      ? context.wcPrimary
                                                      : context.wcMuted,
                                                  fontWeight:
                                                      shell.currentIndex ==
                                                          index
                                                      ? FontWeight.w800
                                                      : FontWeight.w500,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
