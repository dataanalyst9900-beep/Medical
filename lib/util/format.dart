import 'package:intl/intl.dart';

final _whole = NumberFormat('#,##0', 'en_US');
final _cents = NumberFormat('#,##0.00', 'en_US');

/// "Rs 250" for whole amounts, "Rs 2.50" otherwise.
String money(double value, String currency) {
  final v = (value * 100).roundToDouble() / 100;
  final isWhole = (v - v.truncateToDouble()).abs() < 0.001;
  return '$currency ${isWhole ? _whole.format(v) : _cents.format(v)}';
}

String plural(String word, num count) {
  if (count == 1) return word;
  if (word.endsWith('s')) return word;
  return '${word}s';
}

String friendlyDate(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return DateFormat('EEEE').format(d);
  return DateFormat('d MMM yyyy').format(d);
}

String timeOf(DateTime d) => DateFormat('h:mm a').format(d);
String fullDate(DateTime d) => DateFormat('d MMM yyyy, h:mm a').format(d);

/// Turns whatever someone types into a number, or null.
double? parseAmount(String text) {
  final cleaned = text.replaceAll(',', '').trim();
  if (cleaned.isEmpty) return null;
  return double.tryParse(cleaned);
}
