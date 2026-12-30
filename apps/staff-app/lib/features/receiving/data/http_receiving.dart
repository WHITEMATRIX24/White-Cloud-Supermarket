import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/core/network/staff_commands.dart';
import 'package:white_cloud_staff/core/storage/secure_store.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';

class HttpReceiving implements ReceivingRepository {
  HttpReceiving(this._api, this._store, {String? staffId})
    : _staffId = staffId,
      _commands = StaffCommands(_api);

  final StaffApi _api;
  final StaffCommands _commands;
  final String _store;
  final String? _staffId;
  final _reads = CancelToken();
  final _uploadKeys = <String, String>{};

  static const _intake = '/v1/staff/ingestion';
  String get _receiving => '/v1/staff/stores/$_store/receiving';
  String get _deliveries => '/v1/delivery/stores/$_store/tasks';

  @override
  Future<Result<Map<String, Object?>>> requestCategory(
    Map<String, Object?> data,
  ) => _commands.send(
    '$_receiving/category-requests',
    jsonObject,
    body: data,
    staffId: _staffId,
  );
  @override
  Future<Result<Map<String, Object?>>> categoryRequests({String? after}) =>
      _api.request(
        'GET',
        '$_receiving/category-requests',
        jsonObject,
        query: {'after': ?after},
        staffId: _staffId,
        cancelToken: _reads,
      );
  @override
  Future<Result<List<ReceivingChoice>>> suggestCategories(String productName) =>
      _api.request(
        'GET',
        '$_receiving/category-suggestions',
        (body) => jsonList(body)
            .map((row) {
              final r = jsonObject(row);
              return (
                id: r['id'] as String,
                label: r['label'] as String,
                detail: r['detail'] as String,
              );
            })
            .toList(growable: false),
        query: {'q': productName},
        staffId: _staffId,
        cancelToken: _reads,
      );
  @override
  Future<Result<Map<String, Object?>>> requestSupplier(
    Map<String, Object?> data,
  ) => _commands.send(
    '$_receiving/supplier-requests',
    jsonObject,
    body: data,
    staffId: _staffId,
  );
  @override
  Future<Result<Map<String, Object?>>> supplierRequests({String? after}) =>
      _api.request(
        'GET',
        '$_receiving/supplier-requests',
        jsonObject,
        query: {'after': ?after},
        staffId: _staffId,
        cancelToken: _reads,
      );

  @override
  Future<Result<ReturnBag>> returnBag(String label) => _api.request(
    'GET',
    '$_deliveries/return-bags/${Uri.encodeComponent(label)}',
    (body) {
      final data = jsonObject(body);
      return (
        task: data['task_id'] as String,
        label: data['label_code'] as String,
        lines: jsonList(data['lines'])
            .map((row) {
              final line = jsonObject(row);
              return (
                scan: line['pick_scan_id'] as String,
                sku: line['sku_id'] as String,
                lot: line['lot_id'] as String,
                expected: line['expected'] as int,
                name: line['product_name'] as String?,
                batch: line['batch_no'] as String?,
              );
            })
            .toList(growable: false),
      );
    },
    cancelToken: _reads,
  );

  @override
  Future<Result<String>> receiveReturn(
    ReturnBag bag,
    String bin,
    List<int> counts,
  ) => _commands.send(
    '$_deliveries/${bag.task}/returns',
    (body) => jsonObject(body)['id'] as String,
    body: {
      'label_code': bag.label,
      'return_bin_id': bin,
      'lines': [
        for (final (index, line) in bag.lines.indexed)
          {
            'pick_scan_id': line.scan,
            'sku_id': line.sku,
            'lot_id': line.lot,
            'received': counts[index],
          },
      ],
    },
  );

  @override
  Future<Result<List<ReceivingChoice>>> choices(
    ReceivingOption kind,
    String search,
  ) => _api.request(
    'GET',
    '$_receiving/options/${kind.name}',
    (body) {
      return jsonList(body)
          .map((item) {
            final data = jsonObject(item);
            return (
              id: data['id'] as String,
              label: data['label'] as String,
              detail: data['detail'] as String,
            );
          })
          .toList(growable: false);
    },
    query: {'q': search},
    cancelToken: _reads,
  );

  @override
  Future<Result<List<DraftHistoryItem>>> draftHistory() => _api.request(
    'GET',
    '$_intake/drafts',
    (body) {
      return jsonList(body)
          .map((item) {
            final data = jsonObject(item);
            return (
              draft: _decodeDraft(data),
              outcome: data['review_outcome'] as String?,
              name: data['product_name'] as String?,
            );
          })
          .toList(growable: false);
    },
    query: {'store_id': _store},
    cancelToken: _reads,
  );

