import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Takes a photo of the payment (camera first) or picks one from the phone, and
/// keeps a private copy of it,
/// so it stays with the bill even if the original is deleted from the gallery.
class ScreenshotService {
  static final _picker = ImagePicker();

  static Future<String?> pickAndKeep(String billId, {bool camera = true}) async {
    final picked = await _picker.pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, imageQuality: 85, maxWidth: 1600);
    if (picked == null) return null;
    if (kIsWeb) return picked.path; // a blob URL; good enough for the browser preview
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/payment_screenshots');
    await folder.create(recursive: true);
    final ext = picked.name.contains('.') ? picked.name.split('.').last : 'jpg';
    final target = '${folder.path}/bill_$billId.${DateTime.now().millisecondsSinceEpoch}.$ext';
    await File(picked.path).copy(target);
    return target;
  }

  static Future<void> forget(String? path) async {
    if (path == null || kIsWeb) return;
    final f = File(path);
    if (await f.exists()) await f.delete();
  }
}
