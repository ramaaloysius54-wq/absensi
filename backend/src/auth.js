import { createHash, randomBytes, randomUUID, timingSafeEqual, scrypt } from 'node:crypto';
import { promisify } from 'node:util';
import { z } from 'zod';
import { check, dayMs, email, nik, password, text } from './common.js';
import { query, transaction } from './db.js';

const createKey = promisify(scrypt);
const random = () => randomBytes(32).toString('base64url');
const digest = (key) => createHash('sha256').update(key).digest();
let deriving = 0;
async function derive(value, salt) {
  check(deriving < 2, 'Server sibuk. Coba lagi sebentar.', 429);
  deriving++;
  try {
    return await createKey(value, salt, 64, { N: 32768, r: 8, p: 3, maxmem: 64 * 1024 * 1024 });
  } finally {
    deriving--;
  }
}
export async function hash(value) {
  const salt = random();
  return salt + '.' + (await derive(value, salt)).toString('base64url');
}
async function session(q, u, now) {
  const access = random(),
    refresh = random();
  await q('INSERT INTO rh_sessions VALUES(?,?,?,?,?)', [
    digest(access),
    digest(refresh),
    u.id,
    now + 15 * 60000,
    now + 14 * dayMs,
  ]);
  return { id: u.id, role: u.role, access, refresh };
}
const invalid = 'Sesi berakhir. Masuk kembali.';
export async function authorize(q, req, role, now) {
  const token = /^Bearer ([\w-]{43})$/.exec(req.headers.authorization || '')?.[1];
  check(token, invalid, 401);
  const [user] = await q(
    'SELECT u.id,u.role,u.display_name AS name FROM rh_sessions s JOIN rh_users u ON u.id=s.uid WHERE s.access_hash=? AND s.valid_until>? AND u.active=1',
    [digest(token), now],
  );
  check(user, invalid, 401);
  check(!role || user.role === role, 'Akses ditolak.', 403);
  return user;
}
const tokenForm = z.strictObject({ refresh: z.string().regex(/^[\w-]{43}$/) });
const register = z.strictObject({
  name: text(120, 2),
  nik,
  email,
  password,
});
const login = z.strictObject({ username: text(190, 3), password: z.string().min(1).max(128) });
const limited = { config: { rateLimit: { max: 10, timeWindow: '1 minute' } } };
const review = z.strictObject({ id: z.uuid(), approve: z.boolean() });

async function reviewRequest(q, reqId, approve, t) {
  const [entry] = await q(
    'SELECT * FROM rh_hrd_requests WHERE id=? AND expires>? FOR UPDATE',
    [reqId, t],
  );
  check(entry, 'Pendaftaran sudah diproses atau kedaluwarsa.', 409);
  if (approve) {
    await q(
      "INSERT INTO rh_users(id,role,nik,email,display_name,active,password_hash) VALUES(?,'hrd',?,?,?,1,?)",
      [entry.id, entry.nik, entry.email, entry.display_name, entry.password_hash],
    );
    await q('UPDATE rh_state SET registered=1,revision=revision+1 WHERE id=1');
  }
  await q('DELETE FROM rh_hrd_requests WHERE id=?', [reqId]);
}

// Call only while holding the rh_state lock. A pre-upgrade registration keeps
// its place until it expires. Only its verified password can complete setup.
async function canInitialize(q, state, t, requestId = null) {
  if (state.registered || (await q('SELECT id FROM rh_users LIMIT 1')).length) return false;
  const [prior] = await q(
    'SELECT id FROM rh_hrd_requests WHERE expires>? ORDER BY submitted,id LIMIT 1',
    [t],
  );
  return (prior?.id ?? null) === requestId;
}

const pending = (id) => ({ status: 'pending', id, first: false });

async function startFirstSession(q, id, t) {
  await reviewRequest(q, id, true, t);
  return session(q, { id, role: 'hrd' }, t);
}

async function resumeRegistration(pool, waiting, now) {
  return transaction(pool, async (q) => {
    const [state] = await q('SELECT registered FROM rh_state WHERE id=1 FOR UPDATE');
    const t = now();
    const [current] = await q(
      'SELECT id FROM rh_hrd_requests WHERE id=? AND password_hash=? AND expires>? FOR UPDATE',
      [waiting.id, waiting.password_hash, t],
    );
    check(current, 'Pendaftaran telah berubah. Silakan masuk kembali.', 409);
    if (!(await canInitialize(q, state, t, current.id))) return pending(current.id);
    return startFirstSession(q, current.id, t);
  });
}

async function matches(value, stored) {
  const [salt, key] = stored?.split('.') || [random(), null];
  const candidate = await derive(value, salt);
  return !!key && timingSafeEqual(candidate, Buffer.from(key, 'base64url'));
}

