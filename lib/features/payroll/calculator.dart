import '../../core/utils/time.dart';
import '../../shared/models/models.dart';
import '../shift/rules.dart';

/// Figures are integer rupiah. Period totals are rounded once per employee.
Slip calculate(
  Workspace w,
  Employee e,
  String month,
  DateTime now, {
  int bonus = 0,
  int deduction = 0,
  String issued = '',
}) {
  require(bonus >= 0 && deduction >= 0, 'Koreksi tidak boleh negatif.');
  int count = 0,
      missed = 0,
      sick = 0,
      minutesLate = 0,
      timesLate = 0,
      extra = 0;
  for (final d in days('$month-01', lastDay(month))) {
    if (d.compareTo(day(now)) > 0 || d.compareTo(e.joined) < 0) continue;
    final a = w.punch(e.id, d);
    if (a != null) {
      count++;
      minutesLate += a.late;
      if (a.late > 0) timesLate++;
      extra += a.overtime;
    } else if (scheduled(w, e, d)) {
      if (w.onLeave(e.id, d)) {
        sick++;
      } else if (!w.shiftFor(e, d).finishes(d).isAfter(now)) {
        missed++;
      }
    }
  }
  return Slip(
    id: '$month-${e.id}',
    employee: e.id,
    period: month,
    name: e.name,
    nik: e.nik,
    department: e.department,
    shift: w.patterns[e.shift]!.name,
    issued: issued,
    salary: e.salary,
    allowance: e.allowance,
    overtimePay: (e.overtimeRate * extra / 60).round(),
    bpjs: e.bpjs,
    tax: e.tax,
    lateFee: timesLate * e.lateFine,
    absentFee: missed * e.absentFine,
    bonus: bonus,
    deduction: deduction,
    attended: count,
    absent: missed,
    sick: sick,
    lateCount: timesLate,
    lateMinutes: minutesLate,
    overtimeMinutes: extra,
  );
}

bool periodAvailable(Workspace w, String month, DateTime now) {
  if (w.slips.any((p) => p.period == month)) return true;
  if (month.compareTo(period(now)) > 0) return false;
  if (w.attendance.isEmpty) return true;
  final earliest = w.attendance
      .map((a) => a.date)
      .reduce((a, b) => a.compareTo(b) < 0 ? a : b);
  return month.compareTo(earliest.substring(0, 7)) >= 0;
}

List<Slip> ledger(Workspace w, String month, DateTime now) {
  if (!periodAvailable(w, month, now)) return [];
  final fixed = w.slips.where((s) => s.period == month).toList();
  if (fixed.isNotEmpty) return fixed;
  return [
    for (final e in w.active)
      if (e.joined.compareTo(lastDay(month)) <= 0) calculate(w, e, month, now),
  ];
}
