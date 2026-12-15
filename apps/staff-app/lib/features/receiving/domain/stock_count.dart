import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';

typedef CountLocation = ({String lot, String bin});
typedef CountLine = ({
  String id,
  CountLocation location,
  int revision,
  int expected,
  int? observed,
  String? productName,
  String? batch,
  String? binCode,
});
typedef CountSession = ({
  String id,
  String actor,
  String? review,
  List<CountLine> lines,
});
typedef CountObservation = ({
  String line,
  int revision,
  int quantity,
  DateTime at,
  String? remarks,
  String? evidence,
});
typedef PendingCount = ({
  String session,
  String key,
  DraftSyncState state,
  int attempts,
  List<CountObservation> observations,
  String? review,
});

abstract interface class StockCountRepository {
  Future<Result<CountSession>> create(
    List<CountLocation> locations, {
    String? recount,
  });
  Future<Result<CountSession>> get(String id);
  Future<Result<CountSession>> submit(PendingCount pending);
  Future<Result<int>> damageRevision(String lot);
  Future<Result<String>> reportDamage({
    required String lot,
    required String bin,
    required int quantity,
    required String reason,
    required String evidence,
    required int revision,
    required String key,
  });
  void cancelReads();
}
