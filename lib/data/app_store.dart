import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/bill.dart';
import '../models/medicine.dart';
import '../models/settings.dart';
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
  bool updateDismissed = false;

  String get currency => settings.currency;

  // ---------- loading & saving ----------

  void _load() {
    try {
      final m = _prefs.getString(_kMedicines);
      if (m != null) {
        medicines = (jsonDecode(m) as List).map((e) => Medicine.fromJson(Map<String, dynamic>.from(e as Map))).toList();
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
    } catch (_) {
      // A damaged save should never block billing; start clean instead.
    }
  }

  Future<void> _save({bool medicines = false, bool bills = false, bool settings = false, bool draft = false}) async {
    if (medicines) await _prefs.setString(_kMedicines, jsonEncode(this.medicines.map((e) => e.toJson()).toList()));
    if (bills) await _prefs.setString(_kBills, jsonEncode(this.bills.map((e) => e.toJson()).toList()));
    if (settings) await _prefs.setString(_kSettings, jsonEncode(this.settings.toJson()));
    if (draft) {
      await _prefs.setString(_kDraft, jsonEncode(this.draft.toJson()));
      await _prefs.setString(_kLastQty, jsonEncode(lastQuantity));
    }
  }

  void _changed({bool medicines = false, bool bills = false, bool settings = false, bool draft = false}) {
    notifyListeners();
    unawaited(_save(medicines: medicines, bills: bills, settings: settings, draft: draft));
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

  Medicine addMedicine({required String name, required MedicineForm form, required double packPrice, required int unitsPerPack}) {
    final m = Medicine(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim(),
      form: form,
      packPrice: packPrice,
      unitsPerPack: unitsPerPack < 1 ? 1 : unitsPerPack,
    );
    medicines = [...medicines, m];
    _changed(medicines: true);
    return m;
  }

  void updateMedicine(Medicine m) {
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

  int suggestedQuantity(Medicine m) => lastQuantity[m.id] ?? m.form.suggestedQty;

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

  void updateDraftExtras({String? patientName, double? doctorFee, double? otherCharges, double? discount}) {
    if (patientName != null) draft.patientName = patientName;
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

  Bill generateBill() {
    final bill = Bill(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      number: settings.nextBillNumber,
      createdAt: DateTime.now(),
      lines: List.of(draft.lines),
      patientName: draft.patientName.trim(),
      doctorFee: draft.doctorFee,
      otherCharges: draft.otherCharges,
      discount: draft.discount > draft.medicinesTotal + draft.doctorFee + draft.otherCharges
          ? draft.medicinesTotal + draft.doctorFee + draft.otherCharges
          : draft.discount,
    );
    settings.nextBillNumber += 1;
    bills = [bill, ...bills];
    draft = DraftBill();
    _changed(bills: true, settings: true, draft: true);
    return bill;
  }

  // ---------- saved bills ----------

  Bill? billById(String id) {
    for (final b in bills) {
      if (b.id == id) return b;
    }
    return null;
  }

  void setScreenshot(String billId, String? path) {
    bills = [for (final b in bills) b.id == billId ? b.withScreenshot(path) : b];
    _changed(bills: true);
  }

  VoidCallback deleteBill(Bill bill) {
    final index = bills.indexWhere((b) => b.id == bill.id);
    bills = bills.where((b) => b.id != bill.id).toList();
    _changed(bills: true);
    return () {
      final list = List.of(bills);
      list.insert(index.clamp(0, list.length), bill);
      bills = list;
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
      return screenshotPaths.containsKey(b.id) ? b.withScreenshot(screenshotPaths[b.id]) : b;
    }).toList();
    final s = ClinicSettings.fromJson(Map<String, dynamic>.from(data['settings'] as Map));
    medicines = newMeds;
    bills = newBills;
    settings = s..onboarded = true;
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

  void dismissUpdate() {
    updateDismissed = true;
    notifyListeners();
  }
}

/// A downloaded update. It installs by itself; the two flags are only set when
/// Android needs the person once (first update, or older Android versions).
class UpdateInfo {
  const UpdateInfo({required this.version, this.notes = '', this.needsPermission = false, this.needsTap = false});
  final String version;
  final String notes;
  final bool needsPermission;
  final bool needsTap;

  bool get needsPerson => needsPermission || needsTap;

  UpdateInfo copyWith({bool? needsPermission, bool? needsTap}) => UpdateInfo(
        version: version,
        notes: notes,
        needsPermission: needsPermission ?? this.needsPermission,
        needsTap: needsTap ?? this.needsTap,
      );
}

/// Gives every screen access to the store and rebuilds it on changes.
class StoreScope extends InheritedNotifier<AppStore> {
  const StoreScope({super.key, required AppStore store, required super.child}) : super(notifier: store);

  static AppStore of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
  static AppStore read(BuildContext context) => context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
