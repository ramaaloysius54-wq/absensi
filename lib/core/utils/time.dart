import 'package:intl/intl.dart';

/// Calendar values are wall time in Jakarta, independent of the phone timezone.
DateTime wib([DateTime? instant]) =>
    (instant ?? DateTime.now()).toUtc().add(const Duration(hours: 7));
DateTime wall(String date) => DateTime.parse('${date}T00:00:00Z');
String day(DateTime d) => d.toIso8601String().substring(0, 10);
String period(DateTime d) => day(d).substring(0, 7);
String iso(DateTime wallTime) =>
    wallTime.toUtc().subtract(const Duration(hours: 7)).toIso8601String();
String two(int x) => x.toString().padLeft(2, '0');
String hm(int mins) => '${two((mins ~/ 60) % 24)}:${two(mins % 60)}';
int minutes(DateTime d) => d.hour * 60 + d.minute;
String clock(String isoDate) =>
    isoDate.isEmpty ? '—' : hm(minutes(wib(DateTime.parse(isoDate))));
String dateLabel(String date, [String pattern = 'd MMM yyyy']) =>
    DateFormat(pattern, 'id_ID').format(wall(date));
final _money = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp',
  decimalDigits: 0,
);
String money(num n) => _money.format(n);
String durationLabel(int minutes) => '${minutes ~/ 60}j ${minutes % 60}m';
Iterable<String> days(String first, String last) sync* {
  final end = wall(last);
  for (
    var d = wall(first);
    !d.isAfter(end);
    d = d.add(const Duration(days: 1))
  ) {
    yield day(d);
  }
}

String lastDay(String month) {
  final d = wall('$month-01');
  return day(DateTime.utc(d.year, d.month + 1, 0));
}
