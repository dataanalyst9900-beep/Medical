import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/app_store.dart';
import '../data/cloud_config.dart';
import 'bill_alerts.dart';

/// Instant "new bill" alerts, even when the app is closed.
///
/// A small Android service keeps one quiet connection (a WebSocket) open to the
/// clinic's Cloudflare storage. The moment another phone saves a new bill, the
/// storage tells every phone; this one shows a notification at once and asks
/// the app (when it is open) to fetch the bill. Android shows a silent
/// "Ready for new bill alerts" notification while the service runs; it starts
/// again by itself after the phone restarts or the app updates.
class LiveAlerts {
  static bool get supported => !kIsWeb && Platform.isAndroid;
  static const _kAskedBattery = 'askedBattery.v1';
  static AppStore? _store;

  /// True while the service runs, so the app doesn't alert a second time.
  static bool active = false;

  /// Call once at start-up, before the app is shown.
  static void init() {
    if (!supported) return;
    FlutterForegroundTask.initCommunicationPort();
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'live_alerts',
        channelName: 'Ready for new bills',
        channelDescription: 'Shown while the app listens for bills from the other clinic phones',
        channelImportance: NotificationChannelImportance.MIN,
        priority: NotificationPriority.MIN,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(showNotification: false, playSound: false),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(30000),
        autoRunOnBoot: true,
        autoRunOnMyPackageReplaced: true,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  /// Asks for what the alerts need (once), then starts or stops the service to
  /// match the "New bill alerts" switch. Safe to call often.
  static Future<void> setUp(AppStore store) async {
    _store = store;
    if (!supported) return;
    FlutterForegroundTask.removeTaskDataCallback(_onTaskData);
    FlutterForegroundTask.addTaskDataCallback(_onTaskData);
    try {
      // Android 13+: the notification question. Android stops asking after "Don't allow" twice.
      await BillAlerts.askPermission();
      if (!store.cloudConnected || !store.liveAlerts) {
        await stop();
        return;
      }
      // Once: let the service keep running when the screen is off (some phones stop it otherwise).
      final prefs = await SharedPreferences.getInstance();
      if (!(prefs.getBool(_kAskedBattery) ?? false) && !await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
        await prefs.setBool(_kAskedBattery, true);
        await FlutterForegroundTask.requestIgnoreBatteryOptimization();
      }
      await FlutterForegroundTask.saveData(key: 'url', value: CloudConfig.liveUri.toString());
      await FlutterForegroundTask.saveData(key: 'code', value: CloudConfig.code);
      await FlutterForegroundTask.saveData(key: 'device', value: store.deviceId);
      await FlutterForegroundTask.saveData(key: 'currency', value: store.currency);
      if (await FlutterForegroundTask.isRunningService) {
        active = true;
        FlutterForegroundTask.sendDataToTask('reload');
        return;
      }
      final r = await FlutterForegroundTask.startService(
        serviceId: 4242,
        serviceTypes: [ForegroundServiceTypes.remoteMessaging],
        notificationTitle: 'Al-Shamaim',
        notificationText: 'Ready for new bill alerts',
        notificationIcon: const NotificationIcon(metaDataName: 'com.alshamaim.billing.STAT_ICON'),
        callback: liveAlertsCallback,
      );
      active = r is ServiceRequestSuccess;
    } catch (_) {
      // Alerts are an extra; billing never depends on them. The app still checks every 30 seconds.
    }
  }

  static Future<void> stop() async {
    if (!supported) return;
    try {
      active = false;
      if (await FlutterForegroundTask.isRunningService) await FlutterForegroundTask.stopService();
    } catch (_) {}
  }

  static void _onTaskData(Object data) {
    if (data == 'sync') unawaited(_store?.syncNow?.call());
  }
}

@pragma('vm:entry-point')
void liveAlertsCallback() {
  FlutterForegroundTask.setTaskHandler(_LiveHandler());
}

/// Runs inside the Android service, apart from the app's screens.
class _LiveHandler extends TaskHandler {
  WebSocket? _ws;
  bool _connecting = false;
  String _url = '';
  String _code = '';
  String _device = '';
  String _currency = 'Rs';
  int _failures = 0;
  DateTime _nextTry = DateTime(2000);

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    await BillAlerts.init();
    await _load();
    await _connect();
  }

  Future<void> _load() async {
    _url = await FlutterForegroundTask.getData<String>(key: 'url') ?? '';
    _code = await FlutterForegroundTask.getData<String>(key: 'code') ?? '';
    _device = await FlutterForegroundTask.getData<String>(key: 'device') ?? '';
    _currency = await FlutterForegroundTask.getData<String>(key: 'currency') ?? 'Rs';
  }

  Future<void> _connect() async {
    if (_connecting || _url.isEmpty || _code.isEmpty || _ws != null) return;
    if (DateTime.now().isBefore(_nextTry)) return;
    _connecting = true;
    try {
      final ws = await WebSocket.connect(_url, headers: {'Authorization': 'Bearer $_code'}).timeout(const Duration(seconds: 20));
      _ws = ws;
      _failures = 0;
      ws.listen(_onMessage, onDone: _dropped, onError: (_) => _dropped(), cancelOnError: true);
    } catch (_) {
      // No internet or storage asleep: wait a little longer each time (up to 2 minutes).
      _failures++;
      _nextTry = DateTime.now().add(Duration(seconds: (5 * _failures * _failures).clamp(5, 120)));
    } finally {
      _connecting = false;
    }
  }

  void _dropped() {
    _ws = null;
    Future<void>.delayed(const Duration(seconds: 3), _connect);
  }

  Future<void> _onMessage(dynamic data) async {
    if (data is! String || data == 'pong') return;
    try {
      final msg = jsonDecode(data) as Map<String, dynamic>;
      if (msg['type'] != 'bills' || msg['from'] == _device) return;
      final bills = [for (final b in (msg['bills'] as List? ?? const [])) Map<String, dynamic>.from(b as Map)];
      for (final b in bills) {
        await BillAlerts.showSummary(
          number: (b['number'] as num?)?.toInt() ?? 0,
          total: (b['total'] as num?)?.toDouble() ?? 0,
          patient: b['patient'] as String? ?? '',
          items: (b['items'] as num?)?.toInt() ?? 0,
          currency: _currency,
        );
      }
      FlutterForegroundTask.sendDataToMain('sync');
    } catch (_) {}
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    final ws = _ws;
    if (ws == null || ws.readyState != WebSocket.open) {
      _ws = null;
      unawaited(_connect());
    } else {
      ws.add('ping'); // keeps the connection alive through phone networks
    }
  }

  @override
  void onReceiveData(Object data) {
    if (data == 'reload') {
      unawaited(() async {
        await _load();
        await _ws?.close();
        _ws = null;
        _nextTry = DateTime(2000);
        await _connect();
      }());
    }
  }

  @override
  void onNotificationPressed() => FlutterForegroundTask.launchApp();

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _ws?.close();
    _ws = null;
  }
}
