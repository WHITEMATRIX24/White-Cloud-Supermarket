import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

const languageKey = 'customer_language_v1';
const languageNames = <String, (String, String)>{
  'en': ('English', 'English'),
  'kn': ('ಕನ್ನಡ', 'Kannada'),
  'hi': ('हिन्दी', 'Hindi'),
  'ta': ('தமிழ்', 'Tamil'),
  'te': ('తెలుగు', 'Telugu'),
  'ml': ('മലയാളം', 'Malayalam'),
  'mr': ('मराठी', 'Marathi'),
  'bn': ('বাংলা', 'Bengali'),
  'gu': ('ગુજરાતી', 'Gujarati'),
  'pa': ('ਪੰਜਾਬੀ', 'Punjabi'),
  'or': ('ଓଡ଼ିଆ', 'Odia'),
  'as': ('অসমীয়া', 'Assamese'),
  'es': ('Español', 'Spanish'),
};

Locale? parseLanguage(String? code) =>
    code != null && languageNames.containsKey(code) ? Locale(code) : null;

final initialLanguageProvider = Provider<Locale?>((ref) => null);
final languageProvider = NotifierProvider<LanguageController, Locale?>(
  LanguageController.new,
);

class LanguageController extends Notifier<Locale?> {
  @override
  Locale? build() => ref.watch(initialLanguageProvider);

  Future<bool> select(String code) async {
    final locale = parseLanguage(code);
    if (locale == null) return false;
    if (state == locale) return true;
    try {
      final saved = await ref
          .read(keyValueStoreProvider)
          .setString(languageKey, code);
      if (saved && ref.mounted) state = locale;
      return saved;
    } on Exception {
      return false;
    }
  }
}

class LanguagePicker extends ConsumerWidget {
  const LanguagePicker({this.enabled = true, super.key});
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = Localizations.localeOf(context).languageCode;
    final colors = Theme.of(context).colorScheme;
    return OutlinedButton(
      key: const ValueKey('customer-language'),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        side: BorderSide(color: colors.outlineVariant),
        backgroundColor: colors.primary.withValues(alpha: .05),
      ),
      onPressed: !enabled
          ? null
          : () async {
              final code = await showModalBottomSheet<String>(
                context: context,
                useSafeArea: true,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (context) => SafeArea(
                  top: false,
                  child: SizedBox(
                    height: MediaQuery.sizeOf(context).height * .72,
                    child: Column(
                      children: [
                        Text(
                          context.l10n.chooseLanguage,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: ListView(
                            children: [
                              for (final entry in languageNames.entries)
                                ListTile(
                                  key: ValueKey('language-${entry.key}'),
                                  selected: current == entry.key,
                                  selectedTileColor: colors.primary.withValues(
                                    alpha: .08,
                                  ),
                                  title: Text(
                                    entry.value.$1,
                                    locale: Locale(entry.key),
                                  ),
                                  subtitle: entry.value.$1 == entry.value.$2
                                      ? null
                                      : Text(entry.value.$2),
                                  trailing: current == entry.key
                                      ? const Icon(Icons.check_circle_rounded)
                                      : null,
                                  onTap: () =>
                                      Navigator.pop(context, entry.key),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
              if (code == null || !context.mounted) return;
              final saved = await ref
                  .read(languageProvider.notifier)
                  .select(code);
              if (!saved && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(context.l10n.languageSaveFailed)),
                );
              }
            },
      child: Row(
        children: [
          const Icon(Icons.translate_rounded, size: 21),
          const SizedBox(width: 10),
          Expanded(
            child: Text(context.l10n.language, textAlign: TextAlign.start),
          ),
          Flexible(child: Text(languageNames[current]!.$1)),
          const SizedBox(width: 6),
          const Icon(Icons.expand_more_rounded, size: 20),
        ],
      ),
    );
  }
}
