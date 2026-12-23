const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-jobs-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'jobs-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY']) delete process.env[k];

const { app } = require('../server');
const { build } = require('../scripts/build_messages');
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

test('business signup purpose rejects registered numbers with an Arabic hint', async () => {
  await loginUser('+966557700071', 'مسجل');
  const r = await call('POST', '/api/auth/otp/send', { phone: '+966557700071', purpose: 'business' });
  assert.equal(r.status, 409);
  assert.equal(r.data.code, 'ACCOUNT_EXISTS');
  assert.match(r.data.error, /ملفك الشخصي/);
  const fresh = await call('POST', '/api/auth/otp/send', { phone: '+966557700072', purpose: 'business' });
  assert.equal(fresh.status, 200);
});

const JOB = {
  title: 'مندوب مبيعات',
  company: 'مؤسسة النور',
  description: 'نبحث عن مندوب مبيعات نشيط في الرياض براتب ثابت وعمولة.',
  category: 'sales',
  type: 'full',
  experience: 'junior',
  city: 'الرياض',
  salaryMin: 4000,
  salaryMax: 6000,
  requirements: ['رخصة قيادة', 'إجادة التواصل'],
};

test('jobs: post, search, apply once, manage applicants and admin moderation', async () => {
  const boss = await loginUser('+966557700001', 'صاحب عمل');
  const seeker = await loginUser('+966557700002', 'باحث');
  // التحقق من المدخلات.
  assert.equal((await call('POST', '/api/jobs', { ...JOB, title: 'ا' }, boss.token)).status, 400);
  assert.equal((await call('POST', '/api/jobs', { ...JOB, salaryMin: 9000 }, boss.token)).status, 400);
  const created = await call('POST', '/api/jobs', JOB, boss.token);
  assert.equal(created.status, 201);
  const id = created.data.job.id;
  assert.equal(created.data.job.typeLabel, 'دوام كامل');

  const list = (await call('GET', '/api/jobs?q=مبيعات&category=sales', undefined, seeker.token)).data;
  assert.equal(list.jobs.length, 1);
  assert.equal(list.jobs[0].applied, null);
  assert.equal((await call('GET', '/api/jobs?category=tech')).data.jobs.length, 0);

  // لا يتقدم على وظيفته، ولا يتقدم الباحث مرتين.
  assert.equal((await call('POST', `/api/jobs/${id}/apply`, { message: 'أنا صاحب الوظيفة' }, boss.token)).status, 400);
  assert.equal((await call('POST', `/api/jobs/${id}/apply`, { message: 'قصير' }, seeker.token)).status, 400);
  const ap = await call('POST', `/api/jobs/${id}/apply`, { message: 'لدي خبرة سنتين في المبيعات الميدانية.' }, seeker.token);
  assert.equal(ap.status, 201);
  assert.equal((await call('POST', `/api/jobs/${id}/apply`, { message: 'مرة ثانية للتأكد من المنع' }, seeker.token)).data.code, 'ALREADY_APPLIED');

  // صاحب العمل يرى المتقدم ورقمه ويغيّر الحالة ← إشعار للمتقدم.
  assert.equal((await call('GET', `/api/jobs/${id}/applications`, undefined, seeker.token)).status, 404);
  const apps = (await call('GET', `/api/jobs/${id}/applications`, undefined, boss.token)).data.applications;
  assert.equal(apps.length, 1);
  assert.equal(apps[0].applicant.phone, '+966557700002');
  assert.equal((await call('PATCH', `/api/job-applications/${apps[0].id}`, { status: 'accepted' }, boss.token)).status, 200);
  const mine = (await call('GET', '/api/me/applications', undefined, seeker.token)).data.applications;
  assert.equal(mine[0].status, 'accepted');
  const notes = (await call('GET', '/api/notifications', undefined, seeker.token)).data;
  assert.ok((notes.notifications || notes.items || []).some((n) => n.kind === 'job'));

  // الإدارة تخفي الوظيفة فتختفي من القائمة العامة ولا يعيد صاحبها تفعيلها.
  const adm = (await call('GET', '/api/admin/jobs', undefined, owner)).data;
  assert.equal(adm.stats.active, 1);
  assert.equal((await call('PATCH', `/api/admin/jobs/${id}`, { status: 'hidden' }, owner)).status, 200);
  assert.equal((await call('GET', '/api/jobs')).data.jobs.length, 0);
  assert.equal((await call('PATCH', `/api/jobs/${id}`, { status: 'active' }, boss.token)).status, 403);

  // إيقاف القسم من الإدارة.
  assert.equal((await call('PUT', '/api/admin/app-config', { enableJobs: false }, owner)).status, 200);
  assert.equal((await call('GET', '/api/jobs')).data.code, 'FEATURE_DISABLED');
  assert.equal((await call('POST', '/api/jobs', JOB, boss.token)).status, 403);
  await call('PUT', '/api/admin/app-config', { enableJobs: true }, owner);
});

