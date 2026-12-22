import 'package:material_ui/material_ui.dart';

import '../brand.dart';
import '../data/app_store.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/update_card.dart';
import 'bills_screen.dart';
import 'new_bill_flow.dart';
import 'settings_screen.dart';

/// The first screen: a calm look at today, the latest bills, and one big
/// button to start a new bill.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.onSeeAllBills});
  final VoidCallback? onSeeAllBills;

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final c = store.currency;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayBills = store.billsOn(today);
    final todayTotal = store.totalOn(today);
    final yesterday = store.billsOn(today.subtract(const Duration(days: 1)));
    final recent = store.bills.take(4).toList();
    final draft = store.draft;
    final resume = draft.hasContent;

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(AppSpace.page, 14, AppSpace.page, 120),
          children: [
            Row(
              children: [
                const ClinicMark(size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_greeting(), style: AppText.secondary.copyWith(fontSize: 14)),
                      Text(
                        store.settings.clinicName.trim().isEmpty ? Brand.shortName : store.settings.displayName,
                        style: AppText.section.copyWith(fontSize: 18),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Settings',
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.surface,
                    side: const BorderSide(color: AppColors.line),
                    minimumSize: const Size(48, 48),
                  ),
                  icon: const Icon(Icons.settings_rounded, color: AppColors.ink),
                ),
              ],
            ),
            const SizedBox(height: 18),
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              child: store.update == null
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: UpdateBadge(info: store.update!),
                    ),
            ),
            _TodayCard(
              count: todayBills.length,
              total: money(todayTotal, c),
              note: yesterday.isEmpty ? null : '${yesterday.length} ${plural('bill', yesterday.length)} yesterday',
            ),
            if (resume) ...[
              const SizedBox(height: 14),
              AppCard(
                color: AppColors.addSoft,
                borderColor: AppColors.addLine,
                onTap: () => openBillFlow(context),
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                child: Row(
                  children: [
                    const IconBubble(Icons.edit_note_rounded, size: 44, color: AppColors.add, background: Colors.white),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            draft.isEditing ? 'Editing Bill #${draft.editingBillNumber}' : 'Bill in progress',
                            style: AppText.bodyStrong.copyWith(color: AppColors.addDark),
                          ),
                          Text('${money(draft.total, c)} so far · tap to continue', style: AppText.secondary.copyWith(fontSize: 14)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: AppColors.addDark),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(child: SectionLabel('RECENT BILLS')),
                if (store.bills.length > recent.length && onSeeAllBills != null)
                  TextButton(onPressed: onSeeAllBills, child: const Text('See all')),
              ],
            ),
            if (recent.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border: Border.all(color: AppColors.lineStrong, width: 1.2),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.receipt_long_rounded, color: AppColors.teal, size: 32),
                    const SizedBox(height: 8),
                    Text('No bills yet', style: AppText.bodyStrong),
                    Text('Tap New bill to make the first one.', style: AppText.secondary.copyWith(fontSize: 14)),
                  ],
                ),
              )
            else
              for (final b in recent) ...[BillTile(bill: b, currency: c), const SizedBox(height: 10)],
          ],
        ),
        Positioned(
          left: AppSpace.page,
          right: AppSpace.page,
          bottom: 16,
          child: _NewBillButton(resume: resume && !draft.isEditing, onTap: () => openBillFlow(context)),
        ),
      ],
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.count, required this.total, this.note});
  final int count;
  final String total;
  final String? note;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(AppRadius.card),
      gradient: const LinearGradient(colors: [AppColors.teal, AppColors.tealDark], begin: Alignment.topLeft, end: Alignment.bottomRight),
      boxShadow: const [BoxShadow(color: Color(0x330B7A6D), blurRadius: 18, offset: Offset(0, 6))],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('TODAY', style: AppText.label.copyWith(color: Colors.white.withValues(alpha: 0.8), letterSpacing: 1.2, fontSize: 13)),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: count.toDouble()),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => Text('${v.round()}', style: AppText.hero.copyWith(color: Colors.white, fontSize: 52, height: 1)),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  count == 1 ? 'bill handled' : 'bills handled',
                  style: AppText.bodyStrong.copyWith(color: Colors.white, fontSize: 17),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(height: 1, color: Colors.white.withValues(alpha: 0.18)),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(total, style: AppText.bigMoney.copyWith(color: Colors.white, fontSize: 24)),
              ),
            ),
            if (note != null)
              Flexible(
                child: Text(
                  note!,
                  style: AppText.secondary.copyWith(color: Colors.white.withValues(alpha: 0.85), fontSize: 13.5),
                  textAlign: TextAlign.right,
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class _NewBillButton extends StatelessWidget {
  const _NewBillButton({required this.resume, required this.onTap});
  final bool resume;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(AppRadius.button + 4),
      boxShadow: const [BoxShadow(color: Color(0x400B7A6D), blurRadius: 20, offset: Offset(0, 8))],
    ),
    child: PrimaryButton(
      label: resume ? 'Continue bill' : 'New bill',
      icon: resume ? Icons.arrow_forward_rounded : Icons.add_rounded,
      height: 62,
      onPressed: onTap,
    ),
  );
}
