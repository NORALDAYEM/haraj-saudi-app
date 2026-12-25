const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-v3-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'v3-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY', 'E2_ENDPOINT', 'GITHUB_TOKEN']) delete process.env[k];

const { app } = require('../server');
const { PERMISSIONS, PERMISSION_GROUPS } = require('../admin');
let server;
let base;
before(async () => {
  await new Promise((r) => {
    server = app.listen(0, r);
  });
  base = `http://127.0.0.1:${server.address().port}`;
});
after(() => {
  server.close();
  fs.rmSync(tmpDir, { recursive: true, force: true });
});
const call = async (method, p, body, token) => {
  const res = await fetch(base + p, {
    method,
    headers: { 'Content-Type': 'application/json', 'x-app-key': 'app-key', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  return { status: res.status, data: text ? JSON.parse(text) : {} };
};
const upload = async (p, buf, token) => {
  const res = await fetch(base + p, {
    method: 'POST',
    headers: { 'Content-Type': 'application/octet-stream', Authorization: `Bearer ${token}` },
    body: buf,
  });
  return { status: res.status, data: await res.json() };
};
async function loginUser(phone, name) {
  const sent = await call('POST', '/api/auth/otp/send', { phone });
  return (await call('POST', '/api/auth/otp/verify', { phone, code: sent.data.devCode, name })).data;
}
const owner = async () => (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;
const PNG = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.alloc(64, 1)]);
const MP3 = Buffer.concat([Buffer.from('ID3'), Buffer.alloc(64, 0)]);

test('permissions: every permission in exactly one group, no duplicates', () => {
  const seen = new Map();
  for (const [g, list] of Object.entries(PERMISSION_GROUPS)) {
    assert.equal(new Set(list).size, list.length, `duplicate inside ${g}`);
    for (const p of list) {
      assert.ok(PERMISSIONS[p], `unknown permission ${p}`);
      assert.ok(!seen.has(p), `${p} is in ${seen.get(p)} and ${g}`);
      seen.set(p, g);
    }
  }
  assert.deepEqual([...seen.keys()].sort(), Object.keys(PERMISSIONS).sort());
});

test('storage library: upload image and audio, folders, usage protection, delete; all files list', async () => {
  const t = await owner();
  const img = await upload('/api/admin/library?name=' + encodeURIComponent('بنر العيد') + '&folder=' + encodeURIComponent('بنرات'), PNG, t);
  assert.equal(img.status, 201, JSON.stringify(img.data));
  assert.equal(img.data.item.kind, 'image');
  const snd = await upload('/api/admin/library?folder=' + encodeURIComponent('نغمات'), MP3, t);
  assert.equal(snd.data.item.kind, 'audio');
  assert.equal((await upload('/api/admin/library', Buffer.from('hello world, not media'), t)).status, 415);

  let lib = (await call('GET', '/api/admin/library?kind=image', undefined, t)).data;
  assert.equal(lib.items.length, 1);
  assert.equal(lib.folders['بنرات'], 1);
  assert.equal(lib.counts.audio, 1);
  const r = await call('PATCH', `/api/admin/library/${img.data.item.id}`, { name: 'بنر رمضان', folder: 'مواسم' }, t);
  assert.equal(r.data.item.folder, 'مواسم');

  // ملف مستخدم في إشعار منبثق: الحذف يطلب تأكيداً.
  await call('POST', '/api/admin/popups', { title: 'عرض', body: 'خصم', status: 'active', style: { imageUrl: img.data.url } }, t);
  lib = (await call('GET', '/api/admin/library', undefined, t)).data;
  assert.deepEqual(lib.items.find((x) => x.id === img.data.item.id).usage, ['الإشعارات المنبثقة']);
  const del = await call('DELETE', `/api/admin/library/${img.data.item.id}`, undefined, t);
  assert.equal(del.data.code, 'IN_USE');
  assert.equal((await call('DELETE', `/api/admin/library/${img.data.item.id}?force=1`, undefined, t)).status, 200);

  const files = (await call('GET', '/api/admin/storage/files?type=library', undefined, t)).data;
  assert.equal(files.total, 1);
  assert.equal(files.items[0].kind, 'audio');
  assert.equal(files.items[0].type, 'library');
});

test('popups: styles, sounds, buttons, audiences incl. guests and country, schedule, stats', async () => {
  const t = await owner();
  assert.equal((await call('POST', '/api/admin/popups', { title: '' }, t)).status, 400);
  assert.equal((await call('POST', '/api/admin/popups', { title: 'x', buttons: [{ text: 'افتح', action: 'link', value: 'http://bad' }] }, t)).status, 400);
  assert.equal((await call('POST', '/api/admin/popups', { title: 'x', sound: { type: 'custom' } }, t)).status, 400);
  const guests = (await call('POST', '/api/admin/popups', {
    title: 'مرحباً بالزوار',
    body: 'سجّل الآن واحصل على 50 عملة',
    status: 'active',
    style: { layout: 'sheet', icon: 'card_giftcard', bg: '#112233' },
    sound: { type: 'chime', vibrate: true },
    buttons: [{ text: 'سجّل', action: 'screen', value: 'profile' }],
    audience: { who: 'guests' },
    schedule: { frequency: 'daily', priority: 9 },
  }, t)).data.popup;
  assert.equal(guests.style.layout, 'sheet');
  assert.equal(guests.sound.type, 'chime');
  await call('POST', '/api/admin/popups', { title: 'للإمارات', status: 'active', audience: { who: 'country', country: 'AE' } }, t);
  await call('POST', '/api/admin/popups', { title: 'قريباً', status: 'active', schedule: { startAt: new Date(Date.now() + 86400000).toISOString() } }, t);
  await call('POST', '/api/admin/popups', { title: 'مسودة' }, t);

  const asGuest = (await call('GET', '/api/popups')).data.popups.map((p) => p.title);
  assert.ok(asGuest.includes('مرحباً بالزوار'));
  assert.ok(!asGuest.includes('للإمارات'));
  assert.ok(!asGuest.includes('قريباً'));
  assert.ok(!asGuest.includes('مسودة'));
  assert.equal(asGuest[0], 'مرحباً بالزوار'); // الأعلى أولوية أولاً
  assert.ok((await call('GET', '/api/popups?country=AE')).data.popups.some((p) => p.title === 'للإمارات'));

  const u = await loginUser('+966557900001', 'مستخدم');
  const asUser = (await call('GET', '/api/popups', undefined, u.token)).data.popups.map((p) => p.title);
  assert.ok(!asUser.includes('مرحباً بالزوار'));

  await call('POST', `/api/popups/${guests.id}/event`, { type: 'view' });
  await call('POST', `/api/popups/${guests.id}/event`, { type: 'click' });
  const list = (await call('GET', '/api/admin/popups', undefined, t)).data.popups;
  const st = list.find((p) => p.id === guests.id).stats;
  assert.equal(st.views, 1);
  assert.equal(st.clicks, 1);
  await call('PUT', `/api/admin/popups/${guests.id}`, { status: 'paused' }, t);
  assert.ok(!(await call('GET', '/api/popups')).data.popups.some((p) => p.id === guests.id));
  assert.equal((await call('DELETE', `/api/admin/popups/${guests.id}`, undefined, t)).status, 200);
});

test('ambience, device permissions and branding reach the public config', async () => {
  const t = await owner();
  assert.equal((await call('PUT', '/api/admin/ambience', { music: { enabled: true } }, t)).status, 400);
  const a = await call('PUT', '/api/admin/ambience', { effect: { enabled: true, type: 'confetti', density: 500, screens: ['home', 'bad'] } }, t);
  assert.equal(a.status, 200);
  assert.equal(a.data.ambience.effect.density, 150);
  assert.deepEqual(a.data.ambience.effect.screens, ['home']);

  const p = await call('PUT', '/api/admin/app-permissions', {
    style: { layout: 'sheet' },
    items: [{ id: 'camera', enabled: true, when: 'launch', title: 'الكاميرا', message: 'لتصوير المنتجات', required: true }],
    reaskAll: true,
  }, t);
  assert.equal(p.status, 200);
  const cam = p.data.appPermissions.items.find((x) => x.id === 'camera');
  assert.equal(cam.when, 'launch');
  assert.equal(cam.required, true);
  assert.equal(p.data.appPermissions.revision, 1);

  const cfg = (await call('GET', '/api/config')).data;
  assert.equal(cfg.ambience.effect.type, 'confetti');
  assert.equal(cfg.appPermissions.style.layout, 'sheet');

  assert.equal((await call('PUT', '/api/admin/branding', { iconUrl: 'https://evil.example/x.png' }, t)).status, 400);
  const b = await call('PUT', '/api/admin/branding', { appName: 'حراج بلس', iconBg: '#0A7A5A', syncInApp: true }, t);
  assert.equal(b.data.branding.appName, 'حراج بلس');
  const pub = (await (await fetch(base + '/api/public/branding')).json());
  assert.equal(pub.appName, 'حراج بلس');
  assert.equal((await call('GET', '/api/config')).data.appearance.appName, 'حراج بلس');
});

test('launcher looks: baked into the build, switched without an update, tried on one account first', async () => {
  const t = await owner();
  const u = await loginUser('+966557900011', 'مجرب');
  const icon = `${base.replace('http:', 'https:')}/api/media/${'c'.repeat(32)}`;
  const put = (b, token = t) => call('PUT', '/api/admin/branding', b, token);
  const launcher = async (token) => (await call('GET', '/api/config', undefined, token)).data.launcher;
  assert.deepEqual(await launcher(), { slot: 0, rev: '' });
  assert.equal((await put({ activeLook: 1 })).status, 400, 'no such look');
  assert.equal((await put({ looks: [{ slot: 1, name: 'رمضان', iconUrl: 'https://evil.example/x.png' }] })).status, 400);
  assert.equal((await put({ looks: [{ slot: 7, name: 'رمضان', iconUrl: icon }] })).status, 400);
  assert.equal((await put({ looks: [{ slot: 1, name: 'رمضان', iconUrl: icon }, { slot: 1, name: 'العيد', iconUrl: icon }] })).status, 400);
  assert.equal((await put({ looks: [] }, u.token)).status, 401);
  assert.equal((await put({ looks: [{ slot: 1, name: 'رمضان', iconUrl: icon }], activeLook: 1, trialUserId: 'nobody' })).status, 404);
  assert.deepEqual(await launcher(), { slot: 0, rev: '' }, 'a refused save changes nothing');
  assert.equal((await put({ looks: [{ slot: 1, name: 'رمضان', iconUrl: icon }], activeLook: 1, trialUserId: u.userId })).status, 200);
  const built = (await (await fetch(base + '/api/public/branding')).json());
  assert.equal(built.trialUserId, undefined);
  assert.match(built.looks[0].rev, /^r[a-f0-9]{12}$/);
  assert.deepEqual(await launcher(u.token), { slot: 1, rev: built.looks[0].rev });
  assert.deepEqual(await launcher(), { slot: 0, rev: '' });
  assert.equal((await put({ trialUserId: '' })).status, 200);
  assert.deepEqual(await launcher(), { slot: 1, rev: built.looks[0].rev });
  // شكل عُدّل بعد البناء له بصمة أخرى فلا يُبدَّل إليه قبل التحديث.
  await put({ looks: [{ slot: 1, name: 'رمضان كريم', iconUrl: icon }] });
  assert.notEqual((await launcher()).rev, built.looks[0].rev);
  assert.equal((await put({ looks: [] })).status, 400, 'the shown look is not deleted');
  assert.equal((await put({ looks: [], activeLook: 0 })).status, 200);
});

test('users: full edit of name, country, gender and phone; moderators get only what they are granted', async () => {
  const t = await owner();
  const u = await loginUser('+966557900002', 'قديم');
  const other = await loginUser('+966557900003', 'آخر');
  const e = await call('PATCH', `/api/admin/users/${u.userId}/profile`, { name: 'اسم جديد', gender: 'female', country: 'AE', bio: 'نبذة', details: { occupation: 'مهندسة' } }, t);
  assert.equal(e.status, 200, JSON.stringify(e.data));
  assert.equal(e.data.user.country, 'AE');
  const me = (await call('GET', '/api/me/profile', undefined, u.token)).data.profile;
  assert.equal(me.name, 'اسم جديد');
  assert.equal(me.gender, 'female');

  assert.equal((await call('PATCH', `/api/admin/users/${u.userId}/phone`, { phone: '+966557900003' }, t)).data.code, 'PHONE_IN_USE');
  const ph = await call('PATCH', `/api/admin/users/${u.userId}/phone`, { phone: '0557900099', country: 'SA' }, t);
  assert.equal(ph.status, 200, JSON.stringify(ph.data));
  assert.equal(ph.data.phone, '+966557900099');
  const prof = (await call('GET', `/api/admin/users/${u.userId}/profile`, undefined, t)).data;
  assert.equal(prof.user.phone, '+966557900099');
  assert.equal(prof.canEditPhone, true);

  // مشرف بصلاحية عرض المفاتيح فقط: يرى الحالة ولا يعدّل.
  const g = await call('PUT', `/api/admin/users/${other.userId}/moderator`, { title: 'مراقب', permissions: ['keys.view', 'audit.view'] }, t);
  assert.equal(g.status, 200, JSON.stringify(g.data));
  assert.equal((await call('GET', '/api/admin/keys', undefined, other.token)).status, 200);
  assert.equal((await call('PUT', '/api/admin/keys', { values: {} }, other.token)).status, 403);
  assert.equal((await call('PATCH', `/api/admin/users/${u.userId}/profile`, { name: 'xx' }, other.token)).status, 403);
});

test('audit log: categories, actors, filters, paging; versions build needs a GitHub key', async () => {
  const t = await owner();
  assert.equal((await call('POST', '/api/admin/versions/build', {}, t)).data.code, 'NOT_CONFIGURED');
  assert.equal((await call('GET', '/api/admin/versions/builds', undefined, t)).data.configured, false);
  const v = await call('PUT', '/api/admin/app-config', { releaseNotes: '• إصلاحات\n• مزايا جديدة', updateTitle: 'تحديث جديد' }, t);
  assert.equal(v.status, 200, JSON.stringify(v.data));
  const all = (await call('GET', '/api/admin/audit?limit=10', undefined, t)).data;
  assert.ok(all.total > 5);
  assert.ok(all.categories.app >= 1);
  assert.ok(all.actors.boss >= 1);
  const pop = (await call('GET', '/api/admin/audit?category=app&q=popup', undefined, t)).data;
  assert.ok(pop.entries.length >= 1);
  assert.ok(pop.entries.every((x) => x.category === 'app' && x.action.startsWith('popup')));
  const page2 = (await call('GET', '/api/admin/audit?limit=10&offset=10', undefined, t)).data;
  assert.notEqual(page2.entries[0].at + page2.entries[0].action, all.entries[0].at + all.entries[0].action);
});

test('speed: large JSON is gzipped and authenticated sessions are not limited per shared IP', async () => {
  const http = require('http');
  const zlib = require('zlib');
  const token = await owner();
  const raw = await new Promise((resolve, reject) => {
    http
      .get(base + '/api/admin/appearance/schema', { headers: { Authorization: `Bearer ${token}`, 'Accept-Encoding': 'gzip' } }, (res) => {
        const chunks = [];
        res.on('data', (c) => chunks.push(c));
        res.on('end', () => resolve({ headers: res.headers, status: res.statusCode, body: Buffer.concat(chunks) }));
      })
      .on('error', reject);
  });
  assert.equal(raw.status, 200);
  assert.equal(raw.headers['content-encoding'], 'gzip');
  const parsed = JSON.parse(zlib.gunzipSync(raw.body).toString('utf8'));
  assert.equal(parsed.ok, true);
  // بدون gzip في الطلب: JSON عادي.
  const plain = await new Promise((resolve, reject) => {
    http
      .get(base + '/api/admin/appearance/schema', { headers: { Authorization: `Bearer ${token}` } }, (res) => {
        const chunks = [];
        res.on('data', (c) => chunks.push(c));
        res.on('end', () => resolve({ headers: res.headers, body: Buffer.concat(chunks).toString('utf8') }));
      })
      .on('error', reject);
  });
  assert.equal(plain.headers['content-encoding'], undefined);
  assert.equal(JSON.parse(plain.body).ok, true);
  // أكثر من 120 طلباً من نفس العنوان بجلسة موثّقة: لا توقف (الحد القديم كان يجمّد التطبيق).
  for (let i = 0; i < 130; i++) {
    const r = await call('GET', '/api/admin/me', undefined, token);
    assert.equal(r.status, 200, `request ${i} was limited`);
  }
});

test('design studio: fonts, every text type and box sizes/motion are editable and reach the app', async () => {
  const token = await owner();
  const schema = (await call('GET', '/api/admin/appearance/schema', undefined, token)).data;
  const typo = schema.groups.find((g) => g.id === 'typography');
  const boxes = schema.groups.find((g) => g.id === 'boxes');
  assert.ok(typo && boxes);
  assert.ok(typo.fields.some((f) => f.key === 'fontFamily' && f.options.Almarai));
  for (const role of ['pageTitle', 'headline', 'title', 'body', 'small', 'button', 'input', 'tab', 'nav', 'chip', 'listTile']) {
    for (const p of ['Size', 'Color', 'Weight']) assert.ok(typo.fields.some((f) => f.key === `text.${role}${p}`), `${role}${p}`);
  }
  assert.ok(boxes.fields.some((f) => f.key === 'boxMotion'));
  assert.ok(!typo.fields.some((f) => f.section === 'أخرى'));
  const put = await call(
    'PUT',
    '/api/admin/appearance',
    { fontFamily: 'Almarai', headingFontFamily: 'Lalezar', text: { bodySize: 16, bodyColor: '#123456', pageTitleWeight: '900' }, boxMotion: 'lift', buttonHeight: 54, navHideOnScroll: true },
    token,
  );
  assert.equal(put.status, 200, JSON.stringify(put.data));
  const cfg = (await call('GET', '/api/config')).data.appearance;
  assert.equal(cfg.fontFamily, 'Almarai');
  assert.equal(cfg.headingFontFamily, 'Lalezar');
  assert.equal(cfg.text.bodySize, 16);
  assert.equal(cfg.text.bodyColor, '#123456');
  assert.equal(cfg.text.titleSize, 16, 'untouched roles keep their defaults');
  assert.equal(cfg.boxMotion, 'lift');
  assert.equal(cfg.buttonHeight, 54);
  assert.equal(cfg.navHideOnScroll, true);
  assert.equal((await call('PUT', '/api/admin/appearance', { fontFamily: 'Comic' }, token)).status, 400);
  assert.equal((await call('PUT', '/api/admin/appearance', { text: { bodySize: 99 } }, token)).status, 400);
});
