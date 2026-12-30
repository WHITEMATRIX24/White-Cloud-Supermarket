import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/core/storage/key_value_store.dart';
import 'package:white_cloud_customer/core/theme/appearance.dart';
import 'package:white_cloud_customer/features/notifications/push_client.dart';
import 'package:white_cloud_customer/l10n/language.dart';

Future<void> bootstrap(Widget Function() builder) async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final (name, folder) in const [
      ('DM Sans', 'dmsans'),
      ('Plus Jakarta Sans', 'plusjakartasans'),
    ]) {
      yield LicenseEntryWithLineBreaks([
        name,
      ], await rootBundle.loadString('assets/fonts/$folder/OFL.txt'));
    }
  });
  await initializePush();
  final preferences = await SharedPreferencesStore.create();
  final language = parseLanguage(await preferences.getString(languageKey));
  final appearance = parseAppearance(
    await preferences.getString(appearanceKey),
  );
  runApp(
    ProviderScope(
      overrides: [
        keyValueStoreProvider.overrideWithValue(preferences),
        initialAppearanceProvider.overrideWithValue(appearance),
        initialLanguageProvider.overrideWithValue(language),
      ],
      child: builder(),
    ),
  );
}
