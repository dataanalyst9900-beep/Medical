import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';
import '../models/bill.dart';
import '../models/medicine.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/medicine_bits.dart';
import 'invoice_screen.dart';
import 'medicine_form_sheet.dart';

/// Height of the Grand total bar, so messages appear above it.
const _barLift = 84.0;

/// The first screen: search a medicine, pick how many, generate the bill.
class NewBillScreen extends StatefulWidget {
  const NewBillScreen({super.key, this.onOpenMedicines});
  final VoidCallback? onOpenMedicines;

  @override
  State<NewBillScreen> createState() => _NewBillScreenState();
}

class _NewBillScreenState extends State<NewBillScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  Medicine? _selected;
  Timer? _guard;
  int _qty = 1;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _guard?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  bool get _searching => _search.text.trim().isNotEmpty && _selected == null;

  void _select(Medicine m) {
    final store = StoreScope.read(context);
    setState(() {
      _selected = m;
      _qty = store.suggestedQuantity(m);
      _search.clear();
    });
    _searchFocus.unfocus();
  }

  void _addSelected() {
    final store = StoreScope.read(context);
    final m = _selected!;
    final before = store.snapshotDraft();
    final left = store.stockAfter(m, _qty);
    store.addToDraft(m, _qty);
    // "Generate Bill" appears where "Add to bill" was. Hold it for a moment so a
    // quick second tap cannot make the bill by mistake.
    _guard?.cancel();
    _guard = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _guard = null);
    });
    setState(() => _selected = null);
    if (left != null && left < 0) {
      final had = left + _qty;
      showToast(
        context,
        had <= 0 ? 'Added, but stock shows none left' : 'Added, but only ${m.stockLabel(had).replaceAll(' left', '')} were in stock',
        icon: Icons.warning_amber_rounded,
        onUndo: () => store.restoreDraft(before),
        lift: _barLift,
      );
      return;
    }
    showToast(context, m.isService ? 'Added to bill' : 'Medicine added', onUndo: () => store.restoreDraft(before), lift: _barLift);
  }

  Future<void> _addNewMedicine(String name) async {
    _searchFocus.unfocus();
    final m = await showMedicineForm(context, initialName: name);
    if (!mounted || m == null) return;
    showToast(context, 'Saved', lift: _barLift);
    _select(m);
  }

  Future<void> _addOtherItem() async {
    _searchFocus.unfocus();
    final store = StoreScope.read(context);
    final item = await showModalBottomSheet<(String, double)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _OtherItemSheet(currency: store.currency),
    );
    if (item == null || !mounted) return;
    final before = store.snapshotDraft();
    store.addCustomItem(item.$1, item.$2);
    showToast(context, '${item.$1} added', onUndo: () => store.restoreDraft(before), lift: _barLift);
  }

  Future<void> _openDetails() async {
    _searchFocus.unfocus();
    await showModalBottomSheet<void>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => const _DetailsSheet());
  }

  Future<int?> _askQuantity(String title, int current) {
    final c = TextEditingController(text: '$current');
    return showDialog<int>(
      context: context,
      builder: (ctx) {
        void done() {
          final v = int.tryParse(c.text.trim());
          Navigator.pop(ctx, v == null || v < 1 ? null : v);
        }

        return Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 28),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: AppText.section.copyWith(fontSize: 20), textAlign: TextAlign.center),
                const SizedBox(height: 16),
                TextField(
                  controller: c,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: wholeNumberInput,
                  textAlign: TextAlign.center,
                  style: AppText.hero.copyWith(fontSize: 34),
                  onSubmitted: (_) => done(),
                  onTap: () => c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: SoftButton(label: 'Cancel', onPressed: () => Navigator.pop(ctx)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: PrimaryButton(label: 'Done', height: 54, onPressed: done),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _generate() async {
    final store = StoreScope.read(context);
    if (store.draft.isEmpty) return;
    final bill = store.generateBill();
    ScaffoldMessenger.of(context).clearSnackBars();
    setState(() => _selected = null);
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => InvoiceScreen(billId: bill.id, justCreated: true)));
  }

  Future<void> _cancelEditing() async {
    final store = StoreScope.read(context);
    final ok = await confirmAction(
      context,
      title: 'Stop editing?',
      message: 'Bill #${store.draft.editingBillNumber} stays as it was saved.',
      confirmLabel: 'Stop editing',
      destructive: false,
      icon: Icons.edit_off_rounded,
    );
    if (!ok) return;
    store.clearDraft();
    setState(() => _selected = null);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final draft = store.draft;
    final catalogueEmpty = store.medicines.isEmpty;
    final hideTotal = _searchFocus.hasFocus && _selected == null;
    final selected = _selected;

    return Column(
      children: [
        _Header(billNo: draft.editingBillNumber ?? store.settings.nextBillNumber, editing: draft.isEditing, onCancelEdit: _cancelEditing),
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.page, 2, AppSpace.page, 10),
          child: _SearchBox(
            controller: _search,
            focusNode: _searchFocus,
            enabled: !catalogueEmpty,
            onChanged: (_) => setState(() => _selected = null),
            onClear: () => setState(() => _search.clear()),
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: catalogueEmpty
                ? _EmptyCatalogue(key: const ValueKey('empty'), onAdd: () => _addNewMedicine(''), onSamples: store.loadSampleMedicines)
                : _searching
                ? _Results(
                    key: const ValueKey('results'),
                    query: _search.text,
                    results: store.searchMedicines(_search.text),
                    currency: store.currency,
                    onPick: _select,
                    onAddNew: _addNewMedicine,
                  )
                : ListView(
                    key: const ValueKey('bill'),
                    padding: const EdgeInsets.fromLTRB(AppSpace.page, 0, AppSpace.page, 20),
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    children: [
                      AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: selected == null
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: _QuantityCard(
                                  medicine: selected,
                                  qty: _qty,
                                  available: store.stockAfter(selected, 0),
                                  currency: store.currency,
                                  onMinus: _qty > 1 ? () => setState(() => _qty--) : null,
                                  onPlus: () => setState(() => _qty++),
                                  onSet: (v) => setState(() => _qty = v),
                                  onTapNumber: () async {
                                    final v = await _askQuantity(selected.isService ? 'How many?' : 'How many ${selected.unit}s?', _qty);
                                    if (v != null) setState(() => _qty = v);
                                  },
                                  onCancel: () => setState(() => _selected = null),
                                ),
                              ),
                      ),
                      if (selected == null || draft.lines.isNotEmpty)
                        _ItemsCard(
                          draft: draft,
                          currency: store.currency,
                          onEditQty: (line) async {
                            final v = await _askQuantity('How many?', line.quantity);
                            if (v != null) store.setLineQuantity(line.medicineId, v);
                          },
                        ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _QuietAction(icon: Icons.add_circle_outline_rounded, label: 'Other item', onTap: _addOtherItem),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _QuietAction(
                              icon: draft.hasDetails ? Icons.check_circle_rounded : Icons.person_outline_rounded,
                              label: 'Patient & fees',
                              onTap: _openDetails,
                            ),
                          ),
                        ],
                      ),
                      if (draft.hasDetails) ...[
                        const SizedBox(height: 10),
                        _DetailsSummary(draft: draft, currency: store.currency, onTap: _openDetails),
                      ],
                    ],
                  ),
          ),
        ),
        // One clear action at the bottom: "Add to bill" while choosing a quantity,
        // otherwise the Grand total and "Generate Bill".
        if (selected != null)
          _BottomBar(
            label: 'Price',
            amount: money(selected.unitPrice * _qty, store.currency),
            caption: selected.isService ? '×$_qty' : '$_qty ${plural(selected.unit, _qty)}',
            adding: true,
            button: PrimaryButton(label: 'Add to bill', icon: Icons.add_rounded, height: 54, color: AppColors.add, onPressed: _addSelected),
          )
        else if (!hideTotal)
          _BottomBar(
            label: 'Grand total',
            amount: money(draft.total, store.currency),
            caption: draft.lines.isEmpty
                ? 'Nothing added'
                : '${draft.lines.length} ${plural('item', draft.lines.length)}${draft.hasExtras ? ' + fees' : ''}',
            button: PrimaryButton(
              label: draft.isEditing ? 'Save changes' : 'Generate Bill',
              icon: draft.isEditing ? Icons.check_rounded : Icons.receipt_long_rounded,
              height: 54,
              onPressed: draft.lines.isEmpty || _guard != null ? null : _generate,
            ),
          ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.billNo, required this.editing, required this.onCancelEdit});
  final int billNo;
  final bool editing;
  final VoidCallback onCancelEdit;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(AppSpace.page, 12, AppSpace.page - 6, 10),
    child: Row(
      children: [
        const ClinicMark(size: 30),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            editing ? 'Edit Bill #$billNo' : 'Create a New Bill',
            style: AppText.title.copyWith(fontSize: 23),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (editing)
          TextButton(onPressed: onCancelEdit, child: const Text('Cancel'))
        else
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Text('#$billNo', style: AppText.label.copyWith(fontSize: 14)),
          ),
      ],
    ),
  );
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClear,
    this.enabled = true,
  });
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: AppColors.line, width: 1.2),
    );
    return TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      textCapitalization: TextCapitalization.words,
      style: AppText.body.copyWith(fontSize: 17, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        hintText: 'Search medicine by name...',
        hintStyle: AppText.body.copyWith(fontSize: 17, color: AppColors.muted),
        contentPadding: const EdgeInsets.symmetric(vertical: 15),
        prefixIcon: const Padding(
          padding: EdgeInsets.only(left: 14, right: 8),
          child: Icon(Icons.search_rounded, color: AppColors.teal, size: 26),
        ),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                onPressed: onClear,
                icon: const Icon(Icons.cancel_rounded, color: AppColors.muted),
              ),
        border: border,
        enabledBorder: border,
        disabledBorder: border,
        focusedBorder: border.copyWith(borderSide: const BorderSide(color: AppColors.teal, width: 2)),
      ),
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({
    super.key,
    required this.query,
    required this.results,
    required this.currency,
    required this.onPick,
    required this.onAddNew,
  });
  final String query;
  final List<Medicine> results;
  final String currency;
  final ValueChanged<Medicine> onPick;
  final ValueChanged<String> onAddNew;

  @override
  Widget build(BuildContext context) {
    if (results.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 24),
        children: [
          EmptyState(
            icon: Icons.search_off_rounded,
            title: 'Nothing called "${query.trim()}" yet',
            message: 'Check the spelling, or add it to your list now.',
            action: SoftButton(
              label: 'Add "${query.trim()}"',
              icon: Icons.add_rounded,
              expand: false,
              onPressed: () => onAddNew(query.trim()),
            ),
          ),
        ],
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 2, AppSpace.page, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: results.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, i) => MedicineRow(medicine: results[i], currency: currency, onTap: () => onPick(results[i])),
    );
  }
}

