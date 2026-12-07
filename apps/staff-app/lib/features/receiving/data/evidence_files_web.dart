import 'dart:typed_data';

const offlineEvidenceSupported = false;

Future<void> writeEvidenceFile(String id, Uint8List bytes) async =>
    throw UnsupportedError('Offline camera storage requires a native client');
Future<Uint8List> readEvidenceFile(String id) async =>
    throw UnsupportedError('Offline camera storage requires a native client');
Future<void> deleteEvidenceFile(String id) async =>
    throw UnsupportedError('Offline camera storage requires a native client');
Future<void> clearCameraTemporaryFile(String source) async {}
