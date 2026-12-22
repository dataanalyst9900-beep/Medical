import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';
import '../models/medicine.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/medicine_bits.dart';
import 'medicine_form_sheet.dart';

class MedicinesScreen extends StatefulWidget {
  const MedicinesScreen({super.key});

  @override
  State<MedicinesScreen> createState() => _MedicinesScreenState();
}

class _MedicinesScreenState extends State<MedicinesScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final m = await showMedicineForm(context);
    if (m != null && mounted) showToast(context, 'Medicine saved');
  }

  Future<void> _open(Medicine m) async {
    final store = StoreScope.read(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.page, 0, AppSpace.page, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconBubble(formIcon(m.form), size: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.name, style: AppText.title.copyWith(fontSize: 20)),
                        Text('${m.packDescription} · ${money(m.packPrice, store.currency)}', style: AppText.secondary),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              AppCard(
                color: AppColors.tealSofter,
                borderColor: AppColors.tealSoft,
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('On a bill, each ${m.unit} costs', style: AppText.body.copyWith(color: AppColors.tealDark)),
                    ),
                    Text(
                      money(m.needsPackSize ? m.packPrice : m.unitPrice, store.currency),
                      style: AppText.money.copyWith(fontSize: 18, color: AppColors.tealDark),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              PrimaryButton(label: 'Edit medicine', icon: Icons.edit_rounded, onPressed: () => Navigator.pop(ctx, 'edit')),
              const SizedBox(height: 10),
              SoftButton(
                label: 'Delete medicine',
                icon: Icons.delete_outline_rounded,
                danger: true,
                onPressed: () => Navigator.pop(ctx, 'delete'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'edit') {
      final saved = await showMedicineForm(context, existing: m);
      if (saved != null && mounted) showToast(context, 'Changes saved');
    } else if (action == 'delete') {
      final ok = await confirmAction(
        context,
        title: 'Delete ${m.name}?',
        message: 'It will no longer appear in search. Old bills will not change.',
        confirmLabel: 'Delete',
      );
      if (!ok || !mounted) return;
      final undo = store.removeMedicine(m);
      showToast(context, 'Medicine deleted', onUndo: undo);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final list = store.searchMedicines(_search.text);
    final empty = store.medicines.isEmpty;
    return Column(
      children: [
        ScreenHeader(
          title: 'Medicines',
          subtitle: empty ? 'Your price list' : '${store.medicines.length} ${plural('medicine', store.medicines.length)} in your list',
          trailing: empty
              ? null
              : FilledButton.icon(
                  onPressed: _add,
                  style: FilledButton.styleFrom(minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: 16)),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add', style: TextStyle(fontSize: 16)),
                ),
        ),
        if (!empty)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.page, 2, AppSpace.page, 12),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              style: AppText.body.copyWith(fontSize: 17),
              decoration: InputDecoration(
                hintText: 'Find a medicine',
                prefixIcon: const Icon(Icons.search_rounded, color: AppColors.muted),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () => setState(_search.clear),
                        icon: const Icon(Icons.cancel_rounded, color: AppColors.muted),
                      ),
              ),
            ),
          ),
        Expanded(
          child: empty
              ? ListView(
                  padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 24),
                  children: [
                    EmptyState(
                      icon: Icons.medication_rounded,
                      title: 'No medicines yet',
                      message: 'Add the medicines you sell, with the price of one pack.',
                      action: PrimaryButton(label: 'Add your first medicine', icon: Icons.add_rounded, onPressed: _add),
                    ),
                    Center(
                      child: TextButton(onPressed: store.loadSampleMedicines, child: const Text('Or try with sample medicines')),
                    ),
                    const SizedBox(height: 8),
                    PricingExampleCard(currency: store.currency),
                  ],
                )
              : list.isEmpty
              ? ListView(
                  padding: const EdgeInsets.all(AppSpace.page),
                  children: [
                    EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'Nothing called "${_search.text.trim()}"',
                      message: 'Check the spelling, or add it as a new medicine.',
                      action: SoftButton(
                        label: 'Add "${_search.text.trim()}"',
                        icon: Icons.add_rounded,
                        expand: false,
                        onPressed: () async {
                          final m = await showMedicineForm(context, initialName: _search.text.trim());
                          if (m != null && context.mounted) {
                            setState(_search.clear);
                            showToast(context, 'Medicine saved');
                          }
                        },
                      ),
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(AppSpace.page, 0, AppSpace.page, 24),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => MedicineRow(medicine: list[i], currency: store.currency, onTap: () => _open(list[i])),
                ),
        ),
      ],
    );
  }
}
