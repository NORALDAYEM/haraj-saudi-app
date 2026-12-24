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
 * جداول البيانات تُكتب دائماً باسم مخططها `public.`: اسم مستخدم القاعدة على Render هو `haraj`، وهو نفسه اسم
 * مخطط الجداول المترابطة، فيقدّمه PostgreSQL على public ويقرأ الخادم جدولاً فارغاً بدل البيانات.
 * الصور التي رُفعت أثناء ذلك الخلل تُنقل إلى مكانها، والنسخة الجانبية من البيانات تبقى كما هي.
 */
async function adoptStrayImages() {
  if (!(await pool.query("SELECT to_regclass('haraj.app_images') AS t")).rows[0].t) return;
  await pool.query(`INSERT INTO public.app_images (id, owner, mime, data, created_at, remote)
    SELECT id, owner, mime, data, created_at, remote FROM haraj.app_images ON CONFLICT (id) DO NOTHING`);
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
  // انقطاع اتصال خامل يعالجه المخزن باتصال جديد، ولا يوقف الخادم.
  pool.on('error', (e) => console.warn('database connection dropped:', e.message));
  await pool.query(`CREATE TABLE IF NOT EXISTS public.app_store (
      id INT PRIMARY KEY,
      data JSONB NOT NULL,
      updated_at TIMESTAMPTZ NOT NULL DEFAULT now())`);
  await pool.query(`CREATE TABLE IF NOT EXISTS public.app_images (
      id TEXT PRIMARY KEY,
      owner TEXT NOT NULL,
      mime TEXT NOT NULL,
      data BYTEA NOT NULL,
      created_at TIMESTAMPTZ NOT NULL DEFAULT now())`);
  // الملفات المحفوظة في التخزين السحابي: نحفظ هنا البيانات الوصفية فقط.
  await pool.query('ALTER TABLE public.app_images ADD COLUMN IF NOT EXISTS remote TEXT');
  await adoptStrayImages();
  const r = await pool.query('SELECT data FROM public.app_store WHERE id = 1');
  const data = r.rows.length ? r.rows[0].data : null;
  // أقسام محفوظة في جداولها: تُقرأ منها، ونقصها يوقف التشغيل بدل أن يبدأ الخادم ببيانات ناقصة.
  if (data && data[TABLE_MARK]) {
    if (!companion) throw new Error('Sections are stored in tables, but the tables module is not loaded');
    await companion.load(pool, data, data[TABLE_MARK]);
    delete data[TABLE_MARK];
  }
  return data;
}

function usingDatabase() {
  return Boolean(pool);
}

// آخر حفظ وسرعته، لصفحة المراقبة.
const saveState = { count: 0, failed: 0, ms: 0, maxMs: 0, bytes: 0, at: null, error: '' };
function noteSave({ ms, bytes }) {
  Object.assign(saveState, { count: saveState.count + 1, ms, maxMs: Math.max(saveState.maxMs, ms), bytes, at: new Date().toISOString(), error: '' });
}
/** سرعة الرد من القاعدة وحجمها. */
async function health() {
  if (!pool) return { ok: false, kind: 'file' };
  const at = Date.now();
  await pool.query('SELECT 1');
  const ms = Date.now() - at;
  const r = await pool.query('SELECT pg_database_size(current_database())::bigint AS bytes').catch(() => null);
  return { ok: true, kind: 'postgres', ms, bytes: r ? Number(r.rows[0].bytes) : 0 };
}

// في صف البيانات: الأقسام المحفوظة في جداولها بدل هذا الصف، وعدد سجلات كل قسم.
const TABLE_MARK = '_tables';
function without(data, marks) {
  const out = { ...data, [TABLE_MARK]: marks };
  for (const k of Object.keys(marks)) delete out[k];
  return out;
}