export function authentication(api, pool, now) {
  const sql = query(pool);
  api.post('/v1/auth/register-hrd', limited, async (req, res) => {
    const x = register.parse(req.body);
    const [previous] = await sql(
      'SELECT id,password_hash FROM rh_hrd_requests WHERE nik=? AND email=? AND expires>? LIMIT 1',
      [x.nik, x.email, now()],
    );
    if (previous) {
      check(await matches(x.password, previous.password_hash), 'NIK atau email sudah terdaftar.', 409);
      const resumed = await resumeRegistration(pool, previous, now);
      return res.code(resumed.status === 'pending' ? 202 : 200).send(resumed);
    }
    const pw = await hash(x.password);
    const value = await transaction(pool, async (q) => {
      const [state] = await q('SELECT registered FROM rh_state WHERE id=1 FOR UPDATE');
      const t = now();
      const [user] = await q('SELECT id FROM rh_users WHERE nik=? OR email=? LIMIT 1', [x.nik, x.email]);
      check(!user, 'NIK atau email sudah terdaftar.', 409);
      await q('DELETE FROM rh_hrd_requests WHERE expires<=?', [t]);
      const [count] = await q('SELECT COUNT(*) AS n FROM rh_hrd_requests');
      check(count.n < 100, 'Antrean penuh. Hubungi pengelola perusahaan.', 429);
      const first = await canInitialize(q, state, t);
      const id = randomUUID();
      await q(
        'INSERT INTO rh_hrd_requests (id,nik,email,display_name,password_hash,submitted,expires) VALUES(?,?,?,?,?,?,?)',
        [id, x.nik, x.email, x.name, pw, t, t + 7 * dayMs],
      );
      return first ? startFirstSession(q, id, t) : pending(id);
    });
    return res.code(value.status === 'pending' ? 202 : 201).send(value);
  });
  api.get('/v1/hrd/requests', async (req) => {
    await authorize(sql, req, 'hrd', now());
    const items = await sql(
      'SELECT id,nik,email,display_name AS name,submitted FROM rh_hrd_requests WHERE expires>? ORDER BY submitted DESC LIMIT 100',
      [now()],
    );
    return { items };
  });
  api.post('/v1/hrd/requests/review', limited, async (req, res) => {
    const input = review.parse(req.body);
    await transaction(pool, async (q) => {
      await authorize(q, req, 'hrd', now());
      await q('SELECT id FROM rh_state WHERE id=1 FOR UPDATE');
      await reviewRequest(q, input.id, input.approve, now());
    });
    return res.code(204).send();
  });
  api.post('/v1/auth/login', limited, async (req, res) => {
    const x = login.parse(req.body);
    const [u] = await sql(
      'SELECT id,role,password_hash,active FROM rh_users WHERE nik=? OR email=? LIMIT 1',
      [x.username, x.username],
    );
    const [waiting] = u
      ? []
      : await sql(
          'SELECT id,password_hash FROM rh_hrd_requests WHERE (nik=? OR email=?) AND expires>? LIMIT 1',
          [x.username, x.username, now()],
        );
    const denied = 'Email/NIK atau password salah.';
    check(await matches(x.password, (u ?? waiting)?.password_hash), denied, 401);
    if (waiting) {
      const value = await resumeRegistration(pool, waiting, now);
      return res.code(value.status === 'pending' ? 202 : 200).send(value);
    }
    check(u?.active, denied, 401);
    return transaction(pool, async (q) => {
      const [current] = await q(
        'SELECT id FROM rh_users WHERE id=? AND active=1 AND password_hash=? FOR UPDATE',
        [u.id, u.password_hash],
      );
      check(current, denied, 401);
      return session(q, u, now());
    });
  });
  api.post('/v1/auth/refresh', async (req) => {
    const token = digest(tokenForm.parse(req.body).refresh);
    return transaction(pool, async (q) => {
      const [u] = await q(
        'SELECT u.id,u.role FROM rh_sessions s JOIN rh_users u ON u.id=s.uid WHERE s.refresh_hash=? AND s.renew_until>? AND u.active=1 FOR UPDATE',
        [token, now()],
      );
      check(u, invalid, 401);
      await q('DELETE FROM rh_sessions WHERE refresh_hash=?', [token]);
      return session(q, u, now());
    });
  });
  api.post('/v1/auth/logout', async (req, res) => {
    await sql('DELETE FROM rh_sessions WHERE refresh_hash=?', [
      digest(tokenForm.parse(req.body).refresh),
    ]);
    return res.code(204).send();
  });
}
