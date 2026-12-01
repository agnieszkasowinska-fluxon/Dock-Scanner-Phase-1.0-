import 'package:intl/intl.dart';

/// Date rules for delivery dates (R-S.14, R-S.17, R-S.20) and best-by
/// dates (R-C.7).

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

int _daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

/// The earliest delivery date allowed: the same day of the previous month,
/// clamped to that month's length (Mar 31 → Feb 28/29). [decided] R-S.20.
DateTime earliestDeliveryDate(DateTime today) {
  final t = dateOnly(today);
  final year = t.month == 1 ? t.year - 1 : t.year;
  final month = t.month == 1 ? 12 : t.month - 1;
  final day = t.day.clamp(1, _daysInMonth(year, month));
  return DateTime(year, month, day);
}

bool isDeliveryDateAllowed(DateTime date, DateTime today) {
  final d = dateOnly(date);
  final t = dateOnly(today);
  return !d.isAfter(t) && !d.isBefore(earliestDeliveryDate(t));
}

/// Help text under the delivery date field (R-S.17).
String deliveryDateHelp(DateTime date, DateTime today) =>
    dateOnly(date) == dateOnly(today) ? 'Today' : 'Past delivery';

final _fieldFormat = DateFormat('MMM d, y');
final _headlineFormat = DateFormat('EEE, MMM d');
final _mdy = DateFormat('MM/dd/yyyy');

/// "Oct 12, 2026"
String formatDeliveryDate(DateTime d) => _fieldFormat.format(d);

/// "Mon, Oct 12" (date picker headline, R-S.13).
String formatHeadline(DateTime d) => _headlineFormat.format(d);

String formatMdy(DateTime d) => _mdy.format(d);

/// Parses a best-by date typed as MM/DD/YYYY. Returns null unless it's a
/// real calendar date (02/30/2026 is rejected).
DateTime? parseBestBy(String input) {
  final m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(input.trim());
  if (m == null) return null;
  final month = int.parse(m[1]!);
  final day = int.parse(m[2]!);
  final year = int.parse(m[3]!);
  if (month < 1 || month > 12 || year < 1900 || year > 2200) return null;
  if (day < 1 || day > _daysInMonth(year, month)) return null;
  return DateTime(year, month, day);
}
