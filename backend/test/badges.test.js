const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-badges-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'badges-test-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY']) delete process.env[k];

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

test('badges: defaults, levels, grants, staff, hiding, real images only', async () => {
  const owner = (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;
  const u = await loginUser('+966553000001', 'بائع ذهبي');

  const list = await call('GET', '/api/admin/badges', undefined, owner);
  assert.equal(list.status, 200);
  const ids = list.data.badges.map((x) => x.id);
  for (const id of ['top_buyer', 'top_seller', 'top_shipper', 'fastest', 'staff_admin']) assert.ok(ids.includes(id), id);

  const none = await call('GET', `/api/users/${u.userId}`);
  assert.deepEqual(none.data.profile.badges, []);
  assert.equal(none.data.profile.tier, 0);

  // صورة الشارة: رابط خارجي مرفوض.
  const ext = await call('PUT', '/api/admin/badges/top_seller', { iconUrl: 'https://evil.example.com/x.png' }, owner);
  assert.equal(ext.data.code, 'MEDIA_REQUIRED');
  const badLevels = await call('PUT', '/api/admin/badges/top_seller', { levels: [{ threshold: 5 }, { threshold: 3 }] }, owner);
  assert.equal(badLevels.status, 400);

  // منح وسام الأسرع بالمستوى الذهبي، وشارة الإدارة مخفية.
  const g = await call('POST', '/api/admin/badges/fastest/grant', { userId: u.userId, level: 2 }, owner);
  assert.equal(g.status, 200);
  assert.equal(g.data.tier, 3);
  await call('POST', '/api/admin/badges/staff_admin/grant', { userId: u.userId, hidden: true }, owner);
  let pub = (await call('GET', `/api/users/${u.userId}`)).data.profile;
  assert.equal(pub.badges.length, 1);
  assert.equal(pub.badges[0].levelName, 'ذهبي');
  assert.equal(pub.staff, false, 'hidden staff badge is not shown');

  await call('POST', '/api/admin/badges/staff_admin/grant', { userId: u.userId, hidden: false }, owner);
  pub = (await call('GET', `/api/users/${u.userId}`)).data.profile;
  assert.equal(pub.staff, true);
  assert.equal(pub.badges[0].kind, 'staff', 'staff badges come first');

  // المستخدم يخفي شارة الإدارة من ملفه.
  const mine = await call('PATCH', '/api/badges/me', { hidden: ['staff_admin'] }, u.token);
  assert.equal(mine.data.staff, false);
  assert.ok(mine.data.badges.find((x) => x.id === 'staff_admin').hidden);

  // شارة جديدة مخصصة تلقائية.
  const custom = await call(
    'PUT',
    '/api/admin/badges/top_lister',
    { name: 'صاحب إعلانات', kind: 'auto', metric: 'listings', levels: [{ threshold: 1 }, { threshold: 3 }] },
    owner,
  );
  assert.equal(custom.status, 200);
  assert.equal(custom.data.badge.levels[0].name, 'برونزي');

  const revoke = await call('DELETE', `/api/admin/badges/fastest/grant/${u.userId}`, undefined, owner);
  assert.equal(revoke.data.tier, 0);
  assert.equal((await call('DELETE', '/api/admin/badges/top_lister', undefined, owner)).status, 200);
});
