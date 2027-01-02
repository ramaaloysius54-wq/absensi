import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import sharp from 'sharp';
import { build } from '../src/app.js';
import { hash } from '../src/auth.js';
import { init, connect, query } from '../src/db.js';
import { day, endOf } from '../src/common.js';

test('WIB and cross-midnight shift', () => {
  assert.equal(day(Date.parse('2026-12-31T17:00Z')), '2027-01-01');
  assert.equal(endOf('2026-12-31', { start: 960, end: 0 }), Date.parse('2026-12-31T17:00Z'));
});

test('RHRIS API on isolated MySQL', async (t) => {
  assert.equal(process.env.MYSQL_HOST, '127.0.0.1', 'Only use a disposable MySQL on loopback');
  const env = process.env;
  const pool = connect(env),
    q = query(pool);
  t.after(() => pool.end());
  await init(pool, env);
  assert.equal((await q('SELECT id FROM rh_users LIMIT 1')).length, 0, 'Requires unused hris schema');
  let time = Date.parse('2026-11-27T01:14:05Z');
  const api = await build(pool, env, () => time);
  t.after(() => api.close());
  const secret = randomUUID();
  const pic = await sharp({ create: { width: 40, height: 40, channels: 3, background: '#18d0aa' } })
    .jpeg()
    .toBuffer();
  const send = async (
    action,
    token,
    data,
    status = 204,
    photo = false,
    key = randomUUID(),
    extra = {},
  ) => {
    const headers = { 'idempotency-key': key, ...extra };
    if (token) headers.authorization = 'Bearer ' + token.access;
    let payload = data;
    if (photo) {
      headers['content-type'] = 'multipart/form-data; boundary=a1234';
      payload = Buffer.concat([
        Buffer.from(
          '--a1234\r\nContent-Disposition: form-data; name="payload"\r\n\r\n' +
            JSON.stringify(data) +
            '\r\n--a1234\r\nContent-Disposition: form-data; name="file"; filename="picture.jpg"\r\nContent-Type: image/jpeg\r\n\r\n',
        ),
        pic,
        Buffer.from('\r\n--a1234--\r\n'),
      ]);
    }
    const r = await api.inject({
      url: '/v1/' + action,
      remoteAddress: /^EMP|^test@example/.test(data?.username ?? '')
        ? '192.0.2.10'
        : /^OLD/.test(data?.nik ?? data?.username ?? '') ? '192.0.2.11' : '127.0.0.1',
      method: data === undefined ? 'GET' : 'POST',
      payload,
      headers,
    });
    assert.equal(r.statusCode, status, action + ' ' + (r.statusCode >= 400 ? r.body : ''));
    return r.headers['content-type']?.includes('application/json') ? r.json() : r;
  };
  const login = (username, status = 200) =>
    send('auth/login', null, { username, password: secret }, status);
  const read = (s) => send('workspace', s, undefined, 200);
  const person = {
    id: randomUUID(),
    nik: 'EMP123',
    email: 'test@example.org',
    name: 'Employee A',
    title: 'Staff',
    phone: '08123456789',
    department: 'IT',
    shift: 'pagi',
    active: true,
    joined: '2026-11-27',
    salary: 4000000,
    allowance: 200000,
    bpjs: 50000,
    tax: 20000,
    lateFine: 10000,
    absentFine: 30000,
    overtimeRate: 60000,
  };
  let reg = {
    nik: 'HR123',
    name: 'Manager',
    email: 'manager@example.org',
    password: secret,
  };
  const gps = { latitude: -6.2, longitude: 106.8, accuracy: 10, shift: 'pagi' };
  let hr, emp, other;
  await t.test('An earlier pending HRD can sign in after upgrading without losing priority', async () => {
    // Only the disposable, empty schema checked at suite startup is used here.
    const id = randomUUID();
    const old = { ...reg, nik: 'OLD001', email: 'old@example.org' };
    const hashValue = await hash(secret);
    await q('INSERT INTO rh_hrd_requests VALUES(?,?,?,?,?,?,?)', [
      id, old.nik, old.email, old.name, hashValue, time - 10, time + 60000,
    ]);
    const later = await send('auth/register-hrd', null,
      { ...reg, nik: 'OLD002', email: 'later@example.org' }, 202);
    assert.equal(later.access, undefined);
    await send('auth/login', null, { username: old.nik, password: 'wrong' }, 401);
    await send('auth/register-hrd', null, { ...old, password: randomUUID() }, 409);
    await login('OLD002', 202);
    assert.equal((await q('SELECT COUNT(*) AS n FROM rh_users'))[0].n, 0);
    const first = await login(old.nik);
    assert.equal(first.id, id);
    assert.equal(first.role, 'hrd');
    await send('hrd/requests/review', first, { id: later.id, approve: false });
    await send('auth/logout', first, { refresh: first.refresh });
    await q('DELETE FROM rh_users WHERE id=?', [id]);
    await q('UPDATE rh_state SET registered=0 WHERE id=1');
  });

  await t.test('Only one concurrent first registration gets a session, even with an expired request', async () => {
    await send('auth/register-hrd', null, { ...reg, code: randomUUID() }, 422);
    await send('auth/register-hrd', null, { ...reg, role: 'hrd' }, 422);
    await q('INSERT INTO rh_hrd_requests VALUES(?,?,?,?,?,?,?)', [
      randomUUID(), 'OLD003', 'expired@example.org', 'Expired', await hash(secret), time - 10, time,
    ]);
    const forms = [reg, { ...reg, nik: 'HR124', email: 'alternative@example.org' }];
    const results = await Promise.all(forms.map((payload) =>
      api.inject({ url: '/v1/auth/register-hrd', method: 'POST', payload })));
    assert.deepEqual(results.map((r) => r.statusCode).sort(), [201, 202]);
    const winner = results.findIndex((r) => r.statusCode === 201);
    reg = forms[winner];
    hr = results[winner].json();
    assert.equal(hr.role, 'hrd');
    assert.ok(hr.access && hr.refresh);
    assert.equal((await read(hr)).employees.length, 0);
    const waiting = results[1 - winner].json();
    assert.equal(waiting.access, undefined);
    assert.equal(waiting.first, false);
    assert.equal((await q('SELECT COUNT(*) AS n FROM rh_users'))[0].n, 1);
    assert.equal((await q('SELECT COUNT(*) AS n FROM rh_sessions'))[0].n, 1);
    await send('hrd/requests/review', hr, { id: waiting.id, approve: false });
    await send('auth/register-hrd', null, reg, 409);
    await send('auth/login', null, { username: reg.email, password: 'wrong' }, 401);
    await send('hrd/requests', null, undefined, 401);
    await send('hrd/requests/review', null, { id: waiting.id, approve: true }, 401);
  });

  await t.test('Additional HRD accounts still require an active HRD', async () => {
    const second = { ...reg, nik: 'HR456', email: 'second@example.org' };
    const otherReceipt = await send('auth/register-hrd', null, second, 202);
    assert.equal(otherReceipt.first, false);
    assert.deepEqual(await login(second.nik, 202), otherReceipt);
    const queued = await send('hrd/requests', hr, undefined, 200);
    assert.deepEqual(queued.items.map((item) => item.id), [otherReceipt.id]);
    assert.equal(queued.items[0].password_hash, undefined);
    await send('hrd/requests/review', hr, { id: otherReceipt.id, approve: false });
    await login(second.nik, 401);
    const renewed = await send('auth/register-hrd', null, second, 202);
    assert.notEqual(renewed.id, otherReceipt.id);
    await send('hrd/requests/review', hr, { id: renewed.id, approve: true });
    await send('hrd/requests/review', hr, { id: renewed.id, approve: true }, 409);
    assert.equal((await send('hrd/requests', hr, undefined, 200)).items.length, 0);
    assert.equal((await read(hr)).employees.length, 0);
  });
  await t.test('HRD session rotation after approval', async () => {
    const mgr = await login('HR456');
    const fresh = await send('auth/refresh', null, { refresh: mgr.refresh }, 200);
    await send('auth/refresh', null, { refresh: mgr.refresh }, 401);
    await send('auth/logout', fresh, { refresh: fresh.refresh });
    await send('workspace', fresh, undefined, 401);
    assert.equal((await read(hr)).employees.length, 0);
  });
  await t.test('HRD creates employees, sets geofence and assigns shifts', async () => {
    await send('office/save', hr, { latitude: gps.latitude, longitude: gps.longitude, radius: 150 });
    await send('employees/save', hr, { employee: person, password: secret });
    const second = { ...person, id: randomUUID(), email: 'two@example.org', nik: 'EMP200' };
    await send('employees/save', hr, { employee: second, password: secret });
    other = await login(second.nik);
    emp = await login(person.email);
    await send('hrd/requests',emp,undefined,403);
    await send('hrd/requests/review',emp,{id:randomUUID(),approve:true},403);
    assert.equal((await read(emp)).employees.length, 1);
    await send('employees/save', emp, { employee: person }, 403);
    await send('shifts/assign', hr, {
      employee: person.id,
      shift: 'pagi',
      start: '2026-11-27',
      end: '2026-11-27',
    });
    const res = await api.inject({
      url: '/v1/workspace',
      headers: { authorization: 'Bearer ' + emp.access },
    });
    await send('workspace', emp, undefined, 304, false, randomUUID(), {
      'if-none-match': res.headers.etag,
    });
  });
  await t.test('Server time, GPS, retry, duplicate and evidence ownership', async () => {
    await send('attendance/in', emp, gps, 422);
    await send('attendance/in', emp, { ...gps, latitude: -6 }, 422, true);
    await send('attendance/in', emp, { ...gps, inAt: 'untrusted' }, 422, true);
    const k = randomUUID();
    await Promise.all([1, 2].map(() => send('attendance/in', emp, gps, 204, true, k)));
    await send('attendance/in', emp, gps, 409, true);
    const [a] = (await read(emp)).attendance;
    assert.equal(a.late, 14);
    assert.equal((await q('SELECT count(*) AS n FROM rh_files'))[0].n, 1);
    await send('files/' + a.inFile, other, undefined, 404);
    await send('files/' + a.inFile, hr, undefined, 200);
    time = Date.parse('2026-11-27T10:00:05Z');
    await send('workspace', emp, undefined, 401);
    emp = await login(person.nik);
    hr = await login(reg.email);
    await send('attendance/out', emp, gps, 204, true);
  });
  await t.test('Leave, notice read status, recaps and KPI visibility', async () => {
    await send(
      'sick/request',
      emp,
      { start: '2026-11-30', end: '2026-11-30', reason: 'Sakit' },
      204,
      true,
    );
    const [l] = (await read(hr)).sick;
    await send('sick/review', hr, { id: l.id, approve: true, note: 'Disetujui' });
    await send('announcements/create', hr, {
      start: '2026-11-27',
      end: '2026-11-30',
      title: 'Rapat',
      body: 'Rapat Senin',
      category: 'Info',
    });
    const [n] = (await read(emp)).notices;
    await send('announcements/read', emp, { id: n.id });
    assert.deepEqual((await read(emp)).notices[0].readers, [emp.id]);
    const k = {
      employee: emp.id,
      period: '2026-11',
      target: 90,
      quality: 80,
      team: 100,
      note: 'Sesuai target',
    };
    await send('kpi/save', emp, k, 403);
    await send('kpi/save', hr, { ...k, target: 110 }, 422);
    await send('kpi/save', hr, k);
    assert.equal((await read(emp)).kpis[0].score, 89);
    other = await login('EMP200');
    assert.deepEqual((await read(other)).kpis, []);
    time = Date.parse('2026-12-01T01:00:00Z');
    emp = await login(person.nik);
    hr = await login(reg.email);
    const r = await send('reports?month=2026-11', emp, undefined, 200);
    assert.equal(r.rows.length, 1);
    assert.equal(r.kpis.length, 1);
    const s = r.rows[0];
    assert.deepEqual(
      [s.attended, s.absent, s.lateMinutes, s.overtimeMinutes, s.sick],
      [1, 0, 14, 60, 1],
    );
    assert.equal((await send('reports?month=2026-11', hr, undefined, 200)).rows.length, 2);
  });
  await t.test('Server payroll calculation, immutable slips and disabled account', async () => {
    const changes = {
      period: '2026-11',
      adjustments: {
        [emp.id]: { bonus: 0, deduction: 0, expectedNet: 4180000 },
        [other.id]: { bonus: 0, deduction: 0, expectedNet: 0 },
      },
    };
    await send('payroll/publish', hr, changes, 409);
    assert.equal((await read(emp)).slips.length, 0);
    changes.adjustments[other.id].expectedNet = 4070000;
    await send('payroll/publish', hr, changes);
    await send('payroll/publish', hr, changes, 409);
    assert.equal((await read(emp)).slips[0].overtimePay, 60000);
    await send('employees/save', hr, { employee: { ...person, active: false } });
    await send('workspace', emp, undefined, 401);
    await login(person.nik, 401);
  });
});
