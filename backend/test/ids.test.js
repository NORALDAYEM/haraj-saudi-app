const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-ids-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'ids-test-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY']) delete process.env[k];

const { app, store } = require('../server');
const { classify, scoreOf } = require('../ids');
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

test('ids: tiers by pattern', () => {
  // الأقصر والأكثر تكراراً أفخم.
  assert.equal(classify('55555'), 'legend');
  assert.equal(classify('55557'), 'legend');
  assert.equal(classify('12321'), 'royal');
  assert.equal(classify('55517'), 'diamond');
  assert.equal(classify('58391'), 'gold');
  assert.equal(classify('777777'), 'legend');
  assert.equal(classify('123123'), 'royal');
  assert.equal(classify('77777777'), 'diamond');
  assert.ok(scoreOf('55555') > scoreOf('55557') && scoreOf('55557') > scoreOf('55517') && scoreOf('55517') > scoreOf('58391'));
  for (const d of ['3333333', '5555512']) assert.ok(scoreOf(d.slice(0, 5)) > scoreOf(d), 'fewer digits rank higher');
  assert.equal(classify('48213579'), null);
  assert.equal(classify('12'), null);
});

test('ids: every user gets a stable 8-digit id; premium ids are bought, shown with role colors and expire', async () => {
  const a = await loginUser('+966557400001', 'صاحب الرقم');
  const b = await loginUser('+966557400002', 'منافس');
  const me = (await call('GET', '/api/ids/me', undefined, a.token)).data.id;
  assert.match(me.id, /^\d{8}$/);
  assert.equal(me.role, 'user');
  assert.equal(classify(me.id), null, 'regular ids are never premium patterns');
  // نفس الرقم بعد إعادة الدخول بنفس الجوال.
  const again = await loginUser('+966557400001', 'صاحب الرقم');
  assert.equal((await call('GET', '/api/ids/me', undefined, again.token)).data.id.id, me.id);

  const shop = (await call('GET', '/api/ids/store?tier=royal')).data;
  assert.ok(shop.items.length > 20);
  assert.ok(shop.totalPatterns > 5000);
  const pick = shop.items[0];
  let r = await call('POST', '/api/ids/buy', { id: pick.id }, a.token);
  assert.equal(r.status, 402, 'needs coins');
  await call('POST', '/api/admin/grants', { userId: a.userId, coins: 50000, reason: 't' }, owner);
  await call('POST', '/api/admin/grants', { userId: b.userId, coins: 50000, reason: 't' }, owner);
  r = await call('POST', '/api/ids/buy', { id: pick.id }, a.token);
  assert.equal(r.status, 200);
  assert.equal(r.data.id.id, pick.id);
  assert.equal(r.data.id.premium, true);
  // الرقم القديم تُرك ويُعطى لأول مستخدم جديد، ولا عودة إليه.
  assert.equal((await call('POST', '/api/ids/use-base', {}, a.token)).data.code, 'ID_LOCKED');
  const newcomer = await loginUser('+966557400009', 'جديد');
  assert.equal((await call('GET', '/api/ids/me', undefined, newcomer.token)).data.id.id, me.id);
  // محجوز الآن.
  r = await call('POST', '/api/ids/buy', { id: pick.id }, b.token);
  assert.equal(r.data.code, 'ID_TAKEN');
  assert.ok(!(await call('GET', `/api/ids/store?q=${pick.id}`)).data.items.some((x) => x.id === pick.id));
  // يظهر في الملف العام، والبحث بالرقم يعيد صاحبه.
  const prof = (await call('GET', `/api/users/${a.userId}`)).data;
  assert.equal((prof.profile || prof).pid.id, pick.id);
  assert.equal((await call('GET', `/api/ids/lookup/${pick.id}`)).data.userId, a.userId);
  // رقم محجوز للإداريين غير معروض للبيع.
  r = await call('POST', '/api/ids/buy', { id: '777' }, b.token);
  assert.equal(r.data.code, 'ID_NOT_FOR_SALE');

  // الإدارة: مدة للفئة، ودور الإدارة بلون مختلف.
  await call('PUT', '/api/admin/ids/settings', { tiers: { gold: { durationDays: 7, price: 100 } } }, owner);
  const gold = (await call('GET', '/api/ids/store?tier=gold')).data.items[0];
  r = await call('POST', '/api/ids/buy', { id: gold.id }, b.token);
  assert.ok(r.data.id.expiresAt);
  r = await call('POST', '/api/admin/ids/assign', { userId: b.userId, id: '7', role: 'admin' }, owner);
  assert.equal(r.data.id.id, '7');
  assert.equal(r.data.id.role, 'admin');
  // الرقم الذهبي السابق عاد للمتجر.
  assert.ok((await call('GET', `/api/ids/store?q=${gold.id}`)).data.items.some((x) => x.id === gold.id));
  // انتهاء المدة يعيد المستخدم لرقمه الأساسي.
  store.users[b.userId].premiumId.expiresAt = new Date(Date.now() - 1000).toISOString();
  const after = (await call('GET', '/api/ids/me', undefined, b.token)).data.id;
  assert.equal(after.premium, false);
  assert.match(after.id, /^\d{8}$/);
});

