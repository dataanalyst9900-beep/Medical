import 'package:material_ui/material_ui.dart';

import '../models/medicine.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import 'common.dart';

IconData formIcon(MedicineForm f) => switch (f) {
  MedicineForm.tablet => Icons.medication_rounded,
  MedicineForm.capsule => Icons.medication_liquid_rounded,
  MedicineForm.syrup => Icons.local_drink_rounded,
  MedicineForm.injection => Icons.vaccines_rounded,
  MedicineForm.drops => Icons.water_drop_rounded,
  MedicineForm.cream => Icons.sanitizer_rounded,
  MedicineForm.sachet => Icons.inventory_2_rounded,
  MedicineForm.service => Icons.monitor_heart_rounded,
  MedicineForm.other => Icons.medical_services_rounded,
};

/// One medicine shown as a tappable row with its per-piece price.
class MedicineRow extends StatelessWidget {
  const MedicineRow({super.key, required this.medicine, required this.currency, required this.onTap, this.trailingIcon});
  final Medicine medicine;
  final String currency;
  final VoidCallback onTap;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) => AppCard(
    onTap: onTap,
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
    child: Row(
      children: [
        IconBubble(formIcon(medicine.form), size: 46),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(medicine.name, style: AppText.bodyStrong.copyWith(fontSize: 17), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 3),
              Text(
                medicine.isService ? 'Service' : '${medicine.packDescription} · ${money(medicine.packPrice, currency)}',
                style: AppText.secondary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(money(medicine.unitPrice, currency), style: AppText.money.copyWith(fontSize: 17, color: AppColors.tealDark)),
            if (!medicine.isService) Text('per ${medicine.unit}', style: AppText.secondary.copyWith(fontSize: 13.5)),
          ],
        ),
        if (trailingIcon != null) ...[const SizedBox(width: 6), Icon(trailingIcon, color: AppColors.muted)],
      ],
    ),
  );
}

/// Explains, with one real example, how pack prices turn into bill prices.
class PricingExampleCard extends StatelessWidget {
  const PricingExampleCard({super.key, required this.currency});
  final String currency;

  @override
  Widget build(BuildContext context) {
    Widget step(String n, String title, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: AppColors.tealSoft, shape: BoxShape.circle),
            child: Text(n, style: AppText.bodyStrong.copyWith(fontSize: 14, color: AppColors.tealDark)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(title, style: AppText.body.copyWith(fontSize: 15))),
          Text(value, style: AppText.money.copyWith(fontSize: 15.5)),
        ],
      ),
    );
    return AppCard(
      color: AppColors.tealSofter,
      borderColor: AppColors.tealSoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.lightbulb_outline_rounded, color: AppColors.tealDark, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Example: how prices work', style: AppText.bodyStrong.copyWith(color: AppColors.tealDark)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          step('1', 'You enter: box of 100 tablets', money(250, currency)),
          step('2', 'The app works out one tablet', money(2.5, currency)),
          step('3', 'Patient buys 10 tablets', money(25, currency)),
          const SizedBox(height: 6),
          Text('You only type the box price once. Every bill is calculated for you.', style: AppText.secondary),
        ],
      ),
    );
  }
}
