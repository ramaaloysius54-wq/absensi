import { day, monthOffset, lastDay, plus, range, endOf, check, iso } from './common.js';

// Biometrik dan berkas tidak pernah ikut kueri ringkasan.
export async function records(q, uid, from, to, workspace = false) {
  const params = uid ? [uid] : [];
  const own = uid ? ' AND employee=?' : '';
  const employees = (
    await q(
      "SELECT profile FROM rh_users WHERE role='employee'" +
        (uid ? ' AND id=?' : '') +
        ' ORDER BY display_name',
      params,
    )
  ).map((x) => x.profile);
  const shifts = (await q('SELECT payload FROM rh_shifts ORDER BY shift_name')).map((x) => x.payload);
  const roster = await q(
    'SELECT employee,day AS date,shift_id AS shift FROM rh_roster WHERE day BETWEEN ? AND ?' + own,
    [from, workspace ? plus(to, 62) : to, ...params],
  );
  const attendance = (
    await q('SELECT payload FROM rh_attendance WHERE day BETWEEN ? AND ?' + own + ' ORDER BY day DESC', [
      from,
      to,
      ...params,
    ])
  ).map((x) => x.payload);
  const pending = workspace ? " OR status='pending' OR start_day>?" : '';
  const sick = (
    await q('SELECT payload FROM rh_leave WHERE ((end_day>=? AND start_day<=?)' + pending + ')' + own, [
      from,
      to,
      ...(workspace ? [to] : []),
      ...params,
    ])
  )
    .map((x) => x.payload)
    .sort((a, b) => b.created.localeCompare(a.created));
  const patterns = new Map(shifts.map((s) => [s.id, s]));
  const overrides = new Map(roster.map((r) => [r.employee + r.date, r.shift]));
  const punches = new Map(attendance.map((p) => [p.employee + p.date, p]));
  const leave = new Set(
    sick
      .filter((s) => s.state === 'approved')
      .flatMap((s) => range(s.start, s.end).map((d) => s.employee + d)),
  );
  const planned = (e, d) =>
    e.joined <= d && (overrides.has(e.id + d) || ![0, 6].includes(new Date(d).getUTCDay()));
  const shift = (e, d) => patterns.get(overrides.get(e.id + d) ?? e.shift);
  return { employees, shifts, roster, attendance, sick, patterns, leave, planned, shift, punches };
}
export async function workspace(q, user, state, now) {
  const today = day(now),
    month = today.slice(0, 7);
  const hr = user.role === 'hrd',
    uid = hr ? null : user.id;
  const start = monthOffset(today, -2);
  const { employees, shifts, roster, attendance, sick } = await records(
    q,
    uid,
    start + '-01',
    today,
    true,
  );
  const notices = (
    await q(
      'SELECT n.payload,r.uid FROM rh_news n LEFT JOIN rh_reads r ON r.news=n.id AND r.uid=? ' +
        (hr ? '' : 'WHERE n.start_day<=? AND n.end_day>=? ') +
        'ORDER BY n.created_at DESC LIMIT 100',
      hr ? [user.id] : [user.id, today, today],
    )
  ).map(({ payload, uid }) => ({ ...payload, readers: uid ? [uid] : [] }));
  const slips = (
    await q(
      'SELECT payload FROM rh_slips WHERE period>=?' +
        (hr ? '' : ' AND employee=?') +
        ' ORDER BY period DESC',
      [monthOffset(today, -11), ...(hr ? [] : [uid])],
    )
  ).map((x) => x.payload);
  const kpis = await ratings(q, uid, month);
  return {
    name: user.name,
    office: state.office ?? { latitude: 0, longitude: 0, radius: 0 },
    employees,
    shifts,
    roster,
    attendance,
    sick,
    notices,
    slips,
    kpis,
  };
}
export async function ratings(q, uid, month) {
  return (
    await q(
      'SELECT payload FROM rh_kpi WHERE period=?' + (uid ? ' AND employee=?' : ''),
      uid ? [month, uid] : [month],
    )
  ).map((x) => x.payload);
}
export function summary(w, e, m, now) {
  const data = {
    employee: e.id,
    name: e.name,
    nik: e.nik,
    department: e.department,
    period: m,
    attended: 0,
    absent: 0,
    sick: 0,
    lateCount: 0,
    lateMinutes: 0,
    overtimeMinutes: 0,
    earlyMinutes: 0,
    open: 0,
  };
  const today = day(now);
  for (const d of range(m + '-01', lastDay(m))) {
    if (d < e.joined || d > today) continue;
    const a = w.punches.get(e.id + d);
    if (a) {
      data.attended++;
      data.lateCount += Number(a.late > 0);
      data.lateMinutes += a.late;
      data.overtimeMinutes += a.overtime;
      data.earlyMinutes += a.early;
      data.open += Number(!a.outAt);
    } else if (w.planned(e, d)) {
      if (w.leave.has(e.id + d)) data.sick++;
      else if (endOf(d, w.shift(e, d)) <= now) data.absent++;
    }
  }
  return data;
}
export async function report(q, user, m, now) {
  check(m <= day(now).slice(0, 7), 'Periode belum dimulai.');
  const uid = user.role === 'hrd' ? null : user.id;
  const w = await records(q, uid, m + '-01', lastDay(m));
  const rows = w.employees
    .filter(
      (e) =>
        e.joined <= lastDay(m) &&
        (e.active ||
          w.attendance.some((a) => a.employee === e.id) ||
          w.sick.some((s) => s.employee === e.id)),
    )
    .map((e) => summary(w, e, m, now));
  const kpis = await ratings(q, uid, m);
  return { period: m, rows, kpis };
}
export async function publish(q, x, now) {
  const m = x.period;
  check(m < day(now).slice(0, 7), 'Pilih bulan yang sudah selesai.');
  const [issued] = await q('SELECT employee FROM rh_slips WHERE period=? LIMIT 1', [m]);
  check(!issued, 'Slip periode ini sudah terbit.', 409);
  const w = await records(q, null, m + '-01', lastDay(m));
  const team = w.employees.filter((e) => e.active && e.joined <= lastDay(m));
  check(
    team.length > 0 && Object.keys(x.adjustments).length === team.length,
    'Perbarui draf terlebih dahulu.',
    409,
  );
  for (const e of team) {
    const totals = summary(w, e, m, now);
    const edit = x.adjustments[e.id];
    check(
      edit && !totals.open && !w.sick.some((s) => s.employee === e.id && s.state === 'pending'),
      'Periksa izin, presensi terbuka dan draf gaji.',
    );
    check(
      !w.planned(e, lastDay(m)) || endOf(lastDay(m), w.shift(e, lastDay(m))) <= now,
      'Shift terakhir belum selesai.',
    );
    const { salary, allowance, bpjs, tax } = e;
    const overtimePay = Math.round((totals.overtimeMinutes * e.overtimeRate) / 60);
    const lateFee = totals.lateCount * e.lateFine,
      absentFee = totals.absent * e.absentFine;
    const net =
      salary + allowance + overtimePay + edit.bonus - bpjs - tax - lateFee - absentFee - edit.deduction;
    check(net >= 0 && net === edit.expectedNet, 'Gaji berubah atau negatif. Muat ulang draf.', 409);
    const slip = {
      ...totals,
      id: m + '-' + e.id,
      issued: iso(now),
      shift: w.patterns.get(e.shift).name,
      salary,
      allowance,
      bpjs,
      tax,
      overtimePay,
      lateFee,
      absentFee,
      bonus: edit.bonus,
      deduction: edit.deduction,
    };
    await q('INSERT INTO rh_slips VALUES(?,?,?)', [e.id, m, JSON.stringify(slip)]);
  }
}
