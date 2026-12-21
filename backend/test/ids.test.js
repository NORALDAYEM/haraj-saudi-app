const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-ids-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'ids-test-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY']) delete process.env[k];

const { app, store } = require('../server');
const { classify } = require('../ids');
let server;
let base;
let owner;
const call = async (method, p, body, token) => {
  const res = await fetch(base + p, {
    method,
    headers: { 'Content-Type': 'application/json', 'x-app-key': 'app-key', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  return { status: res.status, data: text ? JSON.parse(text) : {} };
};
async function loginUser(phone, name) {
  const sent = await call('POST', '/api/auth/otp/send', { phone });
  return (await call('POST', '/api/auth/otp/verify', { phone, code: sent.data.devCode, name })).data;
}
before(async () => {
  await new Promise((r) => {
    server = app.listen(0, r);
  });
  base = `http://127.0.0.1:${server.address().port}`;
  owner = (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;
});
after(() => {
  server.close();
  fs.rmSync(tmpDir, { recursive: true, force: true });
});

test('ids: tiers by pattern', () => {
  assert.equal(classify('777'), 'legend');
  assert.equal(classify('7777'), 'legend');
  assert.equal(classify('1234'), 'royal');
  assert.equal(classify('5839'), 'diamond');
  assert.equal(classify('777777'), 'legend');
  assert.equal(classify('123123'), 'royal');
  assert.equal(classify('77777777'), 'royal');
  assert.equal(classify('48213579'), null);
  assert.equal(classify('12'), null);
});

test('ids: every user gets a stable 8-digit id; premium ids are bought, shown with role colors and expire', async () => {
  const a = await loginUser('+966557400001', 'صاحب الرقم');
  const b = await loginUser('+966557400002', 'منافس');
  const me = (await call('GET', '/api/ids/me', undefined, a.token)).data.id;
  assert.match(me.id, /^\d{8}$/);
  assert.equal(me.role, 'user');
  assert.equal(classify(me.id), null, 'regular ids are never premium patterns');
  // نفس الرقم بعد إعادة الدخول بنفس الجوال.
  const again = await loginUser('+966557400001', 'صاحب الرقم');
  assert.equal((await call('GET', '/api/ids/me', undefined, again.token)).data.id.id, me.id);

  const shop = (await call('GET', '/api/ids/store?tier=royal')).data;
  assert.ok(shop.items.length > 20);
  assert.ok(shop.totalPatterns > 5000);
  const pick = shop.items[0];
  let r = await call('POST', '/api/ids/buy', { id: pick.id }, a.token);
  assert.equal(r.status, 402, 'needs coins');
  await call('POST', '/api/admin/grants', { userId: a.userId, coins: 50000, reason: 't' }, owner);
  await call('POST', '/api/admin/grants', { userId: b.userId, coins: 50000, reason: 't' }, owner);
  r = await call('POST', '/api/ids/buy', { id: pick.id }, a.token);
  assert.equal(r.status, 200);
  assert.equal(r.data.id.id, pick.id);
  assert.equal(r.data.id.premium, true);
  // الرقم القديم تُرك ويُعطى لأول مستخدم جديد، ولا عودة إليه.
  assert.equal((await call('POST', '/api/ids/use-base', {}, a.token)).data.code, 'ID_LOCKED');
  const newcomer = await loginUser('+966557400009', 'جديد');
  assert.equal((await call('GET', '/api/ids/me', undefined, newcomer.token)).data.id.id, me.id);
  // محجوز الآن.
  r = await call('POST', '/api/ids/buy', { id: pick.id }, b.token);
  assert.equal(r.data.code, 'ID_TAKEN');
  assert.ok(!(await call('GET', `/api/ids/store?q=${pick.id}`)).data.items.some((x) => x.id === pick.id));
  // يظهر في الملف العام، والبحث بالرقم يعيد صاحبه.
  const prof = (await call('GET', `/api/users/${a.userId}`)).data;
  assert.equal((prof.profile || prof).pid.id, pick.id);
  assert.equal((await call('GET', `/api/ids/lookup/${pick.id}`)).data.userId, a.userId);
  // رقم عادي غير معروض للبيع.
  r = await call('POST', '/api/ids/buy', { id: '48213579' }, b.token);
  assert.equal(r.data.code, 'ID_NOT_FOR_SALE');

  // الإدارة: مدة للفئة، ودور الإدارة بلون مختلف.
  await call('PUT', '/api/admin/ids/settings', { tiers: { gold: { durationDays: 7, price: 100 } } }, owner);
  const gold = (await call('GET', '/api/ids/store?tier=gold')).data.items[0];
  r = await call('POST', '/api/ids/buy', { id: gold.id }, b.token);
  assert.ok(r.data.id.expiresAt);
  r = await call('POST', '/api/admin/ids/assign', { userId: b.userId, id: '7', role: 'admin' }, owner);
  assert.equal(r.data.id.id, '7');
  assert.equal(r.data.id.role, 'admin');
  // الرقم الذهبي السابق عاد للمتجر.
  assert.ok((await call('GET', `/api/ids/store?q=${gold.id}`)).data.items.some((x) => x.id === gold.id));
  // انتهاء المدة يعيد المستخدم لرقمه الأساسي.
  store.users[b.userId].premiumId.expiresAt = new Date(Date.now() - 1000).toISOString();
  const after = (await call('GET', '/api/ids/me', undefined, b.token)).data.id;
  assert.equal(after.premium, false);
  assert.match(after.id, /^\d{8}$/);
});

test('purchases: timed decorations expire and appear in my purchases', async () => {
  const u = await loginUser('+966557400003', 'مشتري زينة');
  await call('POST', '/api/admin/grants', { userId: u.userId, coins: 20000, reason: 't' }, owner);
  const shop = (await call('GET', '/api/cosmetics', undefined, u.token)).data;
  const cover = shop.items.find((x) => x.type === 'coverEffect');
  assert.equal(cover.durationDays, 30);
  let r = await call('POST', `/api/cosmetics/${cover.id}/buy`, {}, u.token);
  assert.equal(r.status, 200);
  const firstExp = Date.parse(r.data.expiry[cover.id]);
  assert.ok(firstExp > Date.now() + 29 * 86400000);
  // التجديد يضيف المدة.
  r = await call('POST', `/api/cosmetics/${cover.id}/buy`, {}, u.token);
  assert.ok(Date.parse(r.data.expiry[cover.id]) > firstExp + 29 * 86400000);
  const permanent = shop.items.find((x) => x.durationDays === 0);
  await call('POST', `/api/cosmetics/${permanent.id}/buy`, {}, u.token);
  r = await call('POST', `/api/cosmetics/${permanent.id}/buy`, {}, u.token);
  assert.equal(r.data.code, 'ALREADY_OWNED');
  let mine = (await call('GET', '/api/me/purchases', undefined, u.token)).data;
  const row = mine.items.find((x) => x.id === cover.id);
  assert.ok(row.active && row.daysLeft >= 59 && row.renewable);
  assert.ok(mine.history.length >= 3);
  // بعد الانتهاء لا تظهر في الملف.
  store.cosmetics.expiry[u.userId][cover.id] = new Date(Date.now() - 1000).toISOString();
  mine = (await call('GET', '/api/me/purchases', undefined, u.token)).data;
  assert.equal(mine.items.find((x) => x.id === cover.id).active, false);
  const prof = (await call('GET', '/api/me/profile', undefined, u.token)).data.profile;
  assert.equal(prof.cosmetics.coverEffect, undefined);
  const s = (await call('GET', '/api/cosmetics', undefined, u.token)).data;
  assert.ok(s.expired.includes(cover.id));
  // مسح التأثيرات يرجع البروفايل للافتراضي ولا يغيّر الرقم.
  const pidBefore = (await call('GET', '/api/ids/me', undefined, u.token)).data.id.id;
  await call('POST', '/api/cosmetics/equip', { type: permanent.type, id: permanent.id }, u.token);
  assert.ok((await call('GET', '/api/me/profile', undefined, u.token)).data.profile.cosmetics[permanent.type]);
  assert.equal((await call('POST', '/api/cosmetics/reset', {}, u.token)).status, 200);
  const cleared = (await call('GET', '/api/me/profile', undefined, u.token)).data.profile;
  assert.deepEqual(cleared.cosmetics, {});
  assert.equal(cleared.pid.id, pidBefore);
});
