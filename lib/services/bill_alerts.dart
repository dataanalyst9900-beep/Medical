import 'dart:io';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models/bill.dart';
import '../util/format.dart';

/// Phone notifications for bills made on the clinic's other phones, so the
/// doctor or management sees each new bill as soon as it arrives.
class BillAlerts {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static const _channel = AndroidNotificationDetails(
    'new_bills',
    'New bills',
    channelDescription: 'A bill was made on another clinic phone',
    importance: Importance.high,
    priority: Priority.high,
    color: Color(0xFF0B7A6D),
    groupKey: 'new_bills',
    onlyAlertOnce: true, // the same bill seen twice (live and by sync) alerts once
  );

  static bool get _supported => !kIsWeb && Platform.isAndroid;

  static Future<void> init() async {
    if (!_supported || _ready) return;
    try {
      await _plugin.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_bill')));
      _ready = true;
    } catch (_) {
      // Notifications are a nice extra; billing must never depend on them.
    }
  }

  /// Android 13+ asks the person once; afterwards this does nothing.
  static Future<void> askPermission() async {
    if (!_ready) return;
    try {
      await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    } catch (_) {}
  }

  /// A new bill from the live connection, before the full bill has synced.
  static Future<void> showSummary({
    required int number,
    required double total,
    required String patient,
    required int items,
    required String currency,
  }) async {
    if (!_ready || number <= 0) return;
    try {
      await _plugin.show(
        id: number,
        title: total > 0 ? 'New bill #$number · ${money(total, currency)}' : 'New bill #$number',
        body: [if (patient.isNotEmpty) patient, if (items > 0) '$items ${plural('item', items)}'].join(' · '),
        notificationDetails: const NotificationDetails(android: _channel),
      );
    } catch (_) {}
  }

  static Future<void> showNewBills(List<Bill> bills, String currency) async {
    if (!_ready || bills.isEmpty) return;
    try {
      if (bills.length == 1) {
        final b = bills.single;
        await _plugin.show(
          id: b.number,
          title: 'New bill #${b.number} · ${money(b.total, currency)}',
          body: '${b.displayPatient} · ${b.lines.length} ${plural('item', b.lines.length)}',
          notificationDetails: const NotificationDetails(android: _channel),
        );
        return;
      }
      final total = bills.fold<double>(0, (s, b) => s + b.total);
      await _plugin.show(
        id: 1,
        title: '${bills.length} new bills · ${money(total, currency)}',
        body: bills.map((b) => '#${b.number} ${b.displayPatient}').join(', '),
        notificationDetails: const NotificationDetails(android: _channel),
      );
    } catch (_) {}
  }
}
