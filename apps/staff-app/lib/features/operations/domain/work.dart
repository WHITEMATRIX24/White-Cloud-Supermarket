import 'package:white_cloud_staff/core/utils/result.dart';

enum WorkQueue { picks, deliveries }

typedef TaskSummary = ({
  String id,
  String orderId,
  String state,
  String? assignee,
});
typedef PickAllocation = ({
  String id,
  String sku,
  String lot,
  String bin,
  int remaining,
});
typedef PickWork = ({
  TaskSummary task,
  int revision,
  List<PickAllocation> allocations,
});
typedef Bag = ({String id, String label, String state});
typedef ShortPick = ({String id, String state, int missing, int unresolved});
typedef UnpickWork = ({String id, String scan, String reason, int quantity});
typedef RiderWork = ({
  TaskSummary task,
  int revision,
  String? attempt,
  int outstandingBags,
  int? amountDue,
  String? address,
  String? instructions,
});
typedef DeliveryChallenge = ({String id, DateTime expires});
typedef UpiSession = ({String id, Uri image, DateTime expires, int amount});

abstract interface class WorkRepository {
  Future<Result<List<TaskSummary>>> queue(WorkQueue queue);
  Future<Result<PickWork>> pick(String task);
  Future<Result<void>> claim(String task);
  Future<Result<String>> scan(
    PickWork work,
    PickAllocation allocation, {
    required String sku,
    required String lot,
    required String bin,
    required int count,
  });
  Future<Result<ShortPick>> short(
    PickWork work,
    PickAllocation allocation,
    int units,
    String reason,
  );
  Future<Result<List<ShortPick>>> shortages(String task);
  Future<Result<Bag>> createBag(String task);
  Future<Result<Bag>> bagItem(String task, String bag, String scan, int count);
  Future<Result<Bag>> seal(String task, Bag bag, String scannedLabel);
  Future<Result<void>> pack(PickWork work);
  Future<Result<List<UnpickWork>>> unpick(String task);
  Future<Result<void>> confirmUnpick(
    String task,
    UnpickWork work, {
    required String sku,
    required String lot,
    required String bin,
    required bool damaged,
    required List<String> bagLabels,
  });
  Future<Result<RiderWork>> delivery(String task);
  Future<Result<void>> accept(String task);
  Future<Result<void>> bagScan(String task, String label);
  Future<Result<void>> dispatch(RiderWork work);
  Future<Result<void>> cash(RiderWork work, int paise);
  Future<Result<UpiSession>> startUpi(String task);
  Future<Result<void>> verifyUpi(String task, String session);
  Future<Result<DeliveryChallenge>> requestProof(String task);
  Future<Result<void>> verifyProof(
    String task,
    DeliveryChallenge challenge,
    String code,
  );
  Future<Result<void>> failDelivery(String task, String reason);
  void cancelReads();
}
