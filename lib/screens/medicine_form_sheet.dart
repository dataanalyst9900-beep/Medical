import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';
import '../models/medicine.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';

/// Opens the add/edit medicine sheet. Returns the saved medicine, or null.
Future<Medicine?> showMedicineForm(BuildContext context, {Medicine? existing, String initialName = ''}) {
  return showModalBottomSheet<Medicine>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _MedicineForm(existing: existing, initialName: initialName),
  );
}

class _MedicineForm extends StatefulWidget {
  const _MedicineForm({this.existing, this.initialName = ''});
  final Medicine? existing;
  final String initialName;

  @override
  State<_MedicineForm> createState() => _MedicineFormState();
}

class _MedicineFormState extends State<_MedicineForm> {
  late final TextEditingController _name;
  late final TextEditingController _price;
  late final TextEditingController _units;
  late MedicineForm _form;
  late final TextEditingController _stock;
  bool _stockInPacks = false;
  final _priceFocus = FocusNode();
  final _unitsFocus = FocusNode();
  String? _nameError;
  String? _priceError;
  bool _triedSave = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? widget.initialName);
    _form = e?.form ?? MedicineForm.tablet;
    _price = TextEditingController(text: e == null ? '' : _plain(e.packPrice));
    _units = TextEditingController(text: e == null || e.needsPackSize ? '' : '${e.unitsPerPack}');
    _stock = TextEditingController(text: e?.stock == null ? '' : '${e!.stock}');
  }

  /// Pieces in stock from what was typed, or null when left empty.
  int? _stockPieces(int unitsPerPack) {
    final n = int.tryParse(_stock.text.trim());
    if (n == null || n < 0) return null;
    return _stockInPacks ? n * unitsPerPack : n;
  }

  String _plain(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _units.dispose();
    _stock.dispose();
    _priceFocus.dispose();
    _unitsFocus.dispose();
    super.dispose();
  }

  bool get _soldWhole =>
      _form == MedicineForm.service || (_form.suggestedQty == 1 && _form != MedicineForm.sachet && _form != MedicineForm.injection);

  int get _unitsValue {
    final u = int.tryParse(_units.text.trim());
    if (u == null || u < 1) return 1;
    return u;
  }

  void _validate(AppStore store) {
    final name = _name.text.trim();
    _nameError = name.isEmpty
        ? 'Please type the medicine name'
        : store.nameTaken(name, exceptId: widget.existing?.id)
        ? 'This medicine is already in your list'
        : null;
    final price = parseAmount(_price.text);
    _priceError = price == null || price <= 0 ? 'Please enter the price of one pack' : null;
  }

  void _save() {
    final store = StoreScope.read(context);
    setState(() {
      _triedSave = true;
      _validate(store);
    });
    if (_nameError != null || _priceError != null) return;
    final price = parseAmount(_price.text)!;
    final units = _soldWhole && _units.text.trim().isEmpty ? 1 : _unitsValue;
    final stock = _form == MedicineForm.service ? null : _stockPieces(units);
    Medicine saved;
    if (widget.existing != null) {
      saved = widget.existing!.copyWith(
        name: _name.text.trim(),
        form: _form,
        packPrice: price,
        unitsPerPack: units,
        stock: stock,
        clearStock: stock == null,
      );
      store.updateMedicine(saved);
    } else {
      saved = store.addMedicine(name: _name.text.trim(), form: _form, packPrice: price, unitsPerPack: units, stock: stock);
    }
    Navigator.pop(context, saved);
  }

  String _stockHelper(int units, String unitWord) {
    final pieces = _stockPieces(units);
    if (pieces == null) return 'You get a warning when a bill needs more than is left.';
    return _stockInPacks ? '= $pieces ${unitWord}s. Goes down by itself with each bill.' : 'Goes down by itself with each bill.';
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final currency = store.currency;
    final price = parseAmount(_price.text);
    final units = _unitsValue;
    final each = price == null ? null : price / units;
    final unitWord = _form.unit;
    final editing = widget.existing != null;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(AppSpace.page, 0, AppSpace.page, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(editing ? 'Edit medicine' : 'Add a medicine', style: AppText.title),
            const SizedBox(height: 4),
            Text('Enter the pack price once. The app works out the rest.', style: AppText.secondary),
            const SizedBox(height: 20),
            LabeledField(
              label: 'Medicine name',
              controller: _name,
              hint: 'e.g. Paracetamol 500 mg',
              autofocus: !editing && widget.initialName.isEmpty,
              errorText: _triedSave ? _nameError : null,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.characters,
              onSubmitted: (_) => _priceFocus.requestFocus(),
              onChanged: (_) => setState(() {
                if (_triedSave) _validate(store);
              }),
            ),
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 10),
              child: Text('What kind is it?', style: AppText.label.copyWith(color: AppColors.ink)),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in MedicineForm.values)
                  ChoicePill(label: f.label, selected: _form == f, onTap: () => setState(() => _form = f)),
              ],
            ),
            const SizedBox(height: 18),
            LabeledField(
              label: _form == MedicineForm.service
                  ? 'Price of the service'
                  : _soldWhole
                  ? 'Price of one $unitWord'
                  : 'Price of one ${_form.packWord}',
              controller: _price,
              focusNode: _priceFocus,
              hint: '0',
              prefixText: currency,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: moneyInput,
              errorText: _triedSave ? _priceError : null,
              textInputAction: _soldWhole ? TextInputAction.done : TextInputAction.next,
              onSubmitted: (_) => _soldWhole ? _save() : _unitsFocus.requestFocus(),
              onChanged: (_) => setState(() {
                if (_triedSave) _validate(store);
              }),
            ),
            if (!_soldWhole) ...[
              const SizedBox(height: 18),
              LabeledField(
                label: 'How many ${unitWord}s in one ${_form.packWord}?',
                controller: _units,
                focusNode: _unitsFocus,
                hint: 'e.g. ${_form == MedicineForm.sachet ? 20 : 10}',
                keyboardType: TextInputType.number,
                inputFormatters: wholeNumberInput,
                helper: 'Leave empty if you sell the whole ${_form.packWord}.',
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                onChanged: (_) => setState(() {}),
              ),
            ],
            const SizedBox(height: 18),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: AppCard(
                key: ValueKey(each == null),
                color: AppColors.tealSofter,
                borderColor: AppColors.tealSoft,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const IconBubble(Icons.calculate_rounded, size: 42, background: Colors.white),
                    const SizedBox(width: 12),
                    Expanded(
                      child: each == null
                          ? Text(
                              'Enter the price and we will show what each $unitWord costs on a bill.',
                              style: AppText.secondary.copyWith(color: AppColors.tealDark),
                            )
                          : Text.rich(
                              TextSpan(
                                style: AppText.body.copyWith(color: AppColors.tealDark),
                                children: [
                                  TextSpan(text: 'Each $unitWord will be billed at '),
                                  TextSpan(
                                    text: money(each, currency),
                                    style: const TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
            if (_form != MedicineForm.service) ...[
              const SizedBox(height: 18),
              LabeledField(
                label: 'Stock left (optional)',
                controller: _stock,
                hint: 'Leave empty to skip',
                keyboardType: TextInputType.number,
                inputFormatters: wholeNumberInput,
                helper: _stockHelper(units, unitWord),
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                onChanged: (_) => setState(() {}),
              ),
              if (units > 1) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    ChoicePill(label: 'In ${unitWord}s', selected: !_stockInPacks, onTap: () => setState(() => _stockInPacks = false)),
                    const SizedBox(width: 8),
                    ChoicePill(
                      label: 'In ${_form.packWord}${_form.packWord.endsWith('x') ? 'es' : 's'}',
                      selected: _stockInPacks,
                      onTap: () => setState(() => _stockInPacks = true),
                    ),
                  ],
                ),
              ],
            ],
            const SizedBox(height: 22),
            PrimaryButton(label: editing ? 'Save changes' : 'Save medicine', icon: Icons.check_rounded, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
