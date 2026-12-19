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
  // الملفات المحفوظة في التخزين السحابي: نحفظ هنا البيانات الوصفية فقط.
  await pool.query('ALTER TABLE app_images ADD COLUMN IF NOT EXISTS remote TEXT');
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

// مزود التخزين السحابي (S3 متوافق مثل iDrive e2). يعيد null إذا لم تُضبط مفاتيحه.
let objectStoreProvider = () => null;
function setObjectStore(fn) {
  objectStoreProvider = typeof fn === 'function' ? fn : () => null;
}
function objectStore() {
  try {
    return objectStoreProvider();
  } catch (_) {
    return null;
  }
}
const mediaKey = (id) => `media/${id}`;

async function putImage(id, owner, mime, buf) {
  const os = objectStore();
  if (os) {
    await os.put(mediaKey(id), buf, mime);
    if (pool) {
      await pool.query('INSERT INTO app_images (id, owner, mime, data, remote) VALUES ($1, $2, $3, $4, $5)', [
        id,
        owner,
        mime,
        Buffer.alloc(0),
        os.name,
      ]);
      return;
    }
    const dir = imagesPath();
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, `${id}.json`), JSON.stringify({ owner, mime, remote: os.name }));
    return;
  }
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
    const r = await pool.query('SELECT mime, data, owner, remote FROM app_images WHERE id = $1', [id]);
    if (!r.rows.length) return null;
    const row = r.rows[0];
    return { mime: row.mime, data: row.remote ? null : row.data, owner: row.owner, remote: row.remote || null, key: mediaKey(id) };
  }
  const dir = imagesPath();
  const metaPath = path.join(dir, `${id}.json`);
  if (!fs.existsSync(metaPath)) return null;
  const meta = JSON.parse(fs.readFileSync(metaPath, 'utf8'));
  if (meta.remote) return { mime: meta.mime, data: null, owner: meta.owner, remote: meta.remote, key: mediaKey(id) };
  const bin = path.join(dir, `${id}.bin`);
  if (!fs.existsSync(bin)) return null;
  return { mime: meta.mime, data: fs.readFileSync(bin), owner: meta.owner };
}

module.exports = {
  init,
  usingDatabase,
  scheduleSave,
  flush,
  close,
  detectImageMime,
  detectVideoMime,
  putImage,
  getImage,
  setObjectStore,
  objectStore,
};
