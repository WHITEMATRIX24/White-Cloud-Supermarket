import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_staff/features/assisted/domain/assisted.dart';

void main() {
  test('call desk defaults to India and accepts pasted numbers', () {
    expect(defaultCallCode, '+91');
    for (final text in [
      '9876543210',
      '+91 98765-43210',
      '+91+919876543210',
      '919876543210',
    ]) {
      expect(callDeskPhone(text), '+919876543210');
    }
    expect(callDeskPhone('+91'), isNull);
    expect(callDeskPhone('+919876543'), isNull);
    expect(callDeskPhone('+44 7700 900123'), '+447700900123');
  });
}
