import 'package:white_cloud_staff/core/utils/result.dart';

typedef CallSession = ({String id, DateTime expires, bool consented});

const defaultCallCode = '+91';

String? callDeskPhone(String input) {
  var phone = input.replaceAll(RegExp(r'[\s()-]'), '');
  // A pasted international number can follow the editable default prefix.
  if (phone.startsWith('+91+')) phone = phone.substring(3);
  if (RegExp(r'^[0-9]{10}$').hasMatch(phone)) phone = '+91$phone';
  if (RegExp(r'^91[0-9]{10}$').hasMatch(phone)) phone = '+$phone';
  if (phone.startsWith('+91')) {
    return RegExp(r'^\+91[0-9]{10}$').hasMatch(phone) ? phone : null;
  }
  return RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(phone) ? phone : null;
}

typedef CallAddress = ({String id, String label, String summary});
typedef CallProduct = ({String id, String name, int price, int available});
typedef CallCatalogue = ({List<CallProduct> products, String? next});
typedef CallLine = ({String sku, String name, int quantity, int gross});
typedef CallQuote = ({
  String id,
  int revision,
  int total,
  int delivery,
  int tax,
  DateTime expires,
  DateTime start,
  DateTime end,
  List<CallLine> lines,
});
typedef CallOrder = ({
  String reference,
  String state,
  String payment,
  bool linkQueued,
});
typedef CallPolicy = ({int maxAmount, int minutes, Set<CallPayment> methods});
typedef CallMonitor = ({
  CallSession session,
  DateTime? consentedAt,
  DateTime? confirmedAt,
  String? reference,
  String? status,
  int? total,
  String? link,
  String? collection,
});
typedef CallRecovery = ({
  CallSession session,
  int? revision,
  List<({CallProduct product, int quantity})> items,
});

typedef ManagedOrder = ({
  String reference,
  String state,
  int revision,
  int total,
  String payment,
  bool canEdit,
  bool canCancel,
  bool canResend,
  DateTime start,
  DateTime end,
  List<({String name, int quantity, int gross})> items,
});

enum ManageAction { revise, cancel, resend }

enum CartEdit { add, update, remove }

enum CallPayment {
  hosted('HOSTED_SMS'),
  atDoor('PAY_AT_DOOR');

  const CallPayment(this.code);
  final String code;
}

abstract interface class CallRepository {
  Future<Result<ManagedOrder>> manage(String session);
  Future<Result<CallSession?>> manageAction(
    String session,
    int revision,
    ManageAction action,
    String call,
  );
  Future<Result<CallPolicy>> policy();
  Future<Result<List<CallMonitor>>> monitor();
  Future<Result<CallRecovery>> recover(String session);
  Future<Result<CallSession>> cancelSession(String session);
  Future<Result<CallSession>> lookup(String phone);
  Future<Result<CallSession>> consent(String session, String call);
  Future<Result<List<CallAddress>>> addresses(String session);
  Future<Result<int>> address(String session, String address);
  Future<Result<CallCatalogue>> catalogue(String? next);
  Future<Result<int>> change(
    String session,
    int revision,
    String sku,
    CartEdit edit,
    int? quantity,
  );
  Future<Result<CallQuote>> quote(String session, int revision);
  Future<Result<CallOrder>> place(
    String session,
    CallQuote quote,
    CallPayment mode, {
    String? key,
  });
  void close();
}