// الجداول المترابطة تُكتب في العملية نفسها مع البيانات، فلا يصل أحدهما القاعدة دون الآخر.
let companion = null;
function setCompanion(c) {
  companion = c;
}
const SAVE_SQL = `INSERT INTO public.app_store (id, data, updated_at) VALUES (1, $1, now())
     ON CONFLICT (id) DO UPDATE SET data = EXCLUDED.data, updated_at = now()`;

// مدة تجهيز آخر حفظ. مع بيانات ضخمة تتباعد مرات الحفظ بقدرها، فيبقى الخادم للطلبات. حركة العملات تحفظ فوراً دائماً.
let prepMs = 0;
const saveDelay = () => Math.max(300, Math.min(3000, prepMs * 5));

async function writeNow(data) {
  const at = Date.now();
  const follow = companion ? companion.begin() : null;
  let records = follow && follow.records;
  let json = JSON.stringify(records ? without(data, records.marks) : data);
  prepMs = Date.now() - at;
  if (!follow) await pool.query(SAVE_SQL, [json]);
  else {
    try {
      await transaction(async (db) => {
        if (records) {
          await db.query('SAVEPOINT records');
          try {
            await records.run(db);
          } catch (e) {
            // لم تُحفظ الأقسام في جداولها، فيعود الصف كاملاً ويصبح هو المرجع حتى تنجح الكتابة التالية.
            await db.query('ROLLBACK TO SAVEPOINT records');
            records.failed(e);
            records = null;
            json = JSON.stringify(data);
          }
        }
        await db.query(SAVE_SQL, [json]);
        if (!follow.run) return;
        await db.query('SAVEPOINT tables');
        try {
          await follow.run(db);
        } catch (e) {
          // خلل في الجداول لا يمنع حفظ بيانات التطبيق، ويظهر في صفحة قاعدة البيانات.
          await db.query('ROLLBACK TO SAVEPOINT tables');
          follow.failed(e);
        }
      });
    } catch (e) {
      // قد يكون التثبيت وصل القاعدة قبل انقطاعها، فلا يُبنى على ما نظنه فيها.
      if (follow.lost) follow.lost();
      throw e;
    }
    if (records) records.done();
    follow.done();
  }
  noteSave({ ms: Date.now() - at, bytes: Buffer.byteLength(json) });
  if (companion) companion.saved();
}

async function transaction(fn, from = pool) {
  const db = await from.connect();
  let broken;
  try {
    await db.query('BEGIN');
    const out = await fn(db);
    await db.query('COMMIT');
    return out;
  } catch (e) {
    await db.query('ROLLBACK').catch((x) => { broken = x; });
    throw e;
  } finally {
    db.release(broken);
  }
}

/** عمل على القاعدة ينتظر دوره بعد الحفظ الجاري، فلا يتداخل معه. */
function exclusive(fn) {
  const run = flushing.then(fn);
  flushing = run.catch(() => {});
  return run;
}

/** حفظ مجمّع: يكتب آخر نسخة بعد 300ms أو أكثر (saveDelay) لتقليل الكتابات. */
function scheduleSave(data) {
  pendingData = data;
  if (timer) return;
  timer = setTimeout(() => {
    timer = null;
    const snapshot = pendingData;
    pendingData = null;
    flushing = flushing
      .then(() => writeNow(snapshot))
      .catch((err) => failedSave(err, snapshot));
  }, saveDelay());
}

