import 'dart:math';
import '../../core/utils/time.dart';
import '../../shared/models/models.dart';

extension ShiftRules on Shift {
  String get hours => '${hm(start)} – ${hm(end)}${end <= start ? ' (+1)' : ''}';
  DateTime begins(String date) => wall(date).add(Duration(minutes: start));
  DateTime finishes(String date) =>
      wall(date).add(Duration(minutes: end + (end <= start ? 1440 : 0)));
  void validate() {
    require(name.trim().isNotEmpty && name.length <= 50, 'Isi nama shift.');
    require(
      start >= 0 && start < 1440 && end >= 0 && end < 1440 && end != start,
      'Jam shift tidak valid.',
    );
    require(
      grace >= 0 && grace <= 120 && grace < (end - start + 1440) % 1440,
      'Periksa toleransi keterlambatan.',
    );
  }
}

bool scheduled(Workspace w, Employee e, String date) =>
    date.compareTo(e.joined) >= 0 &&
    (w.overrides.containsKey('${e.id}:$date') || wall(date).weekday <= 5);
String activeDay(Workspace w, Employee e, DateTime now) {
  final prev = day(now.subtract(const Duration(days: 1)));
  if (w.punch(e.id, prev)?.open == true) return prev;
  if (scheduled(w, e, prev) &&
      w.shiftFor(e, prev).finishes(prev).isAfter(now)) {
    return prev;
  }
  return day(now);
}

void validateRoster(
  Workspace w,
  Employee person,
  String first,
  String last,
  Shift s,
) {
  require(
    first.compareTo(last) <= 0 &&
        wall(last).difference(wall(first)).inDays < 31,
    'Pilih rentang 1–31 hari.',
  );
  require(
    first.compareTo(person.joined) >= 0,
    'Jadwal mendahului tanggal masuk.',
  );
  for (final d in days(first, last)) {
    require(
      w.punch(person.id, d) == null && !w.onLeave(person.id, d),
      'Ada presensi atau izin pada $d.',
    );
    require(
      !w.slips.any((p) => p.employee == person.id && d.startsWith(p.period)),
      'Periode sudah terbit.',
    );
  }
  final prev = day(wall(first).subtract(const Duration(days: 1)));
  final next = day(wall(last).add(const Duration(days: 1)));
  require(
    !scheduled(w, person, prev) ||
        !w.shiftFor(person, prev).finishes(prev).isAfter(s.begins(first)),
    'Bertabrakan dengan shift sebelumnya.',
  );
  require(
    !scheduled(w, person, next) ||
        !s.finishes(last).isAfter(w.shiftFor(person, next).begins(next)),
    'Bertabrakan dengan shift berikutnya.',
  );
}

double distance(Office office, double lat, double lon) {
  require(
    lat.isFinite && lon.isFinite && lat.abs() <= 90 && lon.abs() <= 180,
    'Koordinat tidak valid.',
  );
  const r = pi / 180;
  final a =
      pow(sin((lat - office.latitude) * r / 2), 2) +
      cos(office.latitude * r) *
          cos(lat * r) *
          pow(sin((lon - office.longitude) * r / 2), 2);
  return 12742000 * asin(sqrt(a.clamp(0, 1)));
}

Attendance punchIn(
  Employee e,
  Shift s,
  String date,
  DateTime now,
  String file,
) {
  final start = s.begins(date);
  require(
    !now.isBefore(start.subtract(const Duration(hours: 2))) &&
        now.isBefore(s.finishes(date)),
    'Check-in dibuka 2 jam sebelum shift hingga jam selesai.',
  );
  final late = max(0, now.difference(start).inMinutes);
  return Attendance(
    employee: e.id,
    date: date,
    shift: s.id,
    name: s.name,
    inAt: iso(now),
    outAt: '',
    inFile: file,
    outFile: '',
    late: late > s.grace ? late : 0,
    early: 0,
    overtime: 0,
    start: s.start,
    end: s.end,
    grace: s.grace,
  );
}

Attendance punchOut(Attendance a, DateTime now, String file) {
  require(
    a.open && !now.isBefore(wib(DateTime.parse(a.inAt))),
    'Waktu keluar tidak valid.',
  );
  final end = Shift(
    id: a.shift,
    name: a.name,
    start: a.start,
    end: a.end,
    grace: a.grace,
  ).finishes(a.date);
  require(
    now.difference(end).inHours < 24,
    'Hubungi HRD untuk koreksi shift lama.',
  );
  final diff = now.difference(end).inMinutes;
  return Attendance.fromJson({
    ...a.toJson(),
    'outAt': iso(now),
    'outFile': file,
    'early': max(0, -diff),
    'overtime': max(0, diff),
  });
}

String attendanceLabel(Attendance a) => [
  if (a.late > 0) 'Terlambat ${a.late} mnt' else 'Tepat waktu',
  if (a.early > 0) 'Pulang cepat ${a.early} mnt',
  if (a.overtime > 0) 'Lembur ${durationLabel(a.overtime)}',
].join(' · ');
