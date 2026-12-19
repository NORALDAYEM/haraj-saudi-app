'use strict';

// طبقة التخزين: قاعدة PostgreSQL مجانية (Neon / Supabase) عند ضبط DATABASE_URL،
// وإلا ملف JSON على القرص. الصور تُحفظ في جدول مستقل (أو مجلد) وتُقدَّم من السيرفر.

const fs = require('fs');
const path = require('path');

let pool = null;
let pendingData = null;
let timer = null;
let flushing = Promise.resolve();
let imagesDir = null;

function imagesPath() {
  return imagesDir || path.join(path.dirname(process.env.DATA_FILE_PATH || './data/store.json'), 'images');
}

function connectionSsl(url) {
  if (/sslmode=disable/i.test(url)) return false;
  let host = '';
  try {
    host = new URL(url).hostname;
  } catch (_) {
    return { rejectUnauthorized: false };
  }
  // الشبكة الداخلية (localhost أو اسم داخلي بلا نطاق مثل dpg-xxx-a على Render) لا تحتاج SSL.
  if (host === 'localhost' || host === '127.0.0.1' || !host.includes('.')) return false;
  return { rejectUnauthorized: false };
}

/**
 * يجهز التخزين ويعيد البيانات المحفوظة في القاعدة (أو null).
 * @param {{databaseUrl?: string, dataFilePath: string}} opts
 */
async function init({ databaseUrl, dataFilePath }) {
  imagesDir = path.join(path.dirname(dataFilePath), 'images');
  if (!databaseUrl) return null;
  const { Pool } = require('pg');
  pool = new Pool({ connectionString: databaseUrl, ssl: connectionSsl(databaseUrl), max: 4 });
  await pool.query(`CREATE TABLE IF NOT EXISTS app_store (
      id INT PRIMARY KEY,
      data JSONB NOT NULL,
      updated_at TIMESTAMPTZ NOT NULL DEFAULT now())`);
  await pool.query(`CREATE TABLE IF NOT EXISTS app_images (
      id TEXT PRIMARY KEY,
      owner TEXT NOT NULL,
      mime TEXT NOT NULL,
      data BYTEA NOT NULL,
      created_at TIMESTAMPTZ NOT NULL DEFAULT now())`);
  const r = await pool.query('SELECT data FROM app_store WHERE id = 1');
  return r.rows.length ? r.rows[0].data : null;
}

function usingDatabase() {
  return Boolean(pool);
}

async function writeNow(data) {
  await pool.query(
    `INSERT INTO app_store (id, data, updated_at) VALUES (1, $1, now())
     ON CONFLICT (id) DO UPDATE SET data = EXCLUDED.data, updated_at = now()`,
    [JSON.stringify(data)],
  );
}

/** حفظ مجمّع: يكتب آخر نسخة بعد 300ms لتقليل الكتابات. */
function scheduleSave(data) {
  pendingData = data;
  if (timer) return;
  timer = setTimeout(() => {
    timer = null;
    const snapshot = pendingData;
    pendingData = null;
    flushing = flushing
      .then(() => writeNow(snapshot))
      .catch((err) => {
        console.error('Database save failed, retrying soon:', err.message);
        if (!pendingData) scheduleSave(snapshot);
      });
  }, 300);
}

async function flush() {
  if (!pool) return;
  if (timer) {
    clearTimeout(timer);
    timer = null;
  }
  if (pendingData) {
    const snapshot = pendingData;
    pendingData = null;
    flushing = flushing.then(() => writeNow(snapshot));
  }
  await flushing.catch(() => {});
}

async function close() {
  await flush();
  if (pool) await pool.end().catch(() => {});
  pool = null;
}

// ─────────────────────────── الصور ───────────────────────────

const IMAGE_SIGNATURES = [
  { mime: 'image/jpeg', test: (b) => b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff },
  { mime: 'image/png', test: (b) => b.slice(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) },
  { mime: 'image/webp', test: (b) => b.slice(0, 4).toString('ascii') === 'RIFF' && b.slice(8, 12).toString('ascii') === 'WEBP' },
];

/** يتحقق من نوع الصورة من محتواها الفعلي وليس من الاسم. */
function detectImageMime(buf) {
  if (!Buffer.isBuffer(buf) || buf.length < 12) return null;
  const hit = IMAGE_SIGNATURES.find((s) => s.test(buf));
  return hit ? hit.mime : null;
}

/** فيديو MP4/MOV: صندوق ftyp في البايت 4. */
function detectVideoMime(buf) {
  if (!Buffer.isBuffer(buf) || buf.length < 12) return null;
  if (buf.slice(4, 8).toString('ascii') !== 'ftyp') return null;
  const brand = buf.slice(8, 12).toString('ascii');
  return brand.startsWith('qt') ? 'video/quicktime' : 'video/mp4';
}

async function putImage(id, owner, mime, buf) {
  if (pool) {
    await pool.query('INSERT INTO app_images (id, owner, mime, data) VALUES ($1, $2, $3, $4)', [id, owner, mime, buf]);
    return;
  }
  const dir = imagesPath();
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, `${id}.bin`), buf);
  fs.writeFileSync(path.join(dir, `${id}.json`), JSON.stringify({ owner, mime }));
}

async function getImage(id) {
  if (!/^[A-Za-z0-9]{8,64}$/.test(id)) return null;
  if (pool) {
    const r = await pool.query('SELECT mime, data, owner FROM app_images WHERE id = $1', [id]);
    return r.rows.length ? { mime: r.rows[0].mime, data: r.rows[0].data, owner: r.rows[0].owner } : null;
  }
  const dir = imagesPath();
  const bin = path.join(dir, `${id}.bin`);
  if (!fs.existsSync(bin)) return null;
  const meta = JSON.parse(fs.readFileSync(path.join(dir, `${id}.json`), 'utf8'));
  return { mime: meta.mime, data: fs.readFileSync(bin), owner: meta.owner };
}

module.exports = { init, usingDatabase, scheduleSave, flush, close, detectImageMime, detectVideoMime, putImage, getImage };
