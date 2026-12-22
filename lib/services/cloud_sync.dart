import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';
import '../data/cloud_config.dart';

/// Keeps every phone's bills the same, through the clinic's Cloudflare storage
/// (`cloudflare/clinic-cloud`).
///
/// A new, edited or deleted bill is sent within a few seconds. Bills from the
/// other phones are fetched every 30 seconds while the app is open, when it
/// comes back to the screen, and when someone pulls down on the Bills list.
/// Without internet nothing is lost: changes wait on the phone and go later.
class CloudSync with WidgetsBindingObserver {
  CloudSync(this.store, {http.Client? client}) : _http = client ?? http.Client();

  final AppStore store;
  final http.Client _http;
  Timer? _timer;
  Timer? _debounce;
  Future<bool>? _running;
  bool _foreground = true;

  void start() {
    // Phones connect by themselves with the clinic code built into the app.
    if (CloudConfig.available && CloudConfig.builtInCode.isNotEmpty && store.cloudCode.isEmpty) {
      store.setCloudCode(CloudConfig.builtInCode);
    }
    store.syncNow = sync;
    store.connectCloud = connect;
    store.addListener(_onStoreChanged);
    WidgetsBinding.instance.addObserver(this);
    // Every 30 seconds while open; every 2 minutes while the app is in the
    // background (as long as Android keeps it running), so new bill
    // notifications still arrive.
    var tick = 0;
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      tick++;
      if (_foreground || tick % 4 == 0) unawaited(sync());
    });
    unawaited(sync());
  }

  void dispose() {
    _timer?.cancel();
    _debounce?.cancel();
    store.removeListener(_onStoreChanged);
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) unawaited(sync());
  }

  void _onStoreChanged() {
    if ((store.pendingSync.isEmpty && store.pendingMedSync.isEmpty) || !store.cloudConnected) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () => unawaited(sync()));
  }

  /// Sends this phone's changes, then fetches everyone else's. Returns false
  /// when it could not reach the storage.
  Future<bool> sync() {
    if (!store.cloudConnected) return Future.value(false);
    return _running ??= _sync().whenComplete(() => _running = null);
  }

  Future<bool> _sync() async {
    try {
      await _push();
      await _pull();
      await _pushMedicines();
      await _pullMedicines();
      store.markSynced();
      return true;
    } catch (_) {
      return false; // offline or storage unavailable: try again later
    }
  }

  Uri _uri(String path, [Map<String, String>? query]) => Uri.parse('${CloudConfig.baseUrl}$path').replace(queryParameters: query);

  Future<void> _push() async {
    while (store.pendingSync.isNotEmpty) {
      final ids = store.pendingSync.take(100).toList();
      final payload = [
        for (final id in ids)
          if (store.billById(id) case final b?)
            {
              'id': id,
              'number': b.number,
              'deleted': false,
              'data': b.toJson(),
              // A short summary for the other phones' "new bill" notification.
              'alert': {'total': b.total, 'patient': b.displayPatient, 'items': b.lines.length},
            }
          else
            {'id': id, 'deleted': true},
      ];
      final res = await _http
          .post(
            _uri('/api/bills'),
            headers: {...CloudConfig.headers, 'Content-Type': 'application/json', 'X-Device': store.deviceId},
            body: jsonEncode({'bills': payload}),
          )
          .timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw http.ClientException('push ${res.statusCode}');
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final renumbered = {
        for (final e in Map<String, dynamic>.from((body['renumbered'] as Map?) ?? const {}).entries) e.key: (e.value as num).toInt(),
      };
      store.syncPushed(ids, renumbered);
    }
  }

  Future<void> _pull() async {
    var more = true;
    while (more) {
      final res = await _http
          .get(_uri('/api/bills', {'since': '${store.syncCursor}'}), headers: CloudConfig.headers)
          .timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw http.ClientException('pull ${res.statusCode}');
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final changes = [for (final c in body['bills'] as List) Map<String, dynamic>.from(c as Map)];
      store.applyRemote(changes, (body['cursor'] as num).toInt());
      more = body['more'] == true && changes.isNotEmpty;
    }
  }

  Future<void> _pushMedicines() async {
    while (store.pendingMedSync.isNotEmpty) {
      final ids = store.pendingMedSync.take(200).toList();
      final payload = [
        for (final id in ids)
          if (store.medicineById(id) case final m?) {'id': id, 'deleted': false, 'data': m.toJson()} else {'id': id, 'deleted': true},
      ];
      final res = await _http
          .post(
            _uri('/api/medicines'),
            headers: {...CloudConfig.headers, 'Content-Type': 'application/json', 'X-Device': store.deviceId},
            body: jsonEncode({'medicines': payload}),
          )
          .timeout(const Duration(seconds: 30));
      if (res.statusCode == 404) return; // storage not updated yet: try again later
      if (res.statusCode != 200) throw http.ClientException('push medicines ${res.statusCode}');
      store.medicinesPushed(ids);
    }
  }

  Future<void> _pullMedicines() async {
    var more = true;
    while (more) {
      final res = await _http
          .get(_uri('/api/medicines', {'since': '${store.medCursor}'}), headers: CloudConfig.headers)
          .timeout(const Duration(seconds: 30));
      if (res.statusCode == 404) return;
      if (res.statusCode != 200) throw http.ClientException('pull medicines ${res.statusCode}');
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final changes = [for (final c in body['medicines'] as List) Map<String, dynamic>.from(c as Map)];
      if (changes.isEmpty) return;
      store.applyRemoteMedicines(changes, (body['cursor'] as num).toInt());
      more = body['more'] == true;
    }
  }

  /// Checks a clinic code and, when it is right, connects this phone.
  Future<ConnectResult> connect(String code) async {
    final clean = code.trim();
    if (!CloudConfig.available) return ConnectResult.notAvailable;
    try {
      final res = await _http.get(_uri('/api/ping'), headers: CloudConfig.headersFor(clean)).timeout(const Duration(seconds: 20));
      if (res.statusCode == 401) return ConnectResult.wrongCode;
      if (res.statusCode != 200) return ConnectResult.offline;
    } catch (_) {
      return ConnectResult.offline;
    }
    store.setCloudCode(clean);
    unawaited(sync());
    for (final b in store.screenshotsToUpload) {
      store.uploadScreenshot?.call(b);
    }
    return ConnectResult.connected;
  }
}