test('ids: the store never sells admin numbers, and a full custom number shows its status', async () => {
  const u = await loginUser('+966557400021', 'مشتري خاص');
  await call('POST', '/api/admin/grants', { userId: u.userId, coins: 50000, reason: 't' }, owner);
  const home = (await call('GET', '/api/ids/store?home=1')).data;
  assert.deepEqual(home.sections.map((x) => x.tier), ['legend', 'royal', 'diamond', 'gold', 'silver']);
  assert.ok(home.sections.every((x) => x.items.length === 8 && x.items.every((i) => i.id.length >= 5 && !/^(\d)\1+$/.test(i.id))));
  assert.ok((await call('GET', '/api/ids/store?len=6')).data.items.every((x) => x.id.length === 6));
  // القصير والمتشابه كله للإداريين.
  for (const id of ['7', '777', '1234', '77777', '888888']) {
    const r = await call('POST', '/api/ids/buy', { id }, u.token);
    assert.equal(r.data.code, 'ID_NOT_FOR_SALE', id);
  }
  assert.equal((await call('GET', '/api/ids/store?q=77777')).data.pick.status, 'reserved');
  // رقم خاص بلا نمط: بسعر «خاص».
  let pick = (await call('GET', '/api/ids/store?q=48213579')).data.pick;
  assert.equal(pick.status, 'free');
  assert.equal(pick.tier, 'custom');
  const before = (await call('GET', '/api/ids/me', undefined, u.token)).data.balance;
  const r = await call('POST', '/api/ids/buy', { id: '48213579' }, u.token);
  assert.equal(r.status, 200);
  assert.equal(r.data.balance, before - pick.price);
  pick = (await call('GET', '/api/ids/store?q=48213579')).data.pick;
  assert.equal(pick.status, 'taken');
  // الجداول تتغير وحدها بعد الشراء: صاحب الرقم والبيع.
  const { TABLES } = require('../db_schema');
  assert.equal(TABLES.id_numbers.rows(store).find((x) => x.number === '48213579').user_id, u.userId);
  assert.equal(TABLES.premium_ids.rows(store).find((x) => x.number === '48213579').user_id, u.userId);
  assert.equal(TABLES.users.rows(store).find((x) => x.id === u.userId).premium_id, '48213579');
  // الإدارة ترى المحجوز ومن يحمله وتغيّر الحد.
  await call('PUT', '/api/admin/ids/settings', { reserved: ['65656'] }, owner);
  const adm = (await call('GET', '/api/admin/ids', undefined, owner)).data;
  assert.ok(adm.adminNumbers.some((x) => x.id === '77777' && x.why === 'top') && adm.adminNumbers.some((x) => x.id === '65656' && x.why === 'manual'));
  assert.ok(adm.sales.some((x) => x.id === '48213579') && adm.revenue > 0);
  assert.equal(TABLES.id_numbers.rows(store).find((x) => x.number === '65656').reserved, true);
  assert.equal((await call('POST', '/api/ids/buy', { id: '65656' }, u.token)).data.code, 'ID_NOT_FOR_SALE');
  assert.equal((await call('GET', '/api/admin/ids', undefined, u.token)).status, 401);
});

