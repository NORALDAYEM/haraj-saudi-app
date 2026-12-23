'use strict';
// قالب صفحات المشاركة والتحميل العامة.
const esc = (v) =>
  String(v === undefined || v === null ? '' : v).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

/** يرسل الصفحة. button: { href, label, note }، autoHref: يبدأ التنزيل تلقائياً بعد لحظات. */
function page(res, status, { title, desc = '', image = '', url = '', appName, logo = '', body, headline = '', points = [], button = null, autoHref = '' }) {
  res.status(status);
  res.set({
    'Content-Type': 'text/html; charset=utf-8',
    'Content-Security-Policy': "default-src 'none'; img-src https: data:; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'",
    'Referrer-Policy': 'no-referrer',
  });
  res.send(`<!DOCTYPE html>
<html lang="ar" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>${esc(title)} — ${esc(appName)}</title>
<meta name="robots" content="noindex">
${autoHref ? `<meta http-equiv="refresh" content="2;url=${esc(autoHref)}">` : ''}
<meta property="og:site_name" content="${esc(appName)}">
<meta property="og:type" content="website">
<meta property="og:title" content="${esc(title)}">
<meta property="og:description" content="${esc(desc)}">
${url ? `<meta property="og:url" content="${esc(url)}">` : ''}
${image ? `<meta property="og:image" content="${esc(image)}">` : ''}
<meta name="twitter:card" content="${image ? 'summary_large_image' : 'summary'}">
<style>
*{box-sizing:border-box}
body{margin:0;font-family:system-ui,-apple-system,"Segoe UI",Tahoma,sans-serif;background:radial-gradient(circle at 85% 0,#1f7a55 0,transparent 45%),linear-gradient(165deg,#0a2e22,#0f3d2e 50%,#06231a);min-height:100vh;display:flex;flex-direction:column;align-items:center;justify-content:center;padding:22px 16px;color:#12231c}
.brand{display:flex;align-items:center;gap:10px;color:#fff;font-weight:800;font-size:18px;margin-bottom:16px}
.brand img{width:40px;height:40px;border-radius:12px;object-fit:cover}
.card{background:#fff;border-radius:28px;max-width:430px;width:100%;overflow:hidden;text-align:center;box-shadow:0 24px 60px rgba(0,0,0,.4);border:1px solid #d9b45a}
.in{padding:20px 22px 24px}
img.av{width:104px;height:104px;border-radius:50%;object-fit:cover;border:4px solid #d4a017;margin-top:8px}
img.ph{display:block;width:100%;height:270px;object-fit:cover}
h1{font-size:22px;line-height:1.45;margin:6px 0 4px;overflow-wrap:anywhere}p{color:#52635b;margin:6px 0 0;line-height:1.7;overflow-wrap:anywhere}
.id{display:inline-block;background:#f2f6f4;border-radius:12px;padding:4px 14px;font-weight:800;margin-top:6px}
.price{color:#0f7a4d;font-weight:900;font-size:26px;margin-top:4px}
.get{border-top:1px dashed #d8dfdb;margin-top:18px;padding-top:16px}
.get b{font-size:17px}
ul{list-style:none;margin:12px 0 0;padding:0;text-align:start}li{padding:5px 0;color:#33443c;line-height:1.6}li:before{content:"✓";color:#b8860b;font-weight:900;margin-inline-end:8px}
a.btn{display:block;margin-top:16px;background:linear-gradient(135deg,#0f7a4d,#0f3d2e);color:#fff;text-decoration:none;padding:16px;border-radius:18px;font-weight:800;font-size:17px;box-shadow:0 10px 24px rgba(15,61,46,.35)}
small{display:block;color:#6c7b74;margin-top:12px;line-height:1.7}
</style></head><body>
<div class="brand">${logo ? `<img src="${esc(logo)}" alt="">` : ''}<span>${esc(appName)}</span></div>
<div class="card">${body.includes('class="ph"') ? body.replace(/^(<img class="ph"[^>]*>)/, '$1<div class="in">') : `<div class="in">${body}`}
${button ? `<div class="get">${headline ? `<b>${esc(headline)}</b>` : ''}${points.length ? `<ul>${points.map((x) => `<li>${esc(x)}</li>`).join('')}</ul>` : ''}
<a class="btn" href="${esc(button.href)}">${esc(button.label)}</a>${button.note ? `<small>${esc(button.note)}</small>` : ''}</div>` : ''}
</div></div></body></html>`);
}

module.exports = { page, esc };
