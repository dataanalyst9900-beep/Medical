import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../brand.dart';
import '../models/bill.dart';
import '../models/settings.dart';
import '../util/format.dart';

/// One row of the "items sold" report.
class SoldItem {
  SoldItem(this.name, this.unit, this.isCharge);
  final String name;
  final String unit;
  final bool isCharge;
  int quantity = 0;
  double amount = 0;

  String get quantityLabel => isCharge || unit.isEmpty || unit == 'service' || unit == 'item'
      ? '$quantity'
      : '$quantity ${quantity == 1 || unit.endsWith('s') ? unit : '${unit}s'}';
}

/// Everything sold in a set of bills, added up.
class SalesSummary {
  SalesSummary(List<Bill> bills) : bills = bills.length {
    final byKey = <String, SoldItem>{};
    for (final b in bills) {
      doctorFees += b.doctorFee;
      otherCharges += b.otherCharges;
      final subtotal = b.medicinesTotal + b.doctorFee + b.otherCharges;
      discounts += subtotal - b.total;
      total += b.total;
      for (final l in b.lines) {
        // Medicines add up by medicine; one-off charges (Ultrasound…) by name.
        final key = l.isCustom ? 'c:${l.name.trim().toUpperCase()}' : 'm:${l.medicineId}';
        final item = byKey.putIfAbsent(key, () => SoldItem(l.isCustom ? l.name.trim() : l.name, l.unit, l.isCustom));
        item.quantity += l.quantity;
        item.amount += l.amount;
      }
    }
    items = byKey.values.toList()..sort((a, b) => b.amount.compareTo(a.amount));
  }

  final int bills;
  late final List<SoldItem> items;
  double doctorFees = 0;
  double otherCharges = 0;
  double discounts = 0;
  double total = 0;

  double get itemsTotal => items.fold(0, (s, i) => s + i.amount);
}

/// An A4 report of all items sold in a period, to save or share.
class SalesReportPdf {
  static const _teal = PdfColor.fromInt(0xFF0B7A6D);
  static const _tealSoft = PdfColor.fromInt(0xFFE8F3F1);
  static const _ink = PdfColor.fromInt(0xFF14211F);
  static const _muted = PdfColor.fromInt(0xFF5E6B68);
  static const _line = PdfColor.fromInt(0xFFDCE3E1);
  static const _zebra = PdfColor.fromInt(0xFFF7F9F8);

  static Future<pw.Font> _font(String weight) async => pw.Font.ttf(await rootBundle.load('assets/fonts/Figtree-$weight.ttf'));

  static Future<Uint8List> build(List<Bill> bills, ClinicSettings s, {required String period}) async {
    final c = s.currency;
    final regular = await _font('400');
    final bold = await _font('700');
    final heavy = await _font('800');
    final logo = pw.MemoryImage((await rootBundle.load(Brand.logoMark)).buffer.asUint8List());
    final sum = SalesSummary(bills);
    final doc = pw.Document(
      title: 'Items sold · $period',
      author: s.displayName,
      creator: Brand.appName,
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );
    pw.TextStyle st(double size, {pw.Font? font, PdfColor color = _ink}) =>
        pw.TextStyle(font: font ?? regular, fontSize: size, color: color);
    final printed = DateFormat('d MMM yyyy, h:mm a').format(DateTime.now());

    pw.Widget totalRow(String label, String value, {bool strong = false}) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        children: [
          pw.Expanded(
            child: pw.Text(
              label,
              style: st(strong ? 12 : 10, font: strong ? bold : regular, color: strong ? _ink : _muted),
            ),
          ),
          pw.Text(
            value,
            style: st(strong ? 14 : 10, font: strong ? heavy : bold, color: strong ? _teal : _ink),
          ),
        ],
      ),
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 32, 36, 36),
        header: (ctx) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 14),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Image(logo, width: 34, height: 34),
              pw.SizedBox(width: 10),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(s.displayName, style: st(14, font: heavy)),
                    pw.Text('Items sold · $period', style: st(10, color: _muted)),
                  ],
                ),
              ),
              pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}', style: st(8.5, color: _muted)),
            ],
          ),
        ),
        footer: (_) => pw.Text('Printed $printed from ${Brand.appName}', style: st(8, color: _muted)),
        build: (_) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(color: _tealSoft, borderRadius: pw.BorderRadius.circular(8)),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  '${sum.bills} ${plural('bill', sum.bills)} · ${sum.items.length} different ${plural('item', sum.items.length)}',
                  style: st(10.5, font: bold),
                ),
                pw.Text(
                  money(sum.total, c),
                  style: st(15, font: heavy, color: _teal),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          if (sum.items.isEmpty)
            pw.Text('No items were sold in this period.', style: st(11, color: _muted))
          else
            pw.TableHelper.fromTextArray(
              headers: ['#', 'Item', 'Quantity', 'Amount'],
              data: [
                for (var i = 0; i < sum.items.length; i++)
                  ['${i + 1}', sum.items[i].name, sum.items[i].quantityLabel, money(sum.items[i].amount, c)],
              ],
              headerStyle: st(9, font: bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: _teal),
              cellStyle: st(9.5),
              oddRowDecoration: const pw.BoxDecoration(color: _zebra),
              border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _line, width: 0.5)),
              columnWidths: {
                0: const pw.FixedColumnWidth(26),
                1: const pw.FlexColumnWidth(5),
                2: const pw.FlexColumnWidth(2.2),
                3: const pw.FlexColumnWidth(2),
              },
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerLeft,
                2: pw.Alignment.centerRight,
                3: pw.Alignment.centerRight,
              },
              headerAlignments: {0: pw.Alignment.centerLeft, 1: pw.Alignment.centerLeft, 2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight},
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            ),
          pw.SizedBox(height: 16),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.SizedBox(
              width: 240,
              child: pw.Column(
                children: [
                  totalRow('Items', money(sum.itemsTotal, c)),
                  if (sum.doctorFees > 0) totalRow("Doctor's fees", money(sum.doctorFees, c)),
                  if (sum.otherCharges > 0) totalRow('Other charges', money(sum.otherCharges, c)),
                  if (sum.discounts > 0.004) totalRow('Discounts', '- ${money(sum.discounts, c)}'),
                  pw.Divider(color: _line),
                  totalRow('Total', money(sum.total, c), strong: true),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return doc.save();
  }

  static String fileName(String period) => 'Items-sold-${period.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')}.pdf';

  static Future<void> save(List<Bill> bills, ClinicSettings s, String period) async {
    final pdf = await build(bills, s, period: period);
    await Printing.layoutPdf(onLayout: (_) async => pdf, name: fileName(period), format: PdfPageFormat.a4);
  }

  static Future<void> share(List<Bill> bills, ClinicSettings s, String period) async {
    final pdf = await build(bills, s, period: period);
    await Printing.sharePdf(bytes: pdf, filename: fileName(period));
  }
}
