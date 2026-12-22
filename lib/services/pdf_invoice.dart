import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../brand.dart';
import '../models/bill.dart';
import '../models/settings.dart';
import '../util/amount_words.dart';
import '../util/format.dart';
import 'whatsapp_share.dart';

/// A formal A4 invoice: letterhead, patient and invoice details, an itemised
/// table, totals with the amount in words, and an authorisation block, so a
/// patient can submit it for a claim or reimbursement.
class PdfInvoice {
  static const _teal = PdfColor.fromInt(0xFF0B7A6D);
  static const _tealDark = PdfColor.fromInt(0xFF075A50);
  static const _tealSoft = PdfColor.fromInt(0xFFE8F3F1);
  static const _ink = PdfColor.fromInt(0xFF14211F);
  static const _muted = PdfColor.fromInt(0xFF5E6B68);
  static const _line = PdfColor.fromInt(0xFFDCE3E1);
  static const _zebra = PdfColor.fromInt(0xFFF7F9F8);

  static Future<pw.Font> _font(String weight) async => pw.Font.ttf(await rootBundle.load('assets/fonts/Figtree-$weight.ttf'));

  static String invoiceNo(Bill bill) => 'INV-${bill.number}';

  static Future<Uint8List> build(Bill bill, ClinicSettings s, {PdfPageFormat format = PdfPageFormat.a4}) async {
    final c = s.currency;
    final regular = await _font('400');
    final medium = await _font('500');
    final semi = await _font('600');
    final bold = await _font('700');
    final heavy = await _font('800');
    final logo = pw.MemoryImage((await rootBundle.load(Brand.logoFull)).buffer.asUint8List());

    final doc = pw.Document(
      title: 'Invoice ${invoiceNo(bill)}',
      author: s.displayName,
      creator: Brand.appName,
      subject: 'Medical invoice for ${bill.displayPatient}',
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );

    pw.TextStyle st(double size, {pw.Font? font, PdfColor color = _ink, double spacing = 0}) =>
        pw.TextStyle(font: font ?? regular, fontSize: size, color: color, letterSpacing: spacing, lineSpacing: 1.5);

    final date = DateFormat('d MMMM yyyy').format(bill.createdAt);
    final time = DateFormat('h:mm a').format(bill.createdAt);
    final subtotal = bill.medicinesTotal + bill.doctorFee + bill.otherCharges;
    final discount = subtotal - bill.total; // never more than the subtotal

    // ---------- building blocks ----------
    pw.Widget label(String t) => pw.Text(
      t.toUpperCase(),
      style: st(7.5, font: bold, color: _muted, spacing: 0.9),
    );

    pw.Widget kv(String k, String v, {bool strong = false}) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2.2),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 74,
            child: pw.Text(k, style: st(9, color: _muted)),
          ),
          pw.Expanded(
            child: pw.Text(v, style: st(9.5, font: strong ? bold : medium)),
          ),
        ],
      ),
    );

    pw.Widget panel(String title, List<pw.Widget> children) => pw.Container(
      padding: const pw.EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        border: pw.Border.all(color: _line, width: 0.8),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [label(title), pw.SizedBox(height: 6), ...children]),
    );

    // ---------- item rows ----------
    final rows = <List<String>>[];
    var n = 0;
    for (final l in bill.lines) {
      n++;
      final type = l.isCustom || l.unit == 'service' || l.unit.isEmpty ? 'Service' : 'Medicine';
      rows.add(['$n', l.name, type, l.showsUnitPrice ? l.quantityLabel : '${l.quantity}', money(l.unitPrice, c), money(l.amount, c)]);
    }
    if (bill.doctorFee > 0) {
      rows.add(['${++n}', 'Consultation (doctor\'s fee)', 'Service', '1', money(bill.doctorFee, c), money(bill.doctorFee, c)]);
    }
    if (bill.otherCharges > 0) {
      rows.add(['${++n}', 'Other charges', 'Service', '1', money(bill.otherCharges, c), money(bill.otherCharges, c)]);
    }

    const widths = {
      0: pw.FixedColumnWidth(26),
      1: pw.FlexColumnWidth(),
      2: pw.FixedColumnWidth(62),
      3: pw.FixedColumnWidth(70),
      4: pw.FixedColumnWidth(68),
      5: pw.FixedColumnWidth(76),
    };
    const align = [
      pw.Alignment.center,
      pw.Alignment.centerLeft,
      pw.Alignment.centerLeft,
      pw.Alignment.centerRight,
      pw.Alignment.centerRight,
      pw.Alignment.centerRight,
    ];
    const headers = ['#', 'Description', 'Type', 'Qty', 'Unit price', 'Amount'];

    pw.Widget cell(String t, int i, {required bool header}) => pw.Container(
      alignment: align[i],
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: pw.Text(
        t,
        style: header
            ? st(8, font: bold, color: PdfColors.white, spacing: 0.4)
            : st(9.2, font: i == 1 || i == 5 ? semi : regular, color: i == 0 || i == 2 ? _muted : _ink),
      ),
    );

    final table = pw.Table(
      columnWidths: widths,
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _line, width: 0.6),
        bottom: pw.BorderSide(color: _line, width: 0.8),
      ),
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(
            color: _teal,
            borderRadius: pw.BorderRadius.vertical(top: pw.Radius.circular(5)),
          ),
          repeat: true,
          children: [for (var i = 0; i < headers.length; i++) cell(headers[i], i, header: true)],
        ),
        for (var r = 0; r < rows.length; r++)
          pw.TableRow(
            decoration: pw.BoxDecoration(color: r.isOdd ? _zebra : PdfColors.white),
            children: [for (var i = 0; i < rows[r].length; i++) cell(rows[r][i], i, header: false)],
          ),
      ],
    );

    pw.Widget totalRow(String k, String v, {bool grand = false}) => pw.Container(
      padding: pw.EdgeInsets.symmetric(horizontal: 12, vertical: grand ? 9 : 4.5),
      decoration: grand ? const pw.BoxDecoration(color: _teal, borderRadius: pw.BorderRadius.all(pw.Radius.circular(5))) : null,
      child: pw.Row(
        children: [
          pw.Expanded(
            child: pw.Text(
              k,
              style: grand ? st(10.5, font: bold, color: PdfColors.white) : st(9.5, color: _muted),
            ),
          ),
          pw.Text(
            v,
            style: grand ? st(13, font: heavy, color: PdfColors.white) : st(9.5, font: semi),
          ),
        ],
      ),
    );

    final totals = pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Container(
            margin: const pw.EdgeInsets.only(right: 18),
            padding: const pw.EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: pw.BoxDecoration(color: _tealSoft, borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                label('Amount in words'),
                pw.SizedBox(height: 4),
                pw.Text(
                  amountInWords(bill.total),
                  style: st(9.5, font: semi, color: _tealDark),
                ),
              ],
            ),
          ),
        ),
        pw.SizedBox(
          width: 220,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              if (bill.lines.isNotEmpty) totalRow('Items', money(bill.medicinesTotal, c)),
              if (bill.doctorFee + bill.otherCharges > 0) totalRow('Services & fees', money(bill.doctorFee + bill.otherCharges, c)),
              totalRow('Subtotal', money(subtotal, c)),
              if (discount > 0) totalRow('Discount', '- ${money(discount, c)}'),
              pw.SizedBox(height: 6),
              totalRow('Total amount', money(bill.total, c), grand: true),
            ],
          ),
        ),
      ],
    );

    final contact = [if (s.address.trim().isNotEmpty) s.address.trim(), if (s.phone.trim().isNotEmpty) 'Phone: ${s.phone.trim()}'];

    final header = pw.Column(
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Image(logo, width: 62, height: 62),
            pw.SizedBox(width: 14),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    s.displayName,
                    style: st(17, font: heavy, color: _tealDark),
                  ),
                  pw.Text(
                    Brand.tagline,
                    style: st(7.5, font: semi, color: _teal, spacing: 1.1),
                  ),
                  pw.SizedBox(height: 4),
                  for (final line in contact) pw.Text(line, style: st(8.5, color: _muted)),
                ],
              ),
            ),
            pw.SizedBox(width: 12),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  'INVOICE',
                  style: st(24, font: heavy, color: _ink, spacing: 2),
                ),
                pw.Text('Medical bill', style: st(9, color: _muted)),
                pw.SizedBox(height: 6),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: pw.BoxDecoration(color: _tealSoft, borderRadius: pw.BorderRadius.circular(4)),
                  child: pw.Text(
                    invoiceNo(bill),
                    style: st(9.5, font: bold, color: _tealDark),
                  ),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 14),
        pw.Container(height: 2.2, color: _teal),
        pw.Container(height: 0.6, margin: const pw.EdgeInsets.only(top: 1.6), color: _line),
      ],
    );

    final details = pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: panel('Billed to', [
            pw.Text(bill.displayPatient, style: st(12, font: bold)),
            pw.SizedBox(height: 3),
            if (bill.customerPhone.trim().isNotEmpty) kv('Phone', bill.customerPhone.trim()),
          ]),
        ),
        pw.SizedBox(width: 12),
        pw.Expanded(
          child: panel('Invoice details', [
            kv('Invoice no.', invoiceNo(bill), strong: true),
            kv('Date', date),
            kv('Time', time),
            if (bill.editedAt != null)
              kv('Revised', '${DateFormat('d MMM yyyy').format(bill.editedAt!)}, ${DateFormat('h:mm a').format(bill.editedAt!)}'),
          ]),
        ),
      ],
    );

    final signature = pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              label('Notes'),
              pw.SizedBox(height: 4),
              pw.Text(
                'Prices include all items dispensed and services provided at the centre on the date above.',
                style: st(8.5, color: _muted),
              ),
            ],
          ),
        ),
        pw.SizedBox(width: 30),
        pw.SizedBox(
          width: 170,
          child: pw.Column(
            children: [
              pw.SizedBox(height: 34),
              pw.Container(height: 0.8, color: _ink),
              pw.SizedBox(height: 4),
              pw.Text('Authorised signature & stamp', style: st(8.5, font: semi)),
              pw.Text(
                s.displayName,
                style: st(7.5, color: _muted),
                textAlign: pw.TextAlign.center,
              ),
            ],
          ),
        ),
      ],
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: format.copyWith(marginLeft: 40, marginRight: 40, marginTop: 36, marginBottom: 30),
        header: (ctx) => ctx.pageNumber == 1
            ? pw.SizedBox()
            : pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 12),
                child: pw.Row(
                  children: [
                    pw.Expanded(
                      child: pw.Text(
                        s.displayName,
                        style: st(9, font: bold, color: _tealDark),
                      ),
                    ),
                    pw.Text('${invoiceNo(bill)} · continued', style: st(8.5, color: _muted)),
                  ],
                ),
              ),
        footer: (ctx) => pw.Column(
          children: [
            pw.Container(height: 0.6, color: _line),
            pw.SizedBox(height: 6),
            pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Text(
                    'This is a computer-generated invoice. Thank you for choosing ${s.displayName}.',
                    style: st(7.5, color: _muted),
                  ),
                ),
                pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}', style: st(7.5, color: _muted)),
              ],
            ),
          ],
        ),
        build: (ctx) => [
          header,
          pw.SizedBox(height: 18),
          details,
          pw.SizedBox(height: 20),
          table,
          pw.SizedBox(height: 14),
          totals,
          pw.SizedBox(height: 40),
          signature,
        ],
      ),
    );
    return doc.save();
  }

  /// Opens Android's PDF screen, where "Save as PDF" keeps it in Downloads.
  static Future<void> save(Bill bill, ClinicSettings s) async {
    final pdf = await build(bill, s);
    await Printing.layoutPdf(onLayout: (_) async => pdf, name: invoiceNo(bill), format: PdfPageFormat.a4);
  }

  /// Sends the bill. With a customer number, WhatsApp opens straight in their
  /// chat with the PDF attached; otherwise the phone's share menu opens.
  static Future<void> share(Bill bill, ClinicSettings s) async {
    final pdf = await build(bill, s);
    final name = 'Invoice-${invoiceNo(bill)}.pdf'.replaceFirst('Invoice-INV', 'INV');
    final phone = whatsappNumber(bill.customerPhone);
    if (phone != null) {
      final message = 'Your invoice from ${s.displayName}: ${invoiceNo(bill)}, total ${money(bill.total, s.currency)}.';
      if (await WhatsAppShare.sendPdf(pdf, name, phone, message)) return;
    }
    await Printing.sharePdf(bytes: pdf, filename: name);
  }
}