  @override
  Future<Result<List<ReceiptHistoryItem>>> receiptHistory() =>
      _api.request('GET', '$_receiving/receipts', (body) {
        return jsonList(body)
            .map((item) {
              final data = jsonObject(item);
              return (
                id: data['id'] as String,
                date: DateTime.parse(data['received_at'] as String),
                reference: data['invoice_ref'] as String?,
                lots: data['lot_count'] as int,
                blocked: data['blocked_units'] as int,
                supplierName: data['supplier_name'] as String?,
              );
            })
            .toList(growable: false);
      }, cancelToken: _reads);

  @override
  Future<Result<Lookup>> lookup(BarcodeQuery query) => _api.request(
    'POST',
    '$_intake/barcode-lookups',
    (body) {
      final json = jsonObject(body);
      return (
        id: json['lookup_id'] as String,
        barcode: json['normalized_barcode'] as String,
        tier: json['tier'] as int,
        reasons: (json['reasons'] as List).cast<String>(),
        candidates: jsonList(json['results'])
            .map((item) {
              final data = jsonObject(item);
              final fields = jsonList(
                data['fields'] ?? const [],
              ).map(jsonObject);
              return (
                source: data['source'] as String,
                provider: data['provider'] as String,
                status: data['status'] as String,
                skuId: data['sku_id'] as String?,
                draftId: data['draft_id'] as String?,
                versionId: data['version_id'] as String?,
                productName: fields
                    .where((entry) => entry['field'] == 'name')
                    .map((entry) => entry['value'])
                    .whereType<String>()
                    .firstOrNull,
                trusted: data['trusted'] as bool,
              );
            })
            .toList(growable: false),
      );
    },
    body: {
      'store_id': _store,
      'scheme': query.scheme.code,
      'barcode': query.barcode,
    },
    key: commandKey(),
    cancelToken: _reads,
  );

  @override
  Future<Result<IntakeDraft>> sync(SavedDraft draft) => _commands.send(
    '$_intake/sync',
    _decodeDraft,
    durableKey: draft.key,
    staffId: _staffId,
    body: {
      'action': 'CREATE',
      'draft': {
        'store_id': _store,
        'client_draft_id': draft.key,
        'scheme': draft.query.scheme.code,
        'barcode': draft.query.barcode,
        'lookup_id': ?draft.lookupId,
      },
    },
  );

  @override
  Future<Result<DraftComparison>> comparison(String draft) => _api.request(
    'GET',
    '$_intake/drafts/$draft/comparison',
    (body) {
      final json = jsonObject(body);
      return (
        draft: _decodeDraft(json['draft']),
        evidence: jsonList(json['evidence_ids']).cast<String>(),
        conflicts: jsonList(json['conflicts']).cast<String>(),
        evidenceCategories:
            jsonObject(
              json['evidence_categories'] ?? const <String, Object?>{},
            ).map<String, String>(
              (key, value) => MapEntry(key.toString(), value.toString()),
            ),
        extractionStatuses:
            jsonObject(
              json['extraction_statuses'] ?? const <String, Object?>{},
            ).map<String, String>(
              (key, value) => MapEntry(key.toString(), value.toString()),
            ),
        trustReasons: jsonList(
          jsonObject(json['draft'])['trust_reasons'] ?? const [],
        ).cast<String>(),
        correctionReason:
            jsonObject(json['draft'])['correction_reason'] as String?,
        correctionStockReceived: json['correction_stock_received'] == true,
        newProduct:
            jsonObject(json['draft']).containsKey('candidate_sku_id') &&
            jsonObject(json['draft'])['candidate_sku_id'] == null &&
            jsonObject(json['draft'])['correction_source_id'] == null,
        requiredLabelFields:
            jsonObject(
              json['required_label_fields'] ?? const <String, Object?>{},
            ).map<String, List<String>>(
              (key, value) => MapEntry(key, jsonList(value).cast<String>()),
            ),
        classificationLabels:
            jsonObject(
              json['classification_labels'] ?? const <String, Object?>{},
            ).map<String, String>(
              (key, value) => MapEntry(key.toString(), value.toString()),
            ),
        eligibleEvidence:
            jsonObject(
              json['eligible_evidence'] ?? const <String, Object?>{},
            ).map<String, List<String>>(
              (key, value) =>
                  MapEntry(key.toString(), jsonList(value).cast<String>()),
            ),
        observations: jsonList(json['observations'])
            .map((item) {
              final row = jsonObject(item);
              return (
                id: row['id'] as String,
                field: row['field'] as String,
                value: row['value'],
                source: row['source'] as String,
                evidenceId: row['evidence_id'] as String?,
                confirmed: row['confirmed'] as bool,
                conflicting: row['conflicting'] as bool,
              );
            })
            .toList(growable: false),
      );
    },
    query: {'store_id': _store},
    cancelToken: _reads,
  );

