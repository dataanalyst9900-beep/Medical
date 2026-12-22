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

/// Opens the bill being made (or a fresh one) with a soft rise-and-fade.
Future<void> openBillFlow(BuildContext context) {
  FocusManager.instance.primaryFocus?.unfocus();
  return Navigator.of(context).push(billFlowRoute());
}

Route<void> billFlowRoute() => PageRouteBuilder<void>(
  transitionDuration: const Duration(milliseconds: 380),
  reverseTransitionDuration: const Duration(milliseconds: 260),
  pageBuilder: (_, _, _) => const NewBillFlow(),
  transitionsBuilder: (_, anim, _, child) {
    final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(curved),
        child: child,
      ),
    );
  },
);

/// A bill in three calm steps: medicines, then fees and charges, then the
/// patient. Every step can be skipped except that a bill needs something to
/// charge for (a medicine, a service or a fee).
class NewBillFlow extends StatefulWidget {
  const NewBillFlow({super.key});

  @override
  State<NewBillFlow> createState() => _NewBillFlowState();
}

class _NewBillFlowState extends State<NewBillFlow> {
  final _pages = PageController();
  int _step = 0;

  static const _titles = ['Medicines', 'Fees', 'Patient'];

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _goTo(int step) {
    FocusManager.instance.primaryFocus?.unfocus();
    HapticFeedback.selectionClick();
    setState(() => _step = step);
    _pages.animateToPage(step, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
  }

  Future<void> _create() async {
    final store = StoreScope.read(context);
    if (store.draft.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final short = store.stockShortages();
    if (short.isNotEmpty) {
      final names = [for (final e in short.entries) '${store.medicineById(e.key)?.name ?? ''}: ${e.value.toLowerCase()}'];
      final ok = await confirmAction(
        context,
        title: 'Not enough stock',
        message: '${names.join('\n')}\n\nCreate the bill anyway?',
        confirmLabel: 'Create anyway',
        destructive: false,
        icon: Icons.warning_amber_rounded,
      );
      if (!ok || !mounted) return;
    }
    ScaffoldMessenger.of(context).clearSnackBars();
    final bill = store.generateBill();
    await Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (_, _, _) => InvoiceScreen(billId: bill.id, justCreated: true),
        transitionsBuilder: (_, anim, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
          child: ScaleTransition(
            scale: Tween(begin: 0.97, end: 1.0).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
            child: child,
          ),
        ),
      ),
    );
  }

  Future<void> _close() async {
    final store = StoreScope.read(context);
    final draft = store.draft;
    if (draft.isEditing) {
      final ok = await confirmAction(
        context,
        title: 'Stop editing?',
        message: 'Bill #${draft.editingBillNumber} stays as it was saved.',
        confirmLabel: 'Stop editing',
        destructive: false,
        icon: Icons.edit_off_rounded,
      );
      if (!ok) return;
      store.clearDraft();
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final draft = store.draft;
    final number = draft.editingBillNumber ?? store.settings.nextBillNumber;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_step > 0) {
          _goTo(_step - 1);
        } else {
          _close();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 20, 0),
                child: Row(
                  children: [
                    BackCircleButton(icon: Icons.close_rounded, label: 'Close', onPressed: _close),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        draft.isEditing ? 'Edit Bill #$number' : 'New Bill',
                        style: AppText.title.copyWith(fontSize: 22),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (!draft.isEditing) Text('#$number', style: AppText.label.copyWith(fontSize: 14)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.page, 14, AppSpace.page, 6),
                child: _Steps(step: _step, titles: _titles, onTap: (i) => i < _step ? _goTo(i) : null),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  physics: const NeverScrollableScrollPhysics(),
                  children: const [_MedicinesStep(), _FeesStep(), _PatientStep()],
                ),
              ),
              // While typing, the keyboard needs the room: the bar hides on the search
              // step and shrinks to its buttons on the others.
              if (!(keyboardOpen && _step == 0))
                _FlowBar(
                  compact: keyboardOpen,
                  total: draft.total,
                  currency: store.currency,
                  caption: _caption(draft),
                  step: _step,
                  canCreate: !draft.isEmpty,
                  editing: draft.isEditing,
                  onBack: _step == 0 ? null : () => _goTo(_step - 1),
                  onNext: _step < 2 ? () => _goTo(_step + 1) : _create,
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _caption(DraftBill d) {
    final parts = <String>[
      if (d.medicineLines.isNotEmpty) '${d.medicineLines.length} ${plural('medicine', d.medicineLines.length)}',
      if (d.doctorFee > 0) 'fee',
      if (d.chargeLines.isNotEmpty || d.otherCharges > 0) 'charges',
    ];
    return parts.isEmpty ? 'Nothing added yet' : parts.join(' + ');
  }
}

/// Three dots joined by a line that fills as the bill moves forward.
class _Steps extends StatelessWidget {
  const _Steps({required this.step, required this.titles, required this.onTap});
  final int step;
  final List<String> titles;
  final void Function(int) onTap;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < titles.length; i++) ...[
        Expanded(
          child: Semantics(
            button: i < step,
            label: 'Step ${i + 1}, ${titles[i]}',
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onTap(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 380),
                      curve: Curves.easeOutCubic,
                      height: 5,
                      decoration: BoxDecoration(color: i <= step ? AppColors.teal : AppColors.line, borderRadius: BorderRadius.circular(3)),
                    ),
                    const SizedBox(height: 6),
                    AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 250),
                      style: AppText.label.copyWith(
                        fontSize: 13,
                        color: i == step ? AppColors.tealDark : (i < step ? AppColors.ink : AppColors.muted),
                        fontWeight: i == step ? FontWeight.w800 : FontWeight.w600,
                      ),
                      child: Text('${i + 1}  ${titles[i]}', maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (i < titles.length - 1) const SizedBox(width: 8),
      ],
    ],
  );
}