class _QuantityCard extends StatelessWidget {
  const _QuantityCard({
    required this.medicine,
    required this.qty,
    required this.available,
    required this.currency,
    required this.onMinus,
    required this.onPlus,
    required this.onSet,
    required this.onTapNumber,
    required this.onCancel,
  });

  final Medicine medicine;
  final int qty;

  /// Pieces in stock before this quantity, or null when stock is not tracked.
  final int? available;
  final String currency;
  final VoidCallback? onMinus;
  final VoidCallback onPlus;
  final ValueChanged<int> onSet;
  final VoidCallback onTapNumber;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final quick = medicine.form.suggestedQty > 1 ? [5, 10, 20, 30] : [1, 2, 3, 4];
    return AppCard(
      color: AppColors.addSoft,
      borderColor: AppColors.addLine,
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('ADDING TO BILL', style: AppText.label.copyWith(fontSize: 12, color: AppColors.addDark, letterSpacing: 1)),
          const SizedBox(height: 6),
          Row(
            children: [
              IconBubble(formIcon(medicine.form), size: 40, color: AppColors.add, background: Colors.white),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(medicine.name, style: AppText.bodyStrong.copyWith(fontSize: 17)),
                    Text(
                      medicine.isService
                          ? money(medicine.unitPrice, currency)
                          : '${money(medicine.unitPrice, currency)} per ${medicine.unit}',
                      style: AppText.secondary.copyWith(fontSize: 14),
                    ),
                    if (available != null) StockText(medicine: medicine, pieces: available),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Cancel',
                onPressed: onCancel,
                icon: const Icon(Icons.close_rounded, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Row(
              children: [
                RoundIconButton(
                  icon: Icons.remove_rounded,
                  onPressed: onMinus,
                  size: 52,
                  tooltip: 'One less',
                  softColor: Colors.white,
                  iconColor: AppColors.addDark,
                ),
                Expanded(
                  child: Semantics(
                    button: true,
                    label: 'Quantity $qty. Tap to type a number',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: onTapNumber,
                      child: Column(
                        children: [
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 140),
                            transitionBuilder: (c, a) => ScaleTransition(
                              scale: Tween(begin: 0.85, end: 1.0).animate(a),
                              child: FadeTransition(opacity: a, child: c),
                            ),
                            child: Text(
                              '$qty',
                              key: ValueKey(qty),
                              style: AppText.hero.copyWith(fontSize: 32, fontFeatures: tabular),
                            ),
                          ),
                          if (!medicine.isService) Text(plural(medicine.unit, qty), style: AppText.secondary.copyWith(fontSize: 13.5)),
                        ],
                      ),
                    ),
                  ),
                ),
                RoundIconButton(
                  icon: Icons.add_rounded,
                  onPressed: onPlus,
                  size: 52,
                  tooltip: 'One more',
                  filled: true,
                  color: AppColors.add,
                ),
              ],
            ),
          ),
          if (available != null && qty > available!) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(color: AppColors.dangerSoft, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: AppColors.danger, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        available! <= 0
                            ? 'Stock shows none left'
                            : 'Only ${medicine.stockLabel(available).replaceAll(' left', '')} in stock',
                        style: AppText.bodyStrong.copyWith(color: AppColors.danger, fontSize: 14.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (!medicine.isService) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Row(
                children: [
                  for (final n in quick) ...[
                    Expanded(
                      child: _QuickQty(n: n, selected: n == qty, onTap: () => onSet(n)),
                    ),
                    if (n != quick.last) const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickQty extends StatelessWidget {
  const _QuickQty({required this.n, required this.selected, required this.onTap});
  final int n;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? AppColors.add : Colors.white,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: SizedBox(
        height: 42,
        child: Center(
          child: Text('$n', style: AppText.bodyStrong.copyWith(color: selected ? Colors.white : AppColors.ink, fontSize: 16)),
        ),
      ),
    ),
  );
}

/// All items on the bill in one tidy card, one line each.
class _ItemsCard extends StatelessWidget {
  const _ItemsCard({required this.draft, required this.currency, required this.onEditQty});
  final DraftBill draft;
  final String currency;
  final ValueChanged<BillLine> onEditQty;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.read(context);
    if (draft.lines.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: AppColors.lineStrong, width: 1.2),
        ),
        child: Column(
          children: [
            const Icon(Icons.receipt_long_rounded, color: AppColors.teal, size: 30),
            const SizedBox(height: 8),
            Text('No medicines added yet', style: AppText.bodyStrong),
            const SizedBox(height: 2),
            Text('Search above to add the first one.', style: AppText.secondary.copyWith(fontSize: 14), textAlign: TextAlign.center),
          ],
        ),
      );
    }
    void remove(BillLine line) {
      final before = store.snapshotDraft();
      store.removeLine(line.medicineId);
      showToast(context, '${line.name} removed', onUndo: () => store.restoreDraft(before), lift: _barLift);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 4),
          child: Row(
            children: [
              Expanded(child: Text('ON THIS BILL · ${draft.lines.length}', style: AppText.label.copyWith(fontSize: 13))),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(44, 40), padding: const EdgeInsets.symmetric(horizontal: 8)),
                onPressed: () async {
                  final ok = await confirmAction(
                    context,
                    title: 'Clear this bill?',
                    message: 'All items on this bill will be removed.',
                    confirmLabel: 'Clear bill',
                  );
                  if (!ok || !context.mounted) return;
                  final before = store.snapshotDraft();
                  store.clearDraft();
                  if (before.isEditing) {
                    store.restoreDraft(DraftBill(editingBillId: before.editingBillId, editingBillNumber: before.editingBillNumber));
                  }
                  showToast(context, 'Bill cleared', onUndo: () => store.restoreDraft(before), lift: _barLift);
                },
                child: const Text('Clear all'),
              ),
            ],
          ),
        ),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < draft.lines.length; i++) ...[
                _LineRow(
                  line: draft.lines[i],
                  currency: currency,
                  onMinus: () => draft.lines[i].quantity > 1
                      ? store.setLineQuantity(draft.lines[i].medicineId, draft.lines[i].quantity - 1)
                      : remove(draft.lines[i]),
                  onPlus: () => store.setLineQuantity(draft.lines[i].medicineId, draft.lines[i].quantity + 1),
                  onEdit: () => onEditQty(draft.lines[i]),
                ),
                if (i < draft.lines.length - 1) const Divider(height: 1, indent: 14, endIndent: 14, color: AppColors.line),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.line, required this.currency, required this.onMinus, required this.onPlus, required this.onEdit});
  final BillLine line;
  final String currency;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(line.name, style: AppText.bodyStrong.copyWith(fontSize: 15.5), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 1),
              Text(money(line.amount, currency), style: AppText.money.copyWith(fontSize: 14.5, color: AppColors.tealDark)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // Compact stepper: − quantity +. At 1, the − becomes a bin.
        Container(
          decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(999)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _StepButton(
                icon: line.quantity > 1 ? Icons.remove_rounded : Icons.delete_outline_rounded,
                tooltip: line.quantity > 1 ? 'One less' : 'Remove',
                onTap: onMinus,
              ),
              InkWell(
                onTap: onEdit,
                borderRadius: BorderRadius.circular(8),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 44),
                  child: Center(
                    child: Text('${line.quantity}', style: AppText.bodyStrong.copyWith(fontSize: 16, fontFeatures: tabular)),
                  ),
                ),
              ),
              _StepButton(icon: Icons.add_rounded, tooltip: 'One more', onTap: onPlus),
            ],
          ),
        ),
      ],
    ),
  );
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: () {
      HapticFeedback.selectionClick();
      onTap();
    },
    style: IconButton.styleFrom(minimumSize: const Size(44, 44), foregroundColor: AppColors.tealDark),
    icon: Icon(icon, size: 22),
  );
}

