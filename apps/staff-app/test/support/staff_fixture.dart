import 'dart:async';

import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';

const staffStoreA = '10000000-0000-4000-8000-000000000001';
const staffStoreB = '10000000-0000-4000-8000-000000000002';
const staffUser = '10000000-0000-4000-8000-000000000003';
const receiverGrant = (role: StaffRole.receiver, storeId: staffStoreA);
const riderGrant = (role: StaffRole.rider, storeId: staffStoreB);

class TestStaffAuth implements StaffAuth {
  TestStaffAuth({this.requireMfa = false, this.signedIn = false});
  final bool requireMfa;
  bool signedIn;
  int identityReads = 0;
  List<StaffGrant> grants = [receiverGrant, riderGrant];
  final _expired = StreamController<void>.broadcast(sync: true);
  @override
  Stream<void> get expiration => _expired.stream;

  StaffIdentity get staff => StaffIdentity(
    id: staffUser,
    name: 'Test Staff',
    mfaVerified: requireMfa,
    grants: grants,
  );

  @override
  Future<Result<StaffIdentity?>> restore() async =>
      Result.ok(signedIn ? staff : null);

  @override
  Future<Result<StaffIdentity>> login(
    String loginName,
    String password,
    String? code,
  ) async {
    if (loginName != 'operator' ||
        password != 'fixture-only-password' ||
        requireMfa && code != '123456') {
      return const Result.err(ServerFailure(statusCode: 401));
    }
    signedIn = true;
    return Result.ok(staff);
  }

  @override
  Future<Result<StaffIdentity>> identity() async {
    identityReads++;
    return signedIn
        ? Result.ok(staff)
        : const Result.err(ServerFailure(statusCode: 401));
  }

  @override
  Future<Result<void>> logout() async {
    signedIn = false;
    _expired.add(null);
    return const Result.ok(null);
  }

  Future<void> dispose() => _expired.close();
}
