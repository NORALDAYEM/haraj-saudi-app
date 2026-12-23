const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-partners-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'partners-test-secret';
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

test('driver flow: documents, approval, nearby jobs, wallet-gated accept, offers, delivery', async () => {
  const driver = await loginUser('+966556000001', 'سائق دينا');
  const customer = await loginUser('+966556000002', 'زبون');
  const types = await call('GET', '/api/partner/types');
  assert.ok(types.data.types.driver.docs.istimara);

  const missing = await call('POST', '/api/partner/apply', { type: 'driver', businessName: 'أبو سعد للنقل', vehicle: { plate: 'ا ب ج 1234' } }, driver.token);
  assert.equal(missing.data.code, 'DOCS_REQUIRED');
  const docs = {};
  for (const k of ['car_photo', 'istimara', 'license', 'id_photo']) docs[k] = await uploadPrivate(driver.token);
  const applied = await call('POST', '/api/partner/apply', { type: 'driver', businessName: 'أبو سعد للنقل', docs, vehicle: { kind: 'dyna', plate: 'ا ب ج 1234' } }, driver.token);
  assert.equal(applied.status, 201);
  assert.equal(applied.data.partner.status, 'pending');
  assert.equal((await call('GET', '/api/partner/jobs', undefined, driver.token)).data.code, 'NOT_APPROVED');

  // المستندات خاصة: يراها المسؤول فقط.
  const docUrl = new URL(docs.istimara).pathname;
  assert.equal((await fetch(base + docUrl)).status, 404);
  assert.equal((await fetch(base + docUrl, { headers: { Authorization: `Bearer ${owner}` } })).status, 200);

  const pending = await call('GET', '/api/admin/partners?status=pending', undefined, owner);
  assert.equal(pending.data.partners[0].docLabels.istimara, 'الاستمارة');
  await call('PATCH', `/api/admin/partners/${driver.userId}`, { status: 'approved' }, owner);
  await call('PUT', '/api/admin/app-config', { driverAcceptFeeCoins: 80, driverRadiusKm: 25 }, owner);

  await call('POST', '/api/partner/online', { online: true, lat: 24.71, lng: 46.67 }, driver.token);
  const req1 = await call(
    'POST',
    '/api/requests/shipping',
    { id: 'ship-near-1', vehicle: 'dyna', itemTitle: 'كنب', pickup: { lat: 24.72, lng: 46.68 }, dropoff: { lat: 24.8, lng: 46.7 }, estimatedCost: 150 },
    customer.token,
  );
  assert.equal(req1.status, 200, JSON.stringify(req1.data));
  await call('POST', '/api/requests/shipping', { id: 'ship-far-1', vehicle: 'dyna', pickup: { lat: 21.5, lng: 39.2 }, dropoff: { lat: 21.6, lng: 39.3 }, estimatedCost: 300 }, customer.token);
  const notes = await call('GET', '/api/notifications', undefined, driver.token);
  assert.ok(notes.data.notifications.some((n) => n.kind === 'job' && n.ref === 'ship-near-1'), 'instant job alert');

  const jobs = await call('GET', '/api/partner/jobs', undefined, driver.token);
  assert.deepEqual(jobs.data.available.map((j) => j.id), ['ship-near-1'], 'only nearby jobs');
  assert.equal(jobs.data.available[0].customerPhone, '', 'customer phone hidden before accepting');

  // بدون رصيد لا يقبل.
  const poor = await call('POST', '/api/partner/jobs/ship-near-1/accept', {}, driver.token);
  assert.equal(poor.data.code, 'INSUFFICIENT_COINS');
  await call('POST', '/api/admin/grants', { userId: driver.userId, coins: 100, reason: 'شحن' }, owner);

  const offer = await call('POST', '/api/partner/jobs/ship-near-1/offer', { price: 180 }, driver.token);
  assert.equal(offer.status, 200);
  const accepted = await call('POST', '/api/requests/shipping/ship-near-1/accept-offer', { driverId: driver.userId }, customer.token);
  assert.equal(accepted.status, 200, JSON.stringify(accepted.data));
  assert.equal(accepted.data.request.finalCost, 180);
  const mine = (await call('GET', '/api/partner/jobs', undefined, driver.token)).data;
  assert.equal(mine.mine[0].customerPhone, '+966556000002');
  assert.equal(mine.balance, 50 + 100 - 80, 'accept fee charged (welcome bonus + top-up - fee)');

  assert.equal((await call('POST', '/api/partner/jobs/ship-near-1/status', { status: 'delivered' }, driver.token)).status, 400);
  await call('POST', '/api/partner/online', { lat: 24.725, lng: 46.685, speed: 10, heading: 90 }, driver.token);
  const track = await call('GET', '/api/requests/shipping/ship-near-1/track', undefined, customer.token);
  assert.equal(track.data.driver.lat, 24.725);
  assert.equal(track.data.driver.speedKmh, 36);
  assert.ok(track.data.remainingKm !== null && track.data.etaMinutes >= 1);
  assert.equal(track.data.driverPhone, '+966556000001');
  assert.equal(track.data.track.length, 1);
  assert.equal((await call('GET', '/api/requests/shipping/ship-near-1/track', undefined, driver.token)).status, 404, 'only the customer');
  // نقل البضائع: كود الاستلام عند استلام الطلبية، وكود التسليم عند المستلم، مع صورة في كل مرة.
  const proof = await uploadPrivate(driver.token);
  assert.ok(track.data.pickupCode && track.data.deliveryCode, 'transport deliveries get handover codes');
  const noCode = await call('POST', '/api/partner/jobs/ship-near-1/status', { status: 'onTheWay', photos: [proof] }, driver.token);
  assert.equal(noCode.data.code, 'WRONG_CODE');
  await call('POST', '/api/partner/jobs/ship-near-1/status', { status: 'onTheWay', code: track.data.pickupCode, photos: [proof] }, driver.token);
  const done = await call(
    'POST',
    '/api/partner/jobs/ship-near-1/status',
    { status: 'delivered', code: track.data.deliveryCode, photos: [proof] },
    driver.token,
  );
  assert.equal(done.data.job.status, 'delivered');
});

