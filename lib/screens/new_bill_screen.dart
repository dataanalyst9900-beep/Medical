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

/// The first screen: search a medicine, pick how many, generate the bill.
class NewBillScreen extends StatefulWidget {
  const NewBillScreen({super.key, this.onOpenMedicines});
  final VoidCallback? onOpenMedicines;

  @override
  State<NewBillScreen> createState() => _NewBillScreenState();
}

/// Height of the Grand total bar, so messages appear above it.
const _barLift = 96.0;

class _NewBillScreenState extends State<NewBillScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  Medicine? _selected;
  int _qty = 1;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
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

  void _cancelSelection() => setState(() => _selected = null);

  void _addSelected() {
    final store = StoreScope.read(context);
    final m = _selected!;
    final before = store.snapshotDraft();
    store.addToDraft(m, _qty);
    setState(() => _selected = null);
    showToast(context, 'Medicine added', onUndo: () => store.restoreDraft(before), lift: _barLift);
  }

  Future<void> _addNewMedicine(String name) async {
    _searchFocus.unfocus();
    final m = await showMedicineForm(context, initialName: name);
    if (!mounted || m == null) return;
    showToast(context, 'Medicine saved', lift: _barLift);
    _select(m);
  }

  Future<int?> _askQuantity(String unit, int current) {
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
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('How many ${unit}s?', style: AppText.section.copyWith(fontSize: 20)),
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
              Row(children: [
                Expanded(child: SoftButton(label: 'Cancel', onPressed: () => Navigator.pop(ctx))),
                const SizedBox(width: 12),
                Expanded(child: PrimaryButton(label: 'Done', height: 54, onPressed: done)),
              ]),
            ]),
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

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final draft = store.draft;
    final catalogueEmpty = store.medicines.isEmpty;
    final hideTotal = _searchFocus.hasFocus && _selected == null;
    final selected = _selected;

    return Column(children: [
      _Header(clinic: store.settings.displayName, billNo: store.settings.nextBillNumber),
      Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.page, 4, AppSpace.page, 12),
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
                      padding: const EdgeInsets.fromLTRB(AppSpace.page, 2, AppSpace.page, 24),
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      children: [
                        AnimatedSize(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: _selected == null
                              ? const SizedBox(width: double.infinity)
                              : Padding(
                                  padding: const EdgeInsets.only(bottom: 18),
                                  child: _QuantityCard(
                                    medicine: _selected!,
                                    qty: _qty,
                                    currency: store.currency,
                                    onMinus: _qty > 1 ? () => setState(() => _qty--) : null,
                                    onPlus: () => setState(() => _qty++),
                                    onSet: (v) => setState(() => _qty = v),
                                    onTapNumber: () async {
                                      final v = await _askQuantity(_selected!.unit, _qty);
                                      if (v != null) setState(() => _qty = v);
                                    },
                                    onCancel: _cancelSelection,
                                  ),
                                ),
                        ),
                        _ItemsSection(
                          draft: draft,
                          currency: store.currency,
                          onEditQty: (line) async {
                            final v = await _askQuantity(line.unit, line.quantity);
                            if (v != null) store.setLineQuantity(line.medicineId, v);
                          },
                        ),
                        const SizedBox(height: 14),
                        _ExtrasCard(key: ObjectKey(draft), draft: draft, currency: store.currency),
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
          caption: '$_qty ${plural(selected.unit, _qty)}',
          button: PrimaryButton(label: 'Add to bill', icon: Icons.add_rounded, height: 62, onPressed: _addSelected),
        )
      else if (!hideTotal)
        _BottomBar(
          label: 'Grand total',
          amount: money(draft.total, store.currency),
          caption: draft.lines.isEmpty
              ? 'Nothing added'
              : '${draft.lines.length} ${plural('medicine', draft.lines.length)}${draft.hasExtras ? ' + extras' : ''}',
          button: PrimaryButton(
            label: 'Generate Bill',
            icon: Icons.receipt_long_rounded,
            height: 62,
            onPressed: draft.lines.isEmpty ? null : _generate,
          ),
        ),
    ]);
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.clinic, required this.billNo});
  final String clinic;
  final int billNo;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.page, 14, AppSpace.page, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const ClinicMark(size: 26),
            const SizedBox(width: 8),
            Expanded(child: Text(clinic, style: AppText.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: AppColors.line)),
              child: Text('Bill #$billNo', style: AppText.label.copyWith(fontSize: 13)),
            ),
          ]),
          const SizedBox(height: 10),
          Text('Create a New Bill', style: AppText.hero.copyWith(fontSize: MediaQuery.sizeOf(context).height < 700 ? 26 : 30)),
        ]),
      );
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.controller, required this.focusNode, required this.onChanged, required this.onClear, this.enabled = true});
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final focused = focusNode.hasFocus;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: focused
            ? [BoxShadow(color: AppColors.teal.withValues(alpha: 0.16), blurRadius: 0, spreadRadius: 4)]
            : softShadow,
      ),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        enabled: enabled,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        textCapitalization: TextCapitalization.words,
        style: AppText.body.copyWith(fontSize: 18, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: 'Search medicine by name...',
          hintStyle: AppText.body.copyWith(fontSize: 18, color: AppColors.muted),
          contentPadding: const EdgeInsets.symmetric(vertical: 20),
          prefixIcon: const Padding(
            padding: EdgeInsets.only(left: 16, right: 10),
            child: Icon(Icons.search_rounded, color: AppColors.teal, size: 28),
          ),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(tooltip: 'Clear search', onPressed: onClear, icon: const Icon(Icons.cancel_rounded, color: AppColors.muted)),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: const BorderSide(color: AppColors.line, width: 1.4)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: const BorderSide(color: AppColors.line, width: 1.4)),
          disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: const BorderSide(color: AppColors.line, width: 1.4)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: const BorderSide(color: AppColors.teal, width: 2)),
        ),
      ),
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({super.key, required this.query, required this.results, required this.currency, required this.onPick, required this.onAddNew});
  final String query;
  final List<Medicine> results;
  final String currency;
  final ValueChanged<Medicine> onPick;
  final ValueChanged<String> onAddNew;

  @override
  Widget build(BuildContext context) {
    if (results.isEmpty) {
      return ListView(padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 24), children: [
        EmptyState(
          icon: Icons.search_off_rounded,
          title: 'No medicine called "${query.trim()}" yet',
          message: 'Check the spelling, or add it to your medicines now.',
          action: SoftButton(label: 'Add "${query.trim()}"', icon: Icons.add_rounded, expand: false, onPressed: () => onAddNew(query.trim())),
        ),
      ]);
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 2, AppSpace.page, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: results.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        if (i == 0) return SectionLabel('Tap a medicine to add it');
        final m = results[i - 1];
        return MedicineRow(medicine: m, currency: currency, onTap: () => onPick(m));
      },
    );
  }
}

