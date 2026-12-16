import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/update_card.dart';
import 'backup_screen.dart';
import 'settings_screen.dart';

class OverviewScreen extends StatelessWidget {
  const OverviewScreen({super.key, this.onNewBill});
  final VoidCallback? onNewBill;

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
    final yesterdayTotal = store.totalOn(today.subtract(const Duration(days: 1)));
    final weekTotal = store.totalSince(today.subtract(const Duration(days: 6)));
    final monthTotal = store.totalSince(DateTime(now.year, now.month));

    // Most sold medicines today.
    final sold = <String, int>{};
    for (final b in todayBills) {
      for (final l in b.lines) {
        sold[l.name] = (sold[l.name] ?? 0) + l.quantity;
      }
    }
    final top = sold.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return Column(
      children: [
        ScreenHeader(
          title: 'Overview',
          subtitle: '${_greeting()} · ${store.settings.displayName}',
          trailing: IconButton(
            tooltip: 'Settings',
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
            style: IconButton.styleFrom(
              backgroundColor: AppColors.surface,
              side: const BorderSide(color: AppColors.line),
              minimumSize: const Size(50, 50),
            ),
            icon: const Icon(Icons.settings_rounded, color: AppColors.ink),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AppSpace.page, 4, AppSpace.page, 24),
            children: [
              if (store.update?.needsPerson == true && !store.updateDismissed) ...[
                UpdateCard(info: store.update!, onLater: store.dismissUpdate),
                const SizedBox(height: 14),
              ],
              AppCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Today's sales", style: AppText.label),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(money(todayTotal, c), style: AppText.bigMoney.copyWith(fontSize: 38)),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      todayBills.isEmpty
                          ? 'No bills yet today'
                          : '${todayBills.length} ${plural('bill', todayBills.length)} · ${money(yesterdayTotal, c)} yesterday',
                      style: AppText.secondary,
                    ),
                    if (todayBills.isEmpty && onNewBill != null) ...[
                      const SizedBox(height: 14),
                      SoftButton(label: 'Create a New Bill', icon: Icons.add_rounded, onPressed: onNewBill),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _Stat(label: 'Last 7 days', value: money(weekTotal, c)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _Stat(label: DateFormat('MMMM').format(now), value: money(monthTotal, c)),
                  ),
                ],
              ),
              if (store.bills.isNotEmpty) ...[const SizedBox(height: 12), _WeekBars(store: store, today: today)],
              if (top.isNotEmpty) ...[
                const SizedBox(height: 20),
                SectionLabel('MOST SOLD TODAY'),
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Column(
                    children: [
                      for (final e in top.take(3))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(e.key, style: AppText.bodyStrong, overflow: TextOverflow.ellipsis),
                              ),
                              Text('${e.value} sold', style: AppText.secondary),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (store.backupDue) ...[
                const SizedBox(height: 20),
                AppCard(
                  color: AppColors.amberSoft,
                  borderColor: const Color(0xFFF5E2B8),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BackupScreen())),
                  child: Row(
                    children: [
                      const IconBubble(Icons.cloud_upload_rounded, size: 44, color: AppColors.amber, background: Colors.white),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Keep your bills safe', style: AppText.bodyStrong.copyWith(color: AppColors.amber)),
                            Text(
                              store.settings.lastBackupAt == null ? 'You have not made a backup yet.' : 'Last backup was over a week ago.',
                              style: AppText.secondary.copyWith(fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: AppColors.amber),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppText.label),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: AppText.money.copyWith(fontSize: 20)),
        ),
      ],
    ),
  );
}

class _WeekBars extends StatelessWidget {
  const _WeekBars({required this.store, required this.today});
  final AppStore store;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final days = List.generate(7, (i) => today.subtract(Duration(days: 6 - i)));
    final totals = days.map(store.totalOn).toList();
    final maxV = totals.fold<double>(0, (a, b) => b > a ? b : a);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Sales this week', style: AppText.label),
          const SizedBox(height: 14),
          SizedBox(
            height: 110,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Semantics(
                      label: '${DateFormat('EEEE').format(days[i])}: ${money(totals[i], store.currency)}',
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: maxV == 0 ? 0 : totals[i] / maxV),
                            duration: Duration(milliseconds: 400 + i * 40),
                            curve: Curves.easeOutCubic,
                            builder: (_, v, _) => Container(
                              height: 4 + 78 * v,
                              margin: const EdgeInsets.symmetric(horizontal: 6),
                              decoration: BoxDecoration(
                                color: i == 6 ? AppColors.teal : AppColors.tealSoft,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            DateFormat('E').format(days[i]).substring(0, 2),
                            style: AppText.label.copyWith(fontSize: 13, color: i == 6 ? AppColors.tealDark : AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
