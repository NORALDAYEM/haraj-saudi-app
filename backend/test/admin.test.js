const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-admin-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'admin-test-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
delete process.env.TWILIO_ACCOUNT_SID;
delete process.env.ADMIN_API_KEY;

const { app } = require('../server');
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

const call = (method, p, body, headers = {}) =>
  fetch(base + p, {
    method,
    headers: { 'Content-Type': 'application/json', 'x-app-key': 'app-key', ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });

let adminToken;
let userToken;
let userId;

async function loginUser(phone) {
  const sent = await (await call('POST', '/api/auth/otp/send', { phone })).json();
  const v = await (await call('POST', '/api/auth/otp/verify', { phone, code: sent.devCode, name: 'سعد' })).json();
  return v;
}

test('admin endpoints reject anonymous callers', async () => {
  const res = await call('GET', '/api/admin/overview');
  assert.equal(res.status, 401);
});

test('admin login: wrong password, then success', async () => {
  const bad = await call('POST', '/api/admin/login', { username: 'boss', password: 'nope' });
  assert.equal(bad.status, 401);
  assert.equal((await bad.json()).code, 'BAD_CREDENTIALS');
  const ok = await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' });
  const data = await ok.json();
  assert.equal(ok.status, 200);
  assert.ok(data.token);
  adminToken = data.token;
});

test('a user token cannot access admin endpoints', async () => {
  const v = await loginUser('+966551112233');
  userToken = v.token;
  userId = v.userId;
  const res = await call('GET', '/api/admin/overview', undefined, { Authorization: `Bearer ${userToken}` });
  assert.equal(res.status, 401);
});

test('overview, users and app config', async () => {
  const auth = { Authorization: `Bearer ${adminToken}` };
  const ov = await (await call('GET', '/api/admin/overview', undefined, auth)).json();
  assert.equal(ov.users.total, 1);
  assert.equal(ov.system.smsProvider, 'dev');

  const users = await (await call('GET', '/api/admin/users?q=551112233', undefined, auth)).json();
  assert.equal(users.total, 1);
  assert.equal(users.users[0].name, 'سعد');

  const cfg = await call('PUT', '/api/admin/app-config', { maintenanceMode: true, announcement: 'عروض اليوم' }, auth);
  assert.equal(cfg.status, 200);
  const pub = await (await call('GET', '/api/config')).json();
  assert.equal(pub.appConfig.maintenanceMode, true);
  // الصيانة يفرضها السيرفر: المستخدم يُوقف، ثم نطفئها لبقية الاختبارات.
  const blocked = await call('GET', '/api/wallet', undefined, { Authorization: `Bearer ${userToken}` });
  assert.equal(blocked.status, 503);
  assert.equal((await blocked.json()).code, 'MAINTENANCE');
  assert.equal((await call('PUT', '/api/admin/app-config', { maintenanceMode: false }, auth)).status, 200);
  assert.equal(pub.appConfig.announcement, 'عروض اليوم');

  const bad = await call('PUT', '/api/admin/app-config', { enableAuctions: 'yes' }, auth);
  assert.equal(bad.status, 400);
});

test('coin grants appear in the user wallet', async () => {
  const auth = { Authorization: `Bearer ${adminToken}` };
  const g = await call('POST', '/api/admin/grants', { userId, coins: 150, reason: 'مكافأة' }, auth);
  assert.equal(g.status, 200);
  await call('POST', '/api/admin/grants', { userId, coins: -50 }, auth);
  const wallet = await (await call('GET', '/api/wallet', undefined, { Authorization: `Bearer ${userToken}` })).json();
  // 50 هدية ترحيب + 150 منحة - 50 خصم
  assert.equal(wallet.balance, 150);
  assert.equal(wallet.transactions.length, 3);
  assert.ok(wallet.transactions.some((t) => t.type === 'WELCOME'));
});

test('shipping requests flow from user to admin and back', async () => {
  const userAuth = { Authorization: `Bearer ${userToken}` };
  const created = await call(
    'POST',
    '/api/requests/shipping',
    {
      id: 'sh123',
      itemTitle: 'كنب',
      vehicle: 'dyna',
      dropoff: { lat: 24.71, lng: 46.67, city: 'الرياض' },
      estimatedCost: 300,
      helpers: 1,
    },
    userAuth
  );
  assert.equal(created.status, 200);
  const missing = await call('POST', '/api/requests/shipping', { id: 'sh124', vehicle: 'dyna' }, userAuth);
  assert.equal(missing.status, 400);

  const adminAuth = { Authorization: `Bearer ${adminToken}` };
  const list = await (await call('GET', '/api/admin/requests?kind=shipping', undefined, adminAuth)).json();
  assert.equal(list.total, 1);
  const upd = await call(
    'PATCH',
    '/api/admin/requests/shipping/sh123',
    { status: 'assigned', driverName: 'أبو فهد', driverPhone: '0550000000', finalCost: 320 },
    adminAuth
  );
  assert.equal(upd.status, 200);
  const mine = await (await call('GET', '/api/requests/mine', undefined, userAuth)).json();
  assert.equal(mine.shipping[0].status, 'assigned');
  assert.equal(mine.shipping[0].driverName, 'أبو فهد');
  assert.equal(mine.shipping[0].finalCost, 320);
});

test('banned users are blocked everywhere', async () => {
  const adminAuth = { Authorization: `Bearer ${adminToken}` };
  const ban = await call('POST', `/api/admin/users/${userId}/ban`, { banned: true, reason: 'احتيال' }, adminAuth);
  assert.equal(ban.status, 200);
  const me = await call('GET', '/api/auth/me', undefined, { Authorization: `Bearer ${userToken}` });
  assert.equal(me.status, 403);
  assert.equal((await me.json()).code, 'USER_BANNED');
  const req = await call('GET', '/api/requests/mine', undefined, { Authorization: `Bearer ${userToken}` });
  assert.equal(req.status, 403);

  const audit = await (await call('GET', '/api/admin/audit', undefined, adminAuth)).json();
  assert.ok(audit.entries.some((e) => e.action === 'user.ban'));

  await call('POST', `/api/admin/users/${userId}/ban`, { banned: false }, adminAuth);
  // الحظر ينهي الجلسات: بعد فك الحظر يدخل من جديد، والرمز القديم لا يعود.
  const old = await call('GET', '/api/auth/me', undefined, { Authorization: `Bearer ${userToken}` });
  assert.equal(old.status, 401);
  userToken = (await loginUser('+966551112233')).token;
  const me2 = await call('GET', '/api/auth/me', undefined, { Authorization: `Bearer ${userToken}` });
  assert.equal(me2.status, 200);
});

test('admin login locks after repeated failures', async () => {
  for (let i = 0; i < 5; i++) {
    await call('POST', '/api/admin/login', { username: 'boss2', password: 'x' });
  }
  const locked = await call('POST', '/api/admin/login', { username: 'boss2', password: 'x' });
  assert.equal(locked.status, 429);
});

test('dynamic permissions: a support admin cannot change settings', async () => {
  const owner = { Authorization: `Bearer ${adminToken}` };
  const created = await call('POST', '/api/admin/admins', { username: 'sara', password: 'support1', role: 'support' }, owner);
  assert.equal(created.status, 200);
  assert.ok((await created.json()).admin.permissions.includes('requests.manage'));

  const login = await (await call('POST', '/api/admin/login', { username: 'sara', password: 'support1' })).json();
  const sara = { Authorization: `Bearer ${login.token}` };
  assert.equal((await call('GET', '/api/admin/requests?kind=shipping', undefined, sara)).status, 200);
  const denied = await call('PUT', '/api/admin/app-config', { maintenanceMode: false }, sara);
  assert.equal(denied.status, 403);
  assert.equal((await denied.json()).code, 'FORBIDDEN');
  assert.equal((await call('GET', '/api/admin/admins', undefined, sara)).status, 403);

  // تخصيص الصلاحيات ديناميكياً
  const upd = await call('PATCH', '/api/admin/admins/sara', { role: 'custom', permissions: ['settings.edit', 'bogus'] }, owner);
  const updData = await upd.json();
  assert.deepEqual(updData.admin.permissions, ['settings.edit']);
  assert.equal((await call('PUT', '/api/admin/app-config', { announcement: 'تنبيه' }, sara)).status, 200);
  // الصيانة لها صلاحية مستقلة منذ الإصدار 4.
  assert.equal((await call('PUT', '/api/admin/app-config', { maintenanceMode: true }, sara)).status, 403);

  // تعطيل الحساب يُبطل رمز الدخول فوراً
  await call('PATCH', '/api/admin/admins/sara', { active: false }, owner);
  assert.equal((await call('PUT', '/api/admin/app-config', { maintenanceMode: false }, sara)).status, 401);
});

test('the last owner cannot be demoted or deleted', async () => {
  const owner = { Authorization: `Bearer ${adminToken}` };
  const demote = await call('PATCH', '/api/admin/admins/boss', { role: 'manager' }, owner);
  assert.equal(demote.status, 409);
  const del = await call('DELETE', '/api/admin/admins/boss', undefined, owner);
  assert.equal(del.status, 409);
});

test('appearance and content are validated and published to the app', async () => {
  const owner = { Authorization: `Bearer ${adminToken}` };
  assert.equal((await call('PUT', '/api/admin/appearance', { defaultPreset: 'pink' }, owner)).status, 400);
  assert.equal((await call('PUT', '/api/admin/appearance', { backgroundImageUrl: 'http://x.com/a.jpg' }, owner)).status, 400);
  const ok = await call(
    'PUT',
    '/api/admin/appearance',
    { defaultPreset: 'royal', backgroundStyle: 'image', backgroundImageUrl: 'https://example.com/bg.jpg', glassOpacity: 0.6, blurSigma: 18 },
    owner
  );
  assert.equal(ok.status, 200);
  const content = await call(
    'PUT',
    '/api/admin/content',
    { categories: [{ id: 'cars', name: 'سيارات', icon: 'car' }, { id: 'pets', name: 'حيوانات', icon: 'pets' }], supportWhatsapp: '+966500000000' },
    owner
  );
  assert.equal(content.status, 200);
  const dup = await call('PUT', '/api/admin/content', { categories: [{ id: 'a!', name: 'x' }] }, owner);
  assert.equal(dup.status, 400);
  const pub = await (await call('GET', '/api/config')).json();
  assert.equal(pub.appearance.defaultPreset, 'royal');
  assert.equal(pub.appearance.navBarHeight, 60, 'design defaults are published');
  // أبعاد التصميم تُضبط من الإدارة ضمن حدود آمنة.
  assert.equal((await call('PUT', '/api/admin/appearance', { navBarHeight: 200 }, owner)).status, 400);
  assert.equal((await call('PUT', '/api/admin/appearance', { profileTileImages: { listings: 'https://x.com/a.jpg' } }, owner)).status, 400);
  const d = await (await call('PUT', '/api/admin/appearance', { navBarHeight: 64, profileAvatarRadius: 60, navColorful: false, profileTileStyle: 'photo' }, owner)).json();
  assert.equal(d.appearance.profileAvatarRadius, 60);
  assert.equal(d.appearance.navColorful, false);
  const lg = await call('PUT', '/api/admin/appearance', { loginFieldFontSize: 17, loginFieldTextColor: '#111111', loginFontWeight: 'black' }, owner);
  assert.equal(lg.status, 200);
  assert.equal((await call('PUT', '/api/admin/appearance', { loginFieldTextColor: 'red' }, owner)).status, 400);
  assert.equal(pub.content.categories.length, 2);
  assert.equal(pub.content.supportWhatsapp, '+966500000000');
});

test('notifications: broadcast, targeted, and on request status changes', async () => {
  const owner = { Authorization: `Bearer ${adminToken}` };
  await call('POST', '/api/admin/notifications', { title: 'عروض الجمعة', body: 'خصم 20%' }, owner);
  await call('POST', '/api/admin/notifications', { title: 'رسالة خاصة', audience: userId }, owner);
  const anon = await (await call('GET', '/api/notifications')).json();
  assert.ok(anon.notifications.some((n) => n.title === 'عروض الجمعة'));
  assert.ok(!anon.notifications.some((n) => n.title === 'رسالة خاصة'));
  const mine = await (await call('GET', '/api/notifications', undefined, { Authorization: `Bearer ${userToken}` })).json();
  assert.ok(mine.notifications.some((n) => n.title === 'رسالة خاصة'));
  assert.ok(mine.notifications.some((n) => n.title.includes('تم تعيين سائق')));
  assert.ok(mine.notifications.some((n) => n.kind === 'wallet'));
});

test('admin can change own password; old token stops working', async () => {
  const owner = { Authorization: `Bearer ${adminToken}` };
  const wrong = await call('POST', '/api/admin/me/password', { currentPassword: 'x', newPassword: 'newpass1' }, owner);
  assert.equal(wrong.status, 401);
  const weak = await call('POST', '/api/admin/me/password', { currentPassword: 'S3cure!pass', newPassword: '123' }, owner);
  assert.equal(weak.status, 400);
  const ok = await call('POST', '/api/admin/me/password', { currentPassword: 'S3cure!pass', newPassword: 'N3wPass!' }, owner);
  const data = await ok.json();
  assert.equal(ok.status, 200);
  assert.equal((await call('GET', '/api/admin/me', undefined, owner)).status, 401);
  assert.equal((await call('GET', '/api/admin/me', undefined, { Authorization: `Bearer ${data.token}` })).status, 200);
  const relog = await call('POST', '/api/admin/login', { username: 'Boss', password: 'N3wPass!' });
  assert.equal(relog.status, 200);
  adminToken = data.token;
});

test('branding: app name, logo, colors and buttons come from the admin', async () => {
  const owner = { Authorization: `Bearer ${adminToken}` };
  assert.equal((await call('PUT', '/api/admin/appearance', { primaryColor: 'red' }, owner)).status, 400);
  assert.equal((await call('PUT', '/api/admin/appearance', { buttonStyle: 'neon' }, owner)).status, 400);
  assert.equal((await call('PUT', '/api/admin/appearance', { appName: '' }, owner)).status, 400);
  assert.equal((await call('PUT', '/api/admin/appearance', { fontScale: 3 }, owner)).status, 400);

  const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.alloc(100, 1)]);
  const anon = await fetch(`${base}/api/admin/uploads`, { method: 'POST', headers: { 'Content-Type': 'image/png' }, body: png });
  assert.equal(anon.status, 403);
  const up = await (
    await fetch(`${base}/api/admin/uploads`, { method: 'POST', headers: { 'Content-Type': 'image/png', ...owner }, body: png })
  ).json();
  assert.match(up.url, /\/api\/media\/[a-f0-9]{32}$/);
  const img = await fetch(`${base}/api/media/${up.id}`);
  assert.equal(img.status, 200, 'branding images are public');

  const ok = await call(
    'PUT',
    '/api/admin/appearance',
    { appName: 'حراج بلس', tagline: 'كل شي قريب', logoUrl: up.url, primaryColor: '#0f766e', buttonStyle: 'soft', buttonRadius: 24, fontScale: 1.1 },
    owner,
  );
  assert.equal(ok.status, 200);
  const pub = await (await call('GET', '/api/config')).json();
  assert.equal(pub.appearance.appName, 'حراج بلس');
  assert.equal(pub.appearance.logoUrl, up.url);
  assert.equal(pub.appearance.primaryColor, '#0F766E');
  assert.equal(pub.appearance.buttonStyle, 'soft');
  assert.equal(pub.appearance.buttonRadius, 24);
});

