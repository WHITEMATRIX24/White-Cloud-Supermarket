import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/features/receiving/presentation/smart_consumer_link.dart';

void main() {
  test('opens the GS1 product page using a padded GTIN only', () {
    for (final code in [
      '96385074',
      '036000291452',
      '8908001246019',
      '08908001246019',
    ]) {
      expect(
        smartConsumerUri((
          scheme: BarcodeScheme.gtin,
          barcode: code,
        )).toString(),
        "https://smartconsumer.org.in/01/${code.padLeft(14, '0')}",
      );
    }
  });
  test('internal and malformed codes stay private', () {
    expect(
      smartConsumerUri((
        scheme: BarcodeScheme.internal,
        barcode: '8908001246019',
      )),
      isNull,
    );
    for (final code in [
      '00000000',
      '8908001246018',
      '1234',
      '8908001246019?x',
    ]) {
      expect(
        smartConsumerUri((scheme: BarcodeScheme.gtin, barcode: code)),
        isNull,
      );
    }
  });
}
