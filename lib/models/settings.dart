import '../brand.dart';

class ClinicSettings {
  ClinicSettings({
    this.clinicName = '',
    this.phone = '',
    this.address = '',
    this.currency = 'Rs',
    this.nextBillNumber = 1001,
    this.onboarded = false,
    this.lastBackupAt,
    this.backupReminder = true,
  });

  String clinicName;
  String phone;
  String address;
  String currency;
  int nextBillNumber;
  bool onboarded;
  DateTime? lastBackupAt;
  bool backupReminder;

  String get displayName => clinicName.trim().isEmpty ? Brand.appName : clinicName.trim();

  Map<String, dynamic> toJson() => {
        'clinicName': clinicName,
        'phone': phone,
        'address': address,
        'currency': currency,
        'nextBillNumber': nextBillNumber,
        'onboarded': onboarded,
        'lastBackupAt': lastBackupAt?.toIso8601String(),
        'backupReminder': backupReminder,
      };

  factory ClinicSettings.fromJson(Map<String, dynamic> j) => ClinicSettings(
        clinicName: (j['clinicName'] as String?) ?? '',
        phone: (j['phone'] as String?) ?? '',
        address: (j['address'] as String?) ?? '',
        currency: (j['currency'] as String?) ?? 'Rs',
        nextBillNumber: ((j['nextBillNumber'] as num?) ?? 1001).toInt(),
        onboarded: (j['onboarded'] as bool?) ?? false,
        lastBackupAt: j['lastBackupAt'] == null ? null : DateTime.tryParse(j['lastBackupAt'] as String),
        backupReminder: (j['backupReminder'] as bool?) ?? true,
      );
}
