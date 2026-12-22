/// One medicine on a bill. Name and price are copied in, so a bill never
/// changes later if the medicine's price is edited.
class BillLine {
  BillLine({required this.medicineId, required this.name, required this.unit, required this.quantity, required this.unitPrice});

  final String medicineId;
  final String name;
  final String unit;
  final int quantity;
  final double unitPrice;

  double get amount => unitPrice * quantity;

  /// Items typed straight onto a bill (not from the medicines list).
  bool get isCustom => medicineId.startsWith('custom-');

  /// "10 tablets", or "×1" for services and other items.
  String get quantityLabel => unit.isEmpty || unit == 'service' || unit == 'item' && isCustom
      ? '×$quantity'
      : '$quantity ${quantity == 1 || unit.endsWith('s') ? unit : '${unit}s'}';

  /// "Rs 2.50 per tablet", or just the price for services and other items.
  bool get showsUnitPrice => !(unit.isEmpty || unit == 'service' || isCustom);

  BillLine withQuantity(int q) => BillLine(medicineId: medicineId, name: name, unit: unit, quantity: q, unitPrice: unitPrice);

  Map<String, dynamic> toJson() => {'medicineId': medicineId, 'name': name, 'unit': unit, 'quantity': quantity, 'unitPrice': unitPrice};

  factory BillLine.fromJson(Map<String, dynamic> j) => BillLine(
    medicineId: j['medicineId'] as String,
    name: j['name'] as String,
    unit: j['unit'] as String,
    quantity: (j['quantity'] as num).toInt(),
    unitPrice: (j['unitPrice'] as num).toDouble(),
  );
}

class Bill {
  Bill({
    required this.id,
    required this.number,
    required this.createdAt,
    required this.lines,
    this.patientName = '',
    this.doctorFee = 0,
    this.otherCharges = 0,
    this.discount = 0,
    this.paymentScreenshot,
    this.cloudScreenshot,
    this.customerPhone = '',
    this.editedAt,
  });

  final String id;
  final int number;
  final DateTime createdAt;
  final List<BillLine> lines;
  final String patientName;
  final double doctorFee;
  final double otherCharges;
  final double discount;

  /// A file path on the phone (or a data/blob URL on web).
  final String? paymentScreenshot;

  /// Where the screenshot is kept in cloud storage, once uploaded.
  final String? cloudScreenshot;

  /// The customer's mobile number, for sending the bill on WhatsApp.
  final String customerPhone;
  final DateTime? editedAt;

  double get medicinesTotal => lines.fold(0, (s, l) => s + l.amount);
  double get total {
    final t = medicinesTotal + doctorFee + otherCharges - discount;
    return t < 0 ? 0 : t;
  }

  bool get hasExtras => doctorFee > 0 || otherCharges > 0 || discount > 0;
  int get itemCount => lines.length;
  String get displayPatient => patientName.trim().isEmpty ? 'Walk-in patient' : patientName.trim();

  Bill withScreenshot(String? path, {String? cloud}) => Bill(
    id: id,
    number: number,
    createdAt: createdAt,
    lines: lines,
    patientName: patientName,
    doctorFee: doctorFee,
    otherCharges: otherCharges,
    discount: discount,
    paymentScreenshot: path,
    cloudScreenshot: path == null ? null : cloud,
    customerPhone: customerPhone,
    editedAt: editedAt,
  );

  Bill withCloud(String? cloud) => Bill(
    id: id,
    number: number,
    createdAt: createdAt,
    lines: lines,
    patientName: patientName,
    doctorFee: doctorFee,
    otherCharges: otherCharges,
    discount: discount,
    paymentScreenshot: paymentScreenshot,
    cloudScreenshot: cloud,
    customerPhone: customerPhone,
    editedAt: editedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'number': number,
    'createdAt': createdAt.toIso8601String(),
    'lines': lines.map((l) => l.toJson()).toList(),
    'patientName': patientName,
    'doctorFee': doctorFee,
    'otherCharges': otherCharges,
    'discount': discount,
    'paymentScreenshot': paymentScreenshot,
    'cloudScreenshot': cloudScreenshot,
    'customerPhone': customerPhone,
    'editedAt': editedAt?.toIso8601String(),
  };

