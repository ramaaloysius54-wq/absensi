import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rhris/core/router/router.dart';
import 'package:rhris/core/utils/time.dart';
import 'package:rhris/core/constants/config.dart';
import 'package:rhris/features/payroll/document.dart';
import 'package:rhris/features/payroll/calculator.dart';
import 'package:rhris/features/shift/rules.dart';
import 'package:rhris/shared/data/repository.dart';
import 'package:rhris/shared/mock_data/mock_repository.dart';
import 'package:rhris/shared/mock_data/seed.dart';
import 'package:rhris/shared/models/models.dart';
import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('id_ID'));
  final time = DateTime.utc(2026, 11, 11, 8, 20);
  const dayKey = '2026-11-11';
  final w = seed(time),
      e = w.employees.first,
      am = w.shifts.first,
      pm = w.shifts[1];
  final bad = throwsA(isA<Problem>());
  late MockRepository repo;
  late Session hr, emp;
  late DateTime instant;
  final proof = Evidence(Uint8List.fromList([1, 2, 3]), false);
  setUp(() async {
    instant = time;
    repo = MockRepository(MemoryVault(), clock: () => instant);
    hr = await repo.login(demoHR, demoPassword);
    emp = await repo.login(demoEmployee, demoPassword);
  });
  test('guard separates roles and requires authentication', () {
    expect(guard(false, true, '/payroll'), '/login');
    expect(guard(true, false, '/employees/new'), '/employee');
    expect(guard(true, false, '/payroll'), '/employee');
    expect(guard(true, true, '/sick/new'), '/hrd');
    expect(guard(true, true, '/slips'), isNull);
  });
  test(
    'local session filters personal data and refuses cross-role writes',
    () async {
      expect((await repo.load(emp)).employees.single.id, emp.id);
      expect(
        (await repo.load(emp)).slips.every((p) => p.employee == emp.id),
        isTrue,
      );
      await expectLater(repo.login(demoHR, 'salah'), bad);
      await expectLater(repo.execute(emp, 'employees/save', {}, null), bad);
      await expectLater(repo.execute(emp, 'sick/review', {}, null), bad);
    },
  );
  test('midnight shift, grace, early leave, overtime', () {
    expect(pm.finishes(dayKey), DateTime.utc(2026, 11, 12));
    expect(
      punchIn(e, am, dayKey, DateTime.utc(2026, 11, 11, 8, 10), 'a').late,
      0,
    );
    final record = punchIn(
      e,
      pm,
      dayKey,
      DateTime.utc(2026, 11, 11, 16, 11),
      'a',
    );
    expect(record.late, 11);
    expect(punchOut(record, DateTime.utc(2026, 11, 11, 23, 15), 'b').early, 45);
    expect(
      punchOut(record, DateTime.utc(2026, 11, 12, 1, 15), 'b').overtime,
      75,
    );
  });
  test('radius, selfie, duplicate check-in, history, and checkout', () async {
    final office = w.office;
    final valid = {'latitude': office.latitude, 'longitude': office.longitude};
    expect(distance(office, office.latitude, office.longitude), 0);
    await expectLater(
      repo.execute(emp, 'attendance/in', {
        'latitude': 1.0,
        'longitude': 1.0,
      }, proof),
      bad,
    );
    await expectLater(repo.execute(emp, 'attendance/in', valid, null), bad);
    await repo.execute(emp, 'attendance/in', valid, proof);
    await expectLater(repo.execute(emp, 'attendance/in', valid, proof), bad);
    instant = DateTime.utc(2026, 11, 11, 17, 30);
    await repo.execute(emp, 'attendance/out', valid, proof);
    final a = (await repo.load(emp)).punch(e.id, dayKey)!;
    expect(a.late, 20);
    expect(a.overtime, 90);
    expect((await repo.evidence(hr, a.outFile)).bytes, proof.bytes);
    await expectLater(repo.execute(emp, 'attendance/out', valid, proof), bad);
  });
  test('sick leave, conflicting dates, privacy and approval', () async {
    const body = {'start': dayKey, 'end': dayKey, 'reason': 'Demam'};
    await repo.execute(emp, 'sick/request', body, proof);
    await expectLater(repo.execute(emp, 'sick/request', body, proof), bad);
    final leave = (await repo.load(emp)).sick.first;
    final other = await repo.login('EMP002', demoPassword);
    await expectLater(repo.evidence(other, leave.file), bad);
    await repo.execute(hr, 'sick/review', {
      'id': leave.id,
      'approve': true,
      'note': 'OK',
    }, null);
    expect((await repo.load(emp)).onLeave(emp.id, dayKey), isTrue);
    await expectLater(
      repo.execute(hr, 'sick/review', {
        'id': leave.id,
        'approve': false,
        'note': 'No',
      }, null),
      bad,
    );
  });
  test('new roster applies on specified dates only', () async {
    await repo.execute(hr, 'shifts/assign', {
      'employee': e.id,
      'start': '2026-11-14',
      'end': '2026-11-15',
      'shift': 'pm',
    }, null);
    final copy = await repo.load(emp);
    expect(copy.shiftFor(e, '2026-11-14').id, 'pm');
    expect(copy.shiftFor(e, '2026-11-16').id, 'am');
    expect(scheduled(copy, e, '2026-11-15'), isTrue);
  });
  test('announcement read status survives relogin', () async {
    await repo.execute(hr, 'announcements/create', {
      'title': 'Pemberitahuan',
      'category': 'Info',
      'body': 'Pesan baru',
      'start': dayKey,
      'end': dayKey,
    }, null);
    final n = (await repo.load(emp)).notices.first;
    expect(n.readers, isEmpty);
    await repo.execute(emp, 'announcements/read', {'id': n.id}, null);
    expect((await repo.load(emp)).notices.first.readers, [emp.id]);
  });
  test(
    'payroll is frozen after publishing, net and PDF are reproducible',
    () async {
      final draft = calculate(w, e, '2026-09', time);
      final input = {
        'period': '2026-09',
        'adjustments': {
          e.id: {'bonus': 250000, 'deduction': 50000},
        },
      };
      await repo.execute(hr, 'payroll/publish', input, null);
      final p = (await repo.load(
        emp,
      )).slips.firstWhere((v) => v.period == '2026-09');
      expect(p.net, draft.net + 200000);
      expect(p.net, p.gross - p.discounts);
      await expectLater(repo.execute(hr, 'payroll/publish', input, null), bad);
      final doc = await salaryPdf(p);
      expect(ascii.decode(doc.take(5).toList()), '%PDF-');
      expect(doc.length, greaterThan(1000));
    },
  );
  test('employee editor saves profile and deactivation blocks login', () async {
    final edited = {...e.toJson(), 'name': 'Dian', 'active': false};
    await repo.execute(hr, 'employees/save', {'employee': edited}, null);
    expect((await repo.load(hr)).people[e.id]?.name, 'Dian');
    await expectLater(repo.login(e.nik, demoPassword), bad);
  });
  test('WIB at month boundaries, no absence before shift end', () {
    expect(day(wib(DateTime.utc(2026, 12, 31, 17))), '2027-01-01');
    final morning = calculate(w, e, '2026-11', time);
    final night = calculate(w, e, '2026-11', DateTime.utc(2026, 11, 11, 20));
    expect(night.absent, morning.absent + 1);
  });

  test(
    'new employee can log in with their own password via NIK and email',
    () async {
      final employee = {
        ...e.toJson(),
        'id': 'new-user',
        'nik': 'EMP099',
        'email': 'new@rhris.test',
      };
      const pass = 'Testing-saja-123';
      await repo.execute(hr, 'employees/save', {
        'employee': employee,
        'password': pass,
      }, null);
      expect((await repo.login('EMP099', pass)).id, 'new-user');
      expect((await repo.login('new@rhris.test', pass)).role, 'employee');
      await expectLater(repo.login('EMP099', demoPassword), bad);
      await expectLater(
        repo.execute(hr, 'employees/save', {
          'employee': {...employee, 'id': 'other-user'},
          'password': pass,
        }, null),
        bad,
      );
    },
    timeout: const Timeout(Duration(seconds: 90)),
  );
  test('reject with notes and resubmit the same period', () async {
    const body = {'start': dayKey, 'end': dayKey, 'reason': 'Demam'};
    await repo.execute(emp, 'sick/request', body, proof);
    final l = (await repo.load(emp)).sick.first;
    final review = {'id': l.id, 'approve': false, 'note': 'Lampirkan ulang'};
    await expectLater(
      repo.execute(hr, 'sick/review', {...review, 'note': ''}, null),
      bad,
    );
    await repo.execute(hr, 'sick/review', review, null);
    expect((await repo.load(emp)).sick.first.note, 'Lampirkan ulang');
    await repo.execute(emp, 'sick/request', body, proof);
    expect((await repo.load(emp)).sick.first.state, 'pending');
  });
  test(
    'period outside sample and future periods cannot be published',
    () async {
      expect(ledger(w, '2026-08', time), isEmpty);
      expect(ledger(w, '2026-12', time), isEmpty);
      await expectLater(
        repo.execute(hr, 'payroll/publish', {
          'period': '2026-08',
          'adjustments': <String, dynamic>{},
        }, null),
        bad,
      );
    },
  );
  test('roster handles after-midnight checkout against the previous date', () {
    final eve = DateTime.utc(2026, 11, 11, 22);
    const s = Shift(
      id: 'late',
      name: 'Akhir',
      start: 22 * 60,
      end: 6 * 60,
      grace: 5,
    );
    final record = punchIn(e, s, dayKey, eve, 'file');
    final book = Workspace(
      office: w.office,
      employees: [e],
      shifts: [am, s],
      roster: [Roster(employee: e.id, date: dayKey, shift: s.id)],
      attendance: [record],
      sick: [],
      notices: [],
      slips: [],
    );
    final next = DateTime.utc(2026, 11, 12, 6, 15);
    expect(activeDay(book, e, next), dayKey);
    expect(punchOut(record, next, 'out').overtime, 15);
  });
}
