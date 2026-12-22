import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';
import '../models/bill.dart';
import '../services/sales_report_pdf.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';

/// "Export items sold": pick a period, then save or share it as a PDF.
Future<void> showExportSales(BuildContext context) =>
    showModalBottomSheet<void>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => const _ExportSheet());

enum _Period {
  today('Today'),
  week('Last 7 days'),
  month('This month'),
  lastMonth('Last month'),
  all('All time');

  const _Period(this.label);
  final String label;
}

String _day(DateTime d) => DateFormat('d MMM yyyy').format(d);
String _month(DateTime d) => DateFormat('MMMM yyyy').format(d);

class _ExportSheet extends StatefulWidget {
  const _ExportSheet();

  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<_ExportSheet> {
  _Period _period = _Period.today;
  bool _busy = false;

  (List<Bill>, String) _pick(AppStore store) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final (DateTime? from, DateTime? to, String name) = switch (_period) {
      _Period.today => (today, null, _day(today)),
      _Period.week => (today.subtract(const Duration(days: 6)), null, '${_day(today.subtract(const Duration(days: 6)))} to ${_day(today)}'),
      _Period.month => (DateTime(now.year, now.month), null, _month(DateTime(now.year, now.month))),
      _Period.lastMonth => (DateTime(now.year, now.month - 1), DateTime(now.year, now.month), _month(DateTime(now.year, now.month - 1))),
      _Period.all => (null, null, 'All time'),
    };
    final bills = store.bills
        .where((b) => (from == null || !b.createdAt.isBefore(from)) && (to == null || b.createdAt.isBefore(to)))
        .toList();
    return (bills, name);
  }

  Future<void> _run(Future<void> Function(List<Bill>, String) action) async {
    final store = StoreScope.read(context);
    final (bills, name) = _pick(store);
    setState(() => _busy = true);
    try {
      await action(bills, name);
    } catch (_) {
      if (mounted) showToast(context, 'Could not make the PDF. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final (bills, name) = _pick(store);
    final total = bills.fold<double>(0, (s, b) => s + b.total);
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Export items sold', style: AppText.title.copyWith(fontSize: 22)),
          const SizedBox(height: 4),
          Text('Every medicine and charge sold, with quantities and amounts, as a PDF.', style: AppText.secondary),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in _Period.values) ChoicePill(label: p.label, selected: p == _period, onTap: () => setState(() => _period = p)),
            ],
          ),
          const SizedBox(height: 16),
          AppCard(
            color: AppColors.tealSofter,
            borderColor: AppColors.tealSoft,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: AppText.bodyStrong),
                      Text('${bills.length} ${plural('bill', bills.length)}', style: AppText.secondary.copyWith(fontSize: 14)),
                    ],
                  ),
                ),
                Text(money(total, store.currency), style: AppText.money.copyWith(fontSize: 20, color: AppColors.tealDark)),
              ],
            ),
          ),
          const SizedBox(height: 18),
          PrimaryButton(
            label: _busy ? 'Making PDF…' : 'Save PDF',
            icon: Icons.picture_as_pdf_rounded,
            height: 56,
            onPressed: _busy ? null : () => _run((b, n) => SalesReportPdf.save(b, store.settings, n)),
          ),
          const SizedBox(height: 10),
          SoftButton(
            label: 'Share',
            icon: Icons.ios_share_rounded,
            onPressed: _busy ? null : () => _run((b, n) => SalesReportPdf.share(b, store.settings, n)),
          ),
        ],
      ),
    );
  }
}
