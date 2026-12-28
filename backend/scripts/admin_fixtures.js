// يولّد ردوداً حقيقية من السيرفر (ببيانات تجريبية) لاختبار فتح كل صفحات تطبيق الإدارة.
// التشغيل: node scripts/admin_fixtures.js ../admin_app/test/fixtures/admin_fixtures.json
const fs = require('fs');
const os = require('os');
const path = require('path');

const out = path.resolve(process.argv[2] || path.join(__dirname, '../../admin_app/test/fixtures/admin_fixtures.json'));
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-fixtures-'));
process.env.DATA_FILE_PATH = path.join(tmp, 'store.json');
process.env.APP_API_KEY = 'fixture-key';
process.env.SESSION_SECRET = 'fixture-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'owner';
process.env.ADMIN_PASSWORD = 'Fixture!pass1';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY', 'E2_ENDPOINT', 'GITHUB_TOKEN', 'KEEP_ALIVE_URL', 'RENDER_EXTERNAL_URL']) delete process.env[k];

const { app, adminRelease } = require('../server');
adminRelease.net.fetch = async () => ({ ok: true, json: async () => ({ build: 172, apkSize: 69206016, builtAt: '2026-01-02T09:00:00Z' }) });

(async () => {
  const server = await new Promise((r) => {
    const s = app.listen(0, () => r(s));
  });
  const base = `http://127.0.0.1:${server.address().port}`;
  const call = async (method, p, body, token) => {
    const res = await fetch(base + p, {
      method,
      headers: { 'Content-Type': 'application/json', 'x-app-key': 'fixture-key', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    const text = await res.text();
    let data = {};
    try {
      data = text ? JSON.parse(text) : {};
    } catch (_) {}
    return { status: res.status, data };
  };
  const login = async (phone, name) => {
    const sent = await call('POST', '/api/auth/otp/send', { phone });
    return (await call('POST', '/api/auth/otp/verify', { phone, code: sent.data.devCode, name })).data;
  };
  const owner = (await call('POST', '/api/admin/login', { username: 'owner', password: 'Fixture!pass1', deviceId: 'fixture-device-0001', deviceName: 'تطبيق أندرويد' })).data.token;
  if (!owner) throw new Error('owner login failed');

  // بيانات تجريبية: مستخدمون، إعلانات، وظائف، دعم، بلاغات، تعليقات، ملفات، إشعارات منبثقة.
  const users = [];
  for (let i = 1; i <= 4; i++) users.push(await login(`+96655810000${i}`, `مستخدم تجريبي ${i}`));
  const MEDIA = { images: ['https://cdn.example.com/1.jpg', 'https://cdn.example.com/2.jpg', 'https://cdn.example.com/3.jpg', 'https://cdn.example.com/4.jpg'], videoUrl: 'https://cdn.example.com/v.mp4' };
  const loc = { lat: 24.7136, lng: 46.6753, district: 'العليا', city: 'الرياض', region: 'منطقة الرياض' };
  const listingIds = [];
  for (let i = 0; i < 6; i++) {
    const r = await call('POST', '/api/listings', { ...MEDIA, title: `إعلان تجريبي رقم ${i + 1}`, description: 'وصف الإعلان التجريبي', priceSar: 100 * (i + 1), categoryId: i % 2 ? 'phones' : 'furniture', location: loc }, users[i % 3].token);
    if (r.data.listing) listingIds.push(r.data.listing.id);
  }
  await call('POST', '/api/jobs', { title: 'مندوب مبيعات', company: 'مؤسسة النور', description: 'نبحث عن مندوب مبيعات نشيط في الرياض براتب ثابت وعمولة.', category: 'sales', type: 'full', experience: 'junior', city: 'الرياض', salaryMin: 4000, salaryMax: 6000, requirements: ['رخصة قيادة'] }, users[0].token);
  await call('POST', '/api/support/ticket', { text: 'الشحنة ما وصلت حتى الآن' }, users[1].token);
  if (listingIds[0]) {
    await call('POST', `/api/listings/${listingIds[0]}/comments`, { text: 'كم آخر سعر؟' }, users[2].token);
    await call('POST', '/api/reports', { targetType: 'listing', targetId: listingIds[0], reason: 'spam', details: 'إعلان مكرر' }, users[2].token);
  }
  await call('POST', '/api/admin/popups', { title: 'عرض اليوم', body: 'خصم على التمييز', status: 'active' }, owner);
  const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.alloc(64, 1)]);
  await fetch(`${base}/api/admin/library?name=${encodeURIComponent('شعار')}&folder=brand`, { method: 'POST', headers: { 'Content-Type': 'application/octet-stream', Authorization: `Bearer ${owner}` }, body: png });

  // التحكم الموحد والأدوار: تغيير مسجل، ونص وقائمة معدّلان، وتغيير مجدول، ودور مخصص.
  await call('PUT', '/api/admin/control', { changes: { 'listings.maxActive': 40 }, note: 'تجربة' }, owner);
  const texts = (await call('GET', '/api/admin/control/texts?limit=9', undefined, owner)).data.items || [];
  if (texts[0]) await call('PUT', '/api/admin/control/texts', { changes: { [texts[0].id]: 'نص بديل' }, styles: { [texts.find((x, i) => i && x.app).id]: { color: '#1A73E8', scale: 1.2 } } }, owner);
  await call('PUT', '/api/admin/control/options/listing.rentalPeriods', { items: [{ id: 'شهري', label: 'شهري', active: true }, { label: 'أسبوعي', active: true }] }, owner);
  await call('POST', '/api/admin/control/schedule', { at: new Date(Date.now() + 86400000).toISOString(), revertAt: new Date(Date.now() + 2 * 86400000).toISOString(), changes: { 'comments.perMinute': 10 }, note: 'حملة' }, owner);
  await call('PUT', '/api/admin/control/content/listingFields', { items: [
    { label: 'الموديل', type: 'number', required: true, categories: ['cars'] },
    { label: 'اللون', type: 'choice', options: ['أبيض', 'أسود'], active: false },
  ] }, owner);
  await call('PUT', '/api/admin/control/content/boards', { items: [{ label: 'عروض الصيف', place: 'home', slides: [{ type: 'text', title: 'خصومات الصيف', body: 'حتى نهاية الشهر', target: 'screen', value: 'auctions', button: 'شاهد' }] }] }, owner);
  await call('PUT', '/api/admin/control/content/tiles', { items: [{ label: 'سيارات اليوم', place: 'home', target: 'category', value: 'cars' }] }, owner);
  await call('PUT', '/api/admin/control/content/countries', { items: [{ id: 'SA', label: 'السعودية' }, { id: 'SD', label: 'السودان', active: false }] }, owner);
  await call('POST', '/api/admin/roles', { name: 'مراقب محتوى', permissions: ['listings.manage', 'reports.manage'] }, owner);

  // المراقبة: محاولة فحص ومخالفة لفظ وخطأ من التطبيق.
  await fetch(`${base}/wp-login.php`);
  await call('POST', '/api/admin/login', { username: 'owner', password: 'wrong' });
  if (listingIds[0]) await call('POST', `/api/listings/${listingIds[0]}/comments`, { text: 'يا كلب' }, users[3].token);
  await call('POST', '/api/telemetry/health', { installId: 'fixture-install-0001', build: 170, openMs: 1900, apiMs: 260, errors: [{ message: 'Null check operator used on a null value', where: 'home' }] });

  const paths = [
    '/api/admin/me', '/api/admin/overview', '/api/admin/dashboard', '/api/admin/dashboard?days=30', '/api/admin/stats', '/api/admin/users', '/api/admin/name-requests', '/api/admin/kyc',
    '/api/admin/partners', '/api/admin/badges', '/api/admin/listings', '/api/admin/comments', '/api/admin/jobs', '/api/admin/cvs',
    '/api/admin/requests', '/api/admin/ride-pricing', '/api/admin/driver-dues', '/api/admin/live-locations', '/api/admin/support',
    '/api/admin/reports', '/api/admin/chats', '/api/admin/orders', '/api/admin/grants', '/api/admin/cosmetics', '/api/admin/ids',
    '/api/admin/popups', '/api/admin/notifications', '/api/admin/messages', '/api/admin/app-config', '/api/admin/content',
    '/api/admin/appearance', '/api/admin/appearance/schema', '/api/admin/ui', '/api/admin/geo/SA', '/api/admin/maps',
    '/api/admin/ambience', '/api/admin/app-permissions', '/api/admin/branding', '/api/admin/versions', '/api/admin/versions/builds',
    '/api/admin/library', '/api/admin/storage', '/api/admin/backups', '/api/admin/storage/files', '/api/admin/admins', '/api/admin/moderators',
    '/api/admin/keys', '/api/admin/integrations', '/api/admin/audit', '/api/admin/promotions', '/api/admin/setup-status',
    '/api/admin/control', '/api/admin/control/history', '/api/admin/control/schedule', '/api/admin/control/export',
    '/api/admin/control/texts', '/api/admin/control/layouts', '/api/admin/control/options', '/api/admin/roles',
    '/api/admin/control/content/listingFields', '/api/admin/control/content/tiles', '/api/admin/control/content/boards', '/api/admin/control/content/paymentMethods', '/api/admin/topups', '/api/admin/control/content/landmarks', '/api/admin/control/content/mainSections', '/api/admin/control/content/countries',
    '/api/admin/sounds', '/api/admin/notifications/options', '/api/admin/countries', '/api/admin/countries/list', '/api/admin/countries/EG/appearance', '/api/admin/accounts/options',
    '/api/admin/users/lookup?q=055', '/api/admin/push', '/api/admin/themes', '/api/admin/signing',
    '/api/admin/devices', '/api/public/admin-app', '/api/admin/admin-release',
    '/api/admin/monitor/security', '/api/admin/monitor/abuse', '/api/admin/monitor/performance', '/api/admin/monitor/errors',
    '/api/admin/database', '/api/admin/database/mirror', '/api/admin/database/reports', '/api/admin/database/structure', '/api/admin/database/tables/users',
  ];
  const fixtures = {};
  for (const p of paths) {
    const r = await call('GET', p, undefined, owner);
    if (r.status >= 200 && r.status < 300) fixtures[p] = r.data;
    else console.warn(`skip ${p}: ${r.status}`);
  }
  const ticket = (fixtures['/api/admin/support'] && (fixtures['/api/admin/support'].tickets || [])[0]) || null;
  if (ticket) {
    const r = await call('GET', `/api/admin/support/${ticket.id}`, undefined, owner);
    if (r.status === 200) fixtures['/api/admin/support/:id'] = r.data;
  }
  const uid = users[0] && users[0].userId;
  if (uid) {
    const r = await call('GET', `/api/admin/users/${uid}/profile`, undefined, owner);
    if (r.status === 200) fixtures['/api/admin/users/:id/profile'] = r.data;
    const own = await call('GET', `/api/admin/users/${uid}/sections`, undefined, owner);
    if (own.status === 200) fixtures['/api/admin/users/:id/sections'] = own.data;
    const w = await call('GET', `/api/admin/wallets/${uid}`, undefined, owner);
    if (w.status === 200) fixtures['/api/admin/wallets/:id'] = w.data;
    const rec = await call('GET', `/api/admin/database/tables/users/rows/${uid}`, undefined, owner);
    if (rec.status === 200) fixtures['/api/admin/database/tables/users/rows/:id'] = rec.data;
  }
  fs.mkdirSync(path.dirname(out), { recursive: true });
  fs.writeFileSync(out, JSON.stringify(fixtures, null, 1));
  console.log(`fixtures: ${Object.keys(fixtures).length} endpoints → ${out}`);
  server.close();
  fs.rmSync(tmp, { recursive: true, force: true });
  process.exit(0);
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
