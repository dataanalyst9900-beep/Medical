import 'dart:async';
import 'dart:math';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/bill.dart';
import '../models/medicine.dart';
import '../models/settings.dart';
import 'cloud_config.dart';
import 'sample_medicines.dart';

/// Holds everything the app knows and saves it on the phone after each change.
class AppStore extends ChangeNotifier {
  AppStore(this._prefs) {
    _load();
  }

  final SharedPreferences _prefs;
  static const _kMedicines = 'medicines.v1';
  static const _kBills = 'bills.v1';
  static const _kSettings = 'settings.v1';
  static const _kDraft = 'draft.v1';
  static const _kLastQty = 'lastQty.v1';
  static const _kCloud = 'cloud.v1';
  static const _kDevice = 'device.v1';
  static const _kLiveAlerts = 'liveAlerts.v1';

  /// Tells this phone apart from the clinic's other phones, so it is not
  /// alerted about the bills it made itself.
  late final String deviceId = _prefs.getString(_kDevice) ?? _newDeviceId();

  String _newDeviceId() {
    final r = Random.secure();
    final id = List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
    unawaited(_prefs.setString(_kDevice, id));
    return id;
  }

  /// "New bill alerts": other phones' bills show as notifications.
  bool get liveAlerts => _prefs.getBool(_kLiveAlerts) ?? true;
  void setLiveAlerts(bool on) {
    unawaited(_prefs.setBool(_kLiveAlerts, on));
    notifyListeners();
  }

  List<Medicine> medicines = [];
  List<Bill> bills = []; // newest first
  ClinicSettings settings = ClinicSettings();
  DraftBill draft = DraftBill();
  Map<String, int> lastQuantity = {};

  /// Set by the updater when a newer version has been downloaded.
  UpdateInfo? update;

  /// Lets screens ask the updater to install or check now.
  Future<void> Function()? installUpdate;
  Future<bool> Function()? checkForUpdate;

  String get currency => settings.currency;

  // ---------- loading & saving ----------