test('home banners carousel and category images: uploaded images only, links validated', async () => {
  const owner = { Authorization: `Bearer ${adminToken}` };
  const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.alloc(80, 2)]);
  const up = await (
    await fetch(`${base}/api/admin/uploads`, { method: 'POST', headers: { 'Content-Type': 'image/png', ...owner }, body: png })
  ).json();
  const extImg = await call('PUT', '/api/admin/content', { banners: [{ imageUrl: 'https://x.com/a.jpg' }] }, owner);
  assert.equal((await extImg.json()).code, 'MEDIA_REQUIRED');
  const badLink = await call('PUT', '/api/admin/content', { banners: [{ imageUrl: up.url, linkType: 'url', link: 'http://x.com' }] }, owner);
  assert.equal(badLink.status, 400);
  const badCat = await call('PUT', '/api/admin/content', { banners: [{ imageUrl: up.url, linkType: 'category', link: 'nope' }] }, owner);
  assert.equal(badCat.status, 400);
  const catExt = await call(
    'PUT',
    '/api/admin/content',
    { categories: [{ id: 'cars', name: 'سيارات', icon: 'car', iconUrl: 'https://x.com/c.png' }] },
    owner,
  );
  assert.equal((await catExt.json()).code, 'MEDIA_REQUIRED');

  const ok = await call(
    'PUT',
    '/api/admin/content',
    {
      categories: [{ id: 'cars', name: 'سيارات', icon: 'car', iconUrl: up.url }],
      categoryIconShape: 'circle',
      bannerIntervalSec: 4,
      banners: [
        { imageUrl: up.url, title: 'عرض الشتاء', linkType: 'url', link: 'https://example.com/offer' },
        { imageUrl: up.url, title: 'سيارات', linkType: 'category', link: 'cars', active: false },
      ],
    },
    owner,
  );
  assert.equal(ok.status, 200);
  const pub = await (await call('GET', '/api/config')).json();
  assert.equal(pub.content.banners.length, 2);
  assert.equal(pub.content.banners[0].linkType, 'url');
  assert.ok(pub.content.banners[0].id);
  assert.equal(pub.content.categoryIconShape, 'circle');
  assert.equal(pub.content.categories[0].iconUrl, up.url);
});

