/// The kinds of medicine an accountant can pick. Each one knows the friendly
/// word for a single piece, so prices read naturally ("Rs 2.50 per tablet").
enum MedicineForm {
  tablet('Tablet', 'tablet', 'box', 10),
  capsule('Capsule', 'capsule', 'box', 10),
  syrup('Syrup', 'bottle', 'bottle', 1),
  injection('Injection', 'injection', 'box', 1),
  drops('Drops', 'bottle', 'bottle', 1),
  cream('Cream', 'tube', 'tube', 1),
  sachet('Sachet', 'sachet', 'box', 1),
  service('Service', 'service', 'service', 1),
  other('Other', 'item', 'pack', 1);

  const MedicineForm(this.label, this.unit, this.packWord, this.suggestedQty);
  final String label;
  final String unit;
  final String packWord;
  final int suggestedQty;

  static MedicineForm byName(String? name) =>
      MedicineForm.values.firstWhere((f) => f.name == name, orElse: () => MedicineForm.other);
}

class Medicine {
  Medicine({
    required this.id,
    required this.name,
    required this.form,
    required this.packPrice,
    required this.unitsPerPack,
  });

  final String id;
  final String name;
  final MedicineForm form;

  /// What the clinic pays/charges for one whole pack.
  final double packPrice;

  /// How many single pieces are in that pack.
  final int unitsPerPack;

  /// The app bills per piece, so nobody has to divide by hand.
  double get unitPrice => unitsPerPack <= 0 ? packPrice : packPrice / unitsPerPack;

  String get unit => form.unit;

  /// Services (ultrasound, lab test, dressing…) have one fixed price.
  bool get isService => form == MedicineForm.service;

  String get packDescription => isService
      ? 'Service'
      : unitsPerPack <= 1
      ? '1 ${form.unit}'
      : '${form.packWord[0].toUpperCase()}${form.packWord.substring(1)} of $unitsPerPack ${form.unit}s';

  Medicine copyWith({String? name, MedicineForm? form, double? packPrice, int? unitsPerPack}) => Medicine(
        id: id,
        name: name ?? this.name,
        form: form ?? this.form,
        packPrice: packPrice ?? this.packPrice,
        unitsPerPack: unitsPerPack ?? this.unitsPerPack,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'form': form.name,
        'packPrice': packPrice,
        'unitsPerPack': unitsPerPack,
      };

  factory Medicine.fromJson(Map<String, dynamic> j) => Medicine(
        id: j['id'] as String,
        name: j['name'] as String,
        form: MedicineForm.byName(j['form'] as String?),
        packPrice: (j['packPrice'] as num).toDouble(),
        unitsPerPack: (j['unitsPerPack'] as num).toInt(),
      );
}
