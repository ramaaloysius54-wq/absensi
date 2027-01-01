import { z } from 'zod';
import { randomUUID } from 'node:crypto';
import {
  check,
  day,
  iso,
  range,
  id,
  nik,
  email,
  text,
  password,
  money,
  period,
  date,
  lastDay,
  plus,
  shifted,
  endOf,
  dayMs,
  score,
} from './common.js';
import { records, publish } from './records.js';
import { hash } from './auth.js';
const obj = z.strictObject;
const coord = { latitude: z.number().min(-90).max(90), longitude: z.number().min(-180).max(180) };
const office = obj({ ...coord, radius: z.int().min(25).max(2000) });
const location = obj({ ...coord, accuracy: z.number().positive().max(50), shift: id });
const profile = obj({
  id: z.uuid(),
  name: text(120, 2),
  nik,
  email,
  phone: z.string().regex(/^\+?\d{8,16}$/),
  department: text(80),
  title: text(100),
  shift: id,
  joined: date,
  active: z.boolean(),
  salary: money,
  allowance: money,
  overtimeRate: money,
  lateFine: money,
  absentFine: money,
  bpjs: money,
  tax: money,
});
const span = { start: date, end: date };
const minute = z.int().min(0).max(1439);
const mark = z.int().min(0).max(100);
const kpi = obj({ employee: id, period, target: mark, quality: mark, team: mark, note: text(1600, 0) });
const edits = obj({ bonus: money, deduction: money, expectedNet: z.int().nonnegative() });
const hrd = 'hrd',
  employee = 'employee';
