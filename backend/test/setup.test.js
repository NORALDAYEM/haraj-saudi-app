const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-setup-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.SESSION_SECRET = 'setup-test-secret';
process.env.ADMIN_USERNAME = 'ADMIN';
delete process.env.ADMIN_PASSWORD;
delete process.env.ADMIN_API_KEY;
delete process.env.TEXTBEE_API_KEY;
delete process.env.TEXTBEE_DEVICE_ID;
delete process.env.OTP_DEV_MODE;
delete process.env.DATABASE_URL;

const { app, store } = require('../server');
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
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: res.status, data: await res.json() };
};

let token;

test('first run: owner is created from the admin app, only once', async () => {
  const status = await call('GET', '/api/admin/setup-status');
  assert.equal(status.data.needsSetup, true);
  assert.equal(status.data.suggestedUsername, 'ADMIN');
  const login = await call('POST', '/api/admin/login', { username: 'ADMIN', password: 'x' });
  assert.equal(login.data.code, 'ADMIN_NOT_CONFIGURED');
  const weak = await call('POST', '/api/admin/setup', { username: 'ADMIN', password: '123' });
  assert.equal(weak.status, 400);
  const ok = await call('POST', '/api/admin/setup', { username: 'ADMIN', password: 'Owner#2026' });
  assert.equal(ok.status, 201);
  assert.equal(ok.data.admin.role, 'owner');
  token = ok.data.token;
  const again = await call('POST', '/api/admin/setup', { username: 'hacker', password: 'whatever1' });
  assert.equal(again.status, 409, 'nobody can claim ownership after setup');
  const after = await call('GET', '/api/admin/setup-status');
  assert.equal(after.data.needsSetup, false);
  const relog = await call('POST', '/api/admin/login', { username: 'admin', password: 'Owner#2026' });
  assert.equal(relog.status, 200, 'username is case-insensitive');
  assert.ok(!JSON.stringify(store.admins).includes('Owner#2026'), 'password is hashed');
});

test('SMS keys are set from the admin app and never returned in full', async () => {
  const before = await call('GET', '/health');
  assert.equal(before.data.smsProvider, 'none');
  const anon = await call('PUT', '/api/admin/integrations', { textbeeApiKey: 'abc' });
  assert.equal(anon.status, 401);
  const set = await call(
    'PUT',
    '/api/admin/integrations',
    { textbeeApiKey: 'tb_live_1234567890abcdef', textbeeDeviceId: '6b26cbc62e8be5005386674e' },
    token,
  );
  assert.equal(set.status, 200);
  assert.equal(set.data.integrations.textbee.configured, true);
  assert.equal(set.data.integrations.textbee.keyHint, '••••cdef');
  assert.ok(!JSON.stringify(set.data).includes('tb_live_1234567890abcdef'));
  const health = await call('GET', '/health');
  assert.equal(health.data.smsProvider, 'textbee');
  const audit = await call('GET', '/api/admin/audit', undefined, token);
  assert.ok(audit.data.entries.some((e) => e.action === 'integrations.update'));
});