class _FlowBar extends StatelessWidget {
  const _FlowBar({
    required this.total,
    required this.currency,
    required this.caption,
    required this.step,
    required this.canCreate,
    required this.editing,
    required this.onBack,
    required this.onNext,
    this.compact = false,
  });

  final bool compact;
  final double total;
  final String currency;
  final String caption;
  final int step;
  final bool canCreate;
  final bool editing;
  final VoidCallback? onBack;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final last = step == 2;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!compact) ...[
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Total', style: AppText.label.copyWith(fontSize: 13)),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(end: total),
                          duration: const Duration(milliseconds: 380),
                          curve: Curves.easeOutCubic,
                          builder: (_, v, _) => Text(money(v, currency), style: AppText.bigMoney.copyWith(fontSize: 26)),
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: Text(
                    caption,
                    style: AppText.secondary.copyWith(fontSize: 13.5),
                    textAlign: TextAlign.right,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                child: onBack == null
                    ? const SizedBox(height: 54)
                    : Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: SizedBox(
                          height: 54,
                          child: OutlinedButton.icon(
                            onPressed: onBack,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.ink,
                              side: const BorderSide(color: AppColors.lineStrong),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                            ),
                            icon: const Icon(Icons.arrow_back_rounded),
                            label: const Text('Back'),
                          ),
                        ),
                      ),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: PrimaryButton(
                    key: ValueKey(step),
                    label: last ? (editing ? 'Save changes' : 'Create bill') : 'Next',
                    icon: last ? Icons.receipt_long_rounded : Icons.arrow_forward_rounded,
                    height: 54,
                    onPressed: last && !canCreate ? null : onNext,
                  ),
                ),
              ),
            ],
          ),
          if (last && !canCreate)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Add a medicine, a fee or a charge first', style: AppText.secondary.copyWith(fontSize: 13.5)),
            ),
        ],
      ),
    );
  }
}

/// Big heading and one friendly line, at the top of each step.
class _StepTitle extends StatelessWidget {
  const _StepTitle(this.title, this.subtitle);
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppText.title.copyWith(fontSize: 26)),
        const SizedBox(height: 2),
        Text(subtitle, style: AppText.secondary),
      ],
    ),
  );
}

// ───────────────────────────── Step 1: medicines ─────────────────────────────

class _MedicinesStep extends StatefulWidget {
  const _MedicinesStep();

  @override
  State<_MedicinesStep> createState() => _MedicinesStepState();
}

