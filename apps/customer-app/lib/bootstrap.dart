import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/core/storage/key_value_store.dart';
import 'package:white_cloud_customer/core/theme/appearance.dart';
import 'package:white_cloud_customer/features/notifications/push_client.dart';

Future<void> bootstrap(Widget Function() builder) async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializePush();
  final preferences = await SharedPreferencesStore.create();
  final appearance = parseAppearance(
    await preferences.getString(appearanceKey),
  );
  runApp(
    ProviderScope(
      overrides: [
        keyValueStoreProvider.overrideWithValue(preferences),
        initialAppearanceProvider.overrideWithValue(appearance),
      ],
      child: builder(),
    ),
  );
}