test('ui texts and sections are editable without code and published', async () => {
  const owner = { Authorization: `Bearer ${adminToken}` };
  const defs = await (await call('GET', '/api/admin/ui', undefined, owner)).json();
  assert.ok(defs.texts['nav.home']);
  assert.ok(defs.sections['home.banner']);
  const ok = await call(
    'PUT',
    '/api/admin/ui',
    { texts: { 'nav.home': 'السوق', 'bogus.key': 'x', 'nav.chats': 'الرسائل' }, hidden: ['chat.voice', 'nope'] },
    owner,
  );
  assert.equal(ok.status, 200);
  const pub = await (await call('GET', '/api/config')).json();
  assert.deepEqual(pub.content.ui.texts, { 'nav.home': 'السوق' }, 'defaults and unknown keys are dropped');
  assert.deepEqual(pub.content.ui.hidden, ['chat.voice']);
});

let ownerToken;
test('supervisors sign in from the user app with moderation rights only; top admins cannot', async () => {
  const ownerLogin = await (await call('POST', '/api/admin/login', { username: 'boss', password: 'N3wPass!' })).json();
  ownerToken = ownerLogin.token;
  assert.ok(ownerLogin.token, JSON.stringify(ownerLogin));
  const owner = { Authorization: `Bearer ${ownerLogin.token}` };
  const c1 = await call('POST', '/api/admin/admins', { username: 'mod1', password: 'Moderator#2026', role: 'manager' }, owner);
  assert.ok([200, 201].includes(c1.status), await c1.text());

  // المالك ممنوع من بوابة المشرفين.
  const top = await call('POST', '/api/admin/login', { username: 'boss', password: 'N3wPass!', portal: 'staff' });
  assert.equal((await top.json()).code, 'TOP_ADMIN_USE_ADMIN_APP');

  const mod = await (await call('POST', '/api/admin/login', { username: 'mod1', password: 'Moderator#2026', portal: 'staff' })).json();
  assert.equal(mod.admin.staffPortal, true);
  // كل صلاحيات الحساب متاحة من تطبيق المستخدمين أيضاً (الحساسة تتطلب تأكيد كلمة المرور).
  for (const p of ['settings.edit', 'appearance.edit', 'coins.grant', 'payments.view', 'reports.manage']) {
    assert.ok(mod.admin.permissions.includes(p), `staff portal keeps ${p}`);
  }
  const auth = { Authorization: `Bearer ${mod.token}` };
  assert.equal((await call('GET', '/api/admin/reports', undefined, auth)).status, 200);
  const me = await (await call('GET', '/api/admin/me', undefined, auth)).json();
  assert.equal(me.admin.staffPortal, true);

  // نفس المدير من تطبيق الإدارة له صلاحياته الكاملة.
  const full = await (await call('POST', '/api/admin/login', { username: 'mod1', password: 'Moderator#2026' })).json();
  assert.ok(full.admin.permissions.includes('settings.edit'));
});