  @override
  Future<Result<IntakeDraft>> edit(
    IntakeDraft draft, {
    String? supplier,
    String? purchase,
    required Map<String, Object?> fields,
  }) => _commands.send(
    '$_intake/drafts/${draft.id}',
    _decodeDraft,
    method: 'PATCH',
    query: {'store_id': _store},
    body: {
      'expected_revision': draft.revision,
      'supplier_id': ?supplier,
      'purchase_ref': ?purchase,
      'fields': [
        for (final field in fields.entries)
          {'field': field.key, 'value': field.value},
      ],
    },
  );

  @override
  Future<Result<IntakeDraft>> attach(
    IntakeDraft draft,
    String evidence, {
    String? key,
  }) => _attach(draft.id, draft.revision, evidence, key);

  @override
  Future<Result<IntakeDraft>> attachRevision(
    String draft,
    int revision,
    String evidence, {
    required String key,
  }) => _attach(draft, revision, evidence, key);

  Future<Result<IntakeDraft>> _attach(
    String draft,
    int revision,
    String evidence,
    String? key,
  ) => _commands.send(
    '$_intake/drafts/$draft/evidence',
    _decodeDraft,
    query: {'store_id': _store},
    durableKey: key,
    staffId: _staffId,
    body: {'expected_revision': revision, 'evidence_id': evidence},
  );

  @override
  Future<Result<String>> upload(
    List<int> bytes,
    String mimeType,
    String category, {
    String? key,
  }) async {
    final fingerprint = '$category:$mimeType:${sha256.convert(bytes)}';
    final requestKey = key ?? _uploadKeys.putIfAbsent(fingerprint, commandKey);
    final result = await _api.request(
      'POST',
      '$_intake/evidence',
      (body) => jsonObject(body)['evidence_id'] as String,
      key: requestKey,
      staffId: _staffId,
      body: FormData.fromMap({
        'store_id': _store,
        'category': category,
        'file': MultipartFile.fromBytes(
          bytes,
          filename: mimeType == 'image/png' ? 'label.png' : 'label.jpg',
          contentType: DioMediaType.parse(mimeType),
        ),
      }),
    );
    final failure = result.failureOrNull;
    if (result.isOk ||
        failure is ServerFailure &&
            (failure.statusCode ?? 500) < 500 &&
            failure.statusCode != 429) {
      _uploadKeys.remove(fingerprint);
    }
    return result;
  }

