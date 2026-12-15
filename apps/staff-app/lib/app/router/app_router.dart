import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_staff/app/router/app_routes.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/auth/presentation/login_page.dart';
import 'package:white_cloud_staff/features/home/presentation/workspace_page.dart';
import 'package:white_cloud_staff/features/notifications/notification_inbox_page.dart';
import 'package:white_cloud_staff/features/profile/presentation/profile_page.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _StaffRouteRefresh();
  ref.listen(authControllerProvider, (_, _) => refresh.changed());
  ref.listen(selectedGrantProvider, (_, _) => refresh.changed());
  final router = GoRouter(
    initialLocation: AppRoute.home.path,
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final path = state.matchedLocation;
      if (auth.isLoading || auth.hasError) {
        return path == AppRoute.splash.path ? null : AppRoute.splash.path;
      }
      if (auth.asData?.value == null) {
        return path == AppRoute.login.path ? null : AppRoute.login.path;
      }
      final grant = ref.read(selectedGrantProvider);
      if (path == AppRoute.splash.path ||
          path == AppRoute.login.path ||
          (grant == null && path == AppRoute.home.path)) {
        return AppRoute.selection.path;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationInboxPage(),
      ),
      GoRoute(path: '/', redirect: (_, _) => AppRoute.home.path),
      GoRoute(
        path: AppRoute.splash.path,
        builder: (_, _) => const StaffSplashPage(),
      ),
      GoRoute(path: AppRoute.login.path, builder: (_, _) => const LoginPage()),
      GoRoute(
        path: AppRoute.selection.path,
        builder: (_, _) => const WorkspaceSelectionPage(),
      ),
      GoRoute(
        path: AppRoute.home.path,
        builder: (_, _) => const StaffWorkspacePage(),
      ),
      GoRoute(
        path: AppRoute.profile.path,
        builder: (_, _) => const ProfilePage(),
      ),
    ],
    errorBuilder: (context, _) => Scaffold(
      appBar: AppBar(title: Text(context.l10n.appTitle)),
      body: Center(
        child: TextButton(
          onPressed: () => context.go(AppRoute.home.path),
          child: Text(context.l10n.staffChooseWorkspace),
        ),
      ),
    ),
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

class _StaffRouteRefresh extends ChangeNotifier {
  void changed() => notifyListeners();
}
