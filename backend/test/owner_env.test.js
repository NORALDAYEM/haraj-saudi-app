const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-owner-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.SESSION_SECRET = 'owner-env-secret';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'First!pass1';
delete process.env.DATABASE_URL;

const { app, store } = require('../server');
let server;
let base;
const call = async (method, p, body, token) => {
  const res = await fetch(base + p, { method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) }, body: body && JSON.stringify(body) });
  return { status: res.status, data: await res.json().catch(() => ({})) };
};
const login = (username, password) => call('POST', '/api/admin/login', { username, password });
const env = (u, p) => Object.assign(process.env, { ADMIN_USERNAME: u, ADMIN_PASSWORD: p });

before(async () => {
  await new Promise((r) => { server = app.listen(0, r); });
  base = `http://127.0.0.1:${server.address().port}`;
});
after(() => {
  server.close();
  fs.rmSync(tmpDir, { recursive: true, force: true });
});

test('new owner credentials in the environment replace the current ones and end old sessions', async () => {
  const old = (await login('boss', 'First!pass1')).data.token;
  store.adminDevices = { boss: [{ id: 'd1', status: 'approved' }] };
  env('NewBoss', 'Second!pass2');
  assert.equal((await login('newboss', 'wrong-pass')).status, 401);
  const r = await login('NewBoss', 'Second!pass2');
  assert.equal(r.status, 200, JSON.stringify(r.data));
  assert.equal(r.data.admin.role, 'owner');
  assert.equal((await login('boss', 'First!pass1')).status, 401);
  assert.equal((await call('GET', '/api/admin/me', undefined, old)).status, 401);
  assert.deepEqual(Object.keys(store.admins), ['newboss']);
  assert.ok(store.adminDevices.newboss.some((d) => d.id === 'd1'));
  assert.ok(!JSON.stringify(store).includes('Second!pass2'));
  assert.ok(!JSON.stringify((await call('GET', '/api/admin/admins', undefined, r.data.token)).data).includes('ownerEnv'));
  assert.ok(store.auditLog.some((a) => a.action === 'admin.owner.env'));
});

test('a password changed inside the app survives until the environment changes again', async () => {
  const token = (await login('newboss', 'Second!pass2')).data.token;
  assert.equal((await call('POST', '/api/admin/me/password', { currentPassword: 'Second!pass2', newPassword: 'Inside!app33' }, token)).status, 200);
  assert.equal((await login('newboss', 'Inside!app33')).status, 200);
  assert.equal((await login('newboss', 'Second!pass2')).status, 401);
  // إعادة تحميل البيانات كما عند الإقلاع.
  store.admins = JSON.parse(JSON.stringify(store.admins));
  assert.equal((await login('newboss', 'Inside!app33')).status, 200);
});

test('a name that belongs to another admin: that account becomes the owner, the previous one is disabled', async () => {
  const token = (await login('newboss', 'Inside!app33')).data.token;
  await call('POST', '/api/admin/admins', { username: 'helper1', password: 'H3lper!pass', name: 'مساعد', role: 'support' }, token);
  env('helper1', 'Third!pass3');
  assert.equal((await login('helper1', 'Third!pass3')).data.admin.role, 'owner');
  assert.equal((await login('helper1', 'H3lper!pass')).status, 401);
  assert.equal((await login('newboss', 'Inside!app33')).status, 403);
  env('helper1', '12');
  assert.equal((await login('helper1', 'Third!pass3')).status, 200, 'a password that is too short is ignored');
});