/// Small outlined button for secondary actions under the items.
class _QuietAction extends StatelessWidget {
  const _QuietAction({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onTap,
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(44, 48),
      foregroundColor: AppColors.tealDark,
      side: const BorderSide(color: AppColors.lineStrong),
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      textStyle: const TextStyle(fontFamily: 'Figtree', fontSize: 15, fontWeight: FontWeight.w700),
      padding: const EdgeInsets.symmetric(horizontal: 10),
    ),
    icon: Icon(icon, size: 20),
    label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
}

class _DetailsSummary extends StatelessWidget {
  const _DetailsSummary({required this.draft, required this.currency, required this.onTap});
  final DraftBill draft;
  final String currency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final parts = [
      if (draft.patientName.trim().isNotEmpty) draft.patientName.trim(),
      if (draft.customerPhone.trim().isNotEmpty) draft.customerPhone.trim(),
      if (draft.doctorFee > 0) "Doctor's fee ${money(draft.doctorFee, currency)}",
      if (draft.otherCharges > 0) 'Other ${money(draft.otherCharges, currency)}',
      if (draft.discount > 0) 'Discount ${money(draft.discount, currency)}',
    ];
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Text(parts.join('  ·  '), style: AppText.secondary.copyWith(fontSize: 14)),
      ),
    );
  }
}

