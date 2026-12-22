import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../data/app_store.dart';

/// Tells the clinic when a new version is out, and installs it only when the
/// person taps Update.
///
/// It reads `latest.json` from the newest GitHub Release when the app opens,
/// when it comes back to the screen, and every few hours. A newer version shows
/// a small badge at the top of Home. Tapping it downloads the APK (with a
/// progress bar), checks it, and hands it to Android, which closes the app for
/// a few seconds and opens it again on the new version.
class Updater with WidgetsBindingObserver {
  Updater(this.store);

  static const feedUrl = String.fromEnvironment(
    'UPDATE_FEED_URL',
    defaultValue: 'https://github.com/dataanalyst9900-beep/Medical/releases/latest/download/latest.json',
  );
  static const _channel = MethodChannel('app/updater');
  static const _checkEvery = Duration(hours: 3);

  final AppStore store;
  Timer? _timer;
  Map<String, dynamic>? _feed;
  bool _checking = false;
  bool _installing = false;
  bool _waitingForPermission = false;
  DateTime _lastCheck = DateTime(2000);

  static bool get supported => !kIsWeb && Platform.isAndroid;

  void start() {
    if (!supported || feedUrl.isEmpty) return;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_cleanAll());
    unawaited(check());
    _timer = Timer.periodic(_checkEvery, (_) => check());
  }

  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_waitingForPermission) {
      // Back from "Install unknown apps": carry on with the update by itself.
      _waitingForPermission = false;
      unawaited(installNow());
    } else if (DateTime.now().difference(_lastCheck) > const Duration(minutes: 30)) {
      unawaited(check());
    }
  }

  /// Looks for a newer version. Returns true when one is available.
  Future<bool> check() async {
    if (!supported || _checking) return store.update != null;
    _checking = true;
    _lastCheck = DateTime.now();
    try {
      final info = await PackageInfo.fromPlatform();
      final current = int.tryParse(info.buildNumber) ?? 0;
      final res = await http
          .get(Uri.parse('$feedUrl?t=${DateTime.now().millisecondsSinceEpoch ~/ 60000}'))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return store.update != null;
      final feed = jsonDecode(res.body) as Map<String, dynamic>;
      final build = (feed['build'] as num).toInt();
      if (build <= current) {
        _feed = null;
        store.setUpdate(null);
        return false;
      }
      final version = feed['version'] as String? ?? '$build';
      _feed = feed;
      if (store.update?.version != version) {
        store.setUpdate(UpdateInfo(version: version, notes: feed['notes'] as String? ?? ''));
      }
      return true;
    } catch (_) {
      return store.update != null; // offline: try again later
    } finally {
      _checking = false;
    }
  }

  /// The person tapped Update.
  Future<void> installNow() async {
    if (_installing) return;
    final feed = _feed;
    final u = store.update;
    if (feed == null || u == null) return;
    _installing = true;
    try {
      final can = await _channel.invokeMethod<bool>('canInstall') ?? false;
      if (!can) {
        // One time only: Android must allow this app to install updates.
        store.setUpdate(u.copyWith(needsPermission: true, failed: false));
        _waitingForPermission = true;
        await _channel.invokeMethod('openInstallSettings');
        return;
      }
      store.setUpdate(u.copyWith(needsPermission: false, progress: 0, failed: false));
      final build = (feed['build'] as num).toInt();
      final dir = Directory('${(await getApplicationSupportDirectory()).path}/updates');
      await dir.create(recursive: true);
      final apk = File('${dir.path}/update-$build.apk');
      final sha = (feed['sha256'] as String?)?.toLowerCase();
      if (!await apk.exists() || (sha != null && !await _matches(apk, sha))) {
        await _download(Uri.parse(feed['apk'] as String), apk, (p) => store.setUpdate(store.update?.copyWith(progress: p)));
        if (sha != null && !await _matches(apk, sha)) {
          await apk.delete();
          throw const FileSystemException('damaged download');
        }
      }
      store.setUpdate(store.update?.copyWith(clearProgress: true, installing: true));
      await _channel.invokeMethod('install', {'path': apk.path, 'version': u.version});
      // Android now closes the app and opens the new version. If it shows its
      // own "Update" question instead and the person says no, offer it again.
      unawaited(
        Future<void>.delayed(const Duration(seconds: 45), () {
          if (store.update?.installing == true) store.setUpdate(store.update?.copyWith(installing: false));
        }),
      );
    } catch (_) {
      store.setUpdate(store.update?.copyWith(clearProgress: true, installing: false, failed: true));
    } finally {
      _installing = false;
    }
  }

  Future<void> _download(Uri url, File target, void Function(double) onProgress) async {
    final part = File('${target.path}.part');
    final client = http.Client();
    try {
      final res = await client.send(http.Request('GET', url)).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw HttpException('status ${res.statusCode}');
      final total = res.contentLength ?? 0;
      final sink = part.openWrite();
      var got = 0;
      var shown = -1;
      try {
        await for (final chunk in res.stream.timeout(const Duration(seconds: 60))) {
          sink.add(chunk);
          got += chunk.length;
          if (total > 0) {
            final pct = (got * 100 ~/ total).clamp(0, 100);
            if (pct != shown) {
              shown = pct;
              onProgress(pct / 100);
            }
          }
        }
      } finally {
        await sink.close();
      }
      await part.rename(target.path);
    } finally {
      client.close();
    }
  }

  Future<bool> _matches(File f, String sha) async => (await sha256.bind(f.openRead()).first).toString() == sha;

  /// Old downloads are not needed once the app is on a newer version.
  Future<void> _cleanAll() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final current = int.tryParse(info.buildNumber) ?? 0;
      final dir = Directory('${(await getApplicationSupportDirectory()).path}/updates');
      if (!await dir.exists()) return;
      await for (final e in dir.list()) {
        final m = RegExp(r'update-(\d+)\.apk').firstMatch(e.path);
        if (e.path.endsWith('.part') || (m != null && int.parse(m.group(1)!) <= current)) await e.delete();
      }
    } catch (_) {}
  }
}
