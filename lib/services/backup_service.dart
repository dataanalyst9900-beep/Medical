import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/app_store.dart';

/// Saves everything to one file the clinic can keep in Google Drive, WhatsApp
/// or email, and reads such a file back.
class BackupService {
  static Future<void> backUp(AppStore store) async {
    final shots = <String, String>{};
    if (!kIsWeb) {
      for (final b in store.bills) {
        final p = b.paymentScreenshot;
        if (p == null) continue;
        final f = File(p);
        if (await f.exists()) shots[b.id] = base64Encode(await f.readAsBytes());
      }
    }
    final bytes = utf8.encode(jsonEncode(store.exportData(screenshots: shots)));
    final name = 'clinic-backup-${DateFormat('yyyy-MM-dd_HHmm').format(DateTime.now())}.json';
    XFile file;
    if (kIsWeb) {
      file = XFile.fromData(Uint8List.fromList(bytes), name: name, mimeType: 'application/json');
    } else {
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/$name');
      await f.writeAsBytes(bytes);
      file = XFile(f.path, mimeType: 'application/json');
    }
    final result = await SharePlus.instance.share(
      ShareParams(files: [file], title: 'Clinic backup', subject: name, fileNameOverrides: [name]),
    );
    if (result.status != ShareResultStatus.dismissed) store.markBackedUp();
  }

  /// Returns null when the person cancelled; throws FormatException on a bad file.
  static Future<Map<String, dynamic>?> pickBackup() async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['json']);
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    try {
      final data = jsonDecode(utf8.decode(bytes));
      if (data is! Map || data['app'] != 'clinic_billing') {
        throw const FormatException('This file is not a backup from this app.');
      }
      return Map<String, dynamic>.from(data);
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('This file could not be read. Please pick a backup file.');
    }
  }

  static Future<void> restore(AppStore store, Map<String, dynamic> data) async {
    final paths = <String, String>{};
    final shots = data['screenshots'];
    if (!kIsWeb && shots is Map) {
      final dir = await getApplicationDocumentsDirectory();
      final folder = Directory('${dir.path}/payment_screenshots');
      await folder.create(recursive: true);
      for (final e in shots.entries) {
        final f = File('${folder.path}/restored_${e.key}.jpg');
        await f.writeAsBytes(base64Decode(e.value as String));
        paths[e.key as String] = f.path;
      }
    }
    store.importData(data, screenshotPaths: paths);
  }
}
