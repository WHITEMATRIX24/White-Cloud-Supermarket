import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/catalogue_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

final front = (
  url: Uri.parse('https://example.invalid/front?store_id=store'),
  alt: 'Shampoo (front)',
);
final back = (
  url: Uri.parse('https://example.invalid/back?store_id=store'),
  alt: 'Shampoo (back)',
);
final provider = mediaProvider(('store', 'version'));
const page = MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: SizedBox(
      width: 320,
      child: ProductGallery(
        store: 'store',
        version: 'version',
        name: 'Shampoo',
      ),
    ),
  ),
);

void main() {
  testWidgets('swipe, zoom and switch between published shampoo photos', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          provider.overrideWith((ref) async => [front, back]),
        ],
        child: page,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.byType(Image),
        matching: find.byWidgetPredicate(
          (widget) => widget is Container && widget.clipBehavior == Clip.antiAlias,
        ),
      ),
      findsWidgets,
    );
    await tester.drag(find.byType(PageView), const Offset(-270, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Enlarge product photo'));
    await tester.pumpAndSettle();
    String zoomed() {
      final image = tester.widget<Image>(
        find.descendant(
          of: find.byType(InteractiveViewer),
          matching: find.byType(Image),
        ),
      );
      return (image.image as NetworkImage).url;
    }

    expect(zoomed(), 'https://example.invalid/back?store_id=store&size=1200');
    await tester.tap(find.byKey(const ValueKey('photo-thumbnail-0')).last);
    await tester.pumpAndSettle();
    expect(zoomed(), contains('/front?'));
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('photo-thumbnail-1')));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
  });
  testWidgets(
    'opening details reloads cached media for the same product version',
    (tester) async {
      var reads = 0;
      final container = ProviderContainer(
        overrides: [
          provider.overrideWith(
            (ref) async => ++reads == 1 ? [front] : [front, back],
          ),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(provider, (_, _) {});
      addTearDown(sub.close);
      await container.read(provider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: page),
      );
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(find.text('1 / 2'), findsOneWidget);
    },
  );
  for (final photos in [
    <ProductMedia>[],
    [front],
  ]) {
    testWidgets('no extra controls for ${photos.length} photo(s)', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [provider.overrideWith((ref) async => photos)],
          child: page,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('photo-thumbnail-0')), findsNothing);
      expect(
        find.byTooltip('Enlarge product photo'),
        photos.isEmpty ? findsNothing : findsOneWidget,
      );
    });
  }
}