test('showroom: approval, store page with sections and business listing price', async () => {
  const shop = await loginUser('+966556000010', 'مالك المعرض');
  const docs = {};
  for (const k of ['commercial_register', 'id_photo', 'shop_photo']) docs[k] = await uploadPrivate(shop.token);
  await call('POST', '/api/partner/apply', { type: 'furniture_showroom', businessName: 'معرض الفخامة للأثاث', city: 'الرياض', docs }, shop.token);
  assert.equal((await call('GET', `/api/stores/${shop.userId}`)).status, 404, 'hidden until approved');
  await call('PATCH', `/api/admin/partners/${shop.userId}`, { status: 'approved' }, owner);
  await call('PATCH', '/api/partner/me', { sections: ['كنب', 'غرف نوم'], description: 'أثاث فاخر' }, shop.token);
  await call('PUT', '/api/admin/app-config', { partnerListingCostCoins: 0 }, owner);
  const MEDIA = { images: ['https://c.x/1.jpg', 'https://c.x/2.jpg', 'https://c.x/3.jpg', 'https://c.x/4.jpg'], videoUrl: 'https://c.x/v.mp4' };
  const l = await call(
    'POST',
    '/api/listings',
    { ...MEDIA, title: 'كنب زاوية إيطالي', priceSar: 4500, categoryId: 'furniture', section: 'كنب', location: { lat: 24.7, lng: 46.6, city: 'الرياض' } },
    shop.token,
  );
  assert.equal(l.status, 201, JSON.stringify(l.data));
  assert.equal(l.data.charged, 0);
  assert.equal(l.data.listing.businessName, 'معرض الفخامة للأثاث');
  const st = await call('GET', `/api/stores/${shop.userId}`);
  assert.deepEqual(st.data.store.sections, ['كنب', 'غرف نوم']);
  assert.equal(st.data.listings[0].section, 'كنب');
  const all = await call('GET', '/api/stores?type=furniture_showroom');
  assert.equal(all.data.stores.length, 1);
});

const { PARTNER_TYPES } = require('../partners');

test('account upgrade costs gold coins (set by the admin) and is refunded on rejection', async () => {
  const u = await loginUser('+966559990011', 'تاجر جديد');
  const before = (await call('GET', '/api/wallet', undefined, u.token)).data.balance;
  await call('PUT', '/api/admin/app-config', { partnerUpgradeCostCoins: 30 }, owner);
  const me = await call('GET', '/api/partner/me', undefined, u.token);
  assert.equal(me.data.config.partnerUpgradeCostCoins, 30);
  const img = await uploadPrivate(u.token);
  const docs = {};
  for (const k of Object.keys(PARTNER_TYPES.merchant.docs)) docs[k] = img;
  const applied = await call('POST', '/api/partner/apply', { type: 'merchant', businessName: 'متجر الاختبار', docs }, u.token);
  assert.equal(applied.status, 201, JSON.stringify(applied.data));
  assert.equal((await call('GET', '/api/wallet', undefined, u.token)).data.balance, before - 30);
  await call('PATCH', `/api/admin/partners/${u.userId}`, { status: 'rejected', note: 'مستند غير واضح' }, owner);
  assert.equal((await call('GET', '/api/wallet', undefined, u.token)).data.balance, before);
  await call('PUT', '/api/admin/app-config', { partnerUpgradeCostCoins: 0 }, owner);
});