class _MedicinesStepState extends State<_MedicinesStep> with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  final _focus = FocusNode();
  String? _justAdded;
  Timer? _flash;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _flash?.cancel();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _add(Medicine m, {int? quantity}) async {
    final store = StoreScope.read(context);
    if (m.needsPackSize) {
      // First time this medicine is billed: learn its pack size once.
      final n = await _askNumber(
        title: m.name,
        question: 'How many ${m.unit}s in one ${m.form.packWord}?',
        note: 'Saved for next time. Enter 1 if it is only sold as a whole ${m.form.packWord}.',
        initial: '',
        action: 'Save',
      );
      if (n == null || !mounted) return;
      store.updateMedicine(m.copyWith(unitsPerPack: n));
      m = store.medicineById(m.id) ?? m;
    }
    final qty = quantity ?? store.suggestedQuantity(m);
    final before = store.snapshotDraft();
    final left = store.stockAfter(m, qty);
    store.addToDraft(m, qty);
    HapticFeedback.lightImpact();
    _search.clear();
    _flash?.cancel();
    setState(() => _justAdded = m.id);
    _flash = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _justAdded = null);
    });
    if (left != null && left < 0) {
      final had = left + qty;
      showToast(
        context,
        had <= 0
            ? '${m.name} added, but stock shows none left'
            : '${m.name} added, but only ${m.stockLabel(had).replaceAll(' left', '')} in stock',
        icon: Icons.warning_amber_rounded,
        onUndo: () => store.restoreDraft(before),
        lift: 150,
      );
    }
  }

  /// Changes a line's quantity and warns the moment it goes past the stock.
  void _setQty(BillLine line, int quantity) {
    final store = StoreScope.read(context);
    final m = store.medicineById(line.medicineId);
    final wasShort = store.stockShortages().containsKey(line.medicineId);
    final before = store.snapshotDraft();
    store.setLineQuantity(line.medicineId, quantity);
    if (m == null || wasShort) return;
    final msg = store.stockShortages()[m.id];
    if (msg != null) {
      HapticFeedback.mediumImpact();
      showToast(
        context,
        '${m.name}: ${msg.toLowerCase()}',
        icon: Icons.warning_amber_rounded,
        onUndo: () => store.restoreDraft(before),
        lift: 150,
      );
    }
  }

  Future<int?> _askQuantity(BillLine line) =>
      _askNumber(title: line.name, question: 'How many?', initial: '${line.quantity}', action: 'Done');

  Future<int?> _askNumber({
    required String title,
    required String question,
    String? note,
    required String initial,
    required String action,
  }) {
    final c = TextEditingController(text: initial);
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
                Text(title, style: AppText.section.copyWith(fontSize: 19), textAlign: TextAlign.center),
                const SizedBox(height: 4),
                Text(question, style: AppText.bodyStrong, textAlign: TextAlign.center),
                if (note != null) ...[
                  const SizedBox(height: 4),
                  Text(note, style: AppText.secondary.copyWith(fontSize: 13.5), textAlign: TextAlign.center),
                ],
                const SizedBox(height: 14),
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
                      child: PrimaryButton(label: action, height: 54, onPressed: done),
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

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final store = StoreScope.of(context);
    final draft = store.draft;
    final lines = draft.medicineLines;
    final query = _search.text.trim();
    final results = query.isEmpty ? const <Medicine>[] : store.searchMedicines(query).take(6).toList();
    final showDrop = query.isNotEmpty;
    final shortages = store.stockShortages();

    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        // The title steps aside while searching so the matches get the room.
        AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: showDrop
              ? const SizedBox(width: double.infinity, height: 4)
              : const _StepTitle('Medicines', 'Search and tap to add. No medicines? Just tap Next.'),
        ),
        _SearchField(
          controller: _search,
          focusNode: _focus,
          onChanged: (_) => setState(() {}),
          onClear: () => setState(() => _search.clear()),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: showDrop
              ? Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _Dropdown(
                    query: query,
                    results: results,
                    currency: store.currency,
                    onAdd: _add,
                    onCreated: (m) => _add(m, quantity: 1),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: 18),
        if (lines.isEmpty && !showDrop)
          const _EmptyHint(
            icon: Icons.medication_outlined,
            title: 'No medicines on this bill',
            message: 'That is fine for a consultation. Tap Next for the doctor\'s fee.',
          )
        else if (lines.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text('ON THIS BILL · ${lines.length}', style: AppText.label.copyWith(fontSize: 13)),
          ),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < lines.length; i++) ...[
                  _LineRow(
                    key: ValueKey(lines[i].medicineId),
                    line: lines[i],
                    currency: store.currency,
                    highlight: lines[i].medicineId == _justAdded,
                    onMinus: () {
                      final l = lines[i];
                      if (l.quantity > 1) {
                        _setQty(l, l.quantity - 1);
                      } else {
                        final before = store.snapshotDraft();
                        store.removeLine(l.medicineId);
                        showToast(context, '${l.name} removed', onUndo: () => store.restoreDraft(before), lift: 150);
                      }
                    },
                    stockWarning: shortages[lines[i].medicineId],
                    onPlus: () => _setQty(lines[i], lines[i].quantity + 1),
                    onEdit: () async {
                      final line = lines[i];
                      final v = await _askQuantity(line);
                      if (v != null && mounted) _setQty(line, v);
                    },
                  ),
                  if (i < lines.length - 1) const Divider(height: 1, indent: 14, endIndent: 14, color: AppColors.line),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.focusNode, required this.onChanged, required this.onClear});
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: AppColors.line, width: 1.2),
    );
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      textCapitalization: TextCapitalization.characters,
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
        filled: true,
        fillColor: AppColors.surface,
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(borderSide: const BorderSide(color: AppColors.teal, width: 2)),
      ),
    );
  }
}

