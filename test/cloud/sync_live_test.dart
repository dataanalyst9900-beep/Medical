// Two phones syncing through a real local copy of the clinic storage.
// Run with the worker started by `wrangler dev` (see cloudflare/clinic-cloud):
//   flutter test test/cloud --dart-define=CLOUD_URL=http://127.0.0.1:8787 --dart-define=TEST_CLINIC_CODE=<code>
@Tags(['cloud'])
library;

import 'package:clinic_billing/data/app_store.dart';
import 'package:clinic_billing/data/cloud_config.dart';
import 'package:clinic_billing/models/bill.dart';
import 'package:clinic_billing/services/cloud_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

const code = String.fromEnvironment('TEST_CLINIC_CODE');

Future<AppStore> phone() async {
  SharedPreferences.setMockInitialValues({});
  final s = AppStore(await SharedPreferences.getInstance());
  s.finishOnboarding(clinicName: 'Test', withSamples: true);
  return s;
}

void main() {
  test('bills made on one phone appear on the other', () async {
    expect(CloudConfig.available, isTrue, reason: 'pass --dart-define=CLOUD_URL');
    final a = await phone();
    final syncA = CloudSync(a);
    expect(await syncA.connect('wrong'), ConnectResult.wrongCode);

    a.addToDraft(a.medicines.first, 3);
    final first = a.generateBill(); // made before connecting: still shared
    expect(await syncA.connect(code), ConnectResult.connected);
    await syncA.sync();
    expect(a.pendingSync, isEmpty);

    final b = await phone();
    final syncB = CloudSync(b);
    expect(await syncB.connect(code), ConnectResult.connected);
    await syncB.sync();
    expect(b.billById(first.id)?.total, first.total);

    // Both phones make a bill offline with the same number: one is renumbered.
    b.addToDraft(b.medicines.first, 1);
    a.addToDraft(a.medicines[1], 2);
    final fromA = a.generateBill();
    final fromB = b.generateBill();
    expect(fromA.number, fromB.number);
    await syncA.sync();
    await syncB.sync();
    await syncA.sync();
    final numbersA = a.bills.map((x) => x.number).toSet();
    expect(numbersA.length, a.bills.length, reason: 'no duplicate numbers');
    expect(b.bills.map((x) => x.id).toSet(), a.bills.map((x) => x.id).toSet());

    // Edits and deletes travel too.
    a.startEditing(a.billById(first.id)!);
    a.addCustomItem('Ultrasound', 1500);
    final edited = a.generateBill();
    a.deleteBill(a.billById(fromA.id)!);
    await syncA.sync();
    await syncB.sync();
    expect(b.billById(first.id)?.total, edited.total);
    expect(b.billById(fromA.id), isNull);
    expect(b.billById(first.id)?.lines.last.name, 'Ultrasound');
  });
}