test('rides: server pricing by km, nearest driver first, counter within limits, cash + commission dues', async () => {
  const jpegDocs = async (u) => {
    const docs = {};
    for (const k of ['car_photo', 'istimara', 'license', 'id_photo']) docs[k] = await uploadPrivate(u.token);
    return docs;
  };
  const near = await loginUser('+966556100001', 'سائق قريب');
  const far = await loginUser('+966556100002', 'سائق أبعد');
  const customer = await loginUser('+966556100003', 'عميل');
  for (const d of [near, far]) {
    await call('POST', '/api/partner/apply', { type: 'driver', businessName: d === near ? 'القريب' : 'البعيد', docs: await jpegDocs(d), vehicle: { kind: 'sedan', plate: 'ر س ت 1' } }, d.token);
    await call('PATCH', `/api/admin/partners/${d.userId}`, { status: 'approved' }, owner);
  }
  await call('PUT', '/api/admin/app-config', { driverAcceptFeeCoins: 0, driverRadiusKm: 50 }, owner);
  await call('PUT', '/api/admin/ride-pricing', { commissionPercent: 10, counterLimitPercent: 20, vehicles: { sedan: { base: 10, perKm: 2, minFare: 15 } } }, owner);
  await call('POST', '/api/partner/online', { online: true, lat: 24.7101, lng: 46.6701 }, near.token);
  await call('POST', '/api/partner/online', { online: true, lat: 24.75, lng: 46.72 }, far.token);

  // التسعير من السيرفر: التطبيق لا يحدد السعر.
  const pickup = { lat: 24.71, lng: 46.67 };
  const dropoff = { lat: 24.8, lng: 46.7 };
  const q = (await call('POST', '/api/rides/quote', { vehicle: 'sedan', pickup, dropoff })).data.quote;
  assert.ok(q.distanceKm > 9 && q.price >= 15);
  assert.equal(q.paymentMethod, 'cash');
  const created = await call('POST', '/api/requests/shipping', { id: 'ride-1', vehicle: 'sedan', itemTitle: 'مشوار', pickup, dropoff, estimatedCost: 1 }, customer.token);
  assert.equal(created.data.request.estimatedCost, q.price, 'client price ignored');

  // يظهر لأقرب سائق فقط.
  const nearJobs = (await call('GET', '/api/partner/jobs', undefined, near.token)).data;
  const farJobs = (await call('GET', '/api/partner/jobs', undefined, far.token)).data;
  assert.equal(nearJobs.available[0].id, 'ride-1');
  assert.equal(nearJobs.available[0].offeredToMe, true);
  assert.ok(!farJobs.available.some((j) => j.id === 'ride-1'), 'not shown to the farther driver yet');
  assert.equal((await call('POST', '/api/partner/jobs/ride-1/accept', {}, far.token)).data.code, 'NOT_OFFERED');

  // السعر المعدّل يجب أن يكون ضمن الحد.
  const job = nearJobs.available[0];
  assert.equal((await call('POST', '/api/partner/jobs/ride-1/offer', { price: job.priceMax + 50 }, near.token)).data.code, 'PRICE_RANGE');
  assert.equal((await call('POST', '/api/partner/jobs/ride-1/offer', { price: job.priceMax }, near.token)).status, 200);
  let track = (await call('GET', '/api/requests/shipping/ride-1/track', undefined, customer.token)).data;
  assert.equal(track.dispatch.waitingForYou, true);
  // العميل يرفض السعر المعدّل → ينتقل للسائق التالي.
  await call('POST', '/api/requests/shipping/ride-1/decline-offer', { driverId: near.userId }, customer.token);
  const farNow = (await call('GET', '/api/partner/jobs', undefined, far.token)).data;
  assert.ok(farNow.available.some((j) => j.id === 'ride-1' && j.offeredToMe));
  track = (await call('GET', '/api/requests/shipping/ride-1/track', undefined, customer.token)).data;
  assert.equal(track.dispatch.position, 2);

  // القبول ثم التوصيل: الدفع كاش وتُسجّل العمولة مستحقات على السائق.
  assert.equal((await call('POST', '/api/partner/jobs/ride-1/accept', {}, far.token)).status, 200);
  // السائق لا يبدأ ولا ينهي المشوار إلا برمز من الراكب، وبلا صور.
  track = (await call('GET', '/api/requests/shipping/ride-1/track', undefined, customer.token)).data;
  assert.equal((await call('POST', '/api/partner/jobs/ride-1/status', { status: 'onTheWay' }, far.token)).data.code, 'WRONG_CODE');
  assert.equal((await call('POST', '/api/partner/jobs/ride-1/status', { status: 'onTheWay', code: track.pickupCode }, far.token)).status, 200);
  assert.equal((await call('POST', '/api/partner/jobs/ride-1/status', { status: 'delivered' }, far.token)).data.code, 'WRONG_CODE');
  await call('POST', '/api/partner/jobs/ride-1/status', { status: 'delivered', code: track.deliveryCode }, far.token);
  const dues = (await call('GET', '/api/partner/dues', undefined, far.token)).data;
  assert.equal(dues.due, Math.round(q.price * 10) / 100);
  const adminDues = (await call('GET', '/api/admin/driver-dues', undefined, owner)).data;
  assert.ok(adminDues.drivers.some((d) => d.driverId === far.userId && d.due === dues.due));
  assert.equal((await call('POST', `/api/admin/driver-dues/${far.userId}/settle`, { amount: dues.due + 100 }, owner)).status, 400);
  const settled = await call('POST', `/api/admin/driver-dues/${far.userId}/settle`, { amount: dues.due }, owner);
  assert.equal(settled.data.due, 0);
});
