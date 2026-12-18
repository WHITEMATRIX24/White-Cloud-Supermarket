import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

const appearanceKey = 'customer_appearance_v1';
final initialAppearanceProvider = Provider<ThemeMode>((ref) => ThemeMode.light);
final appearanceProvider = NotifierProvider<AppearanceController, ThemeMode>(
  AppearanceController.new,
);

ThemeMode parseAppearance(String? stored) => switch (stored) {
  'dark' => ThemeMode.dark,
  'system' => ThemeMode.system,
  _ => ThemeMode.light,
};

class AppearanceController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ref.watch(initialAppearanceProvider);

  Future<bool> select(ThemeMode mode) async {
    if (state == mode) return true;
    try {
      final saved = await ref
          .read(keyValueStoreProvider)
          .setString(appearanceKey, mode.name);
      if (saved) state = mode;
      return saved;
    } on Exception {
      return false;
    }
  }
}

Future<void> _select(
  BuildContext context,
  WidgetRef ref,
  ThemeMode mode,
) async {
  final saved = await ref.read(appearanceProvider.notifier).select(mode);
  if (!saved && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.appearanceSaveFailed)));
  }
}

class ThemeToggle extends ConsumerWidget {
  const ThemeToggle({this.onDark = false, super.key});
  final bool onDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final strings = context.l10n;
    return IconButton(
      tooltip: dark
          ? strings.appearanceSwitchLight
          : strings.appearanceSwitchDark,
      onPressed: () =>
          _select(context, ref, dark ? ThemeMode.light : ThemeMode.dark),
      color: onDark ? Colors.white : Theme.of(context).colorScheme.onSurface,
      icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
    );
  }
}

class AppearancePage extends ConsumerWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.l10n;
    final mode = ref.watch(appearanceProvider);
    return Scaffold(
      appBar: AppBar(title: Text(strings.appearanceTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              strings.appearanceTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(strings.appearanceBody),
            const SizedBox(height: 16),
            for (final (value, label, icon) in [
              (
                ThemeMode.light,
                strings.appearanceLight,
                Icons.light_mode_outlined,
              ),
              (
                ThemeMode.dark,
                strings.appearanceDark,
                Icons.dark_mode_outlined,
              ),
              (
                ThemeMode.system,
                strings.appearanceSystem,
                Icons.settings_brightness_outlined,
              ),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    selected: mode == value,
                    subtitle: Text(switch (value) {
                      ThemeMode.light => strings.appearanceLightHint,
                      ThemeMode.dark => strings.appearanceDarkHint,
                      ThemeMode.system => strings.appearanceSystemHint,
                    }),
                    leading: Icon(icon),
                    title: Text(label),
                    trailing: Icon(
                      mode == value
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                    ),
                    onTap: () => _select(context, ref, value),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