test('feature switches block pokes and friend requests', async () => {
  const a = await loginUser('+966557700011', 'أ');
  const b = await loginUser('+966557700012', 'ب');
  await call('PUT', '/api/admin/app-config', { enablePokes: false, enableFriendRequests: false }, owner);
  assert.equal((await call('POST', `/api/users/${b.userId}/poke`, {}, a.token)).data.code, 'FEATURE_DISABLED');
  assert.equal((await call('POST', `/api/users/${b.userId}/friend`, {}, a.token)).data.code, 'FEATURE_DISABLED');
  await call('PUT', '/api/admin/app-config', { enablePokes: true, enableFriendRequests: true }, owner);
  assert.equal((await call('POST', `/api/users/${b.userId}/poke`, {}, a.token)).status, 200);
  const cfg = (await call('GET', '/api/config')).data.appConfig;
  assert.equal(cfg.enableJobs, true);
  assert.equal(cfg.jobExpiryDays, 30);
});

test('popup messages: catalog in sync, override, mute and settings published', async () => {
  const committed = JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'messages_catalog.json'), 'utf8'));
  assert.deepEqual(committed, build(), 'run: node scripts/build_messages.js');
  const r = (await call('GET', '/api/admin/messages', undefined, owner)).data;
  assert.ok(r.messages.length > 20);
  const [m1, m2] = r.messages;
  const put = await call(
    'PUT',
    '/api/admin/messages',
    { overrides: { [m1.id]: 'نص جديد من الإدارة' }, muted: { [m2.id]: true }, settings: { position: 'top', durationSec: 5 } },
    owner,
  );
  assert.equal(put.status, 200);
  assert.equal((await call('PUT', '/api/admin/messages', { settings: { durationSec: 99 } }, owner)).status, 400);
  const pub = (await call('GET', '/api/config')).data.messages;
  assert.equal(pub.replace[m1.text], 'نص جديد من الإدارة');
  assert.ok(pub.muted.includes(m2.text));
  assert.equal(pub.settings.position, 'top');
  assert.equal(pub.settings.durationSec, 5);
  // المستخدم العادي لا يصل للوحة الرسائل.
  const u = await loginUser('+966557700021', 'عادي');
  assert.equal((await call('GET', '/api/admin/messages', undefined, u.token)).status, 401);
  await call('PUT', '/api/admin/messages', { resetAll: true }, owner);
  assert.deepEqual((await call('GET', '/api/config')).data.messages.replace, {});
});

test('rides: rating the driver after delivery, once', async () => {
  const driver = await loginUser('+966557700031', 'سائق');
  const rider = await loginUser('+966557700032', 'راكب');
  const docs = {};
  for (const k of ['car_photo', 'istimara', 'license', 'id_photo']) docs[k] = await upload(driver.token, 'kyc');
  await call('POST', '/api/partner/apply', { type: 'driver', businessName: 'كابتن', docs, vehicle: { kind: 'sedan', plate: '1234', model: 'كامري', color: 'أبيض' } }, driver.token);
  await call('PATCH', `/api/admin/partners/${driver.userId}`, { status: 'approved' }, owner);
  await call('POST', '/api/partner/online', { online: true, lat: 24.7, lng: 46.7 }, driver.token);
  const r = await call('POST', '/api/requests/shipping', { id: 'ride-1', service: 'ride', vehicle: 'sedan', pickup: { lat: 24.7, lng: 46.7 }, dropoff: { lat: 24.75, lng: 46.75 } }, rider.token);
  assert.equal(r.status, 200);
  assert.equal((await call('POST', '/api/requests/shipping/ride-1/rate', { stars: 5 }, rider.token)).status, 409);
  await call('POST', '/api/partner/jobs/ride-1/accept', {}, driver.token);
  let t = (await call('GET', '/api/requests/shipping/ride-1/track', undefined, rider.token)).data;
  assert.equal(t.cancelable, true);
  assert.equal(t.vehicle.plate, '1234');
  assert.equal(t.driverRating.count, 0);
  await call('POST', '/api/partner/jobs/ride-1/status', { status: 'onTheWay', code: t.pickupCode }, driver.token);
  // بعد بدء الرحلة لا إلغاء.
  assert.equal((await call('POST', '/api/requests/shipping/ride-1/cancel', {}, rider.token)).status, 409);
  await call('POST', '/api/partner/jobs/ride-1/status', { status: 'delivered', code: t.deliveryCode }, driver.token);
  assert.equal((await call('POST', '/api/requests/shipping/ride-1/rate', { stars: 9 }, rider.token)).status, 400);
  const rate = await call('POST', '/api/requests/shipping/ride-1/rate', { stars: 4, comment: 'سائق محترم' }, rider.token);
  assert.equal(rate.status, 200);
  assert.deepEqual(rate.data.driverRating, { avg: 4, count: 1 });
  assert.equal((await call('POST', '/api/requests/shipping/ride-1/rate', { stars: 5 }, rider.token)).data.code, 'ALREADY_RATED');
  t = (await call('GET', '/api/requests/shipping/ride-1/track', undefined, rider.token)).data;
  assert.equal(t.rated, true);
  const jobs = (await call('GET', '/api/partner/jobs', undefined, driver.token)).data;
  assert.equal(jobs.rating.avg, 4);
});