  factory Bill.fromJson(Map<String, dynamic> j) => Bill(
    id: j['id'] as String,
    number: (j['number'] as num).toInt(),
    createdAt: DateTime.parse(j['createdAt'] as String),
    lines: (j['lines'] as List).map((e) => BillLine.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
    patientName: (j['patientName'] as String?) ?? '',
    doctorFee: ((j['doctorFee'] as num?) ?? 0).toDouble(),
    otherCharges: ((j['otherCharges'] as num?) ?? 0).toDouble(),
    discount: ((j['discount'] as num?) ?? 0).toDouble(),
    paymentScreenshot: j['paymentScreenshot'] as String?,
    cloudScreenshot: j['cloudScreenshot'] as String?,
    customerPhone: (j['customerPhone'] as String?) ?? '',
    editedAt: j['editedAt'] == null ? null : DateTime.tryParse(j['editedAt'] as String),
  );
}

/// The bill being built on the New Bill screen. It is saved as you go, so
/// closing the app by mistake never loses work.
class DraftBill {
  DraftBill({
    List<BillLine>? lines,
    this.patientName = '',
    this.customerPhone = '',
    this.doctorFee = 0,
    this.otherCharges = 0,
    this.discount = 0,
    this.editingBillId,
    this.editingBillNumber,
  }) : lines = lines ?? [];

  final List<BillLine> lines;
  String patientName;
  String customerPhone;

  /// Set when an already saved bill is being changed.
  final String? editingBillId;
  final int? editingBillNumber;
  bool get isEditing => editingBillId != null;
  double doctorFee;
  double otherCharges;
  double discount;

  /// Nothing to bill yet: no medicine, service, fee or charge.
  bool get isEmpty => lines.isEmpty && doctorFee <= 0 && otherCharges <= 0;

  /// Something has been started (used to offer "Continue bill").
  bool get hasContent => !isEmpty || patientName.trim().isNotEmpty || customerPhone.trim().isNotEmpty;

  /// Medicines from the list (not one-off charges like an ultrasound).
  List<BillLine> get medicineLines => lines.where((l) => !l.isCustom).toList();

  /// One-off charges typed on this bill (ultrasound, lab test…).
  List<BillLine> get chargeLines => lines.where((l) => l.isCustom).toList();
  double get medicinesTotal => lines.fold(0, (s, l) => s + l.amount);
  double get total {
    final t = medicinesTotal + doctorFee + otherCharges - discount;
    return t < 0 ? 0 : t;
  }

  bool get hasExtras => doctorFee > 0 || otherCharges > 0 || discount > 0;
  bool get hasDetails => hasExtras || patientName.trim().isNotEmpty || customerPhone.trim().isNotEmpty;

  DraftBill copy() => DraftBill(
    lines: List.of(lines),
    patientName: patientName,
    customerPhone: customerPhone,
    editingBillId: editingBillId,
    editingBillNumber: editingBillNumber,
    doctorFee: doctorFee,
    otherCharges: otherCharges,
    discount: discount,
  );

  Map<String, dynamic> toJson() => {
    'lines': lines.map((l) => l.toJson()).toList(),
    'patientName': patientName,
    'customerPhone': customerPhone,
    'doctorFee': doctorFee,
    'otherCharges': otherCharges,
    'discount': discount,
    'editingBillId': editingBillId,
    'editingBillNumber': editingBillNumber,
  };

  factory DraftBill.fromJson(Map<String, dynamic> j) => DraftBill(
    lines: (j['lines'] as List? ?? []).map((e) => BillLine.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
    patientName: (j['patientName'] as String?) ?? '',
    customerPhone: (j['customerPhone'] as String?) ?? '',
    doctorFee: ((j['doctorFee'] as num?) ?? 0).toDouble(),
    otherCharges: ((j['otherCharges'] as num?) ?? 0).toDouble(),
    discount: ((j['discount'] as num?) ?? 0).toDouble(),
    editingBillId: j['editingBillId'] as String?,
    editingBillNumber: (j['editingBillNumber'] as num?)?.toInt(),
  );
}
