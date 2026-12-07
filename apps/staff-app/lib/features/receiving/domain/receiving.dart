import 'package:white_cloud_staff/core/utils/result.dart';

enum BarcodeScheme {
  gtin('GTIN'),
  internal('INTERNAL');

  const BarcodeScheme(this.code);
  final String code;

  bool accepts(String barcode) {
    if (this == internal) {
      return barcode.isNotEmpty &&
          barcode.length <= 64 &&
          !barcode.codeUnits.any(
            (unit) => unit < 32 || (unit >= 127 && unit <= 159),
          );
    }
    if (!const {8, 12, 13, 14}.contains(barcode.length) ||
        !barcode.codeUnits.every((unit) => unit >= 48 && unit <= 57)) {
      return false;
    }
    var checksum = 0;
    for (
      var index = barcode.length - 2, weight = 3;
      index >= 0;
      index--, weight = 4 - weight
    ) {
      checksum += (barcode.codeUnitAt(index) - 48) * weight;
    }
    return (checksum + barcode.codeUnitAt(barcode.length - 1) - 48) % 10 == 0;
  }
}

typedef BarcodeQuery = ({BarcodeScheme scheme, String barcode});
typedef LookupCandidate = ({
  String source,
  String provider,
  String status,
  String? skuId,
  String? draftId,
  String? versionId,
  bool trusted,
});
typedef Lookup = ({
  String id,
  String barcode,
  int tier,
  List<String> reasons,
  List<LookupCandidate> candidates,
});
typedef IntakeDraft = ({
  String id,
  String barcode,
  int revision,
  String state,
  int tier,
  String? supplierId,
  String? purchaseRef,
});

enum DraftSyncState { local, pending, accepted, conflict, failed, review }

typedef SavedDraft = ({
  String key,
  BarcodeQuery query,
  String? lookupId,
  DraftSyncState state,
  IntakeDraft? server,
  int attempts,
});

typedef StockLot = ({
  String id,
  String batch,
  String sku,
  String bin,
  int available,
  int blocked,
  String? expiry,
  String status,
  bool held,
});

typedef DraftObservation = ({
  String id,
  String field,
  Object? value,
  String source,
  String? evidenceId,
  bool confirmed,
  bool conflicting,
});

typedef DraftComparison = ({
  IntakeDraft draft,
  List<String> evidence,
  List<DraftObservation> observations,
  List<String> conflicts,
});

abstract interface class ReceivingRepository {
  Future<Result<Lookup>> lookup(BarcodeQuery query);
  Future<Result<IntakeDraft>> sync(SavedDraft draft);
  Future<Result<DraftComparison>> comparison(String draft);
  Future<Result<IntakeDraft>> edit(
    IntakeDraft draft, {
    String? supplier,
    String? purchase,
    required Map<String, Object?> fields,
  });
  Future<Result<IntakeDraft>> attach(IntakeDraft draft, String evidence);
  Future<Result<String>> upload(
    List<int> bytes,
    String mimeType,
    String category,
  );
  Future<Result<String>> extract(IntakeDraft draft, String evidence);
  Future<Result<IntakeDraft>> confirm(
    IntakeDraft draft,
    DraftObservation field,
    String evidence,
    String reason,
  );
  Future<Result<IntakeDraft>> submit(IntakeDraft draft);
  Future<Result<List<StockLot>>> lots();
  Future<Result<String>> receive({
    required String supplier,
    required String version,
    required String batch,
    required String bin,
    required int quantity,
    required int mrp,
    String? purchase,
    String? expires,
    String? manufactured,
  });
  void cancelReads();
}
