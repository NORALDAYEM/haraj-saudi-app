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

function fakeBucket() {
  const bucket = new Map();
  return {
    bucket,
    provider: () => ({
      name: 'e2:test2',
      bucket: 'haraj-media-test',
      autoBucket: true,
      async put(key, body) {
        bucket.set(key, Buffer.from(body));
      },
      async get(key) {
        const b = bucket.get(key);
        return b ? { body: b, contentLength: b.length } : null;
      },
      async getBuffer(key) {
        return bucket.get(key) || null;
      },
      async del(key) {
        bucket.delete(key);
      },
      async list(prefix) {
        return [...bucket.keys()].filter((k) => k.startsWith(prefix)).map((k) => ({ key: k, size: bucket.get(k).length, at: null }));
      },
      async presign(key, opts) {
        return `https://cloud.example/${key}?exp=${opts.expiresIn}`;
      },
    }),
  };
}

test('cloud storage: old local media move to the cloud, links keep working; backups and restore', async () => {
  const owner = (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;
  // ملف قديم محفوظ محلياً قبل ربط السحابة.
  storage.setObjectStore(null);
  const sent = await call('POST', '/api/auth/otp/send', { phone: '+966554000002' });
  const user = (await call('POST', '/api/auth/otp/verify', { phone: '+966554000002', code: sent.data.devCode, name: 'قديم' })).data;
  const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.alloc(400, 9)]);
  const up = await (
    await fetch(`${base}/api/uploads`, {
      method: 'POST',
      headers: { 'Content-Type': 'image/png', 'x-app-key': 'app-key', Authorization: `Bearer ${user.token}` },
      body: png,
    })
  ).json();
  assert.ok(fs.existsSync(path.join(tmpDir, 'images', `${up.id}.bin`)), 'stored locally first');
  // بدون مفاتيح: النقل يُرفض بوضوح.
  assert.equal((await call('POST', '/api/admin/storage/migrate', {}, owner)).data.code, 'STORAGE_NOT_CONFIGURED');

  const fake = fakeBucket();
  storage.setObjectStore(fake.provider);
  let st = (await call('GET', '/api/admin/storage', undefined, owner)).data;
  assert.equal(st.configured, true);
  assert.equal(st.bucket, 'haraj-media-test');
  assert.ok(st.counts.local >= 1);

  assert.equal((await call('POST', '/api/admin/storage/migrate', {}, owner)).data.ok, true);
  for (let i = 0; i < 50; i++) {
    st = (await call('GET', '/api/admin/storage', undefined, owner)).data;
    if (!st.migration.migrating) break;
    await new Promise((r) => setTimeout(r, 50));
  }
  assert.equal(st.counts.local, 0);
  assert.ok(st.migration.moved >= 1);
  assert.ok(fake.bucket.has(`media/${up.id}`), 'moved to the bucket');
  assert.ok(!fs.existsSync(path.join(tmpDir, 'images', `${up.id}.bin`)), 'local copy removed after upload');
  // الاستدعاء المباشر: تحويل لرابط موقّع من التخزين السحابي، والبث عبر السيرفر عند الطلب.
  const direct = await fetch(`${base}/api/media/${up.id}`, { redirect: 'manual' });
  assert.equal(direct.status, 302);
  assert.equal(direct.headers.get('location'), `https://cloud.example/media/${up.id}?exp=21600`);
  // طلب يحمل مفتاح دخول لا يُحوَّل (حتى لا يُرسل المفتاح للتخزين السحابي).
  const withAuth = await fetch(`${base}/api/media/${up.id}`, { redirect: 'manual', headers: { Authorization: `Bearer ${user.token}` } });
  assert.equal(withAuth.status, 200);
  const img = await fetch(`${base}/api/media/${up.id}?proxy=1`);
  assert.equal(img.status, 200);
  assert.equal(Buffer.from(await img.arrayBuffer()).length, png.length);

  // النسخ الاحتياطي.
  const b = await call('POST', '/api/admin/storage/backup', {}, owner);
  assert.equal(b.data.ok, true);
  assert.ok(fake.bucket.has('backups/latest.json.gz'));
  st = (await call('GET', '/api/admin/storage', undefined, owner)).data;
  assert.equal(st.backups.length, 1);
  const restored = await storage.readLatestBackup();
  assert.ok(restored.users[user.userId], 'backup holds the users');

  // مستخدم عادي لا يصل لإدارة التخزين.
  assert.equal((await call('GET', '/api/admin/storage', undefined, user.token)).status, 401);
  storage.setObjectStore(null);
});

test('cloud config: bucket is optional and the region comes from the endpoint', () => {
  const { cloudConfig } = require('../cloud');
  const keys = (m) => ({ get: (k) => m[k] || '' });
  const base = { 'e2.endpoint': 's3.us-west-4.idrivee2.com', 'e2.accessKeyId': 'EXAMPLEKEY123456', 'e2.secretAccessKey': 'x'.repeat(30) };
  const c = cloudConfig(keys(base));
  assert.equal(c.endpoint, 'https://s3.us-west-4.idrivee2.com');
  assert.equal(c.region, 'us-west-4');
  assert.equal(c.autoBucket, true);
  assert.match(c.bucket, /^haraj-media-[a-f0-9]{10}$/);
  assert.equal(cloudConfig(keys(base)).bucket, c.bucket, 'stable name across restarts');
  const named = cloudConfig(keys({ ...base, 'e2.bucket': 'my-bucket', 'e2.region': 'eu-central-1' }));
  assert.equal(named.bucket, 'my-bucket');
  assert.equal(named.autoBucket, false);
  assert.equal(named.region, 'eu-central-1');
  assert.equal(cloudConfig(keys({ 'e2.endpoint': 's3.us-west-4.idrivee2.com' })), null);
});