/// Matching medicines right under the search box, each with an Add button,
/// and a quick way to save a medicine that is not in the list yet.
class _Dropdown extends StatefulWidget {
  const _Dropdown({required this.query, required this.results, required this.currency, required this.onAdd, required this.onCreated});
  final String query;
  final List<Medicine> results;
  final String currency;
  final void Function(Medicine) onAdd;
  final void Function(Medicine) onCreated;

  @override
  State<_Dropdown> createState() => _DropdownState();
}

class _DropdownState extends State<_Dropdown> {
  bool _creating = false;
  final _price = TextEditingController();
  final _pieces = TextEditingController();
  bool _tried = false;

  @override
  void didUpdateWidget(covariant _Dropdown old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query && _creating && widget.results.any((m) => m.name.toLowerCase() == widget.query.toLowerCase())) {
      setState(() => _creating = false);
    }
  }

  @override
  void dispose() {
    _price.dispose();
    _pieces.dispose();
    super.dispose();
  }

  void _saveNew() {
    final store = StoreScope.read(context);
    setState(() => _tried = true);
    final price = parseAmount(_price.text);
    if (price == null || price <= 0) return;
    if (store.nameTaken(widget.query)) return;
    final pieces = int.tryParse(_pieces.text.trim()) ?? 1;
    final m = store.addMedicine(
      name: widget.query,
      form: pieces > 1 ? MedicineForm.tablet : MedicineForm.other,
      packPrice: price,
      unitsPerPack: pieces < 1 ? 1 : pieces,
    );
    _price.clear();
    _pieces.clear();
    setState(() {
      _creating = false;
      _tried = false;
    });
    widget.onCreated(m);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final exact = widget.results.any((m) => m.name.toLowerCase() == widget.query.toLowerCase());
    final price = parseAmount(_price.text);
    return Material(
      color: AppColors.surface,
      elevation: 0,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.line),
          boxShadow: const [BoxShadow(color: Color(0x1414211F), blurRadius: 18, offset: Offset(0, 6))],
        ),
        child: Column(
          children: [
            for (var i = 0; i < widget.results.length; i++) ...[
              _ResultRow(
                medicine: widget.results[i],
                currency: widget.currency,
                inDraft: store.quantityInDraft(widget.results[i].id),
                onAdd: () => widget.onAdd(widget.results[i]),
              ),
              const Divider(height: 1, indent: 14, endIndent: 14, color: AppColors.line),
            ],
            if (widget.results.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: Row(
                  children: [
                    const Icon(Icons.search_off_rounded, color: AppColors.muted, size: 20),
                    const SizedBox(width: 8),
                    Expanded(child: Text('No medicine called "${widget.query}" yet', style: AppText.secondary)),
                  ],
                ),
              ),
            if (!exact)
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: !_creating
                    ? InkWell(
                        onTap: () => setState(() => _creating = true),
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          child: Row(
                            children: [
                              const IconBubble(Icons.add_rounded, size: 36),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Add "${widget.query.toUpperCase()}" as a new medicine',
                                  style: AppText.bodyStrong.copyWith(color: AppColors.tealDark, fontSize: 15.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('New medicine: ${widget.query.toUpperCase()}', style: AppText.bodyStrong),
                            const SizedBox(height: 10),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: _MiniField(
                                    label: 'Pack price',
                                    controller: _price,
                                    prefix: widget.currency,
                                    autofocus: true,
                                    decimal: true,
                                    error: _tried && (price == null || price <= 0) ? 'Enter a price' : null,
                                    onChanged: () => setState(() {}),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _MiniField(
                                    label: 'Pieces in pack',
                                    controller: _pieces,
                                    hint: '1',
                                    onChanged: () => setState(() {}),
                                    onSubmitted: _saveNew,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                TextButton(onPressed: () => setState(() => _creating = false), child: const Text('Cancel')),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: PrimaryButton(label: 'Save & add', icon: Icons.add_rounded, height: 48, onPressed: _saveNew),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MiniField extends StatelessWidget {
  const _MiniField({
    required this.label,
    required this.controller,
    this.prefix,
    this.hint,
    this.autofocus = false,
    this.decimal = false,
    this.error,
    required this.onChanged,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final String? prefix;
  final String? hint;
  final bool autofocus;
  final bool decimal;
  final String? error;
  final VoidCallback onChanged;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 6),
        child: Text(label, style: AppText.label.copyWith(fontSize: 13)),
      ),
      TextField(
        controller: controller,
        autofocus: autofocus,
        keyboardType: decimal ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.number,
        inputFormatters: decimal ? moneyInput : wholeNumberInput,
        onChanged: (_) => onChanged(),
        onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
        textInputAction: onSubmitted == null ? TextInputAction.next : TextInputAction.done,
        style: AppText.body.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          isDense: true,
          hintText: hint ?? '0',
          errorText: error,
          prefixText: prefix == null ? null : '$prefix ',
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        ),
      ),
    ],
  );
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.medicine, required this.currency, required this.inDraft, required this.onAdd});
  final Medicine medicine;
  final String currency;
  final int inDraft;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onAdd,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      child: Row(
        children: [
          IconBubble(formIcon(medicine.form), size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(medicine.name, style: AppText.bodyStrong.copyWith(fontSize: 15.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  medicine.isService
                      ? money(medicine.unitPrice, currency)
                      : medicine.needsPackSize
                      ? '${money(medicine.packPrice, currency)} per ${medicine.form.packWord}'
                      : '${money(medicine.unitPrice, currency)} per ${medicine.unit}',
                  style: AppText.secondary.copyWith(fontSize: 13.5),
                ),
                if (medicine.tracksStock) StockText(medicine: medicine),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: 'Add ${medicine.name}',
            child: Material(
              color: inDraft > 0 ? AppColors.teal : AppColors.tealSoft,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: onAdd,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44, minWidth: 72),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_rounded, size: 20, color: inDraft > 0 ? Colors.white : AppColors.tealDark),
                        const SizedBox(width: 4),
                        Text(
                          inDraft > 0 ? '$inDraft' : 'Add',
                          style: AppText.bodyStrong.copyWith(fontSize: 15, color: inDraft > 0 ? Colors.white : AppColors.tealDark),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _LineRow extends StatelessWidget {
  const _LineRow({
    super.key,
    required this.line,
    required this.currency,
    required this.onMinus,
    required this.onPlus,
    required this.onEdit,
    this.highlight = false,
    this.stockWarning,
  });

  final String? stockWarning;
  final BillLine line;
  final String currency;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final VoidCallback onEdit;
  final bool highlight;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 500),
    curve: Curves.easeOut,
    color: highlight
        ? AppColors.tealSofter
        : stockWarning != null
        ? AppColors.amberSoft
        : Colors.transparent,
    padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(line.name, style: AppText.bodyStrong.copyWith(fontSize: 15.5), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 1),
              Text(
                line.showsUnitPrice
                    ? '${money(line.amount, currency)} · ${money(line.unitPrice, currency)} each'
                    : money(line.amount, currency),
                style: AppText.secondary.copyWith(fontSize: 13.5, color: AppColors.tealDark, fontWeight: FontWeight.w700),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (stockWarning != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, size: 15, color: AppColors.amber),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          stockWarning!,
                          style: AppText.secondary.copyWith(fontSize: 13, color: AppColors.amber, fontWeight: FontWeight.w700),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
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
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                      child: Text(
                        '${line.quantity}',
                        key: ValueKey(line.quantity),
                        style: AppText.bodyStrong.copyWith(fontSize: 16, fontFeatures: tabular),
                      ),
                    ),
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

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.icon, required this.title, required this.message});
  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(AppRadius.card),
      border: Border.all(color: AppColors.lineStrong, width: 1.2),
    ),
    child: Column(
      children: [
        Icon(icon, color: AppColors.teal, size: 32),
        const SizedBox(height: 8),
        Text(title, style: AppText.bodyStrong, textAlign: TextAlign.center),
        const SizedBox(height: 2),
        Text(message, style: AppText.secondary.copyWith(fontSize: 14), textAlign: TextAlign.center),
      ],
    ),
  );
}

// ───────────────────────────── Step 2: fees ─────────────────────────────

class _FeesStep extends StatefulWidget {
  const _FeesStep();

  @override
  State<_FeesStep> createState() => _FeesStepState();
}

class _FeesStepState extends State<_FeesStep> with AutomaticKeepAliveClientMixin {
  late final AppStore _store = StoreScope.read(context);
  late final _fee = TextEditingController(text: _num(_store.draft.doctorFee));
  late final _discount = TextEditingController(text: _num(_store.draft.discount));
  final _chargeName = TextEditingController();
  final _chargePrice = TextEditingController();
  final _priceFocus = FocusNode();
  late bool _showDiscount = _store.draft.discount > 0;
  bool _tried = false;

  static const _ideas = ['Ultrasound', 'Lab test', 'Injection fee', 'Dressing', 'Drip (IV)'];

  @override
  bool get wantKeepAlive => true;

  String _num(double v) => v == 0 ? '' : (v == v.roundToDouble() ? '${v.toInt()}' : '$v');

  @override
  void dispose() {
    _fee.dispose();
    _discount.dispose();
    _chargeName.dispose();
    _chargePrice.dispose();
    _priceFocus.dispose();
    super.dispose();
  }

  /// The fees this clinic charges most, newest first, for one-tap picks.
  List<double> _usualFees() {
    final seen = <double>{};
    for (final b in _store.bills) {
      if (b.doctorFee > 0) seen.add(b.doctorFee);
      if (seen.length == 4) break;
    }
    final list = seen.toList();
    if (list.isEmpty) list.addAll([500, 1000, 1500]);
    return list;
  }

  void _setFee(double v) {
    _fee.text = _num(v);
    _store.updateDraftExtras(doctorFee: v);
    HapticFeedback.selectionClick();
    setState(() {});
  }

  void _addCharge() {
    setState(() => _tried = true);
    final name = _chargeName.text.trim();
    final price = parseAmount(_chargePrice.text);
    if (name.isEmpty || price == null || price <= 0) return;
    _store.addCustomItem(name, price);
    HapticFeedback.lightImpact();
    _chargeName.clear();
    _chargePrice.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _tried = false);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final store = StoreScope.of(context);
    final draft = store.draft;
    final c = store.currency;
    final charges = draft.chargeLines;
    final chargePrice = parseAmount(_chargePrice.text);
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        const _StepTitle("Doctor's fee & charges", 'Add the consultation fee and any services. All optional.'),
        AppCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const IconBubble(Icons.medical_services_rounded, size: 40),
                  const SizedBox(width: 12),
                  Text("Doctor's fee", style: AppText.section.copyWith(fontSize: 18)),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('doctorFee'),
                controller: _fee,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: moneyInput,
                style: AppText.hero.copyWith(fontSize: 30),
                onChanged: (v) {
                  _store.updateDraftExtras(doctorFee: parseAmount(v) ?? 0);
                  setState(() {});
                },
                decoration: InputDecoration(
                  hintText: '0',
                  prefixText: '$c  ',
                  prefixStyle: AppText.hero.copyWith(fontSize: 22, color: AppColors.muted),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in _usualFees()) ChoicePill(label: money(f, c), selected: draft.doctorFee == f, onTap: () => _setFee(f)),
                  ChoicePill(label: 'No fee', selected: draft.doctorFee == 0, onTap: () => _setFee(0)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text('OTHER CHARGES', style: AppText.label.copyWith(fontSize: 13)),
        ),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final l in charges) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle_rounded, color: AppColors.teal, size: 20),
                      const SizedBox(width: 10),
                      Expanded(child: Text(l.name, style: AppText.bodyStrong)),
                      Text(money(l.amount, c), style: AppText.money.copyWith(fontSize: 16)),
                      IconButton(
                        tooltip: 'Remove ${l.name}',
                        onPressed: () {
                          final before = store.snapshotDraft();
                          store.removeLine(l.medicineId);
                          showToast(context, '${l.name} removed', onUndo: () => store.restoreDraft(before), lift: 150);
                        },
                        icon: const Icon(Icons.close_rounded, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.line),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final idea in _ideas)
                          ChoicePill(
                            label: idea,
                            selected: _chargeName.text == idea,
                            onTap: () {
                              setState(() => _chargeName.text = idea);
                              _priceFocus.requestFocus();
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: _chargeName,
                            textCapitalization: TextCapitalization.sentences,
                            textInputAction: TextInputAction.next,
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => _priceFocus.requestFocus(),
                            style: AppText.body.copyWith(fontWeight: FontWeight.w600),
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: 'Charge name',
                              errorText: _tried && _chargeName.text.trim().isEmpty ? 'Type a name' : null,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _chargePrice,
                            focusNode: _priceFocus,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: moneyInput,
                            textInputAction: TextInputAction.done,
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => _addCharge(),
                            style: AppText.body.copyWith(fontWeight: FontWeight.w600),
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: 'Price',
                              errorText: _tried && (chargePrice == null || chargePrice <= 0) ? 'Price?' : null,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SoftButton(label: 'Add charge', icon: Icons.add_rounded, height: 48, onPressed: _addCharge),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _showDiscount
              ? LabeledField(
                  label: 'Discount',
                  controller: _discount,
                  hint: '0',
                  prefixText: c,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: moneyInput,
                  onChanged: (v) => _store.updateDraftExtras(discount: parseAmount(v) ?? 0),
                )
              : Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _showDiscount = true),
                    icon: const Icon(Icons.percent_rounded, size: 20),
                    label: const Text('Add a discount'),
                  ),
                ),
        ),
      ],
    );
  }
}

