import 'package:white_cloud_staff/core/utils/result.dart';

typedef CallSession = ({String id, DateTime expires, bool consented});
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

enum CartEdit { add, update, remove }

enum CallPayment {
  hosted('HOSTED_SMS'),
  atDoor('PAY_AT_DOOR');

  const CallPayment(this.code);
  final String code;
}

abstract interface class CallRepository {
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
    CallPayment mode,
  );
  void close();
}
