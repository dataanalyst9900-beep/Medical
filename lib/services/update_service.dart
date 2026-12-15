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

/// Keeps the app up to date by itself, the way Chrome does.
///
/// Every few hours it reads `latest.json` from the newest GitHub Release
/// of this repo, downloads a newer APK quietly, checks it, and installs it the next
/// time the app is in the background. On Android 12+ that needs no tap after
/// the very first update. Bills in progress are saved, so nothing is lost.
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
  String? _readyApk;
  bool _busy = false;
  bool _inBackground = false;

  static bool get supported => !kIsWeb && Platform.isAndroid;

  void start() {
    if (!supported || feedUrl.isEmpty) return;
    WidgetsBinding.instance.addObserver(this);
    unawaited(check());
    _timer = Timer.periodic(_checkEvery, (_) => check());
  }

  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _inBackground = true;
      unawaited(_install(quietOnly: true));
    } else if (state == AppLifecycleState.resumed) {
      _inBackground = false;
      // Coming back from "Install unknown apps" settings: try again.
      if (store.update?.needsPermission == true) unawaited(_refreshPermission());
    }
  }

  /// Checks for an update now. Returns true when one was found.
  Future<bool> check() async {
    if (!supported || _busy) return false;
    _busy = true;
    try {
      final info = await PackageInfo.fromPlatform();
      final current = int.tryParse(info.buildNumber) ?? 0;
      final res = await http
          .get(Uri.parse('$feedUrl?t=${DateTime.now().millisecondsSinceEpoch ~/ 60000}'))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return false;
      final feed = jsonDecode(res.body) as Map<String, dynamic>;
      final build = (feed['build'] as num).toInt();
      final dir = Directory('${(await getApplicationSupportDirectory()).path}/updates');
      await dir.create(recursive: true);
      await _cleanOld(dir, current);
      if (build <= current) {
        store.setUpdate(null);
        return false;
      }
      final apk = File('${dir.path}/update-$build.apk');
      final sha = (feed['sha256'] as String?)?.toLowerCase();
      if (!await apk.exists() || (sha != null && !await _matches(apk, sha))) {
        await _download(Uri.parse(feed['apk'] as String), apk);
        if (sha != null && !await _matches(apk, sha)) {
          await apk.delete();
          return false; // damaged download; try again at the next check
        }
      }
      _readyApk = apk.path;
      store.setUpdate(UpdateInfo(version: feed['version'] as String? ?? '$build', notes: feed['notes'] as String? ?? ''));
      if (_inBackground) await _install(quietOnly: true);
      await _refreshPermission();
      return true;
    } catch (_) {
      return false; // offline or feed not published yet: stay quiet
    } finally {
      _busy = false;
    }
  }

  /// The person tapped "Update now" or "Allow updates".
  Future<void> installNow() async {
    if (store.update?.needsPermission == true) {
      await _channel.invokeMethod('openInstallSettings');
      return;
    }
    await _install(quietOnly: false);
  }

  Future<void> _refreshPermission() async {
    final u = store.update;
    if (u == null || _readyApk == null) return;
    final can = await _channel.invokeMethod<bool>('canInstall') ?? false;
    final silent = await _channel.invokeMethod<bool>('canInstallSilently') ?? false;
    store.setUpdate(u.copyWith(needsPermission: !can, needsTap: can && !silent));
  }

  Future<void> _install({required bool quietOnly}) async {
    final apk = _readyApk;
    if (apk == null || !await File(apk).exists()) return;
    final can = await _channel.invokeMethod<bool>('canInstall') ?? false;
    final silent = await _channel.invokeMethod<bool>('canInstallSilently') ?? false;
    if (!can || (quietOnly && !silent)) {
      await _refreshPermission(); // shows a small card asking for the one-time step
      return;
    }
    await _channel.invokeMethod('install', {'path': apk, 'reopen': !quietOnly});
  }

  Future<void> _download(Uri url, File target) async {
    final part = File('${target.path}.part');
    final client = http.Client();
    try {
      final res = await client.send(http.Request('GET', url)).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw HttpException('status ${res.statusCode}');
      final sink = part.openWrite();
      await res.stream.pipe(sink);
      await part.rename(target.path);
    } finally {
      client.close();
    }
  }

  Future<bool> _matches(File f, String sha) async => (await sha256.bind(f.openRead()).first).toString() == sha;

  Future<void> _cleanOld(Directory dir, int current) async {
    await for (final e in dir.list()) {
      final m = RegExp(r'update-(\d+)\.apk').firstMatch(e.path);
      if (e.path.endsWith('.part') || (m != null && int.parse(m.group(1)!) <= current)) {
        await e.delete();
      }
    }
  }
}
