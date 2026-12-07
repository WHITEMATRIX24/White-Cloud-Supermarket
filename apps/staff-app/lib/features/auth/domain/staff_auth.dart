import 'package:white_cloud_staff/core/utils/result.dart';

enum StaffRole {
  receiver('RECEIVER'),
  picker('PICKER_PACKER'),
  rider('RIDER'),
  callDesk('CALL_DESK_AGENT'),
  manager('MANAGER'),
  superAdmin('SUPER_ADMIN');

  const StaffRole(this.code);
  final String code;

  bool get privileged => this == manager || this == superAdmin;
}

typedef StaffGrant = ({StaffRole role, String? storeId});
typedef StaffScope = ({String staffId, String storeId, StaffRole role});
typedef StaffStore = ({String name, String code, bool active});

class StaffIdentity {
  const StaffIdentity({
    required this.id,
    required this.name,
    required this.mfaVerified,
    required this.grants,
    this.stores = const {},
  });

  final String id;
  final String name;
  final bool mfaVerified;
  final List<StaffGrant> grants;
  final Map<String, StaffStore> stores;
}

abstract interface class StaffAuth {
  Stream<void> get expiration;
  Future<Result<StaffIdentity?>> restore();
  Future<Result<StaffIdentity>> login(
    String loginName,
    String password,
    String? code,
  );
  Future<Result<StaffIdentity>> identity();
  Future<Result<void>> logout();
}
