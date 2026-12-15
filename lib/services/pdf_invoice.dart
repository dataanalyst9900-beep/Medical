import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../brand.dart';
import '../models/bill.dart';
import '../models/settings.dart';
import '../util/format.dart';
import 'whatsapp_share.dart';

/// Builds a clean printable bill (sized for an 80 mm receipt roll by default).
class PdfInvoice {
  static Future<Uint8List> build(Bill bill, ClinicSettings s, {PdfPageFormat format = PdfPageFormat.roll80}) async {
    final c = s.currency;
    final doc = pw.Document(title: 'Bill ${bill.number}');
    final logo = pw.MemoryImage((await rootBundle.load(Brand.logoFull)).buffer.asUint8List());
    final teal = PdfColor.fromInt(0xFF0B7A6D);
    final grey = PdfColor.fromInt(0xFF596663);
    pw.Widget row(String a, String b, {bool bold = false, PdfColor? color}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2),
          child: pw.Row(children: [
            pw.Expanded(child: pw.Text(a, style: pw.TextStyle(fontWeight: bold ? pw.FontWeight.bold : null, color: color))),
            pw.Text(b, style: pw.TextStyle(fontWeight: bold ? pw.FontWeight.bold : null, color: color)),
          ]),
        );
    doc.addPage(pw.Page(
      pageFormat: format.copyWith(marginLeft: 14, marginRight: 14, marginTop: 16, marginBottom: 16),
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Center(child: pw.Image(logo, width: 64, height: 64)),
        pw.SizedBox(height: 4),
        pw.Text(s.displayName, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: teal)),
        pw.Text(Brand.tagline, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 8, color: grey)),
        if (s.address.trim().isNotEmpty) pw.Text(s.address, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 8, color: grey)),
        if (s.phone.trim().isNotEmpty) pw.Text(s.phone, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 8, color: grey)),
        pw.SizedBox(height: 8),
        pw.Divider(color: grey, thickness: 0.4),
        row('Bill #${bill.number}', fullDate(bill.createdAt)),
        row('Patient', bill.displayPatient),
        if (bill.customerPhone.trim().isNotEmpty) row('Phone', bill.customerPhone.trim()),
        pw.Divider(color: grey, thickness: 0.4),
        for (final l in bill.lines) ...[
          pw.Text(l.name, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          row(l.showsUnitPrice ? '  ${l.quantityLabel} x ${money(l.unitPrice, c)}' : '  ${l.quantityLabel}', money(l.amount, c)),
        ],
        pw.Divider(color: grey, thickness: 0.4),
        if (bill.hasExtras) row('Medicines', money(bill.medicinesTotal, c)),
        if (bill.doctorFee > 0) row("Doctor's fee", money(bill.doctorFee, c)),
        if (bill.otherCharges > 0) row('Other charges', money(bill.otherCharges, c)),
        if (bill.discount > 0) row('Discount', '- ${money(bill.discount, c)}'),
        pw.SizedBox(height: 4),
        pw.DefaultTextStyle(style: const pw.TextStyle(fontSize: 13), child: row('Grand total', money(bill.total, c), bold: true, color: teal)),
        pw.SizedBox(height: 10),
        pw.Text('Thank you. Get well soon!', textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 9, color: grey)),
      ]),
    ));
    return doc.save();
  }

  /// Sends the bill. With a customer number, WhatsApp opens straight in their
  /// chat with the PDF attached; otherwise the phone's share menu opens.
  static Future<void> share(Bill bill, ClinicSettings s) async {
    final pdf = await build(bill, s, format: PdfPageFormat.a5);
    final name = 'Bill-${bill.number}.pdf';
    final phone = whatsappNumber(bill.customerPhone);
    if (phone != null) {
      final message = 'Your bill from ${s.displayName}: Bill #${bill.number}, total ${money(bill.total, s.currency)}.';
      if (await WhatsAppShare.sendPdf(pdf, name, phone, message)) return;
    }
    await Printing.sharePdf(bytes: pdf, filename: name);
  }
}
