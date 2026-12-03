// Secure handling of uploaded report files.
//
// Files are copied into the app's private documents directory (not shared
// storage), renamed to random names (no patient identifiers in file names),
// and size/type checked. Android's file-based encryption protects them at
// rest. Per-file application-level encryption is listed in the gap checklist.

import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

const int kMaxUploadBytes = 15 * 1024 * 1024; // 15 MB
const Set<String> kAllowedExtensions = {'pdf', 'jpg', 'jpeg', 'png', 'webp', 'heic'};

class PickedFile {
  PickedFile(this.path, this.mimeType);
  final String path; // path inside app private storage
  final String mimeType;
  bool get isPdf => mimeType == 'application/pdf';
}

class FileRejected implements Exception {
  FileRejected(this.reasonKey);
  final String reasonKey; // translation key
}

String _mimeFor(String ext) {
  switch (ext) {
    case 'pdf':
      return 'application/pdf';
    case 'png':
      return 'image/png';
    case 'webp':
      return 'image/webp';
    case 'heic':
      return 'image/heic';
    default:
      return 'image/jpeg';
  }
}

String _randomName(String ext) {
  final r = Random.secure();
  final hex = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  return '$hex.$ext';
}

Future<Directory> _reportsDir() async {
  final base = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(base.path, 'reports'));
  if (!await dir.exists()) await dir.create(recursive: true);
  return dir;
}

Future<PickedFile> _importFile(File src) async {
  final ext = p.extension(src.path).replaceFirst('.', '').toLowerCase();
  if (!kAllowedExtensions.contains(ext)) throw FileRejected('upload.err.type');
  final size = await src.length();
  if (size > kMaxUploadBytes) throw FileRejected('upload.err.size');
  if (size == 0) throw FileRejected('upload.err.empty');
  final dir = await _reportsDir();
  final dest = File(p.join(dir.path, _randomName(ext)));
  await src.copy(dest.path);
  return PickedFile(dest.path, _mimeFor(ext));
}

/// Pick a PDF or image from the phone. Returns null if cancelled.
Future<PickedFile?> pickDocument() async {
  final res = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: kAllowedExtensions.toList(),
    withData: false,
  );
  final path = res?.files.single.path;
  if (path == null) return null;
  return _importFile(File(path));
}

/// Take a photo of a report with the camera. Returns null if cancelled.
Future<PickedFile?> captureWithCamera() async {
  final x = await ImagePicker().pickImage(
    source: ImageSource.camera,
    imageQuality: 75,
    maxWidth: 2400,
  );
  if (x == null) return null;
  return _importFile(File(x.path));
}

Future<void> deleteFiles(Iterable<String> paths) async {
  for (final path in paths) {
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {
      // Best effort. Failures are visible in the erasure audit entry.
    }
  }
}
