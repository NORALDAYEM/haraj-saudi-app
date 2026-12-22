const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-reauth-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'reauth-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY', 'E2_ENDPOINT']) delete process.env[k];

const { app, signToken } = require('../server');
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
const call = async (method, p, body, headers = {}) => {
  const res = await fetch(base + p, {
    method,
    headers: { 'Content-Type': 'application/json', 'x-app-key': 'app-key', ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  return { status: res.status, data: text ? JSON.parse(text) : {} };
};

test('sensitive actions ask for the password again after 5 minutes', async () => {
  const login = (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data;
  assert.ok(login.token);
  // دخول حديث: لا يُطلب تأكيد.
  assert.equal((await call('PUT', '/api/admin/keys', { values: { 'e2.region': 'us-west-4' } }, { Authorization: `Bearer ${login.token}` })).status, 200);

  // جلسة أقدم من 5 دقائق.
  const payload = JSON.parse(Buffer.from(login.token.split('.')[0], 'base64url').toString('utf8'));
  const auth = { Authorization: `Bearer ${signToken({ ...payload, iat: Date.now() - 10 * 60 * 1000 })}` };
  const r = await call('PUT', '/api/admin/keys', { values: { 'e2.region': 'us-west-3' } }, auth);
  assert.equal(r.status, 428);
  assert.equal(r.data.code, 'REAUTH_REQUIRED');
  assert.equal((await call('POST', '/api/admin/grants', { userId: 'x', coins: 5, reason: 'test' }, auth)).data.code, 'REAUTH_REQUIRED');

  assert.equal((await call('POST', '/api/admin/reauth', { password: 'wrong' }, auth)).data.code, 'WRONG_PASSWORD');
  const ok = (await call('POST', '/api/admin/reauth', { password: 'S3cure!pass' }, auth)).data;
  assert.ok(ok.reauthToken);
  const r2 = await call('PUT', '/api/admin/keys', { values: { 'e2.region': 'us-west-3' } }, { ...auth, 'x-admin-reauth': ok.reauthToken });
  assert.equal(r2.status, 200, JSON.stringify(r2.data));
  // رمز التأكيد خاص بنفس الحساب، ولا يعمل بدون جلسة.
  assert.equal((await call('PUT', '/api/admin/keys', { values: {} }, { 'x-admin-reauth': ok.reauthToken })).status, 401);
});