export const actions = {
  'office/save': [hrd, office],
  'employees/save': [hrd, obj({ employee: profile, password: password.optional() })],
  'shifts/save': [
    hrd,
    obj({ id, name: text(50), start: minute, end: minute, grace: z.int().min(0).max(120) }),
  ],
  'shifts/assign': [hrd, obj({ ...span, employee: id, shift: id })],
  'attendance/in': [employee, location, 'jpg'],
  'attendance/out': [employee, location, 'jpg'],
  'sick/request': [employee, obj({ ...span, reason: text(1500, 3) }), 'required'],
  'sick/review': [hrd, obj({ id, approve: z.boolean(), note: text(1500, 0) })],
  'announcements/create': [
    hrd,
    obj({
      ...span,
      title: text(160, 2),
      category: z.enum(['Penting', 'Info', 'Shift/Operasional']),
      body: text(4000, 2),
    }),
    'optional',
  ],
  'announcements/read': [null, obj({ id })],
  'kpi/save': [hrd, kpi],
  'payroll/publish': [hrd, obj({ period, adjustments: z.record(z.uuid(), edits) })],
};
const json = JSON.stringify;
async function unlocked(q, uid, a, b) {
  const [locked] = await q(
    'SELECT period FROM rh_slips WHERE employee=? AND period BETWEEN ? AND ? LIMIT 1',
    [uid, a.slice(0, 7), b.slice(0, 7)],
  );
  check(!locked, 'Periode sudah masuk slip final.', 409);
}
async function saveEmployee(q, x, pw) {
  const e = x.employee;
  const [current] = await q('SELECT role,password_hash FROM rh_users WHERE id=?', [e.id]);
  check(!current || current.role === 'employee', 'Akun tidak dapat diedit.', 403);
  check(current || pw, 'Masukkan password awal.');
  check((await q('SELECT id FROM rh_shifts WHERE id=?', [e.shift])).length, 'Shift tidak tersedia.');
  const values = [e.nik, e.email, e.name, e.active, pw || current.password_hash, json(e), e.id];
  if (current) {
    await q(
      'UPDATE rh_users SET nik=?,email=?,display_name=?,active=?,password_hash=?,profile=? WHERE id=?',
      values,
    );
    if (pw || !e.active) await q('DELETE FROM rh_sessions WHERE uid=?', [e.id]);
  } else {
    await q(
      "INSERT INTO rh_users(nik,email,display_name,active,password_hash,profile,id,role) VALUES(?,?,?,?,?,?,?,'employee')",
      values,
    );
  }
}
async function assign(q, x) {
  const { employee: uid, start, end, shift } = x;
  const dates = range(start, end);
  await unlocked(q, uid, start, end);
  const prev = plus(start, -1),
    next = plus(end, 1);
  const w = await records(q, uid, prev, next);
  const e = w.employees[0],
    s = w.patterns.get(shift);
  check(e?.active && s && e.joined <= start, 'Periksa karyawan, tanggal, dan shift.');
  check(
    (!w.planned(e, prev) || endOf(prev, w.shift(e, prev)) <= shifted(start, s.start)) &&
      (!w.planned(e, next) || endOf(end, s) <= shifted(next, w.shift(e, next).start)),
    'Jadwal bertabrakan.',
  );
  for (const d of dates) {
    check(
      !w.punches.has(uid + d) && !w.leave.has(uid + d),
      'Ada presensi atau izin pada tanggal pilihan.',
      409,
    );
    await q('INSERT INTO rh_roster VALUES(?,?,?) ON DUPLICATE KEY UPDATE shift_id=?', [
      uid,
      d,
      shift,
      shift,
    ]);
  }
}
function distance(a, b) {
  const r = Math.PI / 180;
  const v =
    Math.sin(((a.latitude - b.latitude) * r) / 2) ** 2 +
    Math.cos(a.latitude * r) *
      Math.cos(b.latitude * r) *
      Math.sin(((a.longitude - b.longitude) * r) / 2) ** 2;
  return 12742000 * Math.asin(Math.sqrt(Math.min(1, v)));
}
async function punch(q, uid, now, office, x, file, out) {
  check(office, 'Lokasi kantor belum diatur HRD.');
  check(distance(office, x) <= office.radius, 'Lokasi di luar radius kantor.');
  const today = day(now),
    prev = plus(today, -1);
  const w = await records(q, uid, prev, today);
  const e = w.employees[0];
  const previous = w.punches.get(uid + prev);
  const d =
    (previous && !previous.outAt) || (w.planned(e, prev) && endOf(prev, w.shift(e, prev)) > now)
      ? prev
      : today;
  const s = w.shift(e, d),
    a = w.punches.get(uid + d);
  await unlocked(q, uid, d, d);
  if (out) {
    check(a && !a.outAt, 'Tidak ada check-in terbuka.', 409);
    const delta = now - endOf(d, a);
    check(now >= Date.parse(a.inAt) && delta < dayMs, 'Waktu keluar tidak valid.');
    const diff = Math.trunc(delta / 60000);
    const value = {
      ...a,
      outAt: iso(now),
      outFile: file,
      early: Math.max(0, -diff),
      overtime: Math.max(0, diff),
    };
    await q('UPDATE rh_attendance SET payload=? WHERE employee=? AND day=?', [json(value), uid, d]);
  } else {
    check(!a, 'Check-in sudah tercatat.', 409);
    check(
      w.planned(e, d) && !w.leave.has(uid + d) && s.id === x.shift,
      'Tidak ada shift aktif atau sedang izin.',
    );
    const minutes = Math.floor((now - shifted(d, s.start)) / 60000);
    check(
      minutes >= -120 && now < endOf(d, s),
      'Check-in dibuka 2 jam sebelum shift hingga jam selesai.',
    );
    const data = {
      employee: uid,
      date: d,
      shift: s.id,
      name: s.name,
      start: s.start,
      end: s.end,
      grace: s.grace,
      inFile: file,
      outFile: '',
      inAt: iso(now),
      outAt: '',
      late: minutes > s.grace ? minutes : 0,
      early: 0,
      overtime: 0,
    };
    await q('INSERT INTO rh_attendance VALUES(?,?,?)', [uid, d, json(data)]);
  }
}
async function leave(q, user, x, now, file) {
  const reviewing = user.role === 'hrd';
  let leave;
  if (reviewing) {
    const [row] = await q("SELECT payload FROM rh_leave WHERE id=? AND status='pending'", [x.id]);
    check(row, 'Pengajuan sudah ditinjau.', 409);
    leave = {
      ...row.payload,
      state: x.approve ? 'approved' : 'rejected',
      note: x.note,
      reviewer: user.id,
    };
    check(x.approve || x.note, 'Tuliskan alasan penolakan.');
  } else {
    range(x.start, x.end);
    const [person] = await q('SELECT profile FROM rh_users WHERE id=?', [user.id]);
    check(
      x.start >= person.profile.joined && x.end <= plus(day(now), 31),
      'Tanggal izin di luar rentang.',
    );
    const [other] = await q(
      "SELECT id FROM rh_leave WHERE employee=? AND status<>'rejected' AND end_day>=? AND start_day<=? LIMIT 1",
      [user.id, x.start, x.end],
    );
    check(!other, 'Ada pengajuan lain pada tanggal tersebut.', 409);
    leave = {
      ...x,
      id: randomUUID(),
      employee: user.id,
      state: 'pending',
      file,
      created: iso(now),
      note: '',
    };
  }
  const { id, employee: uid, start, end, state } = leave;
  if (state !== 'rejected') {
    await unlocked(q, uid, start, end);
    const [punch] = await q(
      'SELECT day FROM rh_attendance WHERE employee=? AND day BETWEEN ? AND ? LIMIT 1',
      [uid, start, end],
    );
    check(!punch, 'Sudah ada presensi pada rentang tersebut.', 409);
  }
  if (reviewing) await q('UPDATE rh_leave SET status=?,payload=? WHERE id=?', [state, json(leave), id]);
  else await q('INSERT INTO rh_leave VALUES(?,?,?,?,?,?)', [id, uid, start, end, state, json(leave)]);
}

