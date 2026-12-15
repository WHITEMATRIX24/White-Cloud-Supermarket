import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/core/storage/secure_store.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/features/receiving/data/evidence_files_web.dart'
    if (dart.library.io) 'package:white_cloud_staff/features/receiving/data/evidence_files_native.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';

export 'package:white_cloud_staff/features/receiving/data/evidence_files_web.dart'
    if (dart.library.io) 'package:white_cloud_staff/features/receiving/data/evidence_files_native.dart'
    show clearCameraTemporaryFile, offlineEvidenceSupported;

class OfflineEvidence {
  OfflineEvidence(
    this._storage, {
    required String origin,
    required String staff,
    required String store,
  }) : _scope =
           'white-cloud.staff.evidence.${sha256.convert(utf8.encode(jsonEncode([origin, staff, store])))}';

  final SecureStore _storage;
  final String _scope;
  static const maxFiles = 12;
  static const maxBytes = 8 * 1024 * 1024;
  static final _uuid = RegExp(r'^[0-9a-f-]{36}$');

  Future<List<Json>> _read() async {
    final raw = await _storage.read(_scope);
    return raw == null
        ? []
        : jsonList(jsonDecode(raw)).map(jsonObject).toList();
  }

  Future<void> _save(List<Json> entries) =>
      _storage.write(_scope, jsonEncode(entries));

  Uint8List _randomBytes(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
      List.generate(length, (_) => random.nextInt(256)),
    );
  }

  Future<Uint8List> _key({bool create = false}) async {
    final encoded = await _storage.read('$_scope.key');
    if (encoded != null) return base64Decode(encoded);
    if (!create) throw StateError('Missing evidence key');
    final generated = _randomBytes(32);
    await _storage.write('$_scope.key', base64Encode(generated));
    return generated;
  }

  Uint8List _crypt(
    bool encrypt,
    Uint8List key,
    Uint8List nonce,
    Json row,
    Uint8List bytes,
  ) {
    final aad = utf8.encode(
      jsonEncode([
        _scope,
        row['id'],
        row['draft'],
        row['local'],
        row['mime'],
        row['category'],
        row['checksum'],
        row['captured'],
      ]),
    );
    final cipher = GCMBlockCipher(AESEngine())
      ..init(encrypt, AEADParameters(KeyParameter(key), 128, nonce, aad));
    return cipher.process(bytes);
  }

  Future<Result<int>> pending() async {
    try {
      return Result.ok((await _read()).length);
    } catch (_) {
      return const Result.err(CacheFailure());
    }
  }

  Future<Result<void>> capture(
    Uint8List bytes,
    String mime,
    String draft, {
    required bool local,
    int? revision,
    String category = 'LABEL',
  }) async {
    if (!offlineEvidenceSupported ||
        bytes.isEmpty ||
        bytes.length > maxBytes ||
        !_uuid.hasMatch(draft) ||
        !const {'image/jpeg', 'image/png'}.contains(mime) ||
        !const {
          'LABEL',
          'FRONT',
          'BACK',
          'LOT',
          'PRINTED_MRP',
          'INGREDIENTS',
          'NUTRITION',
          'ALLERGEN',
          'REGULATORY',
          'BATCH_MANUFACTURE',
          'EXPIRY',
          'PRODUCT_IMAGE',
        }.contains(category)) {
      return const Result.err(ServerFailure(code: 'LABEL_FILE_INVALID'));
    }
    try {
      final entries = await _read();
      if (entries.length >= maxFiles) {
        return const Result.err(ServerFailure(code: 'OFFLINE_EVIDENCE_LIMIT'));
      }
      final id = commandKey();
      final nonce = _randomBytes(12);
      final key = await _key(create: true);
      final row = <String, Object?>{
        'id': id,
        'draft': draft,
        'local': local,
        'mime': mime,
        'category': category,
        'checksum': sha256.convert(bytes).toString(),
        'captured': DateTime.now().toUtc().toIso8601String(),
        'revision': ?revision,
        'attachKey': commandKey(),
      };
      final encrypted = _crypt(true, key, nonce, row, bytes);
      // Journal the write before creating the file so a crash can clean a partial write.
      row['writing'] = true;
      entries.add(row);
      await _save(entries);
      await writeEvidenceFile(id, Uint8List.fromList([...nonce, ...encrypted]));
      row.remove('writing');
      await _save(entries);
      return const Result.ok(null);
    } catch (_) {
      return const Result.err(CacheFailure());
    }
  }

  Future<Result<int>> synchronize(
    ReceivingRepository repository,
    Map<String, IntakeDraft> created,
    bool Function() authorized,
  ) async {
    try {
      final entries = await _read();
      var count = 0;
      for (final row in [...entries]) {
        if (!authorized()) {
          return const Result.err(ServerFailure(statusCode: 403));
        }
        final id = row['id'] as String;
        if (!_uuid.hasMatch(id)) return const Result.err(CacheFailure());
        if (row['done'] != true && row['writing'] != true) {
          final target = row['draft'] as String;
          final local = row['local'] == true;
          final server = local ? created[target] : null;
          final draft =
              row['serverDraft'] as String? ?? (local ? server?.id : target);
          final revision = row['revision'] as int? ?? server?.revision;
          if (draft == null || revision == null) continue;
          var evidence = row['evidenceId'] as String?;
          if (evidence == null) {
            final encrypted = await readEvidenceFile(id);
            final bytes = _crypt(
              false,
              await _key(),
              encrypted.sublist(0, 12),
              row,
              encrypted.sublist(12),
            );
            if (sha256.convert(bytes).toString() != row['checksum']) {
              return const Result.err(CacheFailure());
            }
            if (!authorized()) {
              return const Result.err(ServerFailure(statusCode: 403));
            }
            final upload = await repository.upload(
              bytes,
              row['mime'] as String,
              row['category'] as String,
              key: id,
            );
            if (upload case Err(:final failure)) return Result.err(failure);
            evidence = upload.valueOrNull!;
            row.addAll({
              'evidenceId': evidence,
              'serverDraft': draft,
              'revision': revision,
            });
            await _save(entries);
          }
          if (!authorized()) {
            return const Result.err(ServerFailure(statusCode: 403));
          }
          final attach = await repository.attachRevision(
            draft,
            revision,
            evidence,
            key: row['attachKey'] as String,
          );
          if (attach case Err(:final failure)) return Result.err(failure);
          // Advance unsent photos for the same draft after our own successful attachment.
          for (final next in entries) {
            if (next != row &&
                next['draft'] == target &&
                next['local'] == local &&
                next['evidenceId'] == null &&
                (next['revision'] == null || next['revision'] == revision)) {
              next['revision'] = attach.valueOrNull!.revision;
            }
          }
          row['done'] = true;
          await _save(entries);
          count++;
        }
        await deleteEvidenceFile(id);
        entries.remove(row);
        await _save(entries);
      }
      return Result.ok(count);
    } catch (_) {
      return const Result.err(CacheFailure());
    }
  }
}