class _QuantityCard extends StatelessWidget {
  const _QuantityCard({
    required this.medicine,
    required this.qty,
    required this.currency,
    required this.onMinus,
    required this.onPlus,
    required this.onSet,
    required this.onTapNumber,
    required this.onCancel,
  });

  final Medicine medicine;
  final int qty;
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
      borderColor: AppColors.teal.withValues(alpha: 0.35),
      padding: const EdgeInsets.fromLTRB(18, 16, 10, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconBubble(formIcon(medicine.form), size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(medicine.name, style: AppText.section.copyWith(fontSize: 18)),
              const SizedBox(height: 2),
              Text('${money(medicine.unitPrice, currency)} per ${medicine.unit}', style: AppText.secondary),
            ]),
          ),
          IconButton(tooltip: 'Cancel', onPressed: onCancel, icon: const Icon(Icons.close_rounded, color: AppColors.muted)),
        ]),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Row(children: [
            RoundIconButton(icon: Icons.remove_rounded, onPressed: onMinus, size: 60, tooltip: 'One less'),
            Expanded(
              child: Semantics(
                button: true,
                label: 'Quantity $qty. Tap to type a number',
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: onTapNumber,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 140),
                        transitionBuilder: (c, a) => ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: c)),
                        child: Text('$qty', key: ValueKey(qty), style: AppText.hero.copyWith(fontSize: 38, fontFeatures: tabular)),
                      ),
                      Text(plural(medicine.unit, qty), style: AppText.secondary),
                    ]),
                  ),
                ),
              ),
            ),
            RoundIconButton(icon: Icons.add_rounded, onPressed: onPlus, size: 60, tooltip: 'One more', filled: true),
          ]),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Row(children: [
            for (final n in quick) ...[
              Expanded(child: _QuickQty(n: n, selected: n == qty, onTap: () => onSet(n))),
              if (n != quick.last) const SizedBox(width: 8),
            ],
          ]),
        ),
      ]),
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
        color: selected ? AppColors.tealSoft : AppColors.bg,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: SizedBox(
            height: 46,
            child: Center(
              child: Text('$n', style: AppText.bodyStrong.copyWith(color: selected ? AppColors.tealDark : AppColors.ink, fontSize: 17)),
            ),
          ),
        ),
      );
}

