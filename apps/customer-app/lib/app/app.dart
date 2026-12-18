import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_customer/app/router/app_router.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/core/theme/appearance.dart';
import 'package:white_cloud_customer/features/notifications/push_client.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

/// The root application widget.
///
/// Wires up routing, theming and localization. Kept deliberately thin â€” all
/// real work lives in features and providers.
final _notificationMessenger = GlobalKey<ScaffoldMessengerState>();

class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    ref.watch(pushClientProvider);
    ref.listen(pushForegroundProvider, (_, next) {
      if (next.asData == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final messenger = _notificationMessenger.currentState;
        messenger?.hideCurrentSnackBar();
        messenger?.showSnackBar(
          SnackBar(
            content: const Text('You have a new White Cloud update.'),
            action: SnackBarAction(
              label: 'View',
              onPressed: () => router.push('/account/inbox'),
            ),
          ),
        );
      });
    });

    return MaterialApp.router(
      scaffoldMessengerKey: _notificationMessenger,
      // Localized title (shown in the OS task switcher). Falls back to the
      // flavor name before the first frame resolves localizations.
      onGenerateTitle: (context) => context.l10n.appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(appearanceProvider),
      routerConfig: router,
      restorationScopeId: 'white-cloud-customer',
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }
}
