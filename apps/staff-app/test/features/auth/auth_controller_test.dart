import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';

import '../../support/staff_fixture.dart';

void main() {
  test(
    'restores no identity until verified and clears selected assignment on logout',
    () async {
      final auth = TestStaffAuth();
      addTearDown(auth.dispose);
      final scope = ProviderContainer(
        overrides: [staffAuthProvider.overrideWithValue(auth)],
      );
      addTearDown(scope.dispose);
      expect(await scope.read(authControllerProvider.future), isNull);
      final controller = scope.read(authControllerProvider.notifier);
      expect(await controller.login('operator', 'incorrect', null), isNotNull);
      expect(
        await controller.login('operator', 'fixture-only-password', null),
        isNull,
      );
      final selection = scope.read(selectedGrantProvider.notifier);
      expect(
        selection.select((role: StaffRole.manager, storeId: staffStoreA)),
        isFalse,
      );
      expect(selection.select(receiverGrant), isTrue);
      auth.grants = [riderGrant];
      expect(await controller.refreshIdentity(), isNull);
      expect(scope.read(selectedGrantProvider), isNull);
      expect(selection.select(riderGrant), isTrue);
      expect(await controller.logout(), isNull);
      expect(scope.read(selectedGrantProvider), isNull);
      expect(scope.read(authControllerProvider).asData?.value, isNull);
    },
  );
}