class _ItemsSection extends StatelessWidget {
  const _ItemsSection({required this.draft, required this.currency, required this.onEditQty});
  final DraftBill draft;
  final String currency;
  final ValueChanged<BillLine> onEditQty;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.read(context);
    if (draft.lines.isEmpty) {
      return AppCard(
        padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 20),
        child: Column(children: [
          const IconBubble(Icons.receipt_long_rounded, size: 56),
          const SizedBox(height: 12),
          Text('No medicines added yet', style: AppText.section),
          const SizedBox(height: 4),
          Text('Search above to add the first one.', style: AppText.secondary, textAlign: TextAlign.center),
        ]),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionLabel(
        'ITEMS IN THIS BILL  ·  ${draft.lines.length}',
        trailing: TextButton(
          onPressed: () async {
            final ok = await confirmAction(context,
                title: 'Clear this bill?', message: 'All medicines on this bill will be removed.', confirmLabel: 'Clear bill');
            if (!ok || !context.mounted) return;
            final before = store.snapshotDraft();
            store.clearDraft();
            showToast(context, 'Bill cleared', onUndo: () => store.restoreDraft(before), lift: _barLift);
          },
          child: const Text('Clear all'),
        ),
      ),
      for (final line in draft.lines) ...[
        _LineTile(
          line: line,
          currency: currency,
          onMinus: () {
            if (line.quantity > 1) {
              store.setLineQuantity(line.medicineId, line.quantity - 1);
            } else {
              final before = store.snapshotDraft();
              store.removeLine(line.medicineId);
              showToast(context, '${line.name} removed', onUndo: () => store.restoreDraft(before), lift: _barLift);
            }
          },
          onPlus: () => store.setLineQuantity(line.medicineId, line.quantity + 1),
          onEdit: () => onEditQty(line),
          onRemove: () {
            final before = store.snapshotDraft();
            store.removeLine(line.medicineId);
            showToast(context, '${line.name} removed', onUndo: () => store.restoreDraft(before), lift: _barLift);
          },
        ),
        const SizedBox(height: 10),
      ],
    ]);
  }
}

class _LineTile extends StatelessWidget {
  const _LineTile({required this.line, required this.currency, required this.onMinus, required this.onPlus, required this.onEdit, required this.onRemove});
  final BillLine line;
  final String currency;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
        child: Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(line.name, style: AppText.bodyStrong.copyWith(fontSize: 17)),
                const SizedBox(height: 2),
                Text('${money(line.unitPrice, currency)} per ${line.unit}', style: AppText.secondary.copyWith(fontSize: 14)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(money(line.amount, currency), style: AppText.money.copyWith(fontSize: 18)),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            RoundIconButton(icon: Icons.remove_rounded, onPressed: line.quantity > 1 ? onMinus : null, size: 44, tooltip: 'One less'),
            Flexible(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onEdit,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 84, minHeight: 44),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('${line.quantity} ${plural(line.unit, line.quantity)}',
                            style: AppText.bodyStrong.copyWith(fontSize: 16, fontFeatures: tabular)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            RoundIconButton(icon: Icons.add_rounded, onPressed: onPlus, size: 44, tooltip: 'One more'),
            const Spacer(),
            IconButton(
              tooltip: 'Remove from bill',
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline_rounded, color: AppColors.muted),
            ),
          ]),
        ]),
      );
}

/// Patient name, doctor's fee, other charges and discount: hidden until asked for.
class _ExtrasCard extends StatefulWidget {
  const _ExtrasCard({super.key, required this.draft, required this.currency});
  final DraftBill draft;
  final String currency;

