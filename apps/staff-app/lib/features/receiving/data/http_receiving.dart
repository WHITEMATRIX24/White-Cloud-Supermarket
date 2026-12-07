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
  HttpReceiving(this._api, this._store) : _commands = StaffCommands(_api);

  final StaffApi _api;
  final StaffCommands _commands;
  final String _store;
  final _reads = CancelToken();
  final _uploadKeys = <String, String>{};

  static const _intake = '/v1/staff/ingestion';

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
              return (
                source: data['source'] as String,
                provider: data['provider'] as String,
                status: data['status'] as String,
                skuId: data['sku_id'] as String?,
                draftId: data['draft_id'] as String?,
                versionId: data['version_id'] as String?,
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
    cancelToken: _reads,
  );

  @override
  Future<Result<IntakeDraft>> sync(SavedDraft draft) => _commands.send(
    '$_intake/sync',
    _decodeDraft,
    durableKey: draft.key,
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
  Future<Result<IntakeDraft>> attach(IntakeDraft draft, String evidence) =>
      _commands.send(
        '$_intake/drafts/${draft.id}/evidence',
        _decodeDraft,
        query: {'store_id': _store},
        body: {'expected_revision': draft.revision, 'evidence_id': evidence},
      );

  @override
  Future<Result<String>> upload(
    List<int> bytes,
    String mimeType,
    String category,
  ) async {
    final fingerprint = '$category:$mimeType:${sha256.convert(bytes)}';
    final key = _uploadKeys.putIfAbsent(fingerprint, commandKey);
    final result = await _api.request(
      'POST',
      '$_intake/evidence',
      (body) => jsonObject(body)['evidence_id'] as String,
      key: key,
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
  Future<Result<IntakeDraft>> submit(IntakeDraft draft) => _commands.send(
    '$_intake/drafts/${draft.id}/submit',
    (body) => _decodeDraft(jsonObject(body)['draft']),
    query: {'store_id': _store},
    body: {'expected_revision': draft.revision},
  );

  @override
  Future<Result<List<StockLot>>> lots() => _api.request(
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
    barcode: json['normalized_barcode'] as String,
    revision: json['revision'] as int,
    state: json['state'] as String,
    tier: json['trust_tier'] as int,
    supplierId: json['supplier_id'] as String?,
    purchaseRef: json['purchase_ref'] as String?,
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
                  'revision': server.revision,
                  'state': server.state,
                  'trust_tier': server.tier,
                  'supplier_id': server.supplierId,
                  'purchase_ref': server.purchaseRef,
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
