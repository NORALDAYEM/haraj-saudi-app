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

test('restore: preview first, owner with password only, current state saved, empty copies never replace the last good one', async () => {
  const { store } = require('../server');
  const { createKeyStore } = require('../keys');
  const login = (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data;
  const owner = login.token;
  const fake = fakeBucket();
  storage.setObjectStore(fake.provider);
  const zlib = require('zlib');
  const read = (k) => JSON.parse(zlib.gunzipSync(fake.bucket.get(k)).toString());
  store.users['u-keep'] = { userId: 'u-keep', name: 'محفوظ', createdAt: new Date().toISOString() };
  const ks = createKeyStore(store, 'cloud-test-secret');
  ks.set('textbee.apiKey', 'fake-key-0000000000');
  store.integrations.keys['github.token'] = 'v1:AAAA:BBBB:CCCC';
  const key = (await call('POST', '/api/admin/storage/backup', {}, owner)).data.backup.key;
  // الخادم بدأ فارغاً: نسخته لا تحل محل آخر نسخة سليمة.
  const users = { ...store.users };
  for (const k of Object.keys(store.users)) delete store.users[k];
  delete store.integrations.keys['textbee.apiKey'];
  await new Promise((r) => setTimeout(r, 5));
  const empty = (await call('POST', '/api/admin/storage/backup', {}, owner)).data.backup.key;
  assert.ok(read('backups/latest.json.gz').users['u-keep']);

  const info = (await call('GET', `/api/admin/storage/backup-info?key=${encodeURIComponent(key)}`, undefined, owner)).data.info;
  assert.equal(info.users, Object.keys(users).length);
  assert.equal(info.current.users, 0);
  assert.equal(info.keys - info.readableKeys, 1);
  assert.ok(!JSON.stringify(info).includes('fake-key'));
  assert.equal((await call('GET', '/api/admin/storage/backup-info?key=media/x', undefined, owner)).status, 400);
  assert.equal((await call('POST', '/api/admin/storage/restore', { key })).status, 401);
  // دخول أقدم من 5 دقائق يحتاج تأكيد كلمة المرور.
  const real = Date.now;
  Date.now = () => real() + 6 * 60 * 1000;
  try {
    assert.equal((await call('POST', '/api/admin/storage/restore', { key }, owner)).status, 428);
  } finally {
    Date.now = real;
  }
  const re = (await call('POST', '/api/admin/reauth', { password: 'S3cure!pass' }, owner)).data;
  const restore = async (body, token = owner, reauth = re.reauthToken) => {
    const r = await fetch(`${base}/api/admin/storage/restore`, { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}`, 'x-admin-reauth': reauth || '' }, body: JSON.stringify(body) });
    return { status: r.status, data: await r.json() };
  };
  assert.equal((await restore({ key: empty })).data.code, 'EMPTY_BACKUP');
  // مشرف يملك صلاحية النسخ وليس مالكاً.
  const made = await fetch(`${base}/api/admin/admins`, { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${owner}`, 'x-admin-reauth': re.reauthToken }, body: JSON.stringify({ username: 'copier', password: 'C0pier!pass9', role: 'custom', permissions: ['storage.view', 'storage.backup'] }) });
  assert.equal(made.status, 200, await made.text());
  const copier = (await call('POST', '/api/admin/login', { username: 'copier', password: 'C0pier!pass9' })).data.token;
  assert.equal((await restore({ key }, copier, '')).status, 403);
  assert.equal((await call('GET', `/api/admin/storage/backup-info?key=${encodeURIComponent(key)}`, undefined, copier)).status, 403);

  const done = await restore({ key });
  assert.equal(done.status, 200, JSON.stringify(done.data));
  assert.ok(store.users['u-keep']);
  assert.ok(fake.bucket.has(done.data.result.safety), 'the replaced state is kept');
  assert.deepEqual(done.data.result.lostKeys, ['github.token']);
  assert.equal(createKeyStore(store, 'cloud-test-secret').get('textbee.apiKey'), 'fake-key-0000000000');
  assert.ok(!('_media' in store));
  assert.equal((await call('GET', '/api/admin/storage', undefined, owner)).status, 200, 'the owner stays signed in');
  assert.ok(store.auditLog.some((a) => a.action === 'storage.restore'));
  storage.setObjectStore(null);
});

