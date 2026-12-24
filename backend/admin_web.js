'use strict';
// تطبيق الإدارة في المتصفح على ‎/admin‎: نسخة الويب التي يبنيها GitHub Actions وينشرها في إصدار admin-app.
// تُحمَّل عند أول طلب وتُحفظ مؤقتاً، ويُتحقق من بصمتها. الدخول والصلاحيات كلها في ‎/api/admin‎ كما في تطبيق الجوال.
const crypto = require('crypto');
const fs = require('fs');
const os = require('os');
const path = require('path');
const zlib = require('zlib');

const CHECK_MS = 5 * 60 * 1000;
const MAX_BYTES = 60 * 1024 * 1024;
const MAX_UNPACKED = 160 * 1024 * 1024;
const TYPES = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8', '.json': 'application/json; charset=utf-8', '.wasm': 'application/wasm', '.css': 'text/css; charset=utf-8', '.png': 'image/png', '.webp': 'image/webp', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml', '.ico': 'image/x-icon', '.ttf': 'font/ttf', '.otf': 'font/otf', '.woff2': 'font/woff2', '.wav': 'audio/wav', '.txt': 'text/plain; charset=utf-8' };
const COMPRESS = new Set(['.html', '.js', '.mjs', '.json', '.wasm', '.css', '.svg', '.ttf', '.otf']);
const CSP = [
  "default-src 'self'",
  "script-src 'self' 'wasm-unsafe-eval'",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: blob:",
  "media-src 'self' blob:",
  "font-src 'self' data:",
  // fonts.gstatic.com: خط Flutter الاحتياطي للرموز غير الموجودة في خط التطبيق.
  "connect-src 'self' data: blob: https://fonts.gstatic.com",
  "worker-src 'self' blob:",
  "object-src 'none'",
  "base-uri 'self'",
  "form-action 'self'",
  "frame-ancestors 'none'",
].join('; ');