/// Patient name, WhatsApp number, doctor's fee and discount.
class _DetailsSheet extends StatefulWidget {
  const _DetailsSheet();

  @override
  State<_DetailsSheet> createState() => _DetailsSheetState();
}

class _DetailsSheetState extends State<_DetailsSheet> {
  late final AppStore _store = StoreScope.read(context);
  late final _patient = TextEditingController(text: _store.draft.patientName);
  late final _phone = TextEditingController(text: _store.draft.customerPhone);
  late final _fee = TextEditingController(text: _num(_store.draft.doctorFee));
  late final _discount = TextEditingController(text: _num(_store.draft.discount));

  String _num(double v) => v == 0 ? '' : (v == v.roundToDouble() ? '${v.toInt()}' : '$v');

  @override
  void dispose() {
    _patient.dispose();
    _phone.dispose();
    _fee.dispose();
    _discount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _store.currency;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(AppSpace.page, 0, AppSpace.page, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Patient & fees', style: AppText.title),
            const SizedBox(height: 4),
            Text('All optional.', style: AppText.secondary),
            const SizedBox(height: 18),
            LabeledField(
              label: 'Patient name',
              controller: _patient,
              hint: 'Walk-in patient',
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              onChanged: (v) => _store.updateDraftExtras(patientName: v),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'WhatsApp number',
              controller: _phone,
              hint: '0300 1234567',
              helper: 'The bill can be sent to this number on WhatsApp.',
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              onChanged: (v) => _store.updateDraftExtras(customerPhone: v),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: LabeledField(
                    label: "Doctor's fee",
                    controller: _fee,
                    hint: '0',
                    prefixText: c,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: moneyInput,
                    onChanged: (v) => _store.updateDraftExtras(doctorFee: parseAmount(v) ?? 0),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: LabeledField(
                    label: 'Discount',
                    controller: _discount,
                    hint: '0',
                    prefixText: c,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: moneyInput,
                    onChanged: (v) => _store.updateDraftExtras(discount: parseAmount(v) ?? 0),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            PrimaryButton(label: 'Done', icon: Icons.check_rounded, onPressed: () => Navigator.pop(context)),
          ],
        ),
      ),
    );
  }
}

