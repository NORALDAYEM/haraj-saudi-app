const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-blocks-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'blocks-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY']) delete process.env[k];

const { app } = require('../server');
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
async function upload(token, purpose = '') {
  const jpeg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(300, 7)]);
  const r = await fetch(`${base}/api/uploads${purpose ? `?purpose=${purpose}` : ''}`, {
    method: 'POST',
    headers: { 'Content-Type': 'image/jpeg', 'x-app-key': 'app-key', Authorization: `Bearer ${token}` },
    body: jpeg,
  });
  return (await r.json()).url;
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


test('blocking hides everything between both sides and cuts ties', async () => {
  const MEDIA = { images: ['https://c.x/1.jpg', 'https://c.x/2.jpg', 'https://c.x/3.jpg', 'https://c.x/4.jpg'], videoUrl: 'https://c.x/v.mp4' };
  const riyadh = { lat: 24.7136, lng: 46.6753, district: 'العليا', city: 'الرياض', region: 'منطقة الرياض' };
  await call('PUT', '/api/admin/app-config', { listingsPaid: false }, owner);
  const a = await loginUser('+966557700041', 'سامي');
  const b = await loginUser('+966557700042', 'ماجد');
  const la = (await call('POST', '/api/listings', { ...MEDIA, title: 'كنب سامي', priceSar: 300, categoryId: 'furniture', location: riyadh }, a.token)).data.listing;
  assert.ok(la && la.id);
  await call('POST', `/api/users/${a.userId}/friend`, {}, b.token);
  await call('POST', `/api/users/${b.userId}/friend`, {}, a.token);
  await call('POST', `/api/users/${a.userId}/follow`, {}, b.token);
  assert.ok((await call('GET', '/api/listings?country=SA', undefined, b.token)).data.listings.some((l) => l.id === la.id));

  // سامي يحظر ماجد.
  assert.equal((await call('POST', `/api/users/${b.userId}/block`, {}, a.token)).status, 200);
  // ماجد لا يرى إعلان سامي ولا ملفه، ولا يستطيع التواصل.
  assert.ok(!(await call('GET', '/api/listings?country=SA', undefined, b.token)).data.listings.some((l) => l.id === la.id));
  assert.equal((await call('GET', `/api/listings/${la.id}`, undefined, b.token)).status, 404);
  assert.equal((await call('GET', `/api/users/${a.userId}`, undefined, b.token)).status, 404);
  assert.equal((await call('POST', `/api/users/${a.userId}/friend`, {}, b.token)).data.code, 'BLOCKED');
  assert.equal((await call('POST', '/api/chats', { listingId: la.id, text: 'مرحبا' }, b.token)).data.code, 'BLOCKED');
  assert.equal((await call('POST', '/api/chats/direct', { userId: a.userId }, b.token)).data.code, 'BLOCKED');
  // الصداقة والمتابعة انقطعت.
  const fr = (await call('GET', '/api/me/friends', undefined, b.token)).data;
  assert.ok(!fr.friends.some((f) => f.id === a.userId));
  // سامي يرى اسمه فقط مع إمكانية إلغاء الحظر.
  const p = (await call('GET', `/api/users/${b.userId}`, undefined, a.token)).data.profile;
  assert.equal(p.blockedByMe, true);
  assert.equal((await call('GET', '/api/me/blocks', undefined, a.token)).data.users[0].id, b.userId);
  assert.equal((await call('DELETE', `/api/users/${b.userId}/block`, {}, a.token)).status, 200);
  assert.equal((await call('GET', `/api/users/${a.userId}`, undefined, b.token)).status, 200);
  await call('PUT', '/api/admin/app-config', { listingsPaid: true }, owner);
});

test('regular users only see their own country listings; moderators see all', async () => {
  const u = await loginUser('+966557700051', 'سعودي');
  const other = await call('GET', '/api/listings?country=SD', undefined, u.token);
  assert.ok(other.data.listings.every((l) => l.country === 'SA'), 'a user cannot browse another country');
  const { store } = require('../server');
  store.users[u.userId].moderator = { active: true, permissions: ['listings.manage'] };
  const sd = await call('GET', '/api/listings?country=SD', undefined, u.token);
  assert.ok(sd.data.listings.every((l) => l.country === 'SD'));
  const all = await call('GET', '/api/listings?allCountries=1', undefined, u.token);
  assert.equal(all.status, 200);
});

test('share pages render escaped previews for profiles and listings', async () => {
  const u = await loginUser('+966557700061', '<b>هاكر</b>');
  const r = await fetch(`${base}/u/${u.userId}`);
  assert.equal(r.status, 200);
  const html = await r.text();
  assert.ok(html.includes('&lt;b&gt;'));
  assert.ok(!html.includes('<b>هاكر'));
  assert.equal((await fetch(`${base}/u/nope`)).status, 404);
  assert.equal((await fetch(`${base}/l/nope`)).status, 404);
});