  @override
  Future<Result<List<int>>> readEvidenceImage(String evidence) async {
    try {
      final response = await _api.dio.get<List<int>>(
        '$_intake/evidence/${Uri.encodeComponent(evidence)}',
        queryParameters: {'store_id': _store},
        cancelToken: _reads,
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: false,
          extra: {StaffApi.protected: true, StaffApi.expectedStaff: ?_staffId},
        ),
      );
      final type = response.headers
          .value('content-type')
          ?.split(';')
          .first
          .trim();
      final bytes = response.data;
      if (!const {'image/jpeg', 'image/png', 'image/webp'}.contains(type) ||
          bytes == null ||
          bytes.isEmpty ||
          bytes.length > 8 * 1024 * 1024) {
        return const Result.err(DataFailure());
      }
      return Result.ok(bytes);
    } on DioException catch (error) {
      return Result.err(apiFailure(error));
    } on TypeError {
      return const Result.err(DataFailure());
    }
  }

  @override
  Future<Result<String>> extract(IntakeDraft draft, String evidence) =>
      _commands.send(
        '$_intake/drafts/${draft.id}/extractions',
        (body) => jsonObject(body)['status'] as String,
        query: {'store_id': _store},
        body: {'expected_revision': draft.revision, 'evidence_id': evidence},
      );

  @override
  Future<Result<IntakeDraft>> confirm(
    IntakeDraft draft,
    DraftObservation field,
    String evidence,
    String reason,
  ) => _commands.send(
    '$_intake/drafts/${draft.id}/${field.conflicting ? 'conflicts/resolve' : 'confirmations'}',
    _decodeDraft,
    query: {'store_id': _store},
    body: {
      'expected_revision': draft.revision,
      'observation_id': field.id,
      'evidence_id': evidence,
      'reason': reason,
    },
  );

  @override
  Future<Result<IntakeDraft>> requestReview(IntakeDraft draft, String reason) =>
      _commands.send(
        '$_intake/drafts/${draft.id}/workflow/request-review',
        _decodeDraft,
        query: {'store_id': _store},
        body: {'expected_revision': draft.revision, 'reason': reason},
      );

  @override
  Future<Result<IntakeDraft>> abandon(IntakeDraft draft) => _commands.send(
    '$_intake/drafts/${draft.id}/workflow/abandon',
    _decodeDraft,
    query: {'store_id': _store},
    body: {
      'expected_revision': draft.revision,
      'reason': 'Receiver removed their own registration before approval.',
    },
  );

  @override
  Future<Result<IntakeDraft>> submit(
    IntakeDraft draft, {
    bool manufacturerPack = false,
  }) => _commands.send(
    '$_intake/drafts/${draft.id}/submit',
    (body) => _decodeDraft(jsonObject(body)['draft']),
    query: {'store_id': _store},
    body: {
      'expected_revision': draft.revision,
      if (manufacturerPack) 'product_type': 'MANUFACTURER_COMBO',
    },
  );

  @override
  Future<Result<ExpiredStockPage>> expiredStock({
    required int offset,
    required int limit,
  }) => _api.request(
    'GET',
    '/v1/staff/stores/$_store/inventory/expired-stock',
    (body) {
      final page = jsonObject(body);
      return (
        total: page['total'] as int,
        items: jsonList(page['items']).map((item) {
          final row = jsonObject(item);
          return (
            components: jsonList(row['components'] ?? const []).map((entry) {
              final part = jsonObject(entry);
              return (
                lot: part['lot_id'] as String,
                name: part['name'] as String,
                batch: part['batch'] as String,
                bin: part['bin_code'] as String,
                expiry: part['expiry'] as String?,
                units: part['per_pack'] as int,
                eligible: part['eligible'] == true,
              );
            }).toList(),
            lot: row['lot_id'] as String,
            bin: row['bin_id'] as String,
            binCode: row['bin_code'] as String,
            name: row['product_name'] as String,
            batch: row['batch_no'] as String,
            expiry: row['expires_on'] as String,
            quantity: row['quantity'] as int,
            revision: row['revision'] as int,
          );
        }).toList(),
      );
    },
    query: {'offset': offset, 'limit': limit},
    staffId: _staffId,
    cancelToken: _reads,
  );

  @override
  Future<Result<String>> requestExpiryDisposal(
    ExpiredStock row,
    int quantity,
    String evidence, {
    List<String> recover = const [],
  }) => _commands.send(
    '/v1/staff/stores/$_store/inventory/disposals',
    (body) => jsonObject(body)['id'] as String,
    staffId: _staffId,
    body: {
      'lot_id': row.lot,
      'bin_id': row.bin,
      'expected_revision': row.revision,
      'quantity': quantity,
      'cause': 'EXPIRY',
      'reason': recover.isEmpty ? 'Expired stock' : 'Dismantle expired pack',
      if (recover.isNotEmpty) 'recover_lot_ids': recover,
      'evidence_id': evidence,
    },
  );

  @override
  Future<Result<List<StockLot>>> lots({String search = ''}) => _api.request(
    'GET',
    '/v1/staff/stores/$_store/inventory/lots',
    (body) => jsonList(jsonObject(body)['items'])
        .map((item) {
          final row = jsonObject(item);
          return (
            id: row['id'] as String,
            batch: row['batch_no'] as String,
            sku: row['sku_id'] as String,
            bin: row['bin_id'] as String,
            available: row['available'] as int,
            blocked: row['blocked_on_hand'] as int,
            expiry: row['expires_on'] as String?,
            status: row['status'] as String,
            held: row['safety_hold'] as bool,
            name: row['product_name'] as String?,
            pack: row['pack_size'] as String?,
            originalBin: row['original_bin_code'] as String?,
            physical: row['physical_on_hand'] as int,
            sellable: row['sellable_on_hand'] as int,
            reserved: row['reserved'] as int,
            picked: row['picked_for_orders'] as int,
            imageUrl: row['media_id'] is String
                ? Uri.parse(_api.dio.options.baseUrl)
                      .replace(
                        path: '/v1/catalogue/media/${row['media_id']}',
                        queryParameters: {'store_id': _store},
                      )
                      .toString()
                : null,
          );
        })
        .toList(growable: false),
    query: {'q': search, 'limit': 200},
    cancelToken: _reads,
  );

  @override
  Future<Result<List<ReceivingChoice>>> lotBins(String lot) => _api.request(
    'GET',
    '/v1/staff/stores/$_store/inventory/lots/$lot',
    (body) => jsonList(jsonObject(body)['bins'])
        .map((item) {
          final bin = jsonObject(item);
          return (
            id: bin['bin_id'] as String,
            label: bin['bin_code'] as String? ?? 'Storage location',
            detail: '${bin['physical_on_hand']} units',
          );
        })
        .toList(growable: false),
    cancelToken: _reads,
  );

  @override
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
  }) {
    final lines = [
      {
        'product_version_id': version,
        'bin_id': bin,
        'batch_no': batch,
        'quantity': quantity,
        'pack_mrp_paise': mrp,
        'expires_on': ?expires,
        'manufactured_on': ?manufactured,
      },
    ];
    // The backend uses the command UUID as the receipt's client event reference.
    const command = '/v1/staff/receipts';
    final signature = jsonEncode([supplier, purchase, lines]);
    final key = _receiptKeys.putIfAbsent(signature, commandKey);
    return _commands
        .send(
          command,
          (body) => jsonObject(body)['receipt_id'] as String,
          durableKey: key,
          body: {
            'store_id': _store,
            'supplier_id': supplier,
            'supplier_invoice_ref': ?purchase,
            'client_event_id': key,
            'lines': lines,
          },
        )
        .then((result) {
          final failure = result.failureOrNull;
          if (result.isOk ||
              failure is ServerFailure &&
                  (failure.statusCode ?? 500) < 500 &&
                  failure.statusCode != 429) {
            _receiptKeys.remove(signature);
          }
          return result;
        });
  }

  final _receiptKeys = <String, String>{};

  @override
  void cancelReads() => _reads.cancel();
}