function failedSave(err, snapshot) {
  saveState.failed += 1;
  saveState.error = 'تعذر آخر حفظ، ويُعاد تلقائياً';
  console.error('Database save failed, retrying soon:', err.message);
  if (pool && !pendingData) scheduleSave(snapshot);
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
    flushing = flushing.then(() => writeNow(snapshot)).catch((err) => failedSave(err, snapshot));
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
      await pool.query('INSERT INTO public.app_images (id, owner, mime, data, remote) VALUES ($1, $2, $3, $4, $5)', [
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
    await pool.query('INSERT INTO public.app_images (id, owner, mime, data) VALUES ($1, $2, $3, $4)', [id, owner, mime, buf]);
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
    const r = await pool.query('SELECT mime, data, owner, remote FROM public.app_images WHERE id = $1', [id]);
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

/** مالك الملف دون تحميل محتواه، أو null إن لم يوجد. */
async function mediaOwner(id) {
  if (!/^[A-Za-z0-9]{8,64}$/.test(id)) return null;
  if (pool) {
    const r = await pool.query('SELECT owner FROM public.app_images WHERE id = $1', [id]);
    return r.rows.length ? r.rows[0].owner : null;
  }
  const metaPath = path.join(imagesPath(), `${id}.json`);
  return fs.existsSync(metaPath) ? JSON.parse(fs.readFileSync(metaPath, 'utf8')).owner : null;
}

/** قائمة الملفات (للمخازن في الإدارة): الأحدث أولاً، مع تصفية بالمالك. */
async function listMedia({ limit = 60, offset = 0, ownerPrefix = '', excludePrefixes = [] } = {}) {
  limit = Math.max(1, Math.min(200, Number(limit) || 60));
  offset = Math.max(0, Number(offset) || 0);
  const okOwner = (o) => (!ownerPrefix || String(o).startsWith(ownerPrefix)) && !excludePrefixes.some((p) => String(o).startsWith(p));
  if (pool) {
    const params = [];
    const where = [];
    if (ownerPrefix) {
      params.push(`${ownerPrefix}%`);
      where.push(`owner LIKE $${params.length}`);
    }
    for (const p of excludePrefixes) {
      params.push(`${p}%`);
      where.push(`owner NOT LIKE $${params.length}`);
    }
    const w = where.length ? `WHERE ${where.join(' AND ')}` : '';
    const total = (await pool.query(`SELECT COUNT(*)::int AS n FROM public.app_images ${w}`, params)).rows[0].n;
    params.push(limit, offset);
    const r = await pool.query(
      `SELECT id, owner, mime, remote, octet_length(data)::int AS bytes, created_at FROM public.app_images ${w}
        ORDER BY created_at DESC LIMIT $${params.length - 1} OFFSET $${params.length}`,
      params,
    );
    return {
      total,
      items: r.rows.map((x) => ({ id: x.id, owner: x.owner, mime: x.mime, cloud: Boolean(x.remote), bytes: x.bytes || null, createdAt: x.created_at })),
    };
  }
  const dir = imagesPath();
  if (!fs.existsSync(dir)) return { total: 0, items: [] };
  const all = [];
  for (const f of fs.readdirSync(dir)) {
    if (!f.endsWith('.json')) continue;
    try {
      const full = path.join(dir, f);
      const meta = JSON.parse(fs.readFileSync(full, 'utf8'));
      if (!okOwner(meta.owner)) continue;
      const bin = full.replace(/\.json$/, '.bin');
      all.push({
        id: f.replace(/\.json$/, ''),
        owner: meta.owner,
        mime: meta.mime,
        cloud: Boolean(meta.remote),
        bytes: fs.existsSync(bin) ? fs.statSync(bin).size : null,
        createdAt: fs.statSync(full).mtime.toISOString(),
      });
    } catch (_) {}
  }
  all.sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)));
  return { total: all.length, items: all.slice(offset, offset + limit) };
}

/** حذف ملف نهائياً من القاعدة/القرص ومن التخزين السحابي. */
async function deleteMedia(id) {
  if (!/^[A-Za-z0-9]{8,64}$/.test(id)) return false;
  const os = objectStore();
  let found = false;
  if (pool) {
    const r = await pool.query('DELETE FROM public.app_images WHERE id = $1 RETURNING remote', [id]);
    found = r.rows.length > 0;
    if (found && r.rows[0].remote && os) await os.del(mediaKey(id)).catch(() => {});
    return found;
  }
  const dir = imagesPath();
  const meta = path.join(dir, `${id}.json`);
  if (fs.existsSync(meta)) {
    found = true;
    try {
      const m = JSON.parse(fs.readFileSync(meta, 'utf8'));
      if (m.remote && os) await os.del(mediaKey(id)).catch(() => {});
    } catch (_) {}
    fs.rmSync(meta, { force: true });
    fs.rmSync(path.join(dir, `${id}.bin`), { force: true });
  }
  return found;
}

