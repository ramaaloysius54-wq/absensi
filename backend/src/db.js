import mysql from 'mysql2/promise';
import { readFile } from 'node:fs/promises';

export function connect(env, selectHris = true) {
  if (!env.MYSQL_HOST || !env.MYSQL_USER) throw Error('MySQL configuration required');
  return mysql.createPool({
    host: env.MYSQL_HOST,
    socketPath: env.MYSQL_SOCKET || undefined,
    serverPublicKey: env.MYSQL_SERVER_PUBLIC_KEY || undefined,
    user: env.MYSQL_USER,
    password: env.MYSQL_PASSWORD,
    database: selectHris ? 'hris' : undefined,
    port: Number(env.MYSQL_PORT || 3306),
    dateStrings: true,
    connectionLimit: 5,
    maxIdle: 2,
    idleTimeout: 45000,
    queueLimit: 40,
    connectTimeout: 6000,
    charset: 'utf8mb4',
    timezone: 'Z',
    ssl: env.MYSQL_CA ? { ca: env.MYSQL_CA, rejectUnauthorized: true, verifyIdentity: true } : undefined,
  });
}

export async function init(pool, env) {
  try {
    await pool.query('SELECT 1');
  } catch (err) {
    if (err.code !== 'ER_BAD_DB_ERROR' || !env) throw err;
    const bootstrap = connect(env, false);
    try {
      await bootstrap.query('CREATE DATABASE IF NOT EXISTS hris CHARACTER SET utf8mb4');
    } finally {
      await bootstrap.end();
    }
  }
  const schema = await readFile(new URL('./schema.sql', import.meta.url), 'utf8');
  for (const sql of schema.split(';')) if (sql.trim()) await pool.query(sql);
  await transaction(pool, async (q) => {
    await q('SELECT id FROM rh_state WHERE id=1 FOR UPDATE');
    if ((await q('SELECT id FROM rh_shifts LIMIT 1')).length) return;
    for (const [id, name, start, end] of [
      ['pagi', 'Pagi', 480, 960],
      ['siang', 'Siang', 960, 0],
      ['malam', 'Malam', 0, 480],
    ]) {
      await q('INSERT INTO rh_shifts VALUES (?,?,?)', [
        id,
        name,
        JSON.stringify({ id, name, start, end, grace: 10 }),
      ]);
    }
  });
}
export const query =
  (db) =>
  async (sql, values = []) =>
    (await db.execute(sql, values))[0];

export async function transaction(pool, handler) {
  const db = await pool.getConnection();
  try {
    await db.beginTransaction();
    const value = await handler(query(db));
    await db.commit();
    return value;
  } catch (err) {
    await db.rollback();
    throw err;
  } finally {
    db.release();
  }
}

export async function cleanup(pool) {
  for (const [table, col] of [
    ['rh_sessions', 'renew_until'],
    ['rh_commands', 'expires'],
    ['rh_hrd_requests', 'expires'],
  ]) {
    await pool.execute('DELETE FROM ' + table + ' WHERE ' + col + ' < ? LIMIT 2000', [Date.now()]);
  }
}