// ───────────────────────────── Step 3: patient ─────────────────────────────

class _PatientStep extends StatefulWidget {
  const _PatientStep();

  @override
  State<_PatientStep> createState() => _PatientStepState();
}

class _PatientStepState extends State<_PatientStep> with AutomaticKeepAliveClientMixin {
  late final AppStore _store = StoreScope.read(context);
  late final _name = TextEditingController(text: _store.draft.patientName);
  late final _phone = TextEditingController(text: _store.draft.customerPhone);
  final _phoneFocus = FocusNode();

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final store = StoreScope.of(context);
    final d = store.draft;
    final c = store.currency;
    Widget row(String k, String v, {bool strong = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(k, style: strong ? AppText.bodyStrong : AppText.secondary)),
          Text(v, style: strong ? AppText.money.copyWith(fontSize: 18, color: AppColors.tealDark) : AppText.bodyStrong),
        ],
      ),
    );
    final meds = d.medicineLines.fold<double>(0, (s, l) => s + l.amount);
    final charges = d.chargeLines.fold<double>(0, (s, l) => s + l.amount) + d.otherCharges;
    final discount = (meds + charges + d.doctorFee) - d.total;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        const _StepTitle('Patient', 'Optional, but it helps find the bill and send it on WhatsApp.'),
        LabeledField(
          label: 'Patient name',
          controller: _name,
          hint: 'Walk-in patient',
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _phoneFocus.requestFocus(),
          onChanged: (v) => _store.updateDraftExtras(patientName: v),
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'WhatsApp number',
          controller: _phone,
          focusNode: _phoneFocus,
          hint: '0300 1234567',
          helper: 'The bill PDF can go straight to this number.',
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.done,
          onChanged: (v) => _store.updateDraftExtras(customerPhone: v),
        ),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text('SUMMARY', style: AppText.label.copyWith(fontSize: 13)),
        ),
        AppCard(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: d.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('Nothing to bill yet. Go back to add a medicine or a fee.', style: AppText.secondary),
                )
              : Column(
                  children: [
                    if (d.medicineLines.isNotEmpty) row('Medicines (${d.medicineLines.length})', money(meds, c)),
                    if (d.doctorFee > 0) row("Doctor's fee", money(d.doctorFee, c)),
                    if (charges > 0) row('Other charges', money(charges, c)),
                    if (discount > 0) row('Discount', '− ${money(discount, c)}'),
                    const Divider(height: 18, color: AppColors.line),
                    row('Total', money(d.total, c), strong: true),
                  ],
                ),
        ),
      ],
    );
  }
}
