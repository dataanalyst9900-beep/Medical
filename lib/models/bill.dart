/// One medicine on a bill. Name and price are copied in, so a bill never
/// changes later if the medicine's price is edited.
class BillLine {
  BillLine({
    required this.medicineId,
    required this.name,
    required this.unit,
    required this.quantity,
    required this.unitPrice,
  });

  final String medicineId;
  final String name;
  final String unit;
  final int quantity;
  final double unitPrice;

  double get amount => unitPrice * quantity;

  BillLine withQuantity(int q) =>
      BillLine(medicineId: medicineId, name: name, unit: unit, quantity: q, unitPrice: unitPrice);

  Map<String, dynamic> toJson() => {
        'medicineId': medicineId,
        'name': name,
        'unit': unit,
        'quantity': quantity,
        'unitPrice': unitPrice,
      };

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

  double get medicinesTotal => lines.fold(0, (s, l) => s + l.amount);
  double get total {
    final t = medicinesTotal + doctorFee + otherCharges - discount;
    return t < 0 ? 0 : t;
  }

  bool get hasExtras => doctorFee > 0 || otherCharges > 0 || discount > 0;
  int get itemCount => lines.length;
  String get displayPatient => patientName.trim().isEmpty ? 'Walk-in patient' : patientName.trim();

  Bill withScreenshot(String? path) => Bill(
        id: id,
        number: number,
        createdAt: createdAt,
        lines: lines,
        patientName: patientName,
        doctorFee: doctorFee,
        otherCharges: otherCharges,
        discount: discount,
        paymentScreenshot: path,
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
      );
}

/// The bill being built on the New Bill screen. It is saved as you go, so
/// closing the app by mistake never loses work.
class DraftBill {
  DraftBill({List<BillLine>? lines, this.patientName = '', this.doctorFee = 0, this.otherCharges = 0, this.discount = 0})
      : lines = lines ?? [];

  final List<BillLine> lines;
  String patientName;
  double doctorFee;
  double otherCharges;
  double discount;

  bool get isEmpty => lines.isEmpty;
  double get medicinesTotal => lines.fold(0, (s, l) => s + l.amount);
  double get total {
    final t = medicinesTotal + doctorFee + otherCharges - discount;
    return t < 0 ? 0 : t;
  }

  bool get hasExtras => doctorFee > 0 || otherCharges > 0 || discount > 0 || patientName.trim().isNotEmpty;

  DraftBill copy() => DraftBill(
        lines: List.of(lines),
        patientName: patientName,
        doctorFee: doctorFee,
        otherCharges: otherCharges,
        discount: discount,
      );

  Map<String, dynamic> toJson() => {
        'lines': lines.map((l) => l.toJson()).toList(),
        'patientName': patientName,
        'doctorFee': doctorFee,
        'otherCharges': otherCharges,
        'discount': discount,
      };

  factory DraftBill.fromJson(Map<String, dynamic> j) => DraftBill(
        lines: (j['lines'] as List? ?? []).map((e) => BillLine.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
        patientName: (j['patientName'] as String?) ?? '',
        doctorFee: ((j['doctorFee'] as num?) ?? 0).toDouble(),
        otherCharges: ((j['otherCharges'] as num?) ?? 0).toDouble(),
        discount: ((j['discount'] as num?) ?? 0).toDouble(),
      );
}