// ─────────────────────────── النقل إلى السحابة ───────────────────────────

/** عدد الملفات المحفوظة محلياً (في القاعدة أو القرص) وعدد ما في السحابة. */
async function mediaCounts() {
  if (pool) {
    const r = await pool.query(
      `SELECT COUNT(*) FILTER (WHERE remote IS NULL AND octet_length(data) > 0)::int AS local,
              COALESCE(SUM(octet_length(data)) FILTER (WHERE remote IS NULL), 0)::bigint AS "localBytes",
              COUNT(*) FILTER (WHERE remote IS NOT NULL)::int AS cloud
         FROM public.app_images`,
    );
    const row = r.rows[0] || {};
    return { local: row.local || 0, localBytes: Number(row.localBytes || 0), cloud: row.cloud || 0 };
  }
  const dir = imagesPath();
  if (!fs.existsSync(dir)) return { local: 0, localBytes: 0, cloud: 0 };
  let local = 0;
  let localBytes = 0;
  let cloud = 0;
  for (const f of fs.readdirSync(dir)) {
    if (!f.endsWith('.json')) continue;
    try {
      const meta = JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8'));
      if (meta.remote) cloud += 1;
      else {
        const bin = path.join(dir, f.replace(/\.json$/, '.bin'));
        if (fs.existsSync(bin)) {
          local += 1;
          localBytes += fs.statSync(bin).size;
        }
      }
    } catch (_) {}
  }
  return { local, localBytes, cloud };
}

/**
 * ينقل كل الصور والفيديو والصوت المحفوظة محلياً إلى التخزين السحابي، ملفاً ملفاً
 * (لتوفير الذاكرة)، ولا يحذف النسخة المحلية إلا بعد نجاح الرفع. الروابط لا تتغير.
 */
async function migrateToCloud(onProgress = () => {}) {
  const os = objectStore();
  if (!os) throw new Error('Cloud storage is not configured');
  const out = { moved: 0, failed: 0, lastError: '' };
  if (pool) {
    const ids = (
      await pool.query('SELECT id FROM public.app_images WHERE remote IS NULL AND octet_length(data) > 0 ORDER BY created_at')
    ).rows.map((r) => r.id);
    for (const id of ids) {
      try {
        const r = await pool.query('SELECT mime, data FROM public.app_images WHERE id = $1 AND remote IS NULL', [id]);
        if (!r.rows.length) continue;
        await os.put(mediaKey(id), r.rows[0].data, r.rows[0].mime);
        await pool.query(`UPDATE public.app_images SET remote = $2, data = ''::bytea WHERE id = $1`, [id, os.name]);
        out.moved += 1;
      } catch (e) {
        out.failed += 1;
        out.lastError = String((e && (e.name || e.message)) || e).slice(0, 160);
      }
      onProgress({ ...out, total: ids.length });
    }
    return { ...out, total: ids.length };
  }
  const dir = imagesPath();
  const metas = fs.existsSync(dir) ? fs.readdirSync(dir).filter((f) => f.endsWith('.json')) : [];
  for (const f of metas) {
    const id = f.replace(/\.json$/, '');
    const metaPath = path.join(dir, f);
    const bin = path.join(dir, `${id}.bin`);
    try {
      const meta = JSON.parse(fs.readFileSync(metaPath, 'utf8'));
      if (meta.remote || !fs.existsSync(bin)) continue;
      await os.put(mediaKey(id), fs.readFileSync(bin), meta.mime);
      fs.writeFileSync(metaPath, JSON.stringify({ ...meta, remote: os.name }));
      fs.unlinkSync(bin);
      out.moved += 1;
    } catch (e) {
      out.failed += 1;
      out.lastError = String((e && (e.name || e.message)) || e).slice(0, 160);
    }
    onProgress({ ...out, total: metas.length });
  }
  return { ...out, total: metas.length };
}

