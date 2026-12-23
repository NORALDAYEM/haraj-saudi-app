'use strict';
// صفحات ويب عامة لروابط المشاركة ورموز QR: /u/:id للملف الشخصي و/l/:id للإعلان.
// تعرض معاينة (تظهر في واتساب وتويتر) وزر تحميل التطبيق، وماسح التطبيق يفتحها مباشرة.
const { own } = require('./safe');
const { str } = require('./admin');

const esc = (v) =>
  String(v === undefined || v === null ? '' : v).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const httpsOnly = (u) => (/^https:\/\/[^\s"'<>]+$/.test(String(u || '')) ? String(u) : '');

function page({ title, desc, image, appName, download, body }) {
  return `<!DOCTYPE html>
<html lang="ar" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>${esc(title)} — ${esc(appName)}</title>
<meta name="robots" content="noindex">
<meta property="og:title" content="${esc(title)}">
<meta property="og:description" content="${esc(desc)}">
${image ? `<meta property="og:image" content="${esc(image)}">` : ''}
<meta name="twitter:card" content="${image ? 'summary_large_image' : 'summary'}">
<style>
body{margin:0;font-family:system-ui,-apple-system,"Segoe UI",Tahoma,sans-serif;background:linear-gradient(160deg,#0f3d2e,#14532d 55%,#a16207);min-height:100vh;display:flex;align-items:center;justify-content:center;color:#111}
.card{background:#fff;border-radius:26px;max-width:420px;width:calc(100% - 32px);padding:26px 22px;text-align:center;box-shadow:0 20px 50px rgba(0,0,0,.35)}
img.av{width:96px;height:96px;border-radius:50%;object-fit:cover;border:4px solid #d4a017}
img.ph{width:100%;max-height:260px;object-fit:cover;border-radius:18px}
h1{font-size:22px;margin:12px 0 4px}p{color:#555;margin:4px 0 0;line-height:1.6}
.id{display:inline-block;background:#f3f4f6;border-radius:12px;padding:3px 12px;font-weight:800;margin-top:6px}
.price{color:#15803d;font-weight:900;font-size:22px;margin-top:8px}
a.btn{display:block;margin-top:18px;background:#14532d;color:#fff;text-decoration:none;padding:14px;border-radius:16px;font-weight:800}
small{display:block;color:#888;margin-top:12px}
</style></head><body><div class="card">${body}
<a class="btn" href="${esc(download)}">تحميل تطبيق ${esc(appName)}</a>
<small>افتح التطبيق وامسح الرمز أو اضغط الرابط من داخله</small></div></body></html>`;
}

function registerSharePages(app, { store }) {
  const appName = () => ((store.appearance || {}).appName || 'حراج السعودية');
  const download = () =>
    httpsOnly((store.appConfig || {}).updateUrl) || 'https://github.com/NORALDAYEM/haraj-saudi-app/releases/latest';
  const send = (res, status, html) => {
    res.status(status);
    res.set('Content-Type', 'text/html; charset=utf-8');
    res.set('Cache-Control', 'public, max-age=300');
    res.set('Content-Security-Policy', "default-src 'none'; img-src https: data:; style-src 'unsafe-inline'");
    res.send(html);
  };
  const missing = (res) =>
    send(res, 404, page({ title: 'غير متاح', desc: '', image: '', appName: appName(), download: download(), body: '<h1>هذا الرابط غير متاح</h1>' }));

  app.get('/u/:id', (req, res) => {
    const uid = str(req.params.id, 64);
    const u = (store.users || {})[uid];
    if (!u || u.banned) return missing(res);
    const pid = (u.premiumId && (!u.premiumId.expiresAt || Date.parse(u.premiumId.expiresAt) > Date.now()) && u.premiumId.id) || u.publicId || '';
    const avatar = httpsOnly(u.avatarUrl);
    const name = u.name || 'مستخدم حراج';
    send(
      res,
      200,
      page({
        title: name,
        desc: `الملف الشخصي على ${appName()}`,
        image: avatar,
        appName: appName(),
        download: download(),
        body: `${avatar ? `<img class="av" src="${esc(avatar)}" alt="">` : ''}<h1>${esc(name)}</h1>${pid ? `<div class="id">ID ${esc(pid)}</div>` : ''}${u.bio ? `<p>${esc(String(u.bio).slice(0, 200))}</p>` : ''}`,
      }),
    );
  });

  app.get('/l/:id', (req, res) => {
    const l = own(store.listings, str(req.params.id, 64));
    if (!l || l.status === 'deleted' || l.status === 'hidden') return missing(res);
    const seller = (store.users || {})[l.userId];
    if (seller && seller.banned) return missing(res);
    const image = httpsOnly(l.imageUrl) || httpsOnly((l.images || [])[0]);
    const price = Number(l.priceSar) || 0;
    const place = [l.city, l.region].filter(Boolean).join('، ');
    send(
      res,
      200,
      page({
        title: l.title,
        desc: `${price ? `${price} ر.س` : ''}${place ? ` • ${place}` : ''}`,
        image,
        appName: appName(),
        download: download(),
        body: `${image ? `<img class="ph" src="${esc(image)}" alt="">` : ''}<h1>${esc(l.title)}</h1>${price ? `<div class="price">${esc(price.toLocaleString('en-US'))} ر.س</div>` : ''}${place ? `<p>📍 ${esc(place)}</p>` : ''}`,
      }),
    );
  });
}

module.exports = { registerSharePages, esc };