/** يفك أرشيف tar عادي إلى خريطة: المسار ← المحتوى. أي مسار يخرج عن المجلد يرفض الأرشيف كله. */
function untar(buf) {
  const files = new Map();
  const text = (from, len) => buf.toString('utf8', from, from + len).replace(/\0.*$/s, '');
  let longName = '';
  for (let at = 0; at + 512 <= buf.length;) {
    if (buf[at] === 0) break;
    const size = parseInt(text(at + 124, 12).trim() || '0', 8);
    if (!Number.isInteger(size) || size < 0 || at + 512 + size > buf.length) throw new Error('bad archive');
    const type = String.fromCharCode(buf[at + 156] || 48);
    const body = buf.subarray(at + 512, at + 512 + size);
    const prefix = text(at + 345, 155);
    const name = (longName || (prefix ? `${prefix}/` : '') + text(at, 100)).replace(/^\.\//, '');
    at += 512 + Math.ceil(size / 512) * 512;
    if (type === 'L') {
      longName = body.toString('utf8').replace(/\0.*$/s, '');
      continue;
    }
    longName = '';
    if (type === '5' || !name) continue;
    if (type !== '0') throw new Error('unsupported entry');
    if (name.startsWith('/') || name.includes('\\') || name.split('/').includes('..')) throw new Error('unsafe path');
    files.set(name, body);
  }
  return files;
}

function registerAdminWeb(app, { repo, open = () => true }) {
  const net = { fetch: (...a) => global.fetch(...a) };
  let current = null; // { version, dir, files: Set }
  let checkedAt = 0;
  let running = null;
  let failed = '';

  async function get(name, max) {
    const res = await net.fetch(`https://github.com/${repo()}/releases/download/admin-app/${name}`, { signal: AbortSignal.timeout(60000) });
    if (!res.ok) throw new Error(`${name}: HTTP ${res.status}`);
    const buf = Buffer.from(await res.arrayBuffer());
    if (buf.length > max) throw new Error(`${name}: too large`);
    return buf;
  }

  async function update() {
    const info = JSON.parse((await get('admin-web.json', 4096)).toString('utf8'));
    const version = String(info.sha256 || '');
    if (!/^[a-f0-9]{64}$/.test(version)) throw new Error('bad manifest');
    if (current && current.version === version) return;
    const gz = await get('admin-web.tar.gz', MAX_BYTES);
    if (crypto.createHash('sha256').update(gz).digest('hex') !== version) throw new Error('checksum mismatch');
    const files = untar(zlib.gunzipSync(gz, { maxOutputLength: MAX_UNPACKED }));
    if (!files.has('index.html')) throw new Error('index.html missing');
    const dir = await fs.promises.mkdtemp(path.join(os.tmpdir(), 'haraj-admin-web-'));
    for (const [name, body] of files) {
      const to = path.join(dir, name);
      await fs.promises.mkdir(path.dirname(to), { recursive: true });
      await fs.promises.writeFile(to, body);
      // نسخة مضغوطة جاهزة: لا يُعاد الضغط مع كل طلب.
      if (COMPRESS.has(path.extname(name))) await fs.promises.writeFile(`${to}.gz`, await new Promise((ok, no) => zlib.gzip(body, { level: 6 }, (e, r) => (e ? no(e) : ok(r)))));
    }
    const old = current;
    current = { version, dir, files: new Set(files.keys()) };
    if (old) setTimeout(() => fs.rm(old.dir, { recursive: true, force: true }, () => {}), 10 * 60 * 1000).unref();
  }

  /** النسخة الجاهزة فوراً مع فحص الجديد في الخلفية، والانتظار عند أول مرة فقط. */
  async function ready() {
    if (!running && Date.now() - checkedAt > (current ? CHECK_MS : 15000)) {
      checkedAt = Date.now();
      running = update().then(() => { failed = ''; }, (e) => { failed = 'تعذر التنزيل'; console.error('admin web:', e && e.message); }).finally(() => { running = null; });
    }
    if (!current && running) await running;
    return current;
  }

  app.get(/^\/admin(?:\/.*)?$/, async (req, res, next) => {
    try {
      if (!open()) return res.status(403).set('Cache-Control', 'no-store').type('html').send('<!DOCTYPE html><html lang="ar" dir="rtl"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>لوحة الإدارة</title><body style="font-family:sans-serif;text-align:center;padding:48px 20px"><h2>الدخول من المتصفح متوقف</h2><p>استخدم تطبيق الإدارة على الجوال.</p></body></html>');
      if (req.path === '/admin') return res.redirect(301, '/admin/');
      let name;
      try {
        name = decodeURIComponent(req.path.slice('/admin/'.length)) || 'index.html';
      } catch (_) {
        return next();
      }
      const site = await ready();
      res.set({ 'Content-Security-Policy': CSP, 'Referrer-Policy': 'no-referrer', 'X-Robots-Tag': 'noindex, nofollow' });
      if (!site) {
        res.set('Cache-Control', 'no-store');
        return res.status(503).type('html').send('<!DOCTYPE html><html lang="ar" dir="rtl"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>لوحة الإدارة</title><body style="font-family:sans-serif;text-align:center;padding:48px 20px"><h2>لوحة الإدارة غير متاحة الآن</h2><p>لم تكتمل نسخة المتصفح بعد أو تعذر تحميلها. أعد تحميل الصفحة بعد دقيقة، أو استخدم تطبيق الإدارة على الجوال.</p></body></html>');
      }
      if (!site.files.has(name)) return next();
      const ext = path.extname(name);
      const gzip = COMPRESS.has(ext) && /\bgzip\b/i.test(String(req.headers['accept-encoding'] || ''));
      // أسماء ملفات Flutter ثابتة بين النسخ، فيتحقق المتصفح في كل مرة ولا يعيد التحميل إلا عند التغيير.
      res.set({ 'Content-Type': TYPES[ext] || 'application/octet-stream', 'Cache-Control': 'no-cache', ETag: `"${site.version.slice(0, 20)}${gzip ? '-gz' : ''}"`, Vary: 'Accept-Encoding' });
      if (req.fresh) return res.status(304).end();
      if (gzip) res.set('Content-Encoding', 'gzip');
      fs.createReadStream(path.join(site.dir, name) + (gzip ? '.gz' : '')).on('error', next).pipe(res);
    } catch (e) {
      next(e);
    }
  });

  return {
    net,
    reset: () => { checkedAt = 0; },
    state: () => ({ at: checkedAt ? new Date(checkedAt).toISOString() : null, info: current ? `${current.files.size} ملف` : 'تُحمّل عند أول فتح', error: failed }),
    refresh: async () => {
      checkedAt = 0;
      await ready();
      if (running) await running;
    },
  };
}

module.exports = { registerAdminWeb, untar };