test('ids: emblems are granted automatically by premium spending, never sold', async () => {
  const u = await loginUser('+966557400031', 'صاحب شعار');
  await call('POST', '/api/admin/grants', { userId: u.userId, coins: 90000, reason: 't' }, owner);
  let me = (await call('GET', '/api/ids/me', undefined, u.token)).data;
  assert.equal(me.id.emblem, '', 'coins alone grant nothing');
  assert.equal(me.emblem.next.id, 'silver');
  // حدود مرتبة فقط، ومن الإدارة فقط.
  const emblems = { silver: 200, gold: 1000, diamond: 40000, royal: 50000, legend: 60000 };
  assert.equal((await call('PUT', '/api/admin/ids/settings', { emblems }, u.token)).status, 401);
  assert.equal((await call('PUT', '/api/admin/ids/settings', { emblems: { ...emblems, gold: 100 } }, owner)).status, 400);
  assert.equal((await call('PUT', '/api/admin/ids/settings', { emblems }, owner)).status, 200);
  await call('PUT', '/api/admin/ids/settings', { tiers: { legend: { price: 30000 } } }, owner);
  // رقم خاص رخيص يعطي الفضي فقط، ثم رقم أسطوري لا يعطي شعاراً أسطورياً بل ما يستحقه مجموع الشراء.
  let r = await call('POST', '/api/ids/buy', { id: '48213571' }, u.token);
  assert.equal(r.data.id.emblem, 'silver');
  r = await call('POST', '/api/ids/buy', { id: '90000' }, u.token);
  assert.equal(r.data.id.tier, 'legend');
  assert.equal(r.data.id.emblem, 'gold');
  assert.equal(r.data.emblem.next.need, 40000 - r.data.emblem.spent);
  assert.ok(store.notifications.some((n) => n.audience === u.userId && n.body.includes('ذهبي')));
  assert.equal((await call('GET', `/api/users/${u.userId}`)).data.profile.pid.emblem, 'gold');
  const { TABLES } = require('../db_schema');
  const row = () => TABLES.id_emblems.rows(store).find((x) => x.user_id === u.userId);
  assert.equal(row().emblem, 'gold');
  // استرداد العملات يعيد حساب الشعار.
  const entry = store.grants.filter((g) => g.userId === u.userId && g.type === 'SPEND').pop();
  store.grants.push({ id: 'gtest', type: 'REFUND', userId: u.userId, coins: entry.coins, section: 'ids', refundOf: entry.id, recordedAt: new Date().toISOString() });
  me = (await call('GET', '/api/ids/me', undefined, u.token)).data;
  assert.equal(me.id.emblem, 'silver');
  assert.equal(me.emblem.spent, row().spent);
});

test('purchases: timed decorations expire and appear in my purchases', async () => {
  const u = await loginUser('+966557400003', 'مشتري زينة');
  await call('POST', '/api/admin/grants', { userId: u.userId, coins: 20000, reason: 't' }, owner);
  const shop = (await call('GET', '/api/cosmetics', undefined, u.token)).data;
  const cover = shop.items.find((x) => x.type === 'coverEffect');
  assert.equal(cover.durationDays, 30);
  let r = await call('POST', `/api/cosmetics/${cover.id}/buy`, {}, u.token);
  assert.equal(r.status, 200);
  const firstExp = Date.parse(r.data.expiry[cover.id]);
  assert.ok(firstExp > Date.now() + 29 * 86400000);
  // التجديد يضيف المدة.
  r = await call('POST', `/api/cosmetics/${cover.id}/buy`, {}, u.token);
  assert.ok(Date.parse(r.data.expiry[cover.id]) > firstExp + 29 * 86400000);
  const permanent = shop.items.find((x) => x.durationDays === 0);
  await call('POST', `/api/cosmetics/${permanent.id}/buy`, {}, u.token);
  r = await call('POST', `/api/cosmetics/${permanent.id}/buy`, {}, u.token);
  assert.equal(r.data.code, 'ALREADY_OWNED');
  let mine = (await call('GET', '/api/me/purchases', undefined, u.token)).data;
  const row = mine.items.find((x) => x.id === cover.id);
  assert.ok(row.active && row.daysLeft >= 59 && row.renewable);
  assert.ok(mine.history.length >= 3);
  // بعد الانتهاء لا تظهر في الملف.
  store.cosmetics.expiry[u.userId][cover.id] = new Date(Date.now() - 1000).toISOString();
  mine = (await call('GET', '/api/me/purchases', undefined, u.token)).data;
  assert.equal(mine.items.find((x) => x.id === cover.id).active, false);
  const prof = (await call('GET', '/api/me/profile', undefined, u.token)).data.profile;
  assert.equal(prof.cosmetics.coverEffect, undefined);
  const s = (await call('GET', '/api/cosmetics', undefined, u.token)).data;
  assert.ok(s.expired.includes(cover.id));
  // مسح التأثيرات يرجع البروفايل للافتراضي ولا يغيّر الرقم.
  const pidBefore = (await call('GET', '/api/ids/me', undefined, u.token)).data.id.id;
  await call('POST', '/api/cosmetics/equip', { type: permanent.type, id: permanent.id }, u.token);
  assert.ok((await call('GET', '/api/me/profile', undefined, u.token)).data.profile.cosmetics[permanent.type]);
  assert.equal((await call('POST', '/api/cosmetics/reset', {}, u.token)).status, 200);
  const cleared = (await call('GET', '/api/me/profile', undefined, u.token)).data.profile;
  assert.deepEqual(cleared.cosmetics, {});
  assert.equal(cleared.pid.id, pidBefore);
});
