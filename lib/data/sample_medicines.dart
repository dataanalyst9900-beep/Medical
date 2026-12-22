import '../models/medicine.dart';

/// Example medicines a clinic can start with to see how billing works.
/// Prices are placeholders; the accountant edits them to match their own.
List<Medicine> sampleMedicines() {
  var i = 0;
  Medicine m(String name, MedicineForm form, double packPrice, int units) =>
      Medicine(id: 'sample-${i++}', name: name.toUpperCase(), form: form, packPrice: packPrice, unitsPerPack: units);
  return [
    m('Paracetamol 500 mg', MedicineForm.tablet, 250, 100),
    m('Amoxicillin 250 mg', MedicineForm.capsule, 360, 20),
    m('Cough Syrup 120 ml', MedicineForm.syrup, 185, 1),
    m('Omeprazole 20 mg', MedicineForm.capsule, 210, 14),
    m('ORS Sachet', MedicineForm.sachet, 400, 20),
    m('Cetirizine 10 mg', MedicineForm.tablet, 60, 10),
    m('Ibuprofen 400 mg', MedicineForm.tablet, 150, 30),
    m('Vitamin D3 Drops', MedicineForm.drops, 520, 1),
  ];
}
