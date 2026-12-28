'use strict';
// صفحات ويب عامة لروابط المشاركة ورموز QR: /u/:id للملف الشخصي و/l/:id للإعلان.
// تعرض معاينة (تظهر في واتساب وتويتر) وزر تحميل مباشر للتطبيق، ونصوصها كلها من «مركز التحكم ← المشاركة والتحميل».
const { own } = require('./safe');
const { str } = require('./admin');
const { page, esc } = require('./share_page_html');

const httpsOnly = (u) => (/^https:\/\/[^\s"'<>]+$/.test(String(u || '')) ? String(u) : '');

function registerSharePages(app, { store, control }) {
  const appName = () => ((store.appearance || {}).appName || 'حراج السعودية');
  const logo = () => httpsOnly((store.branding || {}).iconUrl) || httpsOnly((store.appearance || {}).logoUrl);

  function send(req, res, status, data) {
    const ua = String(req.headers['user-agent'] || '');
    const android = /Android/i.test(ua) && !/bot|crawl|spider|facebookexternalhit/i.test(ua);
    const ios = /iPhone|iPad|iPod/.test(ua) && !control.get('share.iosUrl');
    // التنزيل التلقائي مرة كل أسبوع لكل جوال، فلا يتكرر الملف مع كل رابط يفتحه.
    const auto = status === 200 && android && control.get('share.autoDownload') && !/(?:^|;\s*)hd=1/.test(String(req.headers.cookie || ''));
    if (auto) res.cookie('hd', '1', { maxAge: 7 * 86400000, httpOnly: true, sameSite: 'lax', secure: true });
    res.set({ 'Cache-Control': 'private, no-store', Vary: 'User-Agent, Cookie' });
    page(res, status, {
      ...data,
      appName: appName(),
      logo: logo(),
      image: data.image || httpsOnly(control.get('share.imageUrl')) || logo(),
      headline: control.get('share.pageTitle'),
      points: control.get('share.pagePoints').split('\n').map((x) => x.trim()).filter(Boolean).slice(0, 6),
      button: {
        href: '/download',
        label: control.get('share.pageButton'),
        note: ios ? 'التطبيق متاح حالياً لجوالات أندرويد.' : auto ? 'يبدأ التحميل تلقائياً خلال ثوانٍ. إن لم يبدأ فاضغط الزر.' : control.get('share.pageNote'),
      },
      autoHref: auto ? '/download' : '',
    });
  }
  const missing = (req, res) => send(req, res, 404, { title: 'غير متاح', body: '<h1>هذا الرابط لم يعد متاحاً</h1>' });

  app.get('/u/:id', (req, res) => {
    const u = own(store.users, str(req.params.id, 64));
    if (!u || u.banned || u.test) return missing(req, res);
    const pid = (u.premiumId && (!u.premiumId.expiresAt || Date.parse(u.premiumId.expiresAt) > Date.now()) && u.premiumId.id) || u.publicId || '';
    const avatar = httpsOnly(u.avatarUrl);
    const name = u.name || 'مستخدم حراج';
    send(req, res, 200, {
      title: name,
      desc: `الملف الشخصي على ${appName()}`,
      image: avatar,
      body: `${avatar ? `<img class="av" src="${esc(avatar)}" alt="">` : ''}<h1>${esc(name)}</h1>${pid ? `<div class="id">ID ${esc(pid)}</div>` : ''}${u.bio ? `<p>${esc(String(u.bio).slice(0, 200))}</p>` : ''}`,
    });
  });

  app.get('/l/:id', (req, res) => {
    const l = own(store.listings, str(req.params.id, 64));
    if (!l || l.status === 'deleted' || l.status === 'hidden') return missing(req, res);
    const seller = own(store.users, l.userId);
    if (seller && (seller.banned || seller.test)) return missing(req, res);
    const image = httpsOnly(l.imageUrl) || httpsOnly((l.images || [])[0]);
    const price = Number(l.priceSar) || 0;
    const money = price ? `${price.toLocaleString('en-US')} ر.س` : '';
    const place = [l.gov || l.city, l.region].filter(Boolean).join('، ');
    send(req, res, 200, {
      title: l.title,
      desc: [money, place].filter(Boolean).join(' • '),
      image,
      body: `${image ? `<img class="ph" src="${esc(image)}" alt="">` : ''}<h1>${esc(l.title)}</h1>${money ? `<div class="price">${esc(money)}</div>` : ''}${place ? `<p>📍 ${esc(place)}</p>` : ''}`,
    });
  });
}

module.exports = { registerSharePages, esc };
