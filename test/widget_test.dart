import 'package:clinic_billing/data/app_store.dart';
import 'package:clinic_billing/main.dart';
import 'package:clinic_billing/models/medicine.dart';
import 'package:clinic_billing/services/whatsapp_share.dart';
import 'package:clinic_billing/util/format.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppStore> freshStore({bool onboarded = true, bool samples = true}) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  if (onboarded) store.finishOnboarding(clinicName: 'Test Clinic', withSamples: samples);
  return store;
}

void main() {
  group('prices', () {
    test('pack price becomes a per-piece price', () {
      final m = Medicine(id: '1', name: 'Paracetamol', form: MedicineForm.tablet, packPrice: 250, unitsPerPack: 100);
      expect(m.unitPrice, 2.5);
      expect(money(m.unitPrice * 10, 'Rs'), 'Rs 25');
      expect(money(2.5, 'Rs'), 'Rs 2.50');
      expect(money(12345, 'Rs'), 'Rs 12,345');
    });

    test('a bill adds medicines, fee and discount, never below zero', () async {
      final store = await freshStore();
      final para = store.searchMedicines('para').first;
      store.addToDraft(para, 10);
      store.addToDraft(para, 4); // same medicine again merges into one line
      expect(store.draft.lines, hasLength(1));
      expect(store.draft.lines.first.quantity, 14);
      store.updateDraftExtras(doctorFee: 500, discount: 35);
      expect(store.draft.total, 14 * 2.5 + 500 - 35);
      store.updateDraftExtras(discount: 99999);
      expect(store.draft.total, 0);
    });

    test('generating saves the bill, numbers it and clears the draft', () async {
      final store = await freshStore();
      final first = store.settings.nextBillNumber;
      store.addToDraft(store.medicines.first, 2);
      final bill = store.generateBill();
      expect(bill.number, first);
      expect(store.settings.nextBillNumber, first + 1);
      expect(store.bills.first.id, bill.id);
      expect(store.draft.isEmpty, isTrue);
    });

    test('deleting a bill can be undone', () async {
      final store = await freshStore();
      store.addToDraft(store.medicines.first, 1);
      final bill = store.generateBill();
      final undo = store.deleteBill(bill);
      expect(store.bills, isEmpty);
      undo();
      expect(store.bills.single.id, bill.id);
    });

    test('other items like an ultrasound can be added and a bill edited', () async {
      final store = await freshStore();
      store.addToDraft(store.medicines.first, 2);
      store.addCustomItem('Ultrasound', 1500);
      expect(store.draft.lines, hasLength(2));
      expect(store.draft.lines.last.isCustom, isTrue);
      store.updateDraftExtras(customerPhone: '0300 1234567');
      final bill = store.generateBill();
      final next = store.settings.nextBillNumber;
      store.startEditing(bill);
      expect(store.draft.isEditing, isTrue);
      expect(store.draft.customerPhone, '0300 1234567');
      store.removeLine(store.draft.lines.first.medicineId);
      final edited = store.generateBill();
      expect(edited.id, bill.id);
      expect(edited.number, bill.number);
      expect(edited.total, 1500);
      expect(edited.editedAt, isNotNull);
      expect(store.bills, hasLength(1));
      expect(store.settings.nextBillNumber, next);
      expect(store.draft.isEditing, isFalse);
    });

    test('a bill asking for more than the stock is flagged, however the quantity was raised', () async {
      final store = await freshStore(samples: false);
      final m = store.addMedicine(name: 'panadol', form: MedicineForm.tablet, packPrice: 100, unitsPerPack: 10, stock: 5);
      final untracked = store.addMedicine(name: 'Brufen', form: MedicineForm.tablet, packPrice: 100, unitsPerPack: 10);
      expect(m.name, 'PANADOL'); // names are always in capitals
      store.addToDraft(m, 3);
      store.addToDraft(untracked, 500);
      expect(store.stockShortages(), isEmpty);
      store.setLineQuantity(m.id, 8); // raised with + or by typing
      expect(store.stockShortages(), {m.id: 'Only 5 tablets in stock'});
      store.setLineQuantity(m.id, 5);
      expect(store.stockShortages(), isEmpty);
    });

    test('stock goes down with bills and comes back on delete', () async {
      final store = await freshStore(samples: false);
      final m = store.addMedicine(name: 'Panadol', form: MedicineForm.tablet, packPrice: 100, unitsPerPack: 10, stock: 25);
      expect(m.stockLabel(), '2 boxes + 5 tablets left');
      store.addToDraft(m, 20);
      expect(store.stockAfter(m, 10), -5); // more than is left: the app warns
      final bill = store.generateBill();
      expect(store.medicineById(m.id)!.stock, 5);
      store.startEditing(bill);
      expect(store.stockAfter(store.medicineById(m.id)!, 0), 5); // this bill's 20 counted back in, minus the 20 in the draft
      store.setLineQuantity(m.id, 10);
      store.generateBill();
      expect(store.medicineById(m.id)!.stock, 15);
      final undo = store.deleteBill(store.bills.first);
      expect(store.medicineById(m.id)!.stock, 25);
      undo();
      expect(store.medicineById(m.id)!.stock, 15);
    });

    test('bills from other phones are announced, but not on the first sync', () async {
      final store = await freshStore();
      final heard = <int>[];
      store.onNewRemoteBills = (b) => heard.addAll(b.map((x) => x.number));
      Map<String, dynamic> remote(String id, int n) => {
        'id': id,
        'deleted': false,
        'data': {'id': id, 'number': n, 'createdAt': DateTime.now().toIso8601String(), 'lines': <Object>[]},
      };
      store.applyRemote([remote('a', 2001)], 5); // first sync: old bills come in quietly
      expect(heard, isEmpty);
      store.applyRemote([remote('b', 2002), remote('a', 2001)], 7);
      expect(heard, [2002]);
      expect(store.settings.nextBillNumber, 2003);
    });

    test('phone numbers become WhatsApp numbers', () {
      expect(whatsappNumber('0300 1234567'), '923001234567');
      expect(whatsappNumber('+92 300-1234567'), '923001234567');
      expect(whatsappNumber('3001234567'), '923001234567');
      expect(whatsappNumber(''), isNull);
      expect(whatsappNumber('12'), isNull);
    });

    test('backup round-trips', () async {
      final store = await freshStore();
      store.addToDraft(store.medicines.first, 3);
      store.generateBill();
      final data = store.exportData();
      final other = await freshStore(samples: false);
      other.importData(Map<String, dynamic>.from(data));
      expect(other.bills, hasLength(1));
      expect(other.medicines.length, store.medicines.length);
      expect(() => other.importData({'app': 'something-else'}), throwsFormatException);
    });
  });

  testWidgets('first launch shows a friendly welcome', (tester) async {
    final store = await freshStore(onboarded: false);
    await tester.pumpWidget(ClinicBillingApp(store: store));
    expect(find.text('Welcome'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Add your first medicine'), findsOneWidget);
    await tester.tap(find.text('Try with sample medicines'));
    await tester.pumpAndSettle();
    expect(find.text('New bill'), findsOneWidget);
    expect(find.text('TODAY'), findsOneWidget);
  });

  testWidgets('a bill is made in three steps: medicines, fees, patient', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = await freshStore();
    await tester.pumpWidget(ClinicBillingApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('New bill'));
    await tester.pumpAndSettle();
    expect(find.text('No medicines on this bill'), findsOneWidget);

    // Step 1: the drop-down shows matches; Add puts it straight on the bill.
    await tester.enterText(find.byType(TextField).first, 'para');
    await tester.pumpAndSettle();
    expect(find.text('PARACETAMOL 500 MG'), findsOneWidget);
    await tester.tap(find.text('Add').first);
    await tester.pumpAndSettle();
    expect(store.draft.lines.single.name, 'PARACETAMOL 500 MG');
    await tester.tap(find.byTooltip('One more'));
    await tester.pumpAndSettle();
    expect(store.draft.lines.single.quantity, 11);

    // A medicine that is not in the list can be saved and added right there.
    await tester.enterText(find.byType(TextField).first, 'Folic Acid');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add "FOLIC ACID" as a new medicine'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), '300');
    await tester.enterText(find.byType(TextField).at(2), '30');
    await tester.ensureVisible(find.text('Save & add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save & add'));
    await tester.pumpAndSettle();
    expect(store.draft.lines.last.name, 'FOLIC ACID');
    expect(store.draft.lines.last.unitPrice, 10);

    // Step 2: doctor's fee.
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text("Doctor's fee & charges"), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('doctorFee')), '800');
    await tester.pumpAndSettle();
    expect(store.draft.doctorFee, 800);

    // Step 3: patient, then create.
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Walk-in patient'), 'Sara');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create bill'));
    await tester.pumpAndSettle();
    expect(find.text('Bill saved successfully'), findsOneWidget);
    expect(find.text('Save PDF'), findsOneWidget);
    expect(store.bills.single.total, 11 * 2.5 + 10 + 800);
    expect(store.bills.single.patientName, 'Sara');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a bill can be only a doctor\'s fee', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = await freshStore();
    await tester.pumpWidget(ClinicBillingApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New bill'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Add a medicine, a fee or a charge first'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rs 1,000'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create bill'));
    await tester.pumpAndSettle();
    expect(store.bills.single.total, 1000);
    expect(store.bills.single.lines, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