// ─────────────────────────── النسخ الاحتياطي ───────────────────────────

const zlib = require('zlib');
const { partKey } = require('./backups');
const BACKUP_PREFIX = 'backups/';

const hasUsers = (data) => Object.keys((data && data.users) || {}).length > 0;

/**
 * يرفع نسخة مضغوطة من كل بيانات التطبيق إلى السحابة (مع الاحتفاظ بآخر نسخة باسم ثابت).
 * نسخة بلا مستخدمين لا تحل محل «آخر نسخة»: قد يكون الخادم بدأ بقاعدة فارغة بالخطأ.
 */
async function backupToCloud(data) {
  const os = objectStore();
  if (!os) throw new Error('Cloud storage is not configured');
  const gz = zlib.gzipSync(Buffer.from(JSON.stringify({ ...data, [MEDIA_INDEX]: await mediaIndex() })), { level: 9 });
  const stamp = new Date().toISOString().replace(/[:.]/g, '-');
  const key = `${BACKUP_PREFIX}store-${stamp}.json.gz`;
  await os.put(key, gz, 'application/gzip');
  if (hasUsers(data)) await os.put(`${BACKUP_PREFIX}latest.json.gz`, gz, 'application/gzip');
  return { key, size: gz.length, at: new Date().toISOString() };
}

/** تحديث «آخر نسخة» فقط (للمزامنة المتكررة بدون قاعدة بيانات). */
async function syncLatest(data) {
  const os = objectStore();
  if (!os) throw new Error('Cloud storage is not configured');
  if (!hasUsers(data)) return null;
  const gz = zlib.gzipSync(Buffer.from(JSON.stringify(data)), { level: 6 });
  await os.put(`${BACKUP_PREFIX}latest.json.gz`, gz, 'application/gzip');
  return { size: gz.length, at: new Date().toISOString() };
}

async function listBackups(max = 30) {
  const os = objectStore();
  if (!os || typeof os.list !== 'function') return [];
  const list = await os.list(`${BACKUP_PREFIX}store-`, 1000);
  return list.sort((a, b) => String(b.key).localeCompare(String(a.key))).slice(0, max);
}

async function readBackupFile(key) {
  const os = objectStore();
  if (!os || typeof os.getBuffer !== 'function') return null;
  const buf = await os.getBuffer(key);
  if (!buf) return null;
  return JSON.parse(zlib.gunzipSync(buf).toString('utf8'));
}
/** محتوى أي نسخة. الدورية فهرس يُجمع من ملفات أقسامه، ونقص أي ملف خطأ واضح لا نسخة ناقصة. */
async function readBackup(key) {
  const file = await readBackupFile(key);
  if (!file || !key.startsWith(`${BACKUP_PREFIX}auto-`)) return file;
  const names = Object.keys(file.sections || {});
  const out = {};
  for (let i = 0; i < names.length; i += 6) {
    await Promise.all(names.slice(i, i + 6).map(async (name) => {
      const part = await readBackupFile(partKey(name, file.sections[name]));
      if (part === null) throw new Error(`Missing part: ${name}`);
      out[name] = part;
    }));
  }
  return out;
}
/** آخر نسخة احتياطية (لاستعادة البيانات تلقائياً إذا بدأ السيرفر بقاعدة فارغة). */
const readLatestBackup = () => readBackup(`${BACKUP_PREFIX}latest.json.gz`);
const isBackupKey = (key) => /^backups\/(store|auto|keep)-[0-9TZ-]{10,40}(_[A-Za-z0-9_-]{1,240})?\.json\.gz$/.test(String(key));

