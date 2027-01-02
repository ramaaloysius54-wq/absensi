// Local administrative entry point only. Never accepts a role or credentials.
import { readFileSync } from 'node:fs';
import { connect } from './db.js';
import { activateFirst } from './auth.js';

const pool = connect(process.env);
try {
  const id = readFileSync(0, 'utf8').trim();
  await activateFirst(pool, id);
  console.log('Akun HRD pertama aktif. Silakan masuk di RHRIS.');
} catch (err) {
  console.error(err.status === 409 ? err.message : 'Aktivasi gagal. Periksa ID pendaftaran dan status API.');
  process.exitCode = 1;
} finally {
  await pool.end();
}
