import 'dart:io';

import 'package:clinic_billing/models/bill.dart';
import 'package:clinic_billing/models/settings.dart';
import 'package:clinic_billing/services/pdf_invoice.dart';
import 'package:clinic_billing/util/amount_words.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('amounts are written in words', () {
    expect(amountInWords(2270), 'Rupees Two Thousand Two Hundred Seventy Only');
    expect(amountInWords(150000), 'Rupees One Lakh Fifty Thousand Only');
    expect(amountInWords(12.5), 'Rupees Twelve and Fifty Paisa Only');
    expect(amountInWords(0), 'Rupees Zero Only');
  });

  test('builds an A4 invoice', () async {
    final settings = ClinicSettings(clinicName: 'Al-Shamaim Gynaemed Centre', phone: '0300 1234567', address: 'Main Boulevard, Lahore');
    final bill = Bill(
      id: 'b1',
      number: 1001,
      createdAt: DateTime(2026, 12, 15, 14, 20),
      patientName: 'Ayesha Khan',
      customerPhone: '0321 7654321',
      doctorFee: 500,
      discount: 100,
      lines: [
        BillLine(medicineId: 'm1', name: 'Cetirizine 10 mg', unit: 'tablet', quantity: 10, unitPrice: 6),
        BillLine(medicineId: 'm2', name: 'Paracetamol 500 mg', unit: 'tablet', quantity: 10, unitPrice: 2.5),
        BillLine(medicineId: 'm3', name: 'Cough Syrup 120 ml', unit: 'bottle', quantity: 1, unitPrice: 185),
        BillLine(medicineId: 'custom-1', name: 'Ultrasound (obstetric)', unit: '', quantity: 1, unitPrice: 1500),
      ],
    );
    final bytes = await PdfInvoice.build(bill, settings);
    expect(bytes.length, greaterThan(1000));
    final out = Platform.environment['INVOICE_PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });
}
