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

  static MedicineForm byName(String? name) => MedicineForm.values.firstWhere((f) => f.name == name, orElse: () => MedicineForm.other);
}

class Medicine {
  Medicine({required this.id, required this.name, required this.form, required this.packPrice, required this.unitsPerPack, this.stock});

  final String id;
  final String name;
  final MedicineForm form;

  /// What the clinic pays/charges for one whole pack.
  final double packPrice;

  /// How many single pieces are in that pack.
  final int unitsPerPack;

  /// Pieces left in stock (tablets, bottles…), or null when not tracked.
  final int? stock;

  bool get tracksStock => stock != null && !isService;

  /// The pieces in one pack were never counted (medicines from the clinic's
  /// list). The app asks once, the first time it is billed.
  bool get needsPackSize => unitsPerPack <= 0;

  String get packWordTitle => '${form.packWord[0].toUpperCase()}${form.packWord.substring(1)}';

  /// "48 tablets left" or "2 boxes + 4 tablets left".
  String stockLabel([int? pieces]) {
    final n = pieces ?? stock ?? 0;
    if (n <= 0) return 'Out of stock';
    String units(int k) => '$k ${k == 1 ? form.unit : '${form.unit}s'}';
    if (unitsPerPack > 1 && n >= unitsPerPack) {
      final packs = n ~/ unitsPerPack;
      final rest = n % unitsPerPack;
      final p = '$packs ${packs == 1 ? form.packWord : '${form.packWord}${form.packWord.endsWith('x') ? 'es' : 's'}'}';
      return rest == 0 ? '$p left' : '$p + ${units(rest)} left';
    }
    return '${units(n)} left';
  }

  /// The app bills per piece, so nobody has to divide by hand.
  double get unitPrice => unitsPerPack <= 0 ? packPrice : packPrice / unitsPerPack;

  String get unit => form.unit;

  /// Services (ultrasound, lab test, dressing…) have one fixed price.
  bool get isService => form == MedicineForm.service;

  String get packDescription => isService
      ? 'Service'
      : needsPackSize
      ? '$packWordTitle · ${form.unit}s per ${form.packWord} not set'
      : unitsPerPack <= 1
      ? '1 ${form.unit}'
      : '${form.packWord[0].toUpperCase()}${form.packWord.substring(1)} of $unitsPerPack ${form.unit}s';

  Medicine copyWith({String? name, MedicineForm? form, double? packPrice, int? unitsPerPack, int? stock, bool clearStock = false}) =>
      Medicine(
        id: id,
        name: name ?? this.name,
        form: form ?? this.form,
        packPrice: packPrice ?? this.packPrice,
        unitsPerPack: unitsPerPack ?? this.unitsPerPack,
        stock: clearStock ? null : (stock ?? this.stock),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'form': form.name,
    'packPrice': packPrice,
    'unitsPerPack': unitsPerPack,
    'stock': ?stock,
  };

  factory Medicine.fromJson(Map<String, dynamic> j) => Medicine(
    id: j['id'] as String,
    name: j['name'] as String,
    form: MedicineForm.byName(j['form'] as String?),
    packPrice: (j['packPrice'] as num).toDouble(),
    unitsPerPack: (j['unitsPerPack'] as num).toInt(),
    stock: (j['stock'] as num?)?.toInt(),
  );
}
