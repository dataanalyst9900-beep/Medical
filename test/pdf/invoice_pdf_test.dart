import 'dart:io';

import 'package:clinic_billing/models/bill.dart';
import 'package:clinic_billing/models/settings.dart';
import 'package:clinic_billing/services/pdf_invoice.dart';
import 'package:clinic_billing/services/sales_report_pdf.dart';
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
        BillLine(medicineId: 'm1', name: 'CETIRIZINE 10 MG', unit: 'tablet', quantity: 10, unitPrice: 6),
        BillLine(medicineId: 'm2', name: 'PARACETAMOL 500 MG', unit: 'tablet', quantity: 10, unitPrice: 2.5),
        BillLine(medicineId: 'm3', name: 'COUGH SYRUP 120 ML', unit: 'bottle', quantity: 1, unitPrice: 185),
        BillLine(medicineId: 'custom-1', name: 'Ultrasound (obstetric)', unit: '', quantity: 1, unitPrice: 1500),
      ],
    );
    final bytes = await PdfInvoice.build(bill, settings);
    expect(bytes.length, greaterThan(1000));
    final out = Platform.environment['INVOICE_PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });

  test('builds an items-sold report', () async {
    final settings = ClinicSettings(clinicName: 'Al-Shamaim Gynaemed Centre');
    Bill bill(int n, double fee, List<BillLine> lines) =>
        Bill(id: 'b$n', number: n, createdAt: DateTime(2026, 12, 22, 10 + n), doctorFee: fee, lines: lines);
    final bills = [
      for (var i = 0; i < 30; i++)
        bill(i, i.isEven ? 1000 : 0, [
          BillLine(medicineId: 'cat-gestron', name: 'GESTRON', unit: 'tablet', quantity: 10, unitPrice: 115),
          BillLine(medicineId: 'cat-inj-dexa', name: 'INJ DEXA', unit: 'injection', quantity: 1, unitPrice: 400),
          if (i % 3 == 0) BillLine(medicineId: 'custom-$i', name: 'Ultrasound', unit: '', quantity: 1, unitPrice: 1500),
        ]),
    ];
    final bytes = await SalesReportPdf.build(bills, settings, period: 'December 2026');
    expect(bytes.length, greaterThan(1000));
    final out = Platform.environment['SALES_PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });
}
