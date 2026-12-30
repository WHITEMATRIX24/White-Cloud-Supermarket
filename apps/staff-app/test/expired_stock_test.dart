import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/features/receiving/presentation/expired_stock.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receiving_providers.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

const scope = (role: StaffRole.receiver, storeId: 'store', staffId: 'receiver');
const grant = (role: StaffRole.receiver, storeId: 'store');
ExpiredStock fixture(bool pack) => (
  components: <PackComponent>[
    if (pack) ...[
      (
        lot: 'expired',
        name: 'Apples',
        batch: 'A',
        bin: 'A-03',
        expiry: '2026-01-03',
        units: 2,
        eligible: false,
      ),
      (
        lot: 'fresh',
        name: 'Oranges',
        batch: 'B',
        bin: 'B-03',
        expiry: '2026-01-10',
        units: 2,
        eligible: true,
      ),
    ],
  ],
  lot: 'lot',
  bin: 'bin',
  binCode: 'A-03',
  name: 'Milk',
  batch: 'M102',
  expiry: '2026-01-03',
  quantity: 12,
  revision: 3,
);

class _Auth extends AuthController {
  @override
  Future<StaffIdentity?> build() async => const StaffIdentity(
    id: 'receiver',
    name: 'Staff',
    mfaVerified: true,
    grants: [grant],
  );
}

class _Grant extends SelectedGrant {
  @override
  StaffGrant build() => grant;
}

class _Stock extends Fake implements ReceivingRepository {
  _Stock(this.pack);
  final bool pack;
  late final item = fixture(pack);
  int uploads = 0;
  int sends = 0;

  @override
  Future<Result<ExpiredStockPage>> expiredStock({
    required int offset,
    required int limit,
  }) async => Result.ok(
    sends < 2 ? (total: 1, items: [item]) : (total: 0, items: <ExpiredStock>[]),
  );

  @override
  Future<Result<String>> upload(
    List<int> bytes,
    String mimeType,
    String category, {
    String? key,
  }) async {
    expect(category, 'LOT');
    expect(mimeType, 'image/png');
    uploads++;
    return const Result.ok('photo');
  }

  @override
  Future<Result<String>> requestExpiryDisposal(
    ExpiredStock row,
    int quantity,
    String evidence, {
    List<String> recover = const [],
  }) async {
    expect(row, item);
    expect(recover, pack ? ['fresh'] : <String>[]);
    expect(quantity, 8);
    expect(evidence, 'photo');
    sends++;
    if (sends == 1) return const Result.err(NetworkFailure());
    return const Result.ok('request');
  }
}

void main() {
  for (final pack in [false, true]) {
    testWidgets(
      'pack=$pack prefills the bin, requires a photo, bounds quantity and retries with the same evidence',
      (tester) async {
        final stock = _Stock(pack);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              receivingProvider(scope).overrideWithValue(stock),
              authControllerProvider.overrideWith(_Auth.new),
              selectedGrantProvider.overrideWith(_Grant.new),
              disposalPhotoProvider.overrideWithValue(
                (_) async => XFile.fromData(
                  base64Decode(
                    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
                  ),
                ),
              ),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Scaffold(
                body: ExpiredStockTile(scope: scope, enabled: true),
              ),
            ),
          ),
        );
        await ProviderScope.containerOf(
          tester.element(find.byType(ExpiredStockTile)),
          listen: false,
        ).read(authControllerProvider.future);
        await tester.pumpAndSettle();
        expect(find.text('1'), findsOneWidget);
        Future<void> tap(String label) async {
          final button = find.text(label);
          await tester.ensureVisible(button);
          await tester.tap(button);
          await tester.pumpAndSettle();
        }

        await tap('Expired Stock');
        expect(find.textContaining('A-03'), findsOneWidget);
        await tap(pack ? 'Review pack' : 'Request disposal');
        if (pack) {
          expect(find.textContaining('Oranges'), findsOneWidget);
          expect(
            tester
                .widget<CheckboxListTile>(find.byType(CheckboxListTile).first)
                .onChanged,
            isNull,
          );
          expect(
            tester
                .widget<CheckboxListTile>(find.byType(CheckboxListTile).last)
                .value,
            isTrue,
          );
        }
        final input = find.byType(TextField);
        expect(tester.widget<TextField>(input).controller!.text, '12');
        bool enabled() =>
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Submit for approval'),
                )
                .onPressed !=
            null;
        expect(enabled(), isFalse);
        await tester.tap(find.byIcon(Icons.remove));
        await tester.pump();
        expect(tester.widget<TextField>(input).controller!.text, '11');
        await tester.tap(find.byIcon(Icons.add));
        await tester.pump();
        expect(tester.widget<TextField>(input).controller!.text, '12');
        await tap('Choose a photo');
        await tester.enterText(input, '13');
        await tester.pump();
        expect(enabled(), isFalse);
        await tester.enterText(input, '8');
        await tester.pump();
        expect(enabled(), isTrue);
        await tap('Submit for approval');
        await tap('Retry');
        expect(stock.uploads, 1);
        expect(stock.sends, 2);
        expect(find.textContaining('No expired stock'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('1'), findsNothing);
      },
    );
  }
}
