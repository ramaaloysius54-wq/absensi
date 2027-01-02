import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:rhris/core/constants/config.dart';
import '../support.dart';
import 'package:rhris/core/security/validation.dart';
import 'package:rhris/core/utils/time.dart';
import 'package:rhris/features/payroll/calculator.dart';
import 'package:rhris/features/shift/rules.dart';
import 'package:rhris/shared/data/repository.dart';
import 'package:rhris/shared/models/models.dart';
import 'seed.dart';

Future<String> _digest((String, String) pair) async {
  final d = await Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 210000,
    bits: 256,
  ).deriveKeyFromPassword(password: pair.$1, nonce: utf8.encode(pair.$2));
  return base64Encode(await d.extractBytes());
}

String uid() => const Uuid().v4();

class MockRepository implements Repository {
  MockRepository(this.vault, {DateTime Function()? clock}) : now = clock ?? wib;
  final MemoryVault vault;
  final DateTime Function() now;
  @override
  Future<Session> register(Json input) async =>
      throw UnsupportedError('Use server integration tests');
  @override
  Future<List<Json>> hrdRequests() async => [];
  @override
  Future<void> reviewHrd(String id, bool approve) async =>
      throw UnsupportedError('Use server integration tests');
  @override
  Future<Json> report(String month) async {
    final w = seed(now());
    return {
      'rows': [
        for (final e in w.employees)
          {
            ...calculate(w, e, month, now()).toJson(),
            'earlyMinutes': 0,
            'open': 0,
          },
      ],
      'kpis': w.kpis,
    };
  }

  static const db = 'demo-v1';
  Future<Json> _read() async {
    final raw = await vault.get(db);
    if (raw != null) return jsonDecode(utf8.decode(raw)) as Json;
    final state = <String, dynamic>{
      'data': seed(now()).toJson(),
      'passwords': <String, dynamic>{},
      'bytes': 0,
    };
    await _write(state);
    return state;
  }

  Future<void> _write(Json state) =>
      vault.put(db, utf8.encode(jsonEncode(state)));
  @override
  Future<Session> login(String username, String password) async {
    final u = username.toLowerCase().trim();
    String? id;
    if ((u == demoHR || u == 'hr001') && password == demoPassword) {
      id = 'hr';
    } else {
      final database = await _read();
      final w = Workspace.fromJson(database['data']);
      final e = w.active
          .where((p) => p.email.toLowerCase() == u || p.nik.toLowerCase() == u)
          .firstOrNull;
      if (e != null) {
        final creds = database['passwords'][e.id] as Json?;
        if (creds != null) {
          if (await compute(_digest, (password, creds['salt'] as String)) ==
              creds['hash']) {
            id = e.id;
          }
        } else if (password == demoPassword &&
            RegExp(r'^e0\d\d$').hasMatch(e.id)) {
          id = e.id;
        }
      }
    }
    require(
      id != null,
      'Email/NIK atau password salah, atau akun tidak aktif.',
    );
    return Session(
      id: id!,
      role: id == 'hr' ? 'hrd' : 'employee',
      access: uid(),
      refresh: uid(),
    );
  }

  @override
  Future<void> logout(Session session) async {}
  @override
  Future<Workspace> load(Session s) async {
    final w = Workspace.fromJson((await _read())['data']);
    if (s.hrd) return w;
    require(w.people[s.id]?.active == true, 'Akun tidak aktif.');
    final today = day(now());
    return Workspace(
      office: w.office,
      kpis: w.kpis.where((x) => x["employee"] == s.id).toList(),
      employees: [w.people[s.id]!],
      shifts: w.shifts,
      roster: w.roster.where((r) => r.employee == s.id).toList(),
      attendance: w.attendance.where((a) => a.employee == s.id).toList(),
      sick: w.sick.where((r) => r.employee == s.id).toList(),
      notices: w.notices
          .where(
            (p) => p.start.compareTo(today) <= 0 && p.end.compareTo(today) >= 0,
          )
          .map(
            (n) => Notice.fromJson({
              ...n.toJson(),
              'readers': n.readers.where((r) => r == s.id).toList(),
            }),
          )
          .toList(),
      slips: w.slips.where((p) => p.employee == s.id).toList(),
    );
  }

