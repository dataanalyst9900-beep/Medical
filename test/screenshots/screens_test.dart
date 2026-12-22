// Renders every screen at real phone sizes with the real fonts, so the design
// can be reviewed (and layout overflows caught) without a device.
//
//   flutter test test/screenshots --update-goldens
//
// Images are written to test/screenshots/goldens/<size>/.
@Tags(['screenshots'])
library;

import 'dart:io';

import 'package:clinic_billing/brand.dart';
import 'package:clinic_billing/data/app_store.dart';
import 'package:clinic_billing/data/clinic_catalog.dart';
import 'package:clinic_billing/main.dart';
import 'package:clinic_billing/models/bill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

// (screen size in dp, system text size). The last one is a small phone with
// the phone's font size turned up, as many first-time users have it.
const sizes = {
  'normal_412x915': (Size(412, 915), 1.0),
  'small_360x640': (Size(360, 640), 1.0),
  'small_360x640_large_text': (Size(360, 640), 1.3),
};

Future<void> _loadFonts() async {
  final figtree = FontLoader('Figtree');
  for (final w in [400, 500, 600, 700, 800]) {
    figtree.addFont(rootBundle.load('assets/fonts/Figtree-$w.ttf'));
  }
  await figtree.load();
  final root = Platform.environment['FLUTTER_ROOT'] ?? '/opt/fl/flutter';
  final iconFile = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final icons = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(iconFile.readAsBytesSync())));
    await icons.load();
  }
}

Future<AppStore> _store({bool onboarded = true, bool medicines = true, bool history = true}) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  if (!onboarded) return store;
  store.finishOnboarding(clinicName: 'Al-Shamaim Gynaemed Centre', withSamples: medicines);
  store.updateSettings((s) {
    s.address = 'Main Boulevard, Lahore';
    s.phone = '0300 1234567';
  });
  // Some medicines track stock: Cetirizine is running low, Paracetamol has plenty.
  for (final m in List.of(store.medicines)) {
    if (m.name.startsWith('CETIRIZINE')) store.updateMedicine(m.copyWith(stock: 8));
    if (m.name.startsWith('PARACETAMOL')) store.updateMedicine(m.copyWith(stock: 240));
  }
  if (medicines && history) {
    final now = DateTime.now();
    final m = store.medicines;
    BillLine line(int i, int q) => BillLine(medicineId: m[i].id, name: m[i].name, unit: m[i].unit, quantity: q, unitPrice: m[i].unitPrice);
    Bill bill(int no, DateTime at, List<BillLine> lines, {String patient = '', double fee = 0}) =>
        Bill(id: 'b$no', number: no, createdAt: at, lines: lines, patientName: patient, doctorFee: fee);
    final today = DateTime(now.year, now.month, now.day, 9, 15);
    store.bills = [
      bill(1006, today.add(const Duration(minutes: 70)), [line(0, 10), line(5, 10)]),
      bill(1005, today.add(const Duration(minutes: 40)), [line(1, 20), line(2, 1), line(0, 6)], patient: 'Ayesha Malik', fee: 500),
      bill(1004, today, [line(4, 4)]),
      bill(1003, today.subtract(const Duration(hours: 15)), [line(3, 14), line(6, 10)], patient: 'Bilal Ahmed'),
      bill(1002, today.subtract(const Duration(days: 2)), [line(7, 1), line(0, 10)]),
      bill(1001, today.subtract(const Duration(days: 4)), [line(2, 2)]),
    ];
    store.settings.nextBillNumber = 1007;
  }
  return store;
}

