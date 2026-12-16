import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/app_store.dart';
import '../data/cloud_config.dart';
import '../models/bill.dart';

/// Copies payment screenshots to the clinic's Cloudflare storage (R2), through
/// the service in `cloudflare/clinic-cloud`, so every phone can see them.
///
/// The phone keeps its own copy too, so bills open instantly and work offline.
/// Uploads that fail (no internet) are retried when the app next starts and
/// every 15 minutes while it is open.
class CloudPhotos {
  CloudPhotos(this.store);

  static bool get enabled => CloudConfig.connected;
  static Map<String, String> get authHeaders => CloudConfig.headers;

  /// The address of a stored screenshot, for showing it on another phone.
  static String urlFor(String cloudKey) => CloudConfig.photoUrl(cloudKey);

  final AppStore store;
  final _inFlight = <String>{};
  Timer? _timer;

  void start() {
    if (!CloudConfig.available) return;
    store.uploadScreenshot = upload;
    unawaited(uploadPending());
    _timer = Timer.periodic(const Duration(minutes: 15), (_) => uploadPending());
  }

  void dispose() => _timer?.cancel();

  Future<void> uploadPending() async {
    for (final b in store.screenshotsToUpload) {
      await _upload(b);
    }
  }

  void upload(Bill bill) => unawaited(_upload(bill));

  Future<void> _upload(Bill bill) async {
    final path = bill.paymentScreenshot;
    if (!enabled || path == null || kIsWeb || _inFlight.contains(bill.id)) return;
    _inFlight.add(bill.id);
    try {
      final file = File(path);
      if (!await file.exists()) return;
      final ext = path.contains('.') ? path.split('.').last.toLowerCase() : 'jpg';
      final type = ext == 'png'
          ? 'image/png'
          : ext == 'webp'
          ? 'image/webp'
          : 'image/jpeg';
      final key = 'bill-${bill.number}-${bill.id}-${DateTime.now().millisecondsSinceEpoch}.$ext';
      final res = await http
          .put(Uri.parse(urlFor(key)), headers: {...authHeaders, 'Content-Type': type}, body: await file.readAsBytes())
          .timeout(const Duration(seconds: 60));
      // Only record it if this bill still has the same screenshot.
      if (res.statusCode == 200 && store.billById(bill.id)?.paymentScreenshot == path) {
        store.setCloudScreenshot(bill.id, key);
      }
    } catch (_) {
      // Offline: try again later.
    } finally {
      _inFlight.remove(bill.id);
    }
  }
}
