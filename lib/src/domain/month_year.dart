import 'package:meta/meta.dart';

/// A month within a year. Stored as an ISO date so that it sorts correctly.
@immutable
class MonthYear {
  const MonthYear(this.year, this.month);

  final int year;
  final int month;

  static const monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// Reads `YYYY-MM-DD`; returns null for anything else.
  static MonthYear? tryParse(String text) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text.trim());
    if (match == null) return null;
    final month = int.parse(match[2]!);
    if (month < 1 || month > 12) return null;
    return MonthYear(int.parse(match[1]!), month);
  }

  /// The date to store. The day in [previous] is kept if the month is the same,
  /// because the original database records full dates.
  String toStorage({String previous = ''}) => tryParse(previous) == this
      ? previous
      : '${year.toString().padLeft(4, '0')}-'
            '${month.toString().padLeft(2, '0')}-01';

  @override
  bool operator ==(Object other) =>
      other is MonthYear && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => '${monthNames[month - 1]} $year';
}

/// Converts the `M/D/YYYY` dates found in old records to ISO dates.
String normalizeLegacyDate(String text) {
  final match = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$')
      .firstMatch(text.trim());
  if (match == null) return text.trim();
  final month = int.parse(match[1]!);
  final day = int.parse(match[2]!);
  if (month < 1 || month > 12 || day < 1 || day > 31) return text.trim();
  return '${match[3]}-${match[1]!.padLeft(2, '0')}-${match[2]!.padLeft(2, '0')}';
}
