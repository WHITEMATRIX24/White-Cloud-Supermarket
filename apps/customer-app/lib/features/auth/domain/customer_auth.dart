import 'package:white_cloud_customer/core/utils/result.dart';

class OtpChallenge {
  const OtpChallenge(this.id, this.expiresAt);
  final String id;
  final DateTime expiresAt;
}

abstract interface class CustomerAuth {
  Future<Result<String?>> restore();
  Future<Result<OtpChallenge>> requestOtp(String phone);
  Future<Result<String>> confirmOtp(String challenge, String code);
  Future<Result<void>> logout();
  Stream<void> get expiration;
}
