const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-perms-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'perms-test-secret';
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


test('granular permissions: phone masking, deduct, moderator badge visibility', async () => {
  const ol = await (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).json();
  const owner = { Authorization: `Bearer ${ol.token}` };
  await loginUser('+966512340066');
  const created = await call('POST', '/api/admin/admins', { username: 'viewer1', password: 'Viewer#2026', role: 'custom', permissions: ['users.view', 'coins.grant'] }, owner);
  assert.ok([200, 201].includes(created.status), await created.text());
  const v = await (await call('POST', '/api/admin/login', { username: 'viewer1', password: 'Viewer#2026' })).json();
  const auth = { Authorization: `Bearer ${v.token}` };
  const users = await (await call('GET', '/api/admin/users?limit=5', undefined, auth)).json();
  assert.ok(users.users.length > 0);
  assert.ok(users.users.every((u) => u.phoneMasked === true && u.phone.includes('•')));
  const target = users.users[0].userId;
  assert.equal((await call('POST', '/api/admin/grants', { userId: target, coins: 5, reason: 't' }, auth)).status, 200);
  assert.equal((await call('POST', '/api/admin/grants', { userId: target, coins: -5, reason: 't' }, auth)).status, 403);
  const me = await (await call('GET', '/api/admin/me', undefined, auth)).json();
  assert.ok(me.permissionGroups['المستخدمون والحسابات'].includes('users.phone'));

  // شارة المشرف تظهر في البروفايل ويمكن إخفاؤها.
  const m = await loginUser('+966512340077');
  await call('PUT', `/api/admin/users/${m.userId}/moderator`, { title: 'مشرف محتوى', permissions: ['users.view'] }, owner);
  const userAuth = { Authorization: `Bearer ${m.token}`, 'x-app-key': 'app-key' };
  let prof = await (await call('GET', `/api/users/${m.userId}`)).json();
  assert.equal(prof.profile.staff, true);
  await call('PATCH', '/api/me/profile', { showModeratorBadge: false }, userAuth);
  prof = await (await call('GET', `/api/users/${m.userId}`)).json();
  assert.equal(prof.profile.staff, false);
});

test('phones are masked in support, KYC and live-location lists without users.phone', async () => {
  const ol = await (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).json();
  const owner = { Authorization: `Bearer ${ol.token}` };
  const u = await loginUser('+966512340088');
  const opened = await call('POST', '/api/support/ticket', { text: 'عندي مشكلة في الدفع' }, { Authorization: `Bearer ${u.token}` });
  assert.ok([200, 201].includes(opened.status));
  await call('POST', '/api/admin/admins', { username: 'agent1', password: 'Agent#2026', role: 'custom', permissions: ['support.chat', 'kyc.review', 'users.view'] }, owner);
  const a = await (await call('POST', '/api/admin/login', { username: 'agent1', password: 'Agent#2026' })).json();
  const auth = { Authorization: `Bearer ${a.token}` };
  const tickets = await (await call('GET', '/api/admin/support?status=all', undefined, auth)).json();
  const mine = (tickets.tickets || []).filter((t) => !t.guest && t.phone);
  assert.ok(mine.length > 0);
  assert.ok(mine.every((t) => t.phone.includes('•')));
  const ownerTickets = await (await call('GET', '/api/admin/support?status=all', undefined, owner)).json();
  assert.ok((ownerTickets.tickets || []).filter((t) => !t.guest && t.phone).every((t) => !t.phone.includes('•')));
  const kyc = await (await call('GET', '/api/admin/kyc?status=all', undefined, auth)).json();
  assert.ok((kyc.list || kyc.kyc || []).every((k) => !k.phone || k.phone.includes('•')));
  const live = await (await call('GET', '/api/admin/live-locations', undefined, auth)).json();
  assert.ok((live.users || []).every((x) => !x.phone || x.phone.includes('•')));
});

test('moderators can hold any admin permission, without self-escalation or creating admin accounts', async () => {
  const ol = await (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).json();
  const owner = { Authorization: `Bearer ${ol.token}` };
  const mod = await loginUser('+966512340091');
  const other = await loginUser('+966512340092');
  const modAuth = { Authorization: `Bearer ${mod.token}` };
  await call('PUT', `/api/admin/users/${mod.userId}/moderator`,
    { title: 'مشرف عام', permissions: ['users.view', 'settings.edit', 'appearance.edit', 'admins.manage'] }, owner);
  assert.equal((await call('PUT', '/api/admin/app-config', { announcement: 'من مشرف' }, modAuth)).status, 200);
  assert.equal((await call('PUT', `/api/admin/users/${mod.userId}/moderator`, { permissions: ['audit.view'] }, modAuth)).status, 403);
  assert.equal((await call('PUT', `/api/admin/users/${other.userId}/moderator`, { permissions: ['audit.view'] }, modAuth)).status, 403);
  assert.equal((await call('PUT', `/api/admin/users/${other.userId}/moderator`, { permissions: ['users.view'] }, modAuth)).status, 200);
  assert.equal((await call('POST', '/api/admin/admins', { username: 'sneaky', password: 'Sneaky#2026', role: 'manager' }, modAuth)).status, 403);
  await call('PUT', '/api/admin/app-config', { announcement: '' }, owner);
});