export async function prepare(action, raw) {
  const x = actions[action][1].parse(raw);
  const pw = action === 'employees/save' && x.password ? await hash(x.password) : null;
  return { x, pw };
}
export async function apply(q, action, user, state, now, { x, pw }, attachment, quota) {
  const uid = user.id,
    key = randomUUID(),
    file = attachment?.key ?? '';
  if (attachment) {
    check(
      Number(state.used_bytes) + attachment.bytes.length <= quota,
      'Kuota bukti penuh. Hubungi pengelola.',
      507,
    );
    await q('INSERT INTO rh_files(id,owner_id,news,mime,content) VALUES(?,?,?,?,?)', [
      file,
      uid,
      action === 'announcements/create' ? key : null,
      attachment.mime,
      attachment.bytes,
    ]);
  }
  switch (action) {
    case 'office/save':
      await q('UPDATE rh_state SET office=? WHERE id=1', [json(x)]);
      break;
    case 'employees/save':
      await saveEmployee(q, x, pw);
      break;
    case 'shifts/save': {
      check(x.grace < (x.end - x.start + 1440) % 1440, 'Jam shift atau toleransi tidak valid.');
      const [row] = await q('SELECT id FROM rh_shifts WHERE id=?', [x.id]);
      if (row)
        await q('UPDATE rh_shifts SET shift_name=?,payload=? WHERE id=?', [x.name, json(x), x.id]);
      else await q('INSERT INTO rh_shifts VALUES(?,?,?)', [x.id, x.name, json(x)]);
      break;
    }
    case 'shifts/assign':
      await assign(q, x);
      break;
    case 'attendance/in':
    case 'attendance/out':
      await punch(q, uid, now, state.office, x, file, action.endsWith('/out'));
      break;
    case 'sick/request':
    case 'sick/review':
      await leave(q, user, x, now, file);
      break;
    case 'announcements/create':
      check(x.end >= x.start, 'Periksa tanggal berlaku.');
      await q('INSERT INTO rh_news(id,start_day,end_day,payload) VALUES(?,?,?,?)', [
        key,
        x.start,
        x.end,
        json({ ...x, id: key, created: iso(now), file }),
      ]);
      break;
    case 'announcements/read': {
      const [item] = await q(
        'SELECT id FROM rh_news WHERE id=? AND (? OR ? BETWEEN start_day AND end_day)',
        [x.id, user.role === hrd, day(now)],
      );
      check(item, 'Pengumuman tidak ditemukan.', 404);
      await q('INSERT IGNORE INTO rh_reads VALUES(?,?)', [uid, x.id]);
      break;
    }
    case 'kpi/save': {
      const [person] = await q(
        "SELECT profile FROM rh_users WHERE id=? AND role='employee' AND active=1",
        [x.employee],
      );
      check(
        person && x.period <= day(now).slice(0, 7) && person.profile.joined <= lastDay(x.period),
        'Periksa karyawan dan periode.',
      );
      const data = json({ ...x, score: score(x), reviewer: user.name, updated: iso(now) });
      await q('INSERT INTO rh_kpi VALUES(?,?,?,?) ON DUPLICATE KEY UPDATE reviewer=?,payload=?', [
        x.employee,
        x.period,
        uid,
        data,
        uid,
        data,
      ]);
      break;
    }
    case 'payroll/publish':
      await publish(q, x, now);
      break;
    default:
      check(false, 'Operasi tidak dikenal.', 404);
  }
  await q('UPDATE rh_state SET revision=revision+1,used_bytes=used_bytes+? WHERE id=1', [
    attachment?.bytes.length ?? 0,
  ]);
}
