import 'package:white_cloud_staff/core/utils/result.dart';

typedef PackComponent = ({
  String lot,
  String name,
  String batch,
  String bin,
  String? expiry,
  int units,
  bool eligible,
});

typedef ExpiredStock = ({
  List<PackComponent> components,
  String lot,
  String bin,
  String binCode,
  String name,
  String batch,
  String expiry,
  int quantity,
  int revision,
});

typedef ExpiredStockPage = ({int total, List<ExpiredStock> items});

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
  String? productName,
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
  BarcodeScheme? scheme,
  String id,
  String barcode,
  int revision,
  String state,
  int tier,
  String? supplierId,
  String? purchaseRef,
  String? submittedVersionId,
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
  String? name,
  String? pack,
  String? originalBin,
  String? imageUrl,
  int physical,
  int sellable,
  int reserved,
  int picked,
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
  Map<String, String> evidenceCategories,
  Map<String, String> extractionStatuses,
  Map<String, List<String>> eligibleEvidence,
  Map<String, String> classificationLabels,
  Map<String, List<String>> requiredLabelFields,
  String? correctionReason,
  bool correctionStockReceived,
  bool newProduct,
  List<String> trustReasons,
});

enum ReceivingOption { suppliers, bins, versions, categories, tax }

typedef ReceivingChoice = ({String id, String label, String detail});
typedef DraftHistoryItem = ({IntakeDraft draft, String? outcome, String? name});
typedef ReceiptHistoryItem = ({
  String id,
  DateTime date,
  String? reference,
  int lots,
  int blocked,
  String? supplierName,
});
typedef ReturnLine = ({
  String scan,
  String sku,
  String lot,
  int expected,
  String? name,
  String? batch,
});
typedef ReturnBag = ({String task, String label, List<ReturnLine> lines});

abstract interface class ReceivingRepository {
  Future<Result<Map<String, Object?>>> requestCategory(
    Map<String, Object?> data,
  );
  Future<Result<Map<String, Object?>>> categoryRequests({String? after});
  Future<Result<List<ReceivingChoice>>> suggestCategories(String productName);

  Future<Result<Map<String, Object?>>> requestSupplier(
    Map<String, Object?> data,
  );
  Future<Result<Map<String, Object?>>> supplierRequests({String? after});

  Future<Result<List<ReceivingChoice>>> choices(
    ReceivingOption kind,
    String search,
  );
  Future<Result<List<DraftHistoryItem>>> draftHistory();
  Future<Result<List<ReceiptHistoryItem>>> receiptHistory();
  Future<Result<ReturnBag>> returnBag(String label);
  Future<Result<String>> receiveReturn(
    ReturnBag bag,
    String bin,
    List<int> counts,
  );
  Future<Result<Lookup>> lookup(BarcodeQuery query);
  Future<Result<IntakeDraft>> sync(SavedDraft draft);
  Future<Result<DraftComparison>> comparison(String draft);
  Future<Result<IntakeDraft>> edit(
    IntakeDraft draft, {
    String? supplier,
    String? purchase,
    required Map<String, Object?> fields,
  });
  Future<Result<IntakeDraft>> attach(
    IntakeDraft draft,
    String evidence, {
    String? key,
  });
  Future<Result<IntakeDraft>> attachRevision(
    String draft,
    int revision,
    String evidence, {
    required String key,
  });
  Future<Result<String>> upload(
    List<int> bytes,
    String mimeType,
    String category, {
    String? key,
  });
  Future<Result<List<int>>> readEvidenceImage(String evidence);
  Future<Result<String>> extract(IntakeDraft draft, String evidence);
  Future<Result<IntakeDraft>> confirm(
    IntakeDraft draft,
    DraftObservation field,
    String evidence,
    String reason,
  );
  Future<Result<IntakeDraft>> submit(
    IntakeDraft draft, {
    bool manufacturerPack = false,
  });
  Future<Result<IntakeDraft>> requestReview(IntakeDraft draft, String reason);
  Future<Result<IntakeDraft>> abandon(IntakeDraft draft);
  Future<Result<ExpiredStockPage>> expiredStock({
    required int offset,
    required int limit,
  });
  Future<Result<String>> requestExpiryDisposal(
    ExpiredStock row,
    int quantity,
    String evidence, {
    List<String> recover = const [],
  });
  Future<Result<List<StockLot>>> lots({String search = ''});
  Future<Result<List<ReceivingChoice>>> lotBins(String lot);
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
