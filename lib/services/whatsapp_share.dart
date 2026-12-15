import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Turns what the accountant typed into WhatsApp's format: country code and
/// digits only. Pakistani numbers like 0300 1234567 become 923001234567.
String? whatsappNumber(String typed) {
  var d = typed.replaceAll(RegExp(r'[^0-9+]'), '');
  if (d.startsWith('+')) d = d.substring(1);
  if (d.startsWith('00')) d = d.substring(2);
  d = d.replaceAll('+', '');
  if (d.isEmpty) return null;
  if (d.startsWith('03') && d.length == 11) return '92${d.substring(1)}';
  if (d.startsWith('3') && d.length == 10) return '92$d';
  if (d.length < 10) return null;
  return d;
}

class WhatsAppShare {
  static const _channel = MethodChannel('app/updater');

  /// Opens WhatsApp in the customer's chat with the PDF attached.
  /// Returns false if WhatsApp isn't installed (the caller then uses the normal share sheet).
  static Future<bool> sendPdf(Uint8List pdf, String fileName, String phoneDigits, String message) async {
    if (kIsWeb || !Platform.isAndroid) return false;
    final dir = Directory('${(await getTemporaryDirectory()).path}/bills');
    await dir.create(recursive: true);
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(pdf);
    return await _channel.invokeMethod<bool>('shareWhatsApp', {'path': file.path, 'phone': phoneDigits, 'message': message}) ?? false;
  }
}
