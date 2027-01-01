import 'package:rhris/core/utils/time.dart';
import 'package:rhris/features/payroll/calculator.dart';
import 'package:rhris/features/shift/rules.dart';
import 'package:rhris/shared/models/models.dart';

Workspace seed(DateTime now) {
  const shifts = [
    Shift(id: 'am', name: 'Pagi', start: 480, end: 960, grace: 10),
    Shift(id: 'pm', name: 'Siang', start: 960, end: 0, grace: 10),
    Shift(id: 'night', name: 'Malam', start: 0, end: 480, grace: 10),
  ];
  const names = [
    'Raka Pratama',
    'Nadia Putri',
    'Arga Wijaya',
    'Sita Lestari',
    'Ayu Safitri',
    'Tio Nugraha',
    'Dina Utami',
    'Yoga Aditya',
    'Fani Ananda',
    'Bima Mahesa',
    'Nisa Dewi',
    'Rian Hakim',
  ];
  final people = List.generate(names.length, (i) {
    final n = (i + 1).toString().padLeft(3, '0');
    return Employee(
      id: 'e$n',
      name: names[i],
      nik: 'EMP$n',
      email: 'pegawai$n@rhris.test',
      phone: '080000000$n',
      department: ['Teknologi', 'Operasional', 'Pemasaran', 'Keuangan'][i % 4],
      title: [
        'Mobile Developer',
        'Staf Operasional',
        'Content Creator',
        'Staf Keuangan',
      ][i % 4],
      shift:
          shifts[i < 7
                  ? 0
                  : i < 10
                  ? 1
                  : 2]
              .id,
      joined: day(DateTime.utc(now.year - 1, 1)),
      active: true,
      salary: 5600000 + (i % 5) * 325000,
      allowance: 650000,
      overtimeRate: 35000,
      lateFine: 20000,
      absentFine: 150000,
      bpjs: 100000,
      tax: 50000,
    );
  });
  final today = day(now);
  final sampleDays =
      wall(today).difference(DateTime.utc(now.year, now.month - 2)).inDays + 1;
  final data = Workspace(
    name: 'Maya Sari',
    kpis: [
      for (final p in people.take(5))
        {
          'employee': p.id,
          'period': period(now),
          'target': 90,
          'quality': 86,
          'team': 92,
          'score': 89,
          'reviewer': 'Maya Sari',
          'note': 'Pelaporan tepat waktu. Pertahankan koordinasi dengan tim.',
        },
    ],
    office: const Office(
      latitude: -6.175392,
      longitude: 106.827153,
      radius: 150,
    ),
    employees: people,
    shifts: shifts,
    roster: [],
    attendance: [],
    sick: [],
    notices: [],
    slips: [],
  );
  // Include a planned shift today so that the demo also works on weekends.
  for (var i = 0; i < people.length; i++) {
    final e = people[i];
    data.roster.add(
      Roster(
        employee: e.id,
        date: today,
        shift: i == 0
            ? (now.hour < 8
                  ? 'night'
                  : now.hour < 16
                  ? 'am'
                  : 'pm')
            : e.shift,
      ),
    );
    final s = shifts.firstWhere((s) => s.id == e.shift);
    for (int n = 0; n < sampleDays; n++) {
      final d = day(now.subtract(Duration(days: n)));
      if ((n > 0 && wall(d).weekday > 5) ||
          n == 0 && (i == 0 || i == 3 || i == 5) ||
          (n * 3 + i) % 17 == 0) {
        continue;
      }
      final start = s
          .begins(d)
          .add(Duration(minutes: (i + n) % 4 == 1 ? 18 : -4));
      if (start.isAfter(now)) continue;
      final end = s
          .finishes(d)
          .add(Duration(minutes: (i + n) % 6 == 1 ? 70 : 0));
      var a = punchIn(e, s, d, start, '');
      if (!end.isAfter(now)) {
        a = punchOut(a, end, '');
      }
      data.attendance.add(a);
    }
  }
  for (final i in [3, 5]) {
    data.sick.add(
      Sick(
        id: 's$i',
        employee: people[i].id,
        start: today,
        end: today,
        reason: 'Demam dan perlu istirahat di rumah.',
        file: '',
        state: i == 3 ? 'approved' : 'pending',
        note: i == 3 ? 'Semoga lekas pulih.' : '',
        created: iso(now.subtract(Duration(minutes: i * 7))),
      ),
    );
  }
  for (final (i, title, category, body) in [
    (
      0,
      'Jadwal shift pekan depan',
      'Shift/Operasional',
      'Periksa jam kerja di menu Jadwal. Jika perlu menukar shift, hubungi koordinator sebelum Jumat pukul 15.00 WIB.',
    ),
    (
      1,
      'Pembaruan data karyawan',
      'Penting',
      'Pastikan nomor telepon dan alamat email di profil sudah benar. Sampaikan koreksi kepada tim HRD.',
    ),
    (
      2,
      'Ruang diskusi di lantai dua',
      'Info',
      'Mulai pekan ini, ruang diskusi bisa dipesan melalui tim operasional. Batalkan pemesanan jika ruangan tidak digunakan.',
    ),
  ]) {
    final when = now.subtract(Duration(days: i, hours: 1));
    data.notices.add(
      Notice(
        id: 'p$i',
        title: title,
        category: category,
        body: body,
        start: day(when),
        end: day(now.add(const Duration(days: 30))),
        file: '',
        created: iso(when),
        readers: [],
      ),
    );
  }
  final previous = period(DateTime.utc(now.year, now.month - 1, 1));
  for (final e in people) {
    data.slips.add(calculate(data, e, previous, now, issued: iso(now)));
  }
  return data;
}
