// Executed from the API container's working directory using its own adapter.
import { connect, query } from './src/db.js';

const pool = connect(process.env);
const db = await pool.getConnection();
const q = query(db);
try {
  await db.query('START TRANSACTION READ ONLY');
  const [checks] = await q(`SELECT
    VERSION() LIKE '%MariaDB%' AS maria,
    EXISTS(SELECT 1 FROM rh_users WHERE role='hrd' AND active=1) AS initialized,
    EXISTS(SELECT 1 FROM rh_sessions WHERE renew_until>?) AS issued,
    EXISTS(SELECT 1 FROM rh_hrd_requests WHERE expires>?) AS pending`, [Date.now(), Date.now()]);
  console.log('Login health: DB family', checks.maria ? 'MariaDB' : 'MySQL');
  console.log('Login health: active HRD exists', Boolean(checks.initialized));
  console.log('Login health: unexpired session exists', Boolean(checks.issued));
  console.log('Login health: pending registration exists', Boolean(checks.pending));
  const shifts = await q('SELECT payload FROM rh_shifts LIMIT 100');
  const [state] = await q('SELECT office FROM rh_state WHERE id=1');
  const type = (x) => x == null ? 'empty' : Buffer.isBuffer(x) ? 'buffer' : typeof x;
  console.log('Login health: shift payload type', type(shifts[0]?.payload));
  console.log('Login health: office payload type', type(state?.office));
  const ok = shifts.length > 0 && shifts.every(s => typeof s.payload?.id === 'string') &&
    (state.office == null || typeof state.office?.radius === 'number');
  console.log('Login health: workspace JSON matches mobile contract', ok);
} catch (error) {
  console.error('Login health: database check failed', error.code || error.name);
  process.exitCode = 1;
} finally {
  await db.rollback();
  db.release();
  await pool.end();
}
