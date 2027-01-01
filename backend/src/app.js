import Fastify from 'fastify';
import { readFileSync } from 'node:fs';
import rateLimit from '@fastify/rate-limit';
import multipart from '@fastify/multipart';
import sharp from 'sharp';
import { randomUUID } from 'node:crypto';
import { z } from 'zod';
import { check, Rejection, period, day, dayMs } from './common.js';
import { query, transaction } from './db.js';
import { authentication, authorize } from './auth.js';
import { workspace, report } from './records.js';
import { actions, prepare, apply } from './actions.js';

sharp.cache(false);
sharp.concurrency(1);
const maxImage = 600 * 1024;
const maxPdf = 2 * 1024 * 1024;
async function readBody(req, kind) {
  if (!req.isMultipart()) {
    check(!kind || kind === 'optional', 'Lampirkan bukti.');
    return { data: req.body };
  }
  check(kind, 'Lampiran tidak diizinkan.');
  let file, data;
  for await (const part of req.parts()) {
    if (part.type === 'field') {
      check(part.fieldname === 'payload' && !part.valueTruncated, 'Data lampiran tidak lengkap.');
      try {
        data = JSON.parse(part.value);
      } catch {
        throw new Rejection(422, 'Data tidak valid.');
      }
    } else {
      check(part.fieldname === 'file', 'Berkas tidak valid.');
      let bytes = await part.toBuffer();
      const mime = part.mimetype;
      const pdf = mime === 'application/pdf';
      if (pdf) {
        check(
          kind !== 'jpg' &&
            bytes.subarray(0, 5).toString() === '%PDF-' &&
            bytes.subarray(-1024).includes('%%EOF'),
          'PDF tidak valid.',
        );
      } else {
        check(
          mime === 'image/jpeg' && bytes.length <= maxImage && bytes[0] === 255 && bytes[1] === 216,
          'Gunakan JPEG hingga 600 KiB.',
        );
        try {
          bytes = await sharp(bytes, { limitInputPixels: 12500000, failOn: 'error' })
            .rotate()
            .resize({
              width: kind === 'jpg' ? 800 : 1440,
              height: kind === 'jpg' ? 800 : 1440,
              fit: 'inside',
              withoutEnlargement: true,
            })
            .jpeg({ quality: kind === 'jpg' ? 72 : 80 })
            .toBuffer();
        } catch {
          throw new Rejection(422, 'Foto rusak atau terlalu besar.');
        }
        check(bytes.length <= maxImage, 'Foto terlalu besar.');
      }
      file = { key: randomUUID() + (pdf ? '.pdf' : '.jpg'), mime, bytes };
    }
  }
  check(file && data, 'Lampiran tidak lengkap.');
  return { file, data };
}
export async function build(pool, env, now = Date.now) {
  const tlsDir = env.RHRIS_TLS_DIR || '/run/rhris-tls';
  const api = Fastify({
    logger: false,
    bodyLimit: 256 * 1024,
    requestTimeout: 30000,
    trustProxy: env.RHRIS_TLS === '1' ? false : 1,
    ...(env.RHRIS_TLS === '1'
      ? {
          https: {
            minVersion: 'TLSv1.2',
            cert: readFileSync(tlsDir + '/tls.crt'),
            key: readFileSync(tlsDir + '/tls.key'),
          },
        }
      : {}),
    genReqId: () => randomUUID(),
  });
  const quota = Number(env.FILE_QUOTA_MB || 2048) * 1024 * 1024;
  check(Number.isSafeInteger(quota) && quota >= maxPdf, 'Kuota tidak valid.');
  await api.register(rateLimit, { max: 180, timeWindow: '1 minute' });
  await api.register(multipart, {
    limits: { files: 1, fields: 1, parts: 3, fileSize: maxPdf, fieldSize: 32 * 1024 },
  });
  const sql = query(pool);
  api.addHook('onRequest', async (req, res) => {
    res
      .header('Cache-Control', 'no-store')
      .header('X-Content-Type-Options', 'nosniff')
      .header('X-Request-ID', req.id);
  });
  api.setErrorHandler((err, req, res) => {
    if (err instanceof Rejection) return res.code(err.status).send({ message: err.message });
    if (err.code === 'ER_DUP_ENTRY')
      return res.code(409).send({ message: 'NIK, email, atau data tersebut sudah digunakan.' });
    if (err instanceof z.ZodError)
      return res.code(422).send({ message: 'Periksa format dan kelengkapan semua kolom.' });
    if (err.statusCode >= 400 && err.statusCode < 500)
      return res
        .code(err.statusCode)
        .send({
          message: err.statusCode === 429 ? 'Terlalu banyak permintaan.' : 'Permintaan tidak valid.',
        });
    console.error(req.id, err.code || err.name);
    return res.code(503).send({ message: 'Layanan belum siap. Coba lagi nanti.' });
  });
  api.get('/healthz', { config: { rateLimit: false } }, async () => ({ status: 'ok' }));
  const ready = async () => {
    await sql('SELECT revision FROM rh_state WHERE id=1');
    return { status: 'ready' };
  };
  api.get('/readyz', { config: { rateLimit: false } }, ready);
  api.get('/v1/readyz', ready);
  authentication(api, pool, env, now);
  api.get('/v1/workspace', async (req, res) => {
    const t = now();
    const result = await transaction(pool, async (q) => {
      const user = await authorize(q, req, null, t);
      const [state] = await q('SELECT revision,office FROM rh_state WHERE id=1');
      const tag = '"' + [user.id, day(t), state.revision].join('-') + '"';
      res.header('ETag', tag);
      if (tag === req.headers['if-none-match']) return null;
      return workspace(q, user, state, t);
    });
    return result ?? res.code(304).send();
  });
  api.get('/v1/reports', async (req) =>
    transaction(pool, async (q) => {
      const user = await authorize(q, req, null, now());
      return report(q, user, period.parse(req.query.month), now());
    }),
  );
  api.get('/v1/files/:key', async (req, res) => {
    const user = await authorize(sql, req, null, now());
    const [file] = await sql(
      'SELECT f.mime,f.content FROM rh_files f LEFT JOIN rh_news n ON n.id=f.news WHERE f.id=? AND (? OR f.owner_id=? OR ? BETWEEN n.start_day AND n.end_day)',
      [req.params.key, user.role === 'hrd', user.id, day(now())],
    );
    check(file, 'Berkas tidak tersedia.', 404);
    return res.type(file.mime).header('Content-Disposition', 'attachment').send(file.content);
  });
  for (const [action, [role, , kind]] of Object.entries(actions)) {
    api.post('/v1/' + action, async (req, res) => {
      const key = z.uuid().parse(req.headers['idempotency-key']);
      await authorize(sql, req, role, now());
      const { data, file } = await readBody(req, kind);
      const input = await prepare(action, data);
      await transaction(pool, async (q) => {
        const [state] = await q('SELECT office,used_bytes FROM rh_state WHERE id=1 FOR UPDATE');
        const user = await authorize(q, req, role, now());
        const [prior] = await q('SELECT action FROM rh_commands WHERE uid=? AND request_id=?', [
          user.id,
          key,
        ]);
        if (prior) {
          check(prior.action === action, 'Konflik ID permintaan.', 409);
          return;
        }
        await apply(q, action, user, state, now(), input, file, quota);
        await q('INSERT INTO rh_commands VALUES(?,?,?,?)', [user.id, key, action, now() + dayMs]);
      });
      return res.code(204).send();
    });
  }
  return api;
}
