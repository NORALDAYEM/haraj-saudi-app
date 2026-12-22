const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-jobpromo-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'jobs-secret';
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

test('jobs: seeker ads, coin featuring and bumping to the top, contact through the ad', async () => {
  const seeker = await loginUser('+966557700801', 'باحث نشيط');
  const boss = await loginUser('+966557700802', 'صاحب مؤسسة');
  const stranger = await loginUser('+966557700803', 'صاحب عمل آخر');
  const meta = (await call('GET', '/api/jobs/meta')).data;
  assert.equal(meta.kinds.seeker, 'باحث عن عمل');
  assert.equal(meta.seekerPostCostCoins, 5);
  assert.equal(meta.featureCostCoins, 30);
  assert.equal(meta.bumpCostCoins, 5);

  const ad = await call(
    'POST',
    '/api/jobs',
    { kind: 'seeker', title: 'محاسب يبحث عن عمل', description: 'خبرة 3 سنوات في المحاسبة وإعداد القوائم المالية والضرائب.', category: 'accounting', city: 'الرياض', salaryMin: 5000 },
    seeker.token,
  );
  assert.equal(ad.status, 201);
  assert.equal(ad.data.job.kind, 'seeker');
  assert.equal(ad.data.job.company, 'باحث عن عمل');
  assert.equal(ad.data.balance, 45, 'seeker post costs 5 coins');
  const seekers = (await call('GET', '/api/jobs?kind=seeker')).data.jobs;
  assert.ok(seekers.some((j) => j.id === ad.data.job.id));
  assert.ok(!(await call('GET', '/api/jobs')).data.jobs.some((j) => j.id === ad.data.job.id), 'seeker ads are not in job offers');
  assert.equal((await call('POST', `/api/jobs/${ad.data.job.id}/apply`, { message: 'أرغب بالتقديم على هذا' }, boss.token)).status, 400);

  // التواصل مع صاحب الإعلان دون صداقة، وبدون إعلان يبقى ممنوعاً.
  assert.equal((await call('POST', '/api/chats/direct', { userId: seeker.userId }, stranger.token)).data.code, 'NOT_FRIENDS');
  const chat = await call('POST', '/api/chats/direct', { userId: seeker.userId, jobId: ad.data.job.id, text: 'مرحباً، لدينا وظيفة مناسبة' }, stranger.token);
  assert.equal(chat.status, 200);

  // وظيفتان من صاحب العمل: الرفع لأعلى يعيد الأقدم لأول القائمة، والتمييز يقدّمها على الجميع.
  const JOBAD = { title: 'كاشير محل', company: 'سوبرماركت الحي', description: 'مطلوب كاشير بدوام كامل في الرياض مع خبرة بسيطة.', category: 'sales', type: 'full', city: 'الرياض' };
  const first = (await call('POST', '/api/jobs', JOBAD, boss.token)).data.job;
  await new Promise((r) => setTimeout(r, 5));
  const second = (await call('POST', '/api/jobs', { ...JOBAD, title: 'مشرف مبيعات' }, boss.token)).data.job;
  let list = (await call('GET', '/api/jobs?category=sales&q=الحي')).data.jobs;
  assert.equal(list[0].id, second.id);
  assert.equal((await call('POST', `/api/jobs/${first.id}/bump`, {}, stranger.token)).status, 404, 'only the owner can bump');
  const bumped = await call('POST', `/api/jobs/${first.id}/bump`, {}, boss.token);
  assert.equal(bumped.status, 200);
  assert.equal(bumped.data.balance, 45);
  list = (await call('GET', '/api/jobs?category=sales&q=الحي')).data.jobs;
  assert.equal(list[0].id, first.id, 'bumped job is first');
  const feat = await call('POST', `/api/jobs/${second.id}/feature`, {}, boss.token);
  assert.equal(feat.status, 200);
  assert.equal(feat.data.job.featured, true);
  assert.ok(feat.data.job.featuredUntil);
  assert.equal(feat.data.balance, 15);
  list = (await call('GET', '/api/jobs?category=sales&q=الحي')).data.jobs;
  assert.equal(list[0].id, second.id, 'featured job is first');

  // الأسعار من الإدارة، والرصيد غير الكافي يرجع رمزاً واضحاً.
  assert.equal((await call('PUT', '/api/admin/config', { pricingRules: { jobFeatureCostCoins: 900, jobBumpCostCoins: 7 } }, owner)).status, 200);
  const poor = await call('POST', `/api/jobs/${first.id}/feature`, {}, boss.token);
  assert.equal(poor.status, 402);
  assert.equal(poor.data.code, 'INSUFFICIENT_COINS');
  assert.equal(poor.data.needed, 900);
  assert.equal((await call('GET', '/api/jobs/meta')).data.bumpCostCoins, 7);
  await call('PUT', '/api/admin/config', { pricingRules: { jobFeatureCostCoins: 30, jobBumpCostCoins: 5 } }, owner);
  const admin = (await call('GET', '/api/admin/jobs?kind=seeker', undefined, owner)).data;
  assert.ok(admin.jobs.every((j) => j.kind === 'seeker'));
  assert.ok(admin.stats.seekers >= 1);
});
