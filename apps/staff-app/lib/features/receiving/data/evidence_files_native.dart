import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

const offlineEvidenceSupported = true;

Future<File> _file(String id) async {
  final root = await getApplicationSupportDirectory();
  final directory = Directory(
    '${root.path}${Platform.pathSeparator}staff-labels',
  );
  await directory.create(recursive: true);
  return File('${directory.path}${Platform.pathSeparator}$id.aes');
}

Future<void> writeEvidenceFile(String id, Uint8List bytes) async {
  final file = await _file(id);
  await file.writeAsBytes(bytes, flush: true);
}

Future<Uint8List> readEvidenceFile(String id) async =>
    (await _file(id)).readAsBytes();

Future<void> deleteEvidenceFile(String id) async {
  final file = await _file(id);
  if (file.existsSync()) await file.delete();
}

Future<void> clearCameraTemporaryFile(String source) async {
  final file = File(source);
  if (!file.existsSync()) return;
  final root = await (await getTemporaryDirectory()).resolveSymbolicLinks();
  final actual = await file.resolveSymbolicLinks();
  if (actual.startsWith('$root${Platform.pathSeparator}')) {
    await File(actual).delete();
  }
}
