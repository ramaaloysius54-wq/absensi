import { build } from './app.js';
import { connect, init, cleanup } from './db.js';
const env = process.env;
if (!env.MYSQL_PASSWORD || !env.HRD_REGISTER_CODE || env.HRD_REGISTER_CODE.length < 24)
  throw Error('Configuration incomplete');
const pool = connect(env);
try {
  await init(pool, env);
  const api = await build(pool, env);
  await api.listen({ host: '0.0.0.0', port: 8080 });
  const timer = setInterval(() => cleanup(pool).catch((err) => console.error(err.code)), 3600000);
  async function stop() {
    clearInterval(timer);
    await api.close();
    await pool.end();
  }
  process.once('SIGTERM', stop);
  process.once('SIGINT', stop);
} catch (err) {
  console.error('API startup failed', err.code || err.name);
  await pool.end();
  process.exitCode = 1;
}