IntakeDraft _decodeDraft(Object? body) {
  final json = jsonObject(body);
  return (
    id: json['id'] as String,
    scheme: BarcodeScheme.values.where((s) => s.code == json['scheme']).firstOrNull,
    barcode: json['normalized_barcode'] as String,
    revision: json['revision'] as int,
    state: json['state'] as String,
    tier: json['trust_tier'] as int,
    supplierId: json['supplier_id'] as String?,
    purchaseRef: json['purchase_ref'] as String?,
    submittedVersionId: json['submitted_version_id'] as String?,
  );
}

class LocalDraftStore {
  LocalDraftStore(
    this._secure, {
    required String origin,
    required String staff,
    required String store,
  }) : _key = 'white-cloud.staff.drafts.$origin.$staff.$store';

  final SecureStore _secure;
  final String _key;

  Future<Result<List<SavedDraft>>> read() async {
    try {
      final saved = await _secure.read(_key);
      if (saved == null) return const Result.ok([]);
      return Result.ok(
        jsonList(jsonDecode(saved))
            .map((item) {
              final row = jsonObject(item);
              return (
                key: row['key'] as String,
                query: (
                  scheme: BarcodeScheme.values.byName(row['scheme'] as String),
                  barcode: row['barcode'] as String,
                ),
                lookupId: row['lookup'] as String?,
                state: DraftSyncState.values.byName(row['state'] as String),
                server: row['draft'] == null
                    ? null
                    : _decodeDraft(row['draft']),
                attempts: row['attempts'] as int,
              );
            })
            .toList(growable: false),
      );
    } on Object {
      return const Result.err(CacheFailure());
    }
  }

  Future<Result<void>> save(List<SavedDraft> drafts) async {
    try {
      await _secure.write(
        _key,
        jsonEncode([
          for (final item in drafts)
            {
              'key': item.key,
              'scheme': item.query.scheme.name,
              'barcode': item.query.barcode,
              'lookup': item.lookupId,
              'state': item.state.name,
              'attempts': item.attempts,
              if (item.server case final server?)
                'draft': {
                  'id': server.id,
                  'normalized_barcode': server.barcode,
                  'scheme': server.scheme?.code,
                  'revision': server.revision,
                  'state': server.state,
                  'trust_tier': server.tier,
                  'supplier_id': server.supplierId,
                  'purchase_ref': server.purchaseRef,
                  'submitted_version_id': server.submittedVersionId,
                },
            },
        ]),
      );
      return const Result.ok(null);
    } on Exception {
      return const Result.err(CacheFailure());
    }
  }
}