// فهرس الملفات (المالك والنوع) محفوظ خارج بيانات التطبيق، فيُضاف إلى النسخة ليعود ربط الصور معها.
const MEDIA_INDEX = '_media';
async function mediaIndex() {
  if (!pool) return [];
  return (await pool.query('SELECT id, owner, mime FROM public.app_images WHERE remote IS NOT NULL')).rows;
}

const PRIVATE_MEDIA = { kyc: 'kyc:', partners: 'kyc:', cvs: 'cv:', jobApplications: 'cv:' };
/** الملفات المذكورة في بيانات نسخة قديمة بلا فهرس. ما ورد في التوثيق أو السير يبقى خاصاً بصاحبه. */
function mediaIn(data) {
  const out = new Map();
  const walk = (v, owner, secret) => {
    if (typeof v === 'string') {
      const m = /\/api\/media\/([A-Za-z0-9]{8,64})(?:[?#]|$)/.exec(v);
      if (m && (secret || !out.has(m[1]))) out.set(m[1], owner);
    } else if (v && typeof v === 'object') for (const x of Object.values(v)) walk(x, owner, secret);
  };
  for (const [section, box] of Object.entries(data)) {
    const tag = PRIVATE_MEDIA[section];
    if (!tag) walk(box, section === 'mediaLibrary' ? 'lib:restored' : 'restored', false);
    else for (const [id, v] of Object.entries(box || {})) walk(v, `${tag}${(v && v.userId) || id}`, true);
  }
  return [...out].map(([id, owner]) => ({ id, owner }));
}

/** يعيد ربط الملفات الموجودة في السحابة بعد استرداد البيانات في قاعدة جديدة. */
async function relinkMedia(data) {
  const os = objectStore();
  const out = { linked: 0, missing: 0 };
  if (!os || !pool) return out;
  const index = Array.isArray(data[MEDIA_INDEX]) && data[MEDIA_INDEX].length ? data[MEDIA_INDEX] : mediaIn(data);
  const known = new Set((await pool.query('SELECT id FROM public.app_images')).rows.map((r) => r.id));
  for (const m of index) {
    if (!m || known.has(m.id) || !/^[A-Za-z0-9]{8,64}$/.test(String(m.id))) continue;
    let mime = m.mime;
    if (!mime) {
      const head = await os.get(mediaKey(m.id), 'bytes=0-63').catch(() => null);
      const chunks = [];
      if (head) for await (const c of Buffer.isBuffer(head.body) ? [head.body] : head.body) chunks.push(Buffer.from(c));
      const b = Buffer.concat(chunks);
      mime = !b.length ? '' : b.subarray(0, 4).toString('latin1') === '%PDF' ? 'application/pdf' : detectImageMime(b) || detectVideoMime(b) || '';
    }
    if (!mime) {
      out.missing += 1;
      continue;
    }
    await pool.query('INSERT INTO public.app_images (id, owner, mime, data, remote) VALUES ($1, $2, $3, $4, $5) ON CONFLICT (id) DO NOTHING', [m.id, String(m.owner || 'restored'), mime, Buffer.alloc(0), os.name]);
    out.linked += 1;
  }
  return out;
}

module.exports = {
  setCompanion,
  transaction,
  exclusive,
  connectionSsl,
  pool: () => pool,
  noteSave,
  saveStats: () => ({ ...saveState }),
  health,
  listMedia,
  deleteMedia,
  mediaCounts,
  migrateToCloud,
  backupToCloud,
  syncLatest,
  listBackups,
  readLatestBackup,
  readBackup,
  readBackupFile,
  mediaIndex,
  isBackupKey,
  hasUsers,
  mediaIn,
  relinkMedia,
  MEDIA_INDEX,
  init,
  usingDatabase,
  scheduleSave,
  flush,
  close,
  detectImageMime,
  detectVideoMime,
  putImage,
  getImage,
  mediaOwner,
  setObjectStore,
  objectStore,
};