/// Adds a one-off item such as an ultrasound or lab test with its price.
class _OtherItemSheet extends StatefulWidget {
  const _OtherItemSheet({required this.currency});
  final String currency;

  @override
  State<_OtherItemSheet> createState() => _OtherItemSheetState();
}

class _OtherItemSheetState extends State<_OtherItemSheet> {
  final _name = TextEditingController();
  final _price = TextEditingController();
  final _priceFocus = FocusNode();
  bool _tried = false;

  static const _ideas = ['Ultrasound', 'Lab test', 'Injection fee', 'Dressing', 'Drip (IV)'];

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _priceFocus.dispose();
    super.dispose();
  }

  void _add() {
    setState(() => _tried = true);
    final price = parseAmount(_price.text);
    if (_name.text.trim().isEmpty || price == null || price <= 0) return;
    Navigator.pop(context, (_name.text.trim(), price));
  }

  @override
  Widget build(BuildContext context) {
    final price = parseAmount(_price.text);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(AppSpace.page, 0, AppSpace.page, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add other item', style: AppText.title),
            const SizedBox(height: 4),
            Text('For services like an ultrasound. To keep a fixed price, add it under Medicines as a Service.', style: AppText.secondary),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final idea in _ideas)
                  ChoicePill(
                    label: idea,
                    selected: _name.text == idea,
                    onTap: () {
                      setState(() => _name.text = idea);
                      _priceFocus.requestFocus();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            LabeledField(
              label: 'What is it?',
              controller: _name,
              hint: 'e.g. Ultrasound',
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              errorText: _tried && _name.text.trim().isEmpty ? 'Please type what it is' : null,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _priceFocus.requestFocus(),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Price',
              controller: _price,
              focusNode: _priceFocus,
              hint: '0',
              prefixText: widget.currency,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: moneyInput,
              errorText: _tried && (price == null || price <= 0) ? 'Please enter the price' : null,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _add(),
            ),
            const SizedBox(height: 22),
            PrimaryButton(label: 'Add to bill', icon: Icons.add_rounded, color: AppColors.add, onPressed: _add),
          ],
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.label, required this.amount, required this.caption, required this.button, this.adding = false});
  final String label;

  /// Amber while a medicine is being added, so it never looks like the bill total.
  final bool adding;
  final String amount;
  final String caption;
  final Widget button;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: adding ? AppColors.addSoft : AppColors.surface,
      border: Border(top: BorderSide(color: adding ? AppColors.addLine : AppColors.line)),
    ),
    padding: const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 10),
    child: Row(
      children: [
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: AppText.label.copyWith(fontSize: 13, color: adding ? AppColors.addDark : null)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  child: Text(
                    amount,
                    key: ValueKey(amount),
                    style: AppText.bigMoney.copyWith(fontSize: 26, color: adding ? AppColors.addDark : null),
                  ),
                ),
              ),
              Text(caption, style: AppText.secondary.copyWith(fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(flex: 6, child: button),
      ],
    ),
  );
}

class _EmptyCatalogue extends StatelessWidget {
  const _EmptyCatalogue({super.key, required this.onAdd, required this.onSamples});
  final VoidCallback onAdd;
  final VoidCallback onSamples;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 4, AppSpace.page, 24),
      children: [
        AppCard(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
          child: Column(
            children: [
              const IconBubble(Icons.medication_rounded, size: 64),
              const SizedBox(height: 14),
              Text('First, add your medicines', style: AppText.section.copyWith(fontSize: 19)),
              const SizedBox(height: 6),
              Text(
                'Once a medicine is saved, you can find it here and bill it in seconds.',
                style: AppText.secondary,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              PrimaryButton(label: 'Add your first medicine', icon: Icons.add_rounded, onPressed: onAdd),
              const SizedBox(height: 6),
              TextButton(onPressed: onSamples, child: const Text('Or try with sample medicines')),
            ],
          ),
        ),
        const SizedBox(height: 14),
        PricingExampleCard(currency: store.currency),
      ],
    );
  }
}
