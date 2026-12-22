import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../data/app_store.dart';
import '../data/cloud_config.dart';
import 'bill_alerts.dart';

/// Instant news from the clinic's other phones while the app is running.
///
/// The app keeps one quiet connection (a WebSocket) open to the clinic's
/// Cloudflare storage. The moment another phone saves a new bill, a
/// notification shows ("New bill #… · Rs …") and the bill is fetched; a changed
/// medicine list is fetched the same way. The connection stays open while the
/// app is open or in the recent apps, as long as Android keeps it running.
/// There is no permanent notification. If the connection is down, the app still
/// checks every 30 seconds while open.
class LiveAlerts with WidgetsBindingObserver {
  LiveAlerts(this.store);

  static bool get supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  final AppStore store;
  WebSocket? _ws;
  Timer? _timer;
  bool _connecting = false;
  int _failures = 0;
  DateTime _nextTry = DateTime(2000);

  void start() {
    if (!supported) return;
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _tick());
    unawaited(_connect());
  }

  /// Asks for notifications once (Android 13+); called when Home first shows.
  static Future<void> askPermission() => BillAlerts.askPermission();

  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_ws?.close());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _nextTry = DateTime(2000);
      _tick();
    }
  }

  void _tick() {
    final ws = _ws;
    if (ws == null || ws.readyState != WebSocket.open) {
      _ws = null;
      unawaited(_connect());
    } else {
      ws.add('ping'); // keeps the connection alive through phone networks
    }
  }

  Future<void> _connect() async {
    if (_connecting || _ws != null || !store.cloudConnected) return;
    if (DateTime.now().isBefore(_nextTry)) return;
    _connecting = true;
    try {
      final ws = await WebSocket.connect(CloudConfig.liveUri.toString(), headers: CloudConfig.headers).timeout(const Duration(seconds: 20));
      _ws = ws;
      _failures = 0;
      ws.listen(_onMessage, onDone: _dropped, onError: (_) => _dropped(), cancelOnError: true);
      unawaited(store.syncNow?.call()); // catch up on anything missed while away
    } catch (_) {
      // No internet: wait a little longer each time (up to 2 minutes).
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
      if (msg['from'] == store.deviceId) return; // this phone's own change
      if (msg['type'] == 'bills' && store.liveAlerts) {
        for (final b in [for (final x in (msg['bills'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)]) {
          await BillAlerts.showSummary(
            number: (b['number'] as num?)?.toInt() ?? 0,
            total: (b['total'] as num?)?.toDouble() ?? 0,
            patient: b['patient'] as String? ?? '',
            items: (b['items'] as num?)?.toInt() ?? 0,
            currency: store.currency,
          );
        }
      }
      unawaited(store.syncNow?.call());
    } catch (_) {}
  }
}