  @override
  State<_ExtrasCard> createState() => _ExtrasCardState();
}

class _ExtrasCardState extends State<_ExtrasCard> {
  late bool _open = widget.draft.hasExtras;
  late final _patient = TextEditingController(text: widget.draft.patientName);
  late final _fee = TextEditingController(text: _num(widget.draft.doctorFee));
  late final _other = TextEditingController(text: _num(widget.draft.otherCharges));
  late final _discount = TextEditingController(text: _num(widget.draft.discount));

  String _num(double v) => v == 0 ? '' : (v == v.roundToDouble() ? '${v.toInt()}' : '$v');

  @override
  void dispose() {
    _patient.dispose();
    _fee.dispose();
    _other.dispose();
    _discount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.read(context);
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(children: [
        InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            child: Row(children: [
              const IconBubble(Icons.tune_rounded, size: 40, color: AppColors.muted, background: AppColors.bg),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Patient name & other charges', style: AppText.bodyStrong),
                  Text('Optional', style: AppText.secondary.copyWith(fontSize: 13.5)),
                ]),
              ),
              AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: const Duration(milliseconds: 200),
                child: const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.muted, size: 28),
              ),
            ]),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !_open
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                  child: Column(children: [
                    LabeledField(
                      label: 'Patient name',
                      controller: _patient,
                      hint: 'Walk-in patient',
                      textCapitalization: TextCapitalization.words,
                      onChanged: (v) => store.updateDraftExtras(patientName: v),
                    ),
                    const SizedBox(height: 14),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: LabeledField(
                          label: "Doctor's fee",
                          controller: _fee,
                          hint: '0',
                          prefixText: widget.currency,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: moneyInput,
                          onChanged: (v) => store.updateDraftExtras(doctorFee: parseAmount(v) ?? 0),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: LabeledField(
                          label: 'Other charges',
                          controller: _other,
                          hint: '0',
                          prefixText: widget.currency,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: moneyInput,
                          onChanged: (v) => store.updateDraftExtras(otherCharges: parseAmount(v) ?? 0),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 14),
                    LabeledField(
                      label: 'Discount',
                      controller: _discount,
                      hint: '0',
                      prefixText: widget.currency,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: moneyInput,
                      onChanged: (v) => store.updateDraftExtras(discount: parseAmount(v) ?? 0),
                    ),
                  ]),
                ),
        ),
      ]),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.label, required this.amount, required this.caption, required this.button});
  final String label;
  final String amount;
  final String caption;
  final Widget button;

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          boxShadow: [BoxShadow(color: Color(0x1414211F), blurRadius: 24, offset: Offset(0, -6))],
        ),
        padding: const EdgeInsets.fromLTRB(AppSpace.page, 14, AppSpace.page, 14),
        child: Row(children: [
          Expanded(
            flex: 5,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: AppText.label),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  child: Text(amount, key: ValueKey(amount), style: AppText.bigMoney),
                ),
              ),
              Text(caption, style: AppText.secondary.copyWith(fontSize: 13.5), maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(flex: 6, child: button),
        ]),
      );
}

class _EmptyCatalogue extends StatelessWidget {
  const _EmptyCatalogue({super.key, required this.onAdd, required this.onSamples});
  final VoidCallback onAdd;
  final VoidCallback onSamples;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return ListView(padding: const EdgeInsets.fromLTRB(AppSpace.page, 4, AppSpace.page, 24), children: [
      AppCard(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
        child: Column(children: [
          const IconBubble(Icons.medication_rounded, size: 64),
          const SizedBox(height: 14),
          Text('First, add your medicines', style: AppText.section.copyWith(fontSize: 19)),
          const SizedBox(height: 6),
          Text('Once a medicine is saved, you can find it here and bill it in seconds.',
              style: AppText.secondary, textAlign: TextAlign.center),
          const SizedBox(height: 18),
          PrimaryButton(label: 'Add your first medicine', icon: Icons.add_rounded, onPressed: onAdd),
          const SizedBox(height: 6),
          TextButton(onPressed: onSamples, child: const Text('Or try with sample medicines')),
        ]),
      ),
      const SizedBox(height: 14),
      PricingExampleCard(currency: store.currency),
    ]);
  }
}