test('restore: identity papers and CVs stay private when links are rebuilt from an old copy', () => {
  const u = (c) => `https://x.example/api/media/${c.repeat(32)}`;
  const m = new Map(storage.mediaIn({
    listings: { L: { images: [u('a'), u('b')] } }, kyc: { 'u-1': { documentUrl: u('b') } }, partners: { 'u-2': { docs: { id_photo: u('c') } } },
    cvs: { 'u-3': [{ fileUrl: u('d') }] }, jobApplications: { A1: { userId: 'u-3', cvUrl: u('d') } }, chats: { t: { messages: [{ attachment: { url: u('b') } }] } },
  }).map((x) => [x.id[0], x.owner]));
  assert.deepEqual(Object.fromEntries(m), { a: 'restored', b: 'kyc:u-1', c: 'kyc:u-2', d: 'cv:u-3' });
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

test('scheduled backups upload only what changed, permanent ones never change, and sections restore on their own', async () => {
  const { store } = require('../server');
  const plan = require('../backups');
  const login = (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data;
  const owner = login.token;
  assert.equal((await call('POST', '/api/admin/backups/run', {}, owner)).data.code, 'STORAGE_NOT_CONFIGURED');
  const fake = fakeBucket();
  storage.setObjectStore(fake.provider);
  const keysOf = (p) => [...fake.bucket.keys()].filter((k) => k.startsWith(`backups/${p}`));
  store.users['u-bk'] = { userId: 'u-bk', name: 'نسخة' };
  store.listings.LBK = { id: 'LBK', ownerId: 'u-bk', title: 'قبل' };

  assert.equal((await call('GET', '/api/admin/backups')).status, 401);
  assert.equal((await call('PUT', '/api/admin/backups/plan', { enabled: true, mode: 'time', hours: 6, time: '25:00', days: [1], groups: ['market'], keep: 3 }, owner)).status, 400);
  assert.equal((await call('PUT', '/api/admin/backups/plan', { enabled: true, mode: 'time', hours: 6, time: '03:00', days: [1], groups: ['nope'], keep: 3 }, owner)).status, 400);
  const set = await call('PUT', '/api/admin/backups/plan', { enabled: true, mode: 'time', hours: 6, time: '03:00', days: [0, 1, 2, 3, 4, 5, 6], groups: ['accounts', 'market'], keep: 2 }, owner);
  assert.deepEqual(set.data.plan.groups, ['accounts', 'market']);

  const run = async () => (await call('POST', '/api/admin/backups/run', {}, owner)).data.result;
  const first = await run();
  assert.ok(first.changed.includes('listings') && first.changed.includes('grants') && !first.changed.includes('admins'));
  const count = fake.bucket.size;
  // ترتيب المفاتيح يتغير بعد إعادة التشغيل مع JSONB، وليس تغييراً.
  store.listings.LBK = { title: 'قبل', ownerId: 'u-bk', id: 'LBK' };
  await new Promise((r) => setTimeout(r, 5));
  assert.equal((await run()).same, true);
  assert.equal(fake.bucket.size, count, 'nothing new when nothing changed');

  const kept = (await call('POST', '/api/admin/backups/permanent', { name: 'قبل العيد', groups: ['market'] }, owner)).data.backup;
  const frozen = Buffer.from(fake.bucket.get(kept.key));
  assert.equal((await call('POST', '/api/admin/backups/permanent', { name: ' ', groups: ['market'] }, owner)).status, 400);
  for (const title of ['أول', 'ثان', 'ثالث']) {
    store.listings.LBK.title = title;
    await new Promise((r) => setTimeout(r, 5));
    assert.deepEqual((await run()).changed, ['listings']);
  }
  assert.equal(keysOf('auto-').length, 2, 'only the newest points are kept');
  assert.equal(keysOf('parts/listings-').length, 2, 'parts nobody needs are removed');
  assert.equal(keysOf('parts/users-').length, 1);
  assert.ok(frozen.equals(fake.bucket.get(kept.key)));
  const view = (await call('GET', '/api/admin/backups', undefined, owner)).data;
  assert.equal(view.permanent[0].name, 'قبل العيد');
  assert.equal(view.points.length, 2);

  // استرداد الإعلانات وحدها: ما أُضيف للمستخدمين بعد النسخة يبقى.
  store.users['u-new'] = { userId: 'u-new', name: 'جديد' };
  const restore = (body) => call('POST', '/api/admin/storage/restore', body, owner);
  assert.equal((await restore({ key: view.points[1].key, groups: [] })).status, 400);
  assert.equal((await restore({ key: view.points[1].key, groups: ['chats'] })).status, 409);
  assert.equal((await restore({ key: view.points[1].key, groups: ['market'] })).status, 200);
  assert.equal(store.listings.LBK.title, 'ثان');
  assert.ok(store.users['u-new']);
  assert.equal((await restore({ key: kept.key })).status, 200);
  assert.equal(store.listings.LBK.title, 'قبل');
  assert.ok(store.users['u-new'] && Object.keys(store.admins).length);
  // ملف ناقص يوقف الاسترداد قبل أي تغيير.
  fake.bucket.delete(keysOf('parts/users-')[0]);
  assert.equal((await restore({ key: view.points[0].key })).status, 502);
  assert.equal(store.listings.LBK.title, 'قبل');

  assert.equal((await call('DELETE', `/api/admin/backups/permanent?key=${encodeURIComponent(view.points[0].key)}`, undefined, owner)).status, 400);
  assert.equal((await call('DELETE', `/api/admin/backups/permanent?key=${encodeURIComponent(kept.key)}`, undefined, owner)).status, 200);
  assert.equal(keysOf('keep-').length, 0);

  assert.equal((await call('POST', '/api/admin/admins', { username: 'copier2', password: 'C0pier!pass9', role: 'custom', permissions: ['storage.backup'] }, owner)).status, 200);
  const copier = await fetch(`${base}/api/admin/login`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ username: 'copier2', password: 'C0pier!pass9' }) }).then((r) => r.json());
  assert.equal((await call('GET', '/api/admin/backups', undefined, copier.token)).status, 200);
  assert.equal((await call('DELETE', `/api/admin/backups/permanent?key=${encodeURIComponent(kept.key)}`, undefined, copier.token)).status, 403);
  storage.setObjectStore(null);

  // الموعد بتوقيت السعودية: 03:00 = 00:00 UTC. والموعد الفائت أثناء توقف الخادم يُنفذ عند عودته.
  const p = plan.normalizePlan({ mode: 'time', time: '03:00', days: [5], groups: plan.ALL });
  const fri = Date.UTC(2026, 11, 25);
  assert.equal(plan.isDue(p, fri - 3 * 864e5, fri - 1000), false);
  assert.equal(plan.isDue(p, fri - 3 * 864e5, fri + 9 * 36e5), true);
  assert.equal(plan.isDue(p, fri + 1000, fri + 9 * 36e5), false);
  assert.equal(plan.nextAt(p, fri + 1000, fri + 9 * 36e5), fri + 7 * 864e5);
  assert.equal(plan.isDue({ ...p, enabled: false }, 0, fri + 1), false);
});
