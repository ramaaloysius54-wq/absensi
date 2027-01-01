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
  code: z.string().trim().min(24).max(128),
});
const login = z.strictObject({ username: text(190, 3), password: z.string().min(1).max(128) });
const limited = { config: { rateLimit: { max: 10, timeWindow: '1 minute' } } };
export function authentication(api, pool, env, now) {
  const sql = query(pool);
  api.post('/v1/auth/register-hrd', limited, async (req) => {
    const x = register.parse(req.body);
    const pw = await hash(x.password);
    return transaction(pool, async (q) => {
      const [state] = await q('SELECT registered FROM rh_state WHERE id=1 FOR UPDATE');
      let valid = false;
      if (!state.registered && env.HRD_REGISTER_CODE?.length >= 24) {
        valid = timingSafeEqual(digest(x.code), digest(env.HRD_REGISTER_CODE));
      } else if (state.registered) {
        const result = await q('DELETE FROM rh_invites WHERE code_hash=? AND expires>?', [
          digest(x.code),
          now(),
        ]);
        valid = result.affectedRows === 1;
      }
      check(valid, 'Kode HRD salah, kedaluwarsa, atau sudah digunakan.', 422);
      const user = { id: randomUUID(), role: 'hrd' };
      await q(
        'INSERT INTO rh_users(id,role,nik,email,display_name,active,password_hash) VALUES (?,?,?,?,?,1,?)',
        [user.id, user.role, x.nik, x.email, x.name, pw],
      );
      await q('UPDATE rh_state SET registered=1,revision=revision+1 WHERE id=1');
      return session(q, user, now());
    });
  });
  api.post('/v1/hrd/invite', limited, async (req) => {
    const user = await authorize(sql, req, 'hrd', now());
    const code = random();
    await sql('INSERT INTO rh_invites VALUES(?,?,?)', [digest(code), user.id, now() + 900000]);
    return { code };
  });
  api.post('/v1/auth/login', limited, async (req) => {
    const x = login.parse(req.body);
    const [u] = await sql(
      'SELECT id,role,password_hash,active FROM rh_users WHERE nik=? OR email=? LIMIT 1',
      [x.username, x.username],
    );
    const [salt, key] = u?.password_hash.split('.') || [random(), null];
    const candidate = await derive(x.password, salt);
    const denied = 'Email/NIK atau password salah.';
    check(u?.active && timingSafeEqual(candidate, Buffer.from(key, 'base64url')), denied, 401);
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
