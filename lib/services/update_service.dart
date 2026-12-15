import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../data/app_store.dart';

/// Checks a small JSON file for a newer version of the app.
///
/// Publish a file like `{"version":"1.1.0","notes":"Faster search","url":"https://…/app.apk"}`
/// and build with `--dart-define=UPDATE_FEED_URL=https://…/version.json`.
class UpdateService {
  static const feedUrl = String.fromEnvironment('UPDATE_FEED_URL');

  static Future<void> check(AppStore store) async {
    if (feedUrl.isEmpty) return;
    try {
      final res = await http.get(Uri.parse(feedUrl)).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return;
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final latest = j['version'] as String;
      final current = (await PackageInfo.fromPlatform()).version;
      if (isNewer(latest, current)) {
        store.setUpdate(UpdateInfo(version: latest, notes: (j['notes'] as String?) ?? '', url: j['url'] as String));
      }
    } catch (_) {
      // No internet or no feed: simply say nothing.
    }
  }

  static bool isNewer(String a, String b) {
    List<int> parts(String v) => v.split('+').first.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final x = parts(a), y = parts(b);
    for (var i = 0; i < 3; i++) {
      final p = i < x.length ? x[i] : 0, q = i < y.length ? y[i] : 0;
      if (p != q) return p > q;
    }
    return false;
  }
}
