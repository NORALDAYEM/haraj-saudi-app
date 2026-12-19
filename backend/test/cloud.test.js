const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-cloud-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'cloud-test-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY', 'E2_ENDPOINT']) delete process.env[k];

const { app } = require('../server');
const storage = require('../storage');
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

test('cloud storage: new media go to the bucket and stream back with ranges', async () => {
  const owner = (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;
  // بدون مفاتيح: الاختبار يرفض بوضوح.
  assert.equal((await call('POST', '/api/admin/keys/test-storage', {}, owner)).data.code, 'STORAGE_NOT_CONFIGURED');
  const keysView = await call('GET', '/api/admin/keys', undefined, owner);
  assert.ok(keysView.data.groups.some((g) => g.id === 'storage'));

  // مخزن وهمي بدل iDrive e2 الحقيقي.
  const bucket = new Map();
  storage.setObjectStore(() => ({
    name: 'e2:test',
    async put(key, body) {
      bucket.set(key, Buffer.from(body));
    },
    async get(key, range) {
      const b = bucket.get(key);
      if (!b) return null;
      const m = /^bytes=(\d+)-(\d+)$/.exec(range || '');
      if (m) {
        const part = b.subarray(Number(m[1]), Number(m[2]) + 1);
        return { body: part, contentLength: part.length, contentRange: `bytes ${m[1]}-${m[2]}/${b.length}` };
      }
      return { body: b, contentLength: b.length };
    },
    async del(key) {
      bucket.delete(key);
    },
  }));
  const ok = await call('POST', '/api/admin/keys/test-storage', {}, owner);
  assert.equal(ok.data.ok, true);

  const sent = await call('POST', '/api/auth/otp/send', { phone: '+966554000001' });
  const user = (await call('POST', '/api/auth/otp/verify', { phone: '+966554000001', code: sent.data.devCode, name: 'سحابي' })).data;
  const jpeg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(500, 3)]);
  const up = await (
    await fetch(`${base}/api/uploads`, {
      method: 'POST',
      headers: { 'Content-Type': 'image/jpeg', 'x-app-key': 'app-key', Authorization: `Bearer ${user.token}` },
      body: jpeg,
    })
  ).json();
  assert.ok(bucket.has(`media/${up.id}`), 'stored in the bucket');
  assert.ok(!fs.existsSync(path.join(tmpDir, 'images', `${up.id}.bin`)), 'not stored locally');

  const full = await fetch(`${base}/api/media/${up.id}`);
  assert.equal(full.status, 200);
  assert.equal(full.headers.get('content-type'), 'image/jpeg');
  assert.equal(Buffer.from(await full.arrayBuffer()).length, jpeg.length);
  const part = await fetch(`${base}/api/media/${up.id}`, { headers: { Range: 'bytes=0-9' } });
  assert.equal(part.status, 206);
  assert.equal(part.headers.get('content-range'), `bytes 0-9/${jpeg.length}`);

  const health = await (await fetch(`${base}/health`)).json();
  assert.equal(health.mediaStorage, 'cloud');
  storage.setObjectStore(null);
});