  void _load() {
    try {
      final m = _prefs.getString(_kMedicines);
      if (m != null) {
        medicines = (jsonDecode(m) as List).map((e) => Medicine.fromJson(Map<String, dynamic>.from(e as Map))).toList();
        // Medicine names are always in capitals (older versions kept them as typed).
        if (medicines.any((x) => x.name != x.name.toUpperCase())) {
          medicines = [for (final x in medicines) x.copyWith(name: x.name.toUpperCase())];
          unawaited(_save(medicines: true));
        }
      }
      final b = _prefs.getString(_kBills);
      if (b != null) {
        bills = (jsonDecode(b) as List).map((e) => Bill.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      }
      final s = _prefs.getString(_kSettings);
      if (s != null) settings = ClinicSettings.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map));
      final d = _prefs.getString(_kDraft);
      if (d != null) draft = DraftBill.fromJson(Map<String, dynamic>.from(jsonDecode(d) as Map));
      final q = _prefs.getString(_kLastQty);
      if (q != null) lastQuantity = Map<String, int>.from(jsonDecode(q) as Map);
      final c = _prefs.getString(_kCloud);
      if (c != null) {
        final j = Map<String, dynamic>.from(jsonDecode(c) as Map);
        cloudCode = (j['code'] as String?) ?? '';
        syncCursor = ((j['cursor'] as num?) ?? 0).toInt();
        pendingSync = {...((j['pending'] as List?) ?? const []).cast<String>()};
        final at = j['lastSyncAt'] as String?;
        lastSyncAt = at == null ? null : DateTime.tryParse(at);
        medCursor = ((j['medCursor'] as num?) ?? 0).toInt();
        // Phones from before medicine sharing send their whole list once.
        pendingMedSync = j.containsKey('medPending')
            ? {...((j['medPending'] as List?) ?? const []).cast<String>()}
            : (cloudCode.isEmpty ? <String>{} : medicines.map((m) => m.id).toSet());
      }
      _medSeen = _medicineSnapshot();
      CloudConfig.code = cloudCode;
    } catch (_) {
      // A damaged save should never block billing; start clean instead.
    }
  }

  Future<void> _save({bool medicines = false, bool bills = false, bool settings = false, bool draft = false, bool cloud = false}) async {
    if (cloud) {
      await _prefs.setString(
        _kCloud,
        jsonEncode({
          'code': cloudCode,
          'cursor': syncCursor,
          'pending': pendingSync.toList(),
          'lastSyncAt': lastSyncAt?.toIso8601String(),
          'medCursor': medCursor,
          'medPending': pendingMedSync.toList(),
        }),
      );
    }
    if (medicines) await _prefs.setString(_kMedicines, jsonEncode(this.medicines.map((e) => e.toJson()).toList()));
    if (bills) await _prefs.setString(_kBills, jsonEncode(this.bills.map((e) => e.toJson()).toList()));
    if (settings) await _prefs.setString(_kSettings, jsonEncode(this.settings.toJson()));
    if (draft) {
      await _prefs.setString(_kDraft, jsonEncode(this.draft.toJson()));
      await _prefs.setString(_kLastQty, jsonEncode(lastQuantity));
    }
  }

  void _changed({bool medicines = false, bool bills = false, bool settings = false, bool draft = false, bool cloud = false}) {
    if (medicines && _trackMedicineChanges()) cloud = true;
    notifyListeners();
    unawaited(_save(medicines: medicines, bills: bills, settings: settings, draft: draft, cloud: cloud));
  }

  // ---------- sharing the medicine list with the clinic's other phones ----------

  /// How far this phone has read the shared list of medicine changes.
  int medCursor = 0;

  /// Medicines added, changed or deleted here that the other phones don't have yet.
  Set<String> pendingMedSync = {};

  /// Each medicine as this phone last knew it, to spot what changed.
  Map<String, String> _medSeen = {};

  Map<String, String> _medicineSnapshot() => {for (final m in medicines) m.id: jsonEncode(m.toJson())};

  /// Marks every medicine that changed since last time (whatever changed it)
  /// to be sent. Returns true when something was marked.
  bool _trackMedicineChanges() {
    final now = _medicineSnapshot();
    var marked = false;
    if (cloudCode.isNotEmpty) {
      final changed = {
        for (final e in now.entries)
          if (_medSeen[e.key] != e.value) e.key,
        for (final id in _medSeen.keys)
          if (!now.containsKey(id)) id,
      };
      if (changed.isNotEmpty) {
        pendingMedSync = {...pendingMedSync, ...changed};
        marked = true;
      }
    }
    _medSeen = now;
    return marked;
  }

  void medicinesPushed(Iterable<String> ids) {
    pendingMedSync = {...pendingMedSync}..removeAll(ids);
    unawaited(_save(cloud: true));
  }

  /// Takes in medicines added, changed or deleted on other phones.
  void applyRemoteMedicines(List<Map<String, dynamic>> changes, int cursor) {
    final list = List.of(medicines);
    for (final c in changes) {
      final id = c['id'] as String?;
      if (id == null || pendingMedSync.contains(id)) continue; // this phone's newer change wins
      final at = list.indexWhere((m) => m.id == id);
      if (c['deleted'] == true || c['data'] == null) {
        if (at >= 0) list.removeAt(at);
        continue;
      }
      final remote = Medicine.fromJson(Map<String, dynamic>.from(c['data'] as Map));
      if (at >= 0) {
        list[at] = remote;
      } else {
        list.add(remote);
      }
    }
    medicines = list;
    medCursor = cursor;
    _medSeen = _medicineSnapshot(); // arrived from the cloud: nothing to send back
    notifyListeners();
    unawaited(_save(medicines: true, cloud: true));
  }

  // ---------- the clinic's own medicine list ----------

  static const _kCatalog = 'catalog.v1';

  /// Adds the clinic's medicine list once per phone, and clears the example
  /// medicines nobody has billed. Every phone gives the list the same ids, so
  /// sharing never makes doubles.
  void importCatalog(List<Medicine> catalog) {
    if (_prefs.getBool(_kCatalog) ?? false) return;
    final used = {for (final b in bills) ...b.lines.map((l) => l.medicineId)};
    final kept = medicines.where((m) => !m.id.startsWith('sample-') || used.contains(m.id)).toList();
    final names = kept.map((m) => m.name.toUpperCase()).toSet();
    final ids = kept.map((m) => m.id).toSet();
    medicines = [...kept, ...catalog.where((m) => !names.contains(m.name.toUpperCase()) && !ids.contains(m.id))];
    unawaited(_prefs.setBool(_kCatalog, true));
    _changed(medicines: true);
  }

  // ---------- sharing bills with the clinic's other phones ----------

  /// The clinic code typed on this phone; empty when not connected.
  String cloudCode = '';

  /// How far this phone has read the shared list of bill changes.
  int syncCursor = 0;

  /// Bills changed here that the other phones have not received yet.
  Set<String> pendingSync = {};
  DateTime? lastSyncAt;

  /// Set by the sync service.
  Future<bool> Function()? syncNow;
  Future<ConnectResult> Function(String code)? connectCloud;

  bool get cloudConnected => CloudConfig.available && cloudCode.isNotEmpty;

  void _markForSync(Iterable<String> ids) {
    if (cloudCode.isEmpty) return;
    pendingSync = {...pendingSync, ...ids};
    unawaited(_save(cloud: true));
  }

  /// Connects this phone; everything already here is shared, and everything
  /// shared is fetched.
  void setCloudCode(String code) {
    cloudCode = code.trim();
    CloudConfig.code = cloudCode;
    syncCursor = 0;
    pendingSync = cloudCode.isEmpty ? {} : bills.map((b) => b.id).toSet();
    medCursor = 0;
    pendingMedSync = cloudCode.isEmpty ? {} : medicines.map((m) => m.id).toSet();
    lastSyncAt = null;
    _changed(cloud: true);
  }

  /// The other phones now have these bills. [renumbered] holds bills that got
  /// a new number because another phone used the same one first.
  void syncPushed(Iterable<String> ids, Map<String, int> renumbered) {
    pendingSync = {...pendingSync}..removeAll(ids);
    if (renumbered.isNotEmpty) {
      bills = [
        for (final b in bills) renumbered.containsKey(b.id) ? Bill.fromJson({...b.toJson(), 'number': renumbered[b.id]}) : b,
      ];
      _bumpNextNumber();
      _changed(bills: true, settings: true, cloud: true);
    } else {
      unawaited(_save(cloud: true));
    }
  }

  /// Told about bills that just arrived from the clinic's other phones.
  void Function(List<Bill> bills)? onNewRemoteBills;

  /// Takes in bills made, changed or deleted on other phones.
  void applyRemote(List<Map<String, dynamic>> changes, int cursor) {
    var list = List.of(bills);
    // The first sync on a phone brings in old bills; only later ones are news.
    final announce = lastSyncAt != null;
    final arrived = <Bill>[];
    for (final c in changes) {
      final id = c['id'] as String?;
      if (id == null || pendingSync.contains(id)) continue; // this phone's newer change wins
      final at = list.indexWhere((b) => b.id == id);
      if (c['deleted'] == true || c['data'] == null) {
        if (at >= 0) list.removeAt(at);
        continue;
      }
      var remote = Bill.fromJson(Map<String, dynamic>.from(c['data'] as Map));
      final local = at >= 0 ? list[at] : null;
      // Keep this phone's own copy of the screenshot when it is the same one.
      if (local?.paymentScreenshot != null && local!.cloudScreenshot == remote.cloudScreenshot) {
        remote = remote.withScreenshot(local.paymentScreenshot, cloud: remote.cloudScreenshot);
      }
      if (at >= 0) {
        list[at] = remote;
      } else {
        list.add(remote);
        if (announce && DateTime.now().difference(remote.createdAt) < const Duration(days: 1)) arrived.add(remote);
      }
    }
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    bills = list;
    syncCursor = cursor;
    lastSyncAt = DateTime.now();
    _bumpNextNumber();
    _changed(bills: true, settings: true, cloud: true);
    if (arrived.isNotEmpty) onNewRemoteBills?.call(arrived);
  }

  void markSynced() {
    lastSyncAt = DateTime.now();
    _changed(cloud: true);
  }

  void _bumpNextNumber() {
    for (final b in bills) {
      if (b.number >= settings.nextBillNumber) settings.nextBillNumber = b.number + 1;
    }
  }

  // ---------- first launch ----------

  void finishOnboarding({required String clinicName, bool withSamples = false}) {
    settings.clinicName = clinicName.trim();
    settings.onboarded = true;
    if (withSamples && medicines.isEmpty) medicines = sampleMedicines();
    _changed(settings: true, medicines: true);
  }

  void loadSampleMedicines() {
    final existing = medicines.map((m) => m.name.toLowerCase()).toSet();
    medicines = [...medicines, ...sampleMedicines().where((m) => !existing.contains(m.name.toLowerCase()))];
    _changed(medicines: true);
  }

  // ---------- medicines ----------

  List<Medicine> searchMedicines(String query) {
    final q = query.trim().toLowerCase();
    final sorted = List.of(medicines)..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    if (q.isEmpty) return sorted;
    final squashed = q.replaceAll(' ', '');
    final starts = <Medicine>[];
    final contains = <Medicine>[];
    for (final m in sorted) {
      final n = m.name.toLowerCase();
      if (n.startsWith(q)) {
        starts.add(m);
      } else if (n.contains(q) || n.replaceAll(' ', '').contains(squashed)) {
        contains.add(m);
      }
    }
    return [...starts, ...contains];
  }

  bool nameTaken(String name, {String? exceptId}) {
    final n = name.trim().toLowerCase();
    return medicines.any((m) => m.id != exceptId && m.name.trim().toLowerCase() == n);
  }

  Medicine? medicineById(String id) {
    for (final m in medicines) {
      if (m.id == id) return m;
    }
    return null;
  }

  Medicine addMedicine({
    required String name,
    required MedicineForm form,
    required double packPrice,
    required int unitsPerPack,
    int? stock,
  }) {
    final m = Medicine(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim().toUpperCase(),
      form: form,
      packPrice: packPrice,
      unitsPerPack: unitsPerPack < 1 ? 1 : unitsPerPack,
      stock: stock,
    );
    medicines = [...medicines, m];
    _changed(medicines: true);
    return m;
  }

  void updateMedicine(Medicine m) {
    if (m.name != m.name.toUpperCase()) m = m.copyWith(name: m.name.toUpperCase());
    medicines = [for (final x in medicines) x.id == m.id ? m : x];
    _changed(medicines: true);
  }

  /// Returns a function that puts the medicine back (for Undo).
  VoidCallback removeMedicine(Medicine m) {
    final index = medicines.indexWhere((x) => x.id == m.id);
    medicines = medicines.where((x) => x.id != m.id).toList();
    _changed(medicines: true);
    return () {
      final list = List.of(medicines);
      list.insert(index.clamp(0, list.length), m);
      medicines = list;
      _changed(medicines: true);
    };
  }

  // ---------- the bill being made ----------

  /// A medicine always goes on the bill as 1; the accountant raises it with +.
  int suggestedQuantity(Medicine m) => 1;

  // ---------- stock ----------

  /// Pieces of [m] already on the bill being made.
  int quantityInDraft(String medicineId) => draft.lines.where((l) => l.medicineId == medicineId).fold(0, (s, l) => s + l.quantity);

  /// How many would be left if [extra] more went on the bill, or null when the
  /// medicine's stock is not tracked. When editing a bill, the pieces it
  /// already took are counted back in.
  /// What this bill needs of a medicine beyond its stock: a short message for
  /// each line that asks for more than is left, or none when all is fine.
  /// Medicines without a stock count never appear here.
  Map<String, String> stockShortages() {
    final out = <String, String>{};
    for (final l in draft.lines) {
      final m = medicineById(l.medicineId);
      if (m == null) continue;
      final left = stockAfter(m, 0);
      if (left == null || left >= 0) continue;
      final had = left + quantityInDraft(m.id);
      out[m.id] = had <= 0 ? 'Out of stock' : 'Only ${m.stockLabel(had).replaceAll(' left', '')} in stock';
    }
    return out;
  }

  int? stockAfter(Medicine m, int extra) {
    if (!m.tracksStock) return null;
    var available = m.stock!;
    final editing = draft.editingBillId == null ? null : billById(draft.editingBillId!);
    if (editing != null) {
      available += editing.lines.where((l) => l.medicineId == m.id).fold(0, (s, l) => s + l.quantity);
    }
    return available - quantityInDraft(m.id) - extra;
  }

  /// Moves stock by the pieces in [lines]: -1 takes them out, +1 puts them back.
  void _moveStock(Iterable<BillLine> lines, int sign) {
    final change = <String, int>{};
    for (final l in lines) {
      change[l.medicineId] = (change[l.medicineId] ?? 0) + sign * l.quantity;
    }
    var touched = false;
    medicines = [
      for (final m in medicines)
        if (m.tracksStock && change.containsKey(m.id))
          (() {
            touched = true;
            final left = m.stock! + change[m.id]!;
            return m.copyWith(stock: left < 0 ? 0 : left);
          })()
        else
          m,
    ];
    if (touched) unawaited(_save(medicines: true));
  }

  void addToDraft(Medicine m, int qty) {
    final i = draft.lines.indexWhere((l) => l.medicineId == m.id);
    if (i >= 0) {
      draft.lines[i] = draft.lines[i].withQuantity(draft.lines[i].quantity + qty);
    } else {
      draft.lines.add(BillLine(medicineId: m.id, name: m.name, unit: m.unit, quantity: qty, unitPrice: m.unitPrice));
    }
    lastQuantity[m.id] = qty;
    _changed(draft: true);
  }

  void setLineQuantity(String medicineId, int qty) {
    final i = draft.lines.indexWhere((l) => l.medicineId == medicineId);
    if (i < 0 || qty < 1) return;
    draft.lines[i] = draft.lines[i].withQuantity(qty);
    _changed(draft: true);
  }

  void removeLine(String medicineId) {
    draft.lines.removeWhere((l) => l.medicineId == medicineId);
    _changed(draft: true);
  }

  /// Adds something typed straight onto the bill, such as an ultrasound.
  void addCustomItem(String name, double price, {int quantity = 1}) {
    draft.lines.add(
      BillLine(
        medicineId: 'custom-${DateTime.now().microsecondsSinceEpoch}',
        name: name.trim(),
        unit: '',
        quantity: quantity,
        unitPrice: price,
      ),
    );
    _changed(draft: true);
  }

  void updateDraftExtras({String? patientName, String? customerPhone, double? doctorFee, double? otherCharges, double? discount}) {
    if (patientName != null) draft.patientName = patientName;
    if (customerPhone != null) draft.customerPhone = customerPhone;
    if (doctorFee != null) draft.doctorFee = doctorFee;
    if (otherCharges != null) draft.otherCharges = otherCharges;
    if (discount != null) draft.discount = discount;
    _changed(draft: true);
  }

  DraftBill snapshotDraft() => draft.copy();

  void restoreDraft(DraftBill d) {
    draft = d;
    _changed(draft: true);
  }

  void clearDraft() {
    draft = DraftBill();
    _changed(draft: true);
  }

  /// Opens a saved bill on the New Bill screen so it can be changed.
  /// Whatever was being typed before is kept so it can come back on Cancel.
  DraftBill startEditing(Bill bill) {
    final before = draft.copy();
    draft = DraftBill(
      lines: List.of(bill.lines),
      patientName: bill.patientName,
      customerPhone: bill.customerPhone,
      doctorFee: bill.doctorFee,
      otherCharges: bill.otherCharges,
      discount: bill.discount,
      editingBillId: bill.id,
      editingBillNumber: bill.number,
    );
    _changed(draft: true);
    return before;
  }

  Bill generateBill() {
    final ceiling = draft.medicinesTotal + draft.doctorFee + draft.otherCharges;
    final discount = draft.discount > ceiling ? ceiling : draft.discount;
    final original = draft.editingBillId == null ? null : billById(draft.editingBillId!);
    Bill bill;
    if (original != null) {
      bill = Bill(
        id: original.id,
        number: original.number,
        createdAt: original.createdAt,
        lines: List.of(draft.lines),
        patientName: draft.patientName.trim(),
        customerPhone: draft.customerPhone.trim(),
        doctorFee: draft.doctorFee,
        otherCharges: draft.otherCharges,
        discount: discount,
        paymentScreenshot: original.paymentScreenshot,
        cloudScreenshot: original.cloudScreenshot,
        editedAt: DateTime.now(),
      );
      bills = [for (final b in bills) b.id == bill.id ? bill : b];
      _moveStock(original.lines, 1);
      _moveStock(bill.lines, -1);
    } else {
      bill = Bill(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        number: settings.nextBillNumber,
        createdAt: DateTime.now(),
        lines: List.of(draft.lines),
        patientName: draft.patientName.trim(),
        customerPhone: draft.customerPhone.trim(),
        doctorFee: draft.doctorFee,
        otherCharges: draft.otherCharges,
        discount: discount,
      );
      settings.nextBillNumber += 1;
      bills = [bill, ...bills];
      _moveStock(bill.lines, -1);
    }
    draft = DraftBill();
    _markForSync([bill.id]);
    _changed(bills: true, settings: true, draft: true);
    return bill;
  }

  // ---------- moving between sections ----------

  /// The bottom section to show (0 New Bill, 1 Medicines, 2 Bills, 3 Overview).
  final tab = ValueNotifier<int>(0);
  void requestTab(int i) => tab.value = i;

  // ---------- saved bills ----------

  Bill? billById(String id) {
    for (final b in bills) {
      if (b.id == id) return b;
    }
    return null;
  }

  void setScreenshot(String billId, String? path, {String? cloud}) {
    bills = [for (final b in bills) b.id == billId ? b.withScreenshot(path, cloud: cloud) : b];
    _markForSync([billId]);
    _changed(bills: true);
  }

  void setCloudScreenshot(String billId, String? cloud) {
    bills = [for (final b in bills) b.id == billId ? b.withCloud(cloud) : b];
    _markForSync([billId]);
    _changed(bills: true);
  }

  /// Bills whose screenshot is on the phone but not yet in cloud storage.
  List<Bill> get screenshotsToUpload => bills.where((b) => b.paymentScreenshot != null && b.cloudScreenshot == null).toList();

  /// Lets screens start a cloud upload without knowing how it works.
  void Function(Bill bill)? uploadScreenshot;

  VoidCallback deleteBill(Bill bill) {
    final index = bills.indexWhere((b) => b.id == bill.id);
    bills = bills.where((b) => b.id != bill.id).toList();
    _moveStock(bill.lines, 1);
    _markForSync([bill.id]);
    _changed(bills: true, medicines: true);
    return () {
      _moveStock(bill.lines, -1);
      final list = List.of(bills);
      list.insert(index.clamp(0, list.length), bill);
      bills = list;
      _markForSync([bill.id]);
      _changed(bills: true);
    };
  }

  // ---------- numbers for the Overview ----------

  List<Bill> billsOn(DateTime day) =>
      bills.where((b) => b.createdAt.year == day.year && b.createdAt.month == day.month && b.createdAt.day == day.day).toList();

  double totalOn(DateTime day) => billsOn(day).fold(0, (s, b) => s + b.total);

  double totalSince(DateTime from) => bills.where((b) => !b.createdAt.isBefore(from)).fold(0, (s, b) => s + b.total);

  // ---------- settings ----------

  void updateSettings(void Function(ClinicSettings s) change) {
    change(settings);
    _changed(settings: true);
  }

  bool get backupDue {
    if (!settings.backupReminder || bills.isEmpty) return false;
    final last = settings.lastBackupAt;
    return last == null || DateTime.now().difference(last).inDays >= 7;
  }

  // ---------- backup ----------

  Map<String, dynamic> exportData({Map<String, String>? screenshots}) => {
    'app': 'clinic_billing',
    'version': 1,
    'exportedAt': DateTime.now().toIso8601String(),
    'settings': settings.toJson(),
    'medicines': medicines.map((e) => e.toJson()).toList(),
    'bills': bills.map((e) => e.toJson()).toList(),
    'screenshots': ?screenshots,
  };

  /// Throws [FormatException] with a friendly message when the file is not a backup.
  void importData(Map<String, dynamic> data, {Map<String, String> screenshotPaths = const {}}) {
    if (data['app'] != 'clinic_billing') {
      throw const FormatException('This file is not a backup from this app.');
    }
    final newMeds = (data['medicines'] as List).map((e) => Medicine.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    final newBills = (data['bills'] as List).map((e) {
      final b = Bill.fromJson(Map<String, dynamic>.from(e as Map));
      return screenshotPaths.containsKey(b.id) ? b.withScreenshot(screenshotPaths[b.id], cloud: b.cloudScreenshot) : b;
    }).toList();
    final s = ClinicSettings.fromJson(Map<String, dynamic>.from(data['settings'] as Map));
    medicines = newMeds;
    bills = newBills;
    settings = s..onboarded = true;
    _markForSync(bills.map((b) => b.id));
    _changed(medicines: true, bills: true, settings: true);
  }

  void markBackedUp() {
    settings.lastBackupAt = DateTime.now();
    _changed(settings: true);
  }

  void setUpdate(UpdateInfo? info) {
    update = info;
    notifyListeners();
  }
}