test('regular users promoted to moderators use their own account with granted permissions only', async () => {
  const ownerLogin = await (await call('POST', '/api/admin/login', { username: 'boss', password: 'N3wPass!' })).json();
  const owner = { Authorization: `Bearer ${ownerLogin.token}` };
  const mod = await loginUser('+966512340001');
  const other = await loginUser('+966512340002');
  const modAuth = { Authorization: `Bearer ${mod.token}` };

  // قبل الترقية لا يملك المستخدم أي وصول.
  assert.equal((await call('GET', '/api/admin/me', undefined, modAuth)).status, 401);

  const cat = await (await call('GET', '/api/admin/moderators', undefined, owner)).json();
  assert.ok(cat.grantable.some((g) => g.key === 'support.chat'));
  // كل صلاحيات تطبيق الإدارة قابلة للمنح لمشرف.
  assert.ok(cat.grantable.some((g) => g.key === 'settings.edit'));
  assert.ok(cat.grantable.some((g) => g.key === 'appearance.edit'));

  const up = await call('PUT', `/api/admin/users/${mod.userId}/moderator`,
    { title: 'مشرف دعم', permissions: ['support.chat', 'users.view', 'users.ban'] }, owner);
  assert.equal(up.status, 200);
  const upBody = await up.json();
  assert.deepEqual(upBody.user.moderator.permissions, ['support.chat', 'users.view', 'users.ban']);

  const me = await (await call('GET', '/api/admin/me', undefined, modAuth)).json();
  assert.equal(me.admin.roleLabel, 'مشرف دعم');
  assert.equal(me.admin.staffUser, true);
  assert.equal((await call('GET', '/api/admin/support', undefined, modAuth)).status, 200);
  assert.equal((await call('GET', '/api/admin/audit', undefined, modAuth)).status, 403);
  assert.equal((await call('PUT', '/api/admin/app-config', { maintenanceMode: true }, modAuth)).status, 403);
  // لا يستطيع ترقية غيره.
  assert.equal((await call('PUT', `/api/admin/users/${other.userId}/moderator`, { permissions: ['users.view'] }, modAuth)).status, 403);

  // الحظر مسموح على المستخدمين العاديين فقط.
  assert.equal((await call('POST', `/api/admin/users/${other.userId}/ban`, { banned: true, reason: 'احتيال' }, modAuth)).status, 200);
  await call('POST', `/api/admin/users/${other.userId}/ban`, { banned: false }, modAuth);
  assert.equal((await call('POST', `/api/admin/users/${mod.userId}/ban`, { banned: true }, modAuth)).status, 403);

  // إلغاء الترقية يغلق الوصول فوراً.
  await call('PUT', `/api/admin/users/${mod.userId}/moderator`, { active: false }, owner);
  assert.equal((await call('GET', '/api/admin/me', undefined, modAuth)).status, 401);
});

