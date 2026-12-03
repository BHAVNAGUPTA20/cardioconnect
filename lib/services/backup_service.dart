// Export / backup / restore.
//
// Exports are JSON files written to app-private storage and offered through
// the Android share sheet so the user decides where they go. The files are
// NOT encrypted. The UI warns about this, and it is in the gap checklist.
// Report attachments (images/PDFs) are not included in the JSON backup.

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/repository.dart';

Future<File> _writeJson(String prefix, Map<String, Object?> data) async {
  final base = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(base.path, 'exports'));
  if (!await dir.exists()) await dir.create(recursive: true);
  final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
  final f = File(p.join(dir.path, '${prefix}_$stamp.json'));
  await f.writeAsString(const JsonEncoder.withIndent('  ').convert(data));
  return f;
}

Future<File> exportFullBackup(Repository repo, Session s) async {
  final data = await repo.exportAll(s);
  final f = await _writeJson('cardioconnect_backup', data);
  await Share.shareXFiles([XFile(f.path, mimeType: 'application/json')],
      subject: 'CardioConnect backup (sensitive health data)');
  return f;
}

Future<File> exportMyData(Repository repo, Session s, int patientId) async {
  final data = await repo.exportPatientData(s, patientId);
  final f = await _writeJson('my_cardioconnect_data', data);
  await Share.shareXFiles([XFile(f.path, mimeType: 'application/json')],
      subject: 'My CardioConnect data');
  return f;
}

/// Lets the clinician pick a backup JSON and restores it.
/// Returns false if the user cancelled.
Future<bool> restoreFromFile(Repository repo, Session s) async {
  final res = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['json'],
  );
  final path = res?.files.single.path;
  if (path == null) return false;
  final text = await File(path).readAsString();
  final decoded = jsonDecode(text);
  if (decoded is! Map) throw ValidationFailed(['File is not a CardioConnect backup.']);
  await repo.restoreAll(s, Map<String, Object?>.from(decoded));
  return true;
}
