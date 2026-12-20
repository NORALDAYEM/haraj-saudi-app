const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-rides-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'rides-test-secret';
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
async function uploadPrivate(token) {
  const jpeg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(300, 5)]);
  const r = await fetch(`${base}/api/uploads?purpose=kyc`, {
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

test('rides: the request moves to the next driver when the nearest one rejects', async () => {
  const a = await loginUser('+966556200001', 'أ');
  const b = await loginUser('+966556200002', 'ب');
  const customer = await loginUser('+966556200003', 'عميل 2');
  for (const d of [a, b]) {
    const docs = {};
    for (const k of ['car_photo', 'istimara', 'license', 'id_photo']) docs[k] = await uploadPrivate(d.token);
    await call('POST', '/api/partner/apply', { type: 'driver', businessName: 'سائق', docs, vehicle: { kind: 'pickup', plate: '1' } }, d.token);
    await call('PATCH', `/api/admin/partners/${d.userId}`, { status: 'approved' }, owner);
  }
  await call('POST', '/api/partner/online', { online: true, lat: 21.5001, lng: 39.2001 }, a.token);
  await call('POST', '/api/partner/online', { online: true, lat: 21.53, lng: 39.23 }, b.token);
  await call('POST', '/api/requests/shipping', { id: 'ride-2', vehicle: 'pickup', pickup: { lat: 21.5, lng: 39.2 }, dropoff: { lat: 21.6, lng: 39.3 } }, customer.token);
  const aJobs = await call('GET', '/api/partner/jobs', undefined, a.token);
  assert.ok(aJobs.data.available.some((j) => j.id === 'ride-2'));
  await call('POST', '/api/partner/jobs/ride-2/reject', {}, a.token);
  const bJobs = (await call('GET', '/api/partner/jobs', undefined, b.token)).data;
  assert.ok(bJobs.available.some((j) => j.id === 'ride-2' && j.offeredToMe));
  // بعد رفض الجميع يصبح متاحاً لكل السائقين القريبين.
  await call('POST', '/api/partner/jobs/ride-2/reject', {}, b.token);
  const { store } = require('../server');
  assert.equal(store.shippingRequests['ride-2'].dispatch.mode, 'broadcast');
});
