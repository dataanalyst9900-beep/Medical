import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';
import '../models/bill.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/screenshot_image.dart';
import 'invoice_screen.dart';

enum _Range { today, week, all }

class BillsScreen extends StatefulWidget {
  const BillsScreen({super.key, this.onNewBill});
  final VoidCallback? onNewBill;

  @override
  State<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends State<BillsScreen> {
  _Range _range = _Range.today;
  bool _onlyScreenshots = false;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Bill> _filter(List<Bill> all) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final from = switch (_range) {
      _Range.today => today,
      _Range.week => today.subtract(const Duration(days: 6)),
      _Range.all => DateTime(2000),
    };
    final q = _search.text.trim().toLowerCase();
    return all.where((b) {
      if (b.createdAt.isBefore(from)) return false;
      if (_onlyScreenshots && b.paymentScreenshot == null) return false;
      if (q.isEmpty) return true;
      return '${b.number}'.contains(q) ||
          b.displayPatient.toLowerCase().contains(q) ||
          b.lines.any((l) => l.name.toLowerCase().contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final bills = _filter(store.bills);
    final total = bills.fold<double>(0, (s, b) => s + b.total);

    // Group by day, keeping newest first.
    final groups = <String, List<Bill>>{};
    for (final b in bills) {
      groups.putIfAbsent(friendlyDate(b.createdAt), () => []).add(b);
    }

    return Column(
      children: [
        ScreenHeader(title: 'Bills', subtitle: store.cloudConnected ? 'Bills from all clinic phones' : 'Every bill you have made'),
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.page, 2, AppSpace.page, 0),
          child: _Segmented(value: _range, onChanged: (r) => setState(() => _range = r)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.page, 12, AppSpace.page, 0),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            style: AppText.body,
            decoration: const InputDecoration(
              hintText: 'Bill no., patient or medicine',
              prefixIcon: Icon(Icons.search_rounded, color: AppColors.muted),
              contentPadding: EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ChoicePill(
              label: 'With payment screenshot',
              icon: Icons.image_rounded,
              selected: _onlyScreenshots,
              onTap: () => setState(() => _onlyScreenshots = !_onlyScreenshots),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.teal,
            notificationPredicate: (_) => store.cloudConnected,
            onRefresh: () async {
              final ok = await store.syncNow?.call() ?? false;
              if (!ok && context.mounted) showToast(context, "Couldn't reach the other phones. Try again soon.");
            },
            child: bills.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(AppSpace.page),
                    children: [
                      EmptyState(
                        icon: Icons.receipt_long_rounded,
                        title: store.bills.isEmpty ? 'No bills yet' : 'No bills here',
                        message: store.bills.isEmpty
                            ? 'Bills you generate will be saved here automatically.'
                            : _onlyScreenshots
                            ? 'No bills with a payment screenshot in this period.'
                            : 'Try another period or a different search.',
                        action: store.bills.isEmpty && widget.onNewBill != null
                            ? SoftButton(label: 'Create a bill', icon: Icons.add_rounded, expand: false, onPressed: widget.onNewBill)
                            : null,
                      ),
                    ],
                  )
                : ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(AppSpace.page, 4, AppSpace.page, 24),
                    children: [
                      AppCard(
                        color: AppColors.tealSofter,
                        borderColor: AppColors.tealSoft,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${bills.length} ${plural('bill', bills.length)}',
                                style: AppText.bodyStrong.copyWith(color: AppColors.tealDark),
                              ),
                            ),
                            Text(money(total, store.currency), style: AppText.money.copyWith(fontSize: 19, color: AppColors.tealDark)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      for (final entry in groups.entries) ...[
                        SectionLabel(entry.key.toUpperCase()),
                        for (final b in entry.value) ...[BillTile(bill: b, currency: store.currency), const SizedBox(height: 10)],
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.value, required this.onChanged});
  final _Range value;
  final ValueChanged<_Range> onChanged;

  @override
  Widget build(BuildContext context) {
    const labels = {_Range.today: 'Today', _Range.week: 'This week', _Range.all: 'All'};
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: const Color(0xFFE9ECEA), borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          for (final r in _Range.values)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(r),
                child: Semantics(
                  button: true,
                  selected: r == value,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: r == value ? AppColors.surface : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: r == value ? softShadow : null,
                    ),
                    child: Text(
                      labels[r]!,
                      style: AppText.bodyStrong.copyWith(fontSize: 15, color: r == value ? AppColors.ink : AppColors.muted),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class BillTile extends StatelessWidget {
  const BillTile({super.key, required this.bill, required this.currency});
  final Bill bill;
  final String currency;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceScreen(billId: bill.id))),
    child: Row(
      children: [
        bill.paymentScreenshot == null
            ? const IconBubble(Icons.receipt_long_rounded, size: 46)
            : ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(width: 46, height: 46, child: ScreenshotImage(bill.paymentScreenshot!, cloudKey: bill.cloudScreenshot)),
              ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Bill #${bill.number}', style: AppText.bodyStrong.copyWith(fontSize: 16.5)),
              const SizedBox(height: 2),
              Text(
                '${bill.displayPatient} · ${bill.itemCount} ${plural('item', bill.itemCount)}',
                style: AppText.secondary.copyWith(fontSize: 14),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(money(bill.total, currency), style: AppText.money.copyWith(fontSize: 16.5)),
            const SizedBox(height: 2),
            Text(timeOf(bill.createdAt), style: AppText.secondary.copyWith(fontSize: 13.5)),
          ],
        ),
      ],
    ),
  );
}