test('geography per country is served and editable from the admin app', async () => {
  const sa = await (await call('GET', '/api/geo?country=SA')).json();
  assert.ok(Object.keys(sa.regions).length >= 13);
  assert.ok(sa.regions['منطقة الرياض']['الرياض'].includes('حي الملقا'));
  const sd = await (await call('GET', '/api/geo?country=SD')).json();
  assert.ok(sd.regions['ولاية الخرطوم']);
  const owner = { Authorization: `Bearer ${ownerToken}` };
  const regions = { ...sd.regions, 'ولاية الخرطوم': { ...sd.regions['ولاية الخرطوم'], 'حي جديد للاختبار': ['حي أ'] } };
  const put = await call('PUT', '/api/admin/geo/SD', { regions }, owner);
  assert.equal(put.status, 200);
  const after = await (await call('GET', '/api/geo?country=SD')).json();
  assert.deepEqual(after.regions['ولاية الخرطوم']['حي جديد للاختبار'], ['حي أ']);
  await call('PUT', '/api/admin/geo/SD', { reset: true }, owner);
});

test('admin user search matches partial phone numbers in any format', async () => {
  const owner = { Authorization: `Bearer ${ownerToken}` };
  await loginUser('+966512349876');
  for (const q of ['05123498', '9665123498', '+966512349876', '512349']) {
    const r = await (await call('GET', `/api/admin/users?q=${encodeURIComponent(q)}`, undefined, owner)).json();
    assert.ok(r.users.some((u) => u.phone === '+966512349876'), q);
  }
});