  @override
  Future<Evidence> evidence(Session s, String key) async {
    final w = await load(s);
    require(
      key.isNotEmpty &&
          (w.notices.any((n) => n.file == key) ||
              w.sick.any((l) => l.file == key) ||
              w.attendance.any((a) => a.inFile == key || a.outFile == key)),
      'Lampiran tidak dapat diakses.',
    );
    final b = await vault.get(key);
    require(b != null, 'Lampiran tidak tersedia.');
    return Evidence(b!, key.endsWith('.pdf'));
  }

  @override
  Future<void> execute(
    Session s,
    String action,
    Json input,
    Evidence? file,
  ) async {
    final store = await _read();
    final w = Workspace.fromJson(store['data']);
    final time = now();
    final me = w.people[s.id];
    if (!s.hrd) require(me?.active == true, 'Akun tidak aktif.');
    final fileId = file == null ? '' : '${uid()}.${file.pdf ? 'pdf' : 'jpg'}';
    if (file != null) {
      require(
        file.bytes.isNotEmpty &&
            file.bytes.length <= (file.pdf ? maxPdf : maxImage),
        'Lampiran terlalu besar.',
      );
      require(
        (store['bytes'] as int) + file.bytes.length <= 64 * 1024 * 1024,
        'Kuota penyimpanan demo 64 MB sudah penuh.',
      );
    }
    switch (action) {
      case 'employees/save':
        require(s.hrd, 'Khusus HRD.');
        final e = Employee.fromJson(input['employee']);
        final password = input['password'] as String? ?? '';
        final old = w.people[e.id];
        validateEmployee(e, password, create: old == null);
        require(w.patterns.containsKey(e.shift), 'Pilih shift yang tersedia.');
        require(
          e.email.toLowerCase() != demoHR &&
              e.nik.toLowerCase() != 'hr001' &&
              !w.employees.any(
                (v) =>
                    v.id != e.id &&
                    (v.email.toLowerCase() == e.email.toLowerCase() ||
                        v.nik.toLowerCase() == e.nik.toLowerCase()),
              ),
          'NIK atau email sudah digunakan.',
        );
        if (old != null) w.employees.remove(old);
        w.employees.add(e);
        if (password.isNotEmpty) {
          final salt = uid();
          store['passwords'][e.id] = {
            'salt': salt,
            'hash': await compute(_digest, (password, salt)),
          };
        }
      case 'shifts/save':
        require(s.hrd, 'Khusus HRD.');
        final shift = Shift.fromJson(input)..validate();
        require(
          !w.shifts.any(
            (v) =>
                v.id != shift.id &&
                v.name.toLowerCase() == shift.name.toLowerCase(),
          ),
          'Nama shift sudah digunakan.',
        );
        w.shifts.removeWhere((v) => v.id == shift.id);
        w.shifts.add(shift);
      case 'shifts/assign':
        require(s.hrd, 'Khusus HRD.');
        final e = w.people[input['employee']]!;
        final shift = w.patterns[input['shift']]!;
        final first = input['start'] as String, last = input['end'] as String;
        require(e.active, 'Akun tidak aktif.');
        validateRoster(w, e, first, last, shift);
        for (final date in days(first, last)) {
          w.roster.removeWhere((r) => r.employee == e.id && r.date == date);
          w.roster.add(Roster(employee: e.id, date: date, shift: shift.id));
        }
      case 'attendance/in':
      case 'attendance/out':
        require(
          !s.hrd && file != null && !file.pdf,
          'Selfie karyawan diperlukan.',
        );
        final date = activeDay(w, me!, time);
        final a = w.punch(me.id, date);
        require(
          distance(w.office, input['latitude'], input['longitude']) <=
              w.office.radius,
          'Di luar radius kantor.',
        );
        require(
          !w.slips.any((p) => p.employee == me.id && date.startsWith(p.period)),
          'Periode sudah ditutup.',
        );
        if (action == 'attendance/in') {
          require(scheduled(w, me, date), 'Hari ini tidak ada shift.');
          require(
            !w.onLeave(me.id, date) && a == null,
            'Sudah absen atau memiliki izin.',
          );
          w.attendance.insert(
            0,
            punchIn(me, w.shiftFor(me, date), date, time, fileId),
          );
        } else {
          require(a?.open == true, 'Tidak ada shift yang terbuka.');
          w.attendance.remove(a);
          w.attendance.insert(0, punchOut(a!, time, fileId));
        }
      case 'sick/request':
        require(!s.hrd && file != null, 'Lampiran harus disertakan.');
        final first = input['start'] as String, last = input['end'] as String;
        require(
          first.compareTo(me!.joined) >= 0 &&
              first.compareTo(last) <= 0 &&
              wall(last).difference(wall(first)).inDays < 31,
          'Rentang izin harus 1–31 hari setelah mulai bekerja.',
        );
        require(
          clean(input['reason']).length >= 5,
          'Lengkapi keterangan izin.',
        );
        require(
          !w.sick.any(
            (v) =>
                v.employee == s.id &&
                v.state != 'rejected' &&
                v.start.compareTo(last) <= 0 &&
                v.end.compareTo(first) >= 0,
          ),
          'Tanggal bertumpuk dengan izin lain.',
        );
        for (final d in days(first, last)) {
          require(
            w.punch(s.id, d) == null &&
                !w.slips.any(
                  (p) => p.employee == s.id && d.startsWith(p.period),
                ),
            'Sudah ada presensi atau slip terbit pada $d.',
          );
        }
        w.sick.insert(
          0,
          Sick(
            id: uid(),
            employee: s.id,
            start: first,
            end: last,
            reason: clean(input['reason']),
            file: fileId,
            state: 'pending',
            note: '',
            created: iso(time),
          ),
        );
      case 'sick/review':
        require(s.hrd, 'Khusus HRD.');
        final leave = w.sick.firstWhere((l) => l.id == input['id']);
        final accept = input['approve'] == true;
        require(leave.state == 'pending', 'Pengajuan sudah diproses.');
        require(
          accept || clean(input['note']).isNotEmpty,
          'Isi alasan penolakan.',
        );
        if (accept) {
          for (final d in days(leave.start, leave.end)) {
            require(
              w.punch(leave.employee, d) == null &&
                  !w.slips.any(
                    (p) =>
                        p.employee == leave.employee && d.startsWith(p.period),
                  ),
              'Ada presensi atau slip final pada $d.',
            );
          }
        }
        w.sick[w.sick.indexOf(leave)] = Sick.fromJson({
          ...leave.toJson(),
          'state': accept ? 'approved' : 'rejected',
          'note': clean(input['note']),
        });
      case 'announcements/create':
        require(s.hrd, 'Khusus HRD.');
        final n = Notice.fromJson({
          ...input,
          'file': fileId,
          'id': uid(),
          'created': iso(time),
          'readers': [s.id],
        });
        require(
          n.title.isNotEmpty &&
              n.body.isNotEmpty &&
              n.end.compareTo(n.start) >= 0,
          'Lengkapi pengumuman dan tanggal berlaku.',
        );
        w.notices.insert(0, n);
      case 'announcements/read':
        final n = w.notices.firstWhere((n) => n.id == input['id']);
        if (!n.readers.contains(s.id)) n.readers.add(s.id);
      case 'payroll/publish':
        require(s.hrd, 'Khusus HRD.');
        final month = input['period'] as String;
        require(
          month.compareTo(period(time)) <= 0 &&
              !w.slips.any((p) => p.period == month),
          'Periode belum dimulai atau sudah terbit.',
        );
        require(
          !w.sick.any(
            (l) =>
                l.state == 'pending' &&
                l.start.compareTo(lastDay(month)) <= 0 &&
                l.end.compareTo('$month-01') >= 0,
          ),
          'Selesaikan semua review izin periode ini.',
        );
        require(
          !w.attendance.any((a) => a.open && a.date.startsWith(month)),
          'Masih ada shift terbuka.',
        );
        require(
          month.compareTo(period(time)) < 0,
          'Finalisasi setelah periode berakhir.',
        );
        final adjustments = input['adjustments'] as Json;
        final draft = ledger(w, month, time);
        require(draft.isNotEmpty, 'Tidak ada karyawan pada periode ini.');
        for (final v in draft) {
          final edit = adjustments[v.employee];
          final p = calculate(
            w,
            w.people[v.employee]!,
            month,
            time,
            bonus: edit?['bonus'] ?? 0,
            deduction: edit?['deduction'] ?? 0,
            issued: iso(time),
          );
          require(p.net >= 0, 'Gaji bersih ${p.name} negatif.');
          w.slips.add(p);
        }
      default:
        throw const Problem('Aksi tidak dikenal.');
    }
    if (file != null) {
      await vault.put(fileId, file.bytes);
      store['bytes'] = (store['bytes'] as int) + file.bytes.length;
    }
    store['data'] = w.toJson();
    await _write(store);
  }
}
