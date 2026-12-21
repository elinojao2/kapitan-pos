import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Copies a picked store logo into app-private storage so it survives even if
/// the original photo is deleted from the gallery. Fully offline.
class LogoStorage {
  LogoStorage._();

  /// Returns the new local path, or null if the user cancelled.
  static Future<String?> pickAndSave() =>
      pickAndSaveTo(folder: 'store_logo', prefix: 'store_logo');

  /// Generic version used for product photos too.
  static Future<String?> pickAndSaveTo(
      {required String folder, required String prefix}) async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 85,
    );
    if (picked == null) return null;
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, folder));
    if (!await dir.exists()) await dir.create(recursive: true);
    final ext = p.extension(picked.path).isEmpty ? '.jpg' : p.extension(picked.path);
    final dest = p.join(
        dir.path, '${prefix}_${DateTime.now().millisecondsSinceEpoch}$ext');
    await File(picked.path).copy(dest);
    return dest;
  }

  static Future<void> deleteFile(String? path) async {
    if (path == null) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {
      // Best effort; a leftover file is harmless.
    }
  }
}