void main() {
  setUpAll(() async {
    PackageInfo.setMockInitialValues(
      appName: 'Al-Shamaim',
      packageName: 'com.alshamaim.billing',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    await _loadFonts();
  });

  for (final entry in sizes.entries) {
    final dir = entry.key;
    final (size, textScale) = entry.value;

    group(dir, () {
      final errors = <String>[];

      Future<void> boot(WidgetTester t, AppStore store) async {
        t.view.physicalSize = size * 2;
        t.view.devicePixelRatio = 2;
        t.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await t.pumpWidget(ClinicBillingApp(store: store));
        // Asset images load asynchronously; decode the logos before taking pictures.
        final ctx = t.element(find.byType(MaterialApp));
        await t.runAsync(() async {
          for (final a in [Brand.logoFull, Brand.logoMark]) {
            await precacheImage(AssetImage(a), ctx);
          }
        });
        await t.pumpAndSettle();
      }

      Future<void> shot(WidgetTester t, String name) async {
        await t.pumpAndSettle();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$dir/$name.png'));
        final e = t.takeException();
        if (e != null) errors.add('$dir/$name: $e');
      }

      void keyboard(WidgetTester t, bool open) {
        t.view.viewInsets = open ? FakeViewPadding(bottom: 270 * 2) : FakeViewPadding.zero;
      }

      testWidgets('01 welcome', (t) async {
        await boot(t, await _store(onboarded: false));
        await shot(t, '01_welcome');
        await t.tap(find.text('Continue'));
        await shot(t, '02_welcome_medicines');
      });

      testWidgets('03 home and new bill', (t) async {
        final store = await _store();
        await boot(t, store);
        await shot(t, '03_home');
        await t.tap(find.text('New bill'));
        await t.pumpAndSettle();
        await shot(t, '04_step1_empty');

        await t.tap(find.byType(TextField).first);
        keyboard(t, true);
        await t.enterText(find.byType(TextField).first, 'c');
        await shot(t, '05_step1_dropdown_keyboard');
        await t.tap(find.text('Add').first);
        keyboard(t, false);
        await t.pump();
        FocusManager.instance.primaryFocus?.unfocus();
        await t.pump(const Duration(milliseconds: 300));
        await shot(t, '06_step1_added');
        await t.pump(const Duration(seconds: 6));

        final m = store.medicines;
        store.addToDraft(m.firstWhere((x) => x.name.startsWith('PARACETAMOL')), 10);
        store.addToDraft(m.firstWhere((x) => x.name.startsWith('COUGH')), 1);
        await shot(t, '07_step1_items');

        await t.enterText(find.byType(TextField).first, 'Folic');
        await t.pumpAndSettle();
        await t.tap(find.text('Add "FOLIC" as a new medicine'));
        await shot(t, '07b_step1_new_medicine');
        await t.tap(find.text('Cancel'));
        await t.enterText(find.byType(TextField).first, '');
        FocusManager.instance.primaryFocus?.unfocus();
        await t.pumpAndSettle();

        await t.tap(find.text('Next'));
        await shot(t, '08_step2_fees');
        await t.tap(find.text('Rs 500'));
        await t.pumpAndSettle();
        await t.scrollUntilVisible(find.text('Ultrasound'), 150, scrollable: find.byType(Scrollable).at(1));
        await t.pumpAndSettle();
        await t.tap(find.text('Ultrasound'));
        await t.pumpAndSettle();
        await t.enterText(find.widgetWithText(TextField, 'Price'), '1500');
        FocusManager.instance.primaryFocus?.unfocus();
        await t.pumpAndSettle();
        await t.ensureVisible(find.text('Add charge'));
        await t.pumpAndSettle();
        await t.tap(find.text('Add charge'));
        await shot(t, '08b_step2_filled');

        await t.tap(find.text('Next'));
        await t.pumpAndSettle();
        await t.enterText(find.widgetWithText(TextField, 'Walk-in patient'), 'Ayesha Khan');
        await t.enterText(find.widgetWithText(TextField, '0300 1234567'), '0300 1234567');
        FocusManager.instance.primaryFocus?.unfocus();
        await shot(t, '08c_step3_patient');

        await t.tap(find.text('Create bill'));
        await t.pumpAndSettle();
        await shot(t, '09_bill_saved');
        await t.drag(find.byType(ListView).first, const Offset(0, -600));
        await shot(t, '10_bill_saved_scrolled');
      });

      testWidgets('11 empty catalogue', (t) async {
        await boot(t, await _store(medicines: false));
        await t.tap(find.text('New bill'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField).first, 'Panadol');
        FocusManager.instance.primaryFocus?.unfocus();
        await shot(t, '11_step1_no_medicines');
        await t.tap(find.byTooltip('Close'));
        await t.pumpAndSettle();
        await t.tap(find.text('Medicines'));
        await shot(t, '12_medicines_empty');
      });

      testWidgets('13 medicines', (t) async {
        await boot(t, await _store());
        await t.tap(find.text('Medicines'));
        await shot(t, '13_medicines');
        await t.tap(find.text('Add'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField).at(1), 'Azithromycin 500 mg');
        await t.enterText(find.byType(TextField).at(2), '540');
        await t.enterText(find.byType(TextField).at(3), '6');
        FocusManager.instance.primaryFocus?.unfocus();
        await shot(t, '14_add_medicine');
      });

      testWidgets('15 bills and overview', (t) async {
        final store = await _store();
        store.setUpdate(const UpdateInfo(version: '1.0.12'));
        await boot(t, store);
        await t.tap(find.text('Bills'));
        await shot(t, '15_bills');
        await t.tap(find.text('Bill #1005'));
        await shot(t, '16_bill_details');
        await t.tap(find.text('Edit bill'));
        await t.pumpAndSettle();
        await shot(t, '16b_editing_bill');
        await t.tap(find.byTooltip('Close'));
        await t.pumpAndSettle();
        await t.tap(find.text('Stop editing'));
        await t.pumpAndSettle();
        await t.tap(find.text('Reports'));
        await shot(t, '17_reports');
        await t.scrollUntilVisible(find.text('Export items sold (PDF)'), 150, scrollable: find.byType(Scrollable).first);
        await t.pumpAndSettle();
        await t.tap(find.text('Export items sold (PDF)'));
        await shot(t, '17b_export_items_sold');
        await t.tapAt(const Offset(10, 10));
        await t.pumpAndSettle();
        await t.tap(find.text('Home'));
        await t.tap(find.byTooltip('Settings'));
        await shot(t, '18_settings');
        await t.scrollUntilVisible(
          find.text('Backup & Restore'),
          200,
          scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first,
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Backup & Restore'));
        await shot(t, '19_backup');
      });

      testWidgets('20 clinic medicine list', (t) async {
        final store = await _store(medicines: false);
        store.importCatalog(clinicCatalog());
        await boot(t, store);
        await t.tap(find.text('New bill'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField).first, 'ge');
        FocusManager.instance.primaryFocus?.unfocus();
        await shot(t, '20_clinic_list_search');
        await t.tap(find.text('Add').first);
        await shot(t, '21_ask_pack_size');
      });

      tearDownAll(() {
        if (errors.isNotEmpty) fail('Layout problems:\n${errors.join('\n')}');
      });
    });
  }
}