/// A newer version on the release page. Nothing is downloaded or installed
/// until the person taps Update.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    this.notes = '',
    this.needsPermission = false,
    this.progress,
    this.installing = false,
    this.failed = false,
  });
  final String version;
  final String notes;

  /// Android's "Install unknown apps" switch is off for this app.
  final bool needsPermission;

  /// 0..1 while the new version downloads; null otherwise.
  final double? progress;

  /// Handed to Android; the app closes and opens again in a few seconds.
  final bool installing;

  /// The last try did not finish (no internet, or Android said no).
  final bool failed;

  bool get busy => progress != null || installing;

  UpdateInfo copyWith({bool? needsPermission, double? progress, bool clearProgress = false, bool? installing, bool? failed}) => UpdateInfo(
    version: version,
    notes: notes,
    needsPermission: needsPermission ?? this.needsPermission,
    progress: clearProgress ? null : (progress ?? this.progress),
    installing: installing ?? this.installing,
    failed: failed ?? this.failed,
  );
}

/// Gives every screen access to the store and rebuilds it on changes.
class StoreScope extends InheritedNotifier<AppStore> {
  const StoreScope({super.key, required AppStore store, required super.child}) : super(notifier: store);

  static AppStore of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
  static AppStore read(BuildContext context) => context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}

/// The answer when a phone tries to join the clinic's shared storage.
enum ConnectResult { connected, wrongCode, offline, notAvailable }
