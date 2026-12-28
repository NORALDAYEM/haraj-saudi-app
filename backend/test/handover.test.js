const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-handover-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'handover-test-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY']) delete process.env[k];

const { app, store, adminApi } = require('../server');
let server;
let base;
let owner;
let ip = 0;
const call = async (method, p, body, token) => {
  const res = await fetch(base + p, {
    method,
    headers: { 'Content-Type': 'application/json', 'x-app-key': 'app-key', 'x-forwarded-for': `10.8.0.${(ip += 1) % 250}`, ...(token ? { Authorization: `Bearer ${token}` } : {}) },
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


async function driverAt(phone, lat, lng) {
  const d = await loginUser(phone, 'مندوب');
  const docs = {};
  for (const k of ['car_photo', 'istimara', 'license', 'id_photo']) docs[k] = await upload(d.token, 'kyc');
  await call('POST', '/api/partner/apply', { type: 'driver', businessName: 'مندوب', docs, vehicle: { kind: 'pickup', plate: '9' } }, d.token);
  await call('PATCH', `/api/admin/partners/${d.userId}`, { status: 'approved' }, owner);
  await call('POST', '/api/partner/online', { online: true, lat, lng }, d.token);
  return d;
}
const incoming = async (t) => (await call('GET', '/api/requests/incoming', undefined, t)).data.requests;
const step = (id, body, t) => call('POST', `/api/partner/jobs/${id}/status`, body, t);
const notices = (uid, kind) => store.notifications.filter((n) => n.audience === uid && n.kind === kind);

test('handover: each party sees only its own code and the driver cannot skip a step', async () => {
  const driver = await driverAt('+966556310001', 24.7, 46.7);
  const sender = await loginUser('+966556310002', 'مرسل');
  const recipient = await loginUser('+966556310003', 'مستلم');
  const stranger = await loginUser('+966556310004', 'غريب');
  const photo = await upload(sender.token);
  const made = await call('POST', '/api/requests/shipping', {
    id: 'hand-0001', service: 'parcel', vehicle: 'pickup', pickup: { lat: 24.7, lng: 46.7 }, dropoff: { lat: 24.8, lng: 46.8 },
    parcel: { contents: 'كتب', photos: [photo], declared: true, recipientName: 'مستلم', recipientPhone: '0556310003' },
  }, sender.token);
  const real = store.shippingRequests['hand-0001'];
  assert.equal(made.data.request.pickupCode, real.pickupCode);
  assert.equal(made.data.request.deliveryCode, '', 'the recipient holds the delivery code');
  assert.deepEqual(await incoming(recipient.token), [], 'nothing before a driver accepts');

  await call('POST', '/api/partner/jobs/hand-0001/accept', {}, driver.token);
  const mine = (await call('GET', '/api/requests/mine', undefined, sender.token)).data.shipping.find((r) => r.id === 'hand-0001');
  assert.deepEqual([mine.pickupCode, mine.deliveryCode, mine.pickupWith, mine.deliveryWith], [real.pickupCode, '', 'me', 'other']);
  const track = await call('GET', '/api/requests/shipping/hand-0001/track', undefined, sender.token);
  assert.ok(!JSON.stringify(track.data).includes(`"${real.deliveryCode}"`));
  const inc = await incoming(recipient.token);
  assert.deepEqual([inc.length, inc[0].role, inc[0].code], [1, 'delivery', real.deliveryCode]);
  assert.ok(!JSON.stringify(inc).includes(`"${real.pickupCode}"`));
  assert.deepEqual(await incoming(stranger.token), []);
  assert.deepEqual(await incoming(driver.token), []);
  assert.equal((await call('GET', '/api/requests/incoming')).status, 401);

  const proof = await upload(driver.token);
  assert.equal((await step('hand-0001', { status: 'delivered', code: real.deliveryCode, photos: [proof] }, driver.token)).status, 400, 'no skipping pickup');
  assert.equal((await step('hand-0001', { status: 'onTheWay', photos: [proof] }, driver.token)).data.code, 'WRONG_CODE');
  assert.equal(real.status, 'assigned');
  assert.equal((await step('hand-0001', { status: 'onTheWay', code: real.pickupCode, photos: [proof] }, driver.token)).status, 200);
  assert.equal(notices(recipient.userId, 'handover').length, 1);
  assert.match(notices(recipient.userId, 'handover')[0].body, new RegExp(real.deliveryCode));

  // إعادة إرسال الرمز: لصاحب الطلب فقط، وبمهلة.
  assert.equal((await call('POST', '/api/requests/shipping/hand-0001/remind-code', {}, stranger.token)).status, 404);
  assert.equal((await call('POST', '/api/requests/shipping/hand-0001/remind-code', {}, sender.token)).status, 200);
  assert.equal((await call('POST', '/api/requests/shipping/hand-0001/remind-code', {}, sender.token)).status, 429);

  assert.equal((await step('hand-0001', { status: 'delivered', photos: [proof] }, driver.token)).data.code, 'WRONG_CODE');
  assert.equal(real.status, 'onTheWay');
  assert.equal((await step('hand-0001', { status: 'delivered', code: real.deliveryCode, photos: [proof] }, driver.token)).status, 200);
  assert.deepEqual(await incoming(recipient.token), []);
});

test('handover: the seller holds the pickup code of a bought item', async () => {
  const seller = await loginUser('+966556320001', 'بائع');
  const buyer = await loginUser('+966556320002', 'مشتري');
  const driver = await driverAt('+966556320003', 21.4, 39.1);
  store.listings.LH = { id: 'LH', userId: seller.userId, title: 'كنب', images: [], status: 'active', location: { lat: 21.4, lng: 39.1 } };
  await call('POST', '/api/requests/shipping', { id: 'hand-0002', service: 'transport', vehicle: 'pickup', listingId: 'LH', itemTitle: 'كنب', dropoff: { lat: 21.5, lng: 39.2 } }, buyer.token);
  const r = store.shippingRequests['hand-0002'];
  await call('POST', '/api/partner/jobs/hand-0002/accept', {}, driver.token);
  assert.equal(r.status, 'assigned');
  const t = (await call('GET', '/api/requests/shipping/hand-0002/track', undefined, buyer.token)).data;
  assert.deepEqual([t.pickupCode, t.deliveryCode], ['', r.deliveryCode]);
  const inc = await incoming(seller.token);
  assert.deepEqual([inc[0].role, inc[0].code], ['pickup', r.pickupCode]);
  assert.equal(notices(seller.userId, 'handover').length, 1);
});

test('late: staff who see requests are alerted, reminded, and can take over', async () => {
  const customer = await loginUser('+966556330001', 'عميل');
  const mod = await loginUser('+966556330002', 'مشرف طلبات');
  const abroad = await loginUser('+966556330003', 'مشرف دولة أخرى');
  const other = await loginUser('+966556330004', 'مشرف تعليقات');
  store.users[mod.userId].moderator = { active: true, permissions: ['requests.view', 'requests.manage'], permsVersion: 7 };
  store.users[abroad.userId].moderator = { active: true, permissions: ['requests.view'], permsVersion: 7, limits: { countries: ['EG'] } };
  store.users[other.userId].moderator = { active: true, permissions: ['comments.moderate'], permsVersion: 7 };
  const now = Date.now();
  const ago = (min) => new Date(now - min * 60000).toISOString();
  store.shippingRequests = {
    fine: { id: 'fine', userId: customer.userId, status: 'onTheWay', distanceKm: 40, pickedUpAt: ago(100), itemTitle: 'أ' },
    late: { id: 'late', userId: customer.userId, status: 'onTheWay', distanceKm: 40, pickedUpAt: ago(130), itemTitle: 'ثلاجة', driverId: 'd', driverName: 'سالم' },
    waiting: { id: 'waiting', userId: customer.userId, status: 'assigned', schedule: 'tomorrow', createdAt: ago(200), assignedAt: ago(200) },
    ancient: { id: 'ancient', userId: customer.userId, status: 'onTheWay', pickedUpAt: ago(60 * 24 * 30) },
  };
  const { handover } = adminApi;
  handover.checkLate(now);
  const S = store.shippingRequests;
  assert.deepEqual([S.fine.late, S.waiting.late], [undefined, undefined]);
  assert.equal(S.late.late.stage, 'delivery');
  assert.ok(S.ancient.late, 'listed without a notification');
  assert.equal(notices(mod.userId, 'late').length, 1);
  assert.match(notices(mod.userId, 'late')[0].body, /ثلاجة — سالم/);
  assert.equal(notices(abroad.userId, 'late').length + notices(other.userId, 'late').length + notices(customer.userId, 'late').length, 0);

  handover.checkLate(now + 30 * 60000 - 1);
  assert.equal(notices(mod.userId, 'late').filter((n) => n.ref === 'late').length, 1);
  handover.checkLate(now + 61 * 60000);
  assert.equal(notices(mod.userId, 'late').filter((n) => n.ref === 'late').length, 2, 'reminder');

  const list = await call('GET', '/api/admin/requests?kind=shipping&status=late', undefined, owner);
  assert.ok(list.data.requests.some((r) => r.id === 'late') && list.data.requests.every((r) => r.late));
  assert.ok((await call('GET', '/api/admin/overview', undefined, owner)).data.requests.shippingLate >= 2);
  const ack = '/api/admin/requests/shipping/late/late-ack';
  assert.equal((await call('POST', ack, {})).status, 401);
  assert.equal((await call('POST', ack, {}, other.token)).status, 403);
  assert.equal((await call('POST', ack, {}, abroad.token)).status, 403);
  assert.equal((await call('POST', ack, {}, mod.token)).status, 200);
  handover.checkLate(now + 200 * 60000);
  assert.equal(notices(mod.userId, 'late').filter((n) => n.ref === 'late').length, 2, 'no reminders once taken');
  // صاحب الطلب لا يرى بيانات متابعة المشرفين.
  assert.equal((await call('GET', '/api/requests/mine', undefined, customer.token)).data.shipping.find((r) => r.id === 'late').late, undefined);
  S.late.status = 'delivered';
  handover.checkLate(now);
  assert.equal(S.late.late, undefined);
});

test('live location: required for drivers, and every party tracks only what concerns it', async () => {
  const d = await loginUser('+966556320001', 'سائق');
  const docs = {};
  for (const k of ['car_photo', 'istimara', 'license', 'id_photo']) docs[k] = await upload(d.token, 'kyc');
  await call('POST', '/api/partner/apply', { type: 'driver', businessName: 'سائق', docs, vehicle: { kind: 'pickup', plate: '7' } }, d.token);
  await call('PATCH', `/api/admin/partners/${d.userId}`, { status: 'approved' }, owner);
  const sender = await loginUser('+966556320002', 'مرسل');
  const recipient = await loginUser('+966556320003', 'مستلم');
  const stranger = await loginUser('+966556320004', 'غريب');
  const online = (body, t = d.token) => call('POST', '/api/partner/online', body, t);
  const jobs = () => call('GET', '/api/partner/jobs', undefined, d.token);
  const activeTrips = async () => (await call('GET', '/api/auth/me', undefined, d.token)).data.user.partner.activeTrips;
  const p = store.partners[d.userId];
  const old = () => { p.lastLocation.at = new Date(Date.now() - 20 * 60000).toISOString(); };

  // لا اتصال بلا موقع، ولا يُقبل موقع فارغ على أنه 0،0.
  assert.equal((await online({ online: true })).data.code, 'DRIVER_LOCATION');
  assert.equal((await online({ online: true, lat: null, lng: null })).data.code, 'DRIVER_LOCATION');
  assert.ok(!p.online);
  assert.equal((await online({ online: true, lat: 27.5, lng: 41.7 })).status, 200);
  await online({ lat: 27.501, lng: 41.7 });
  assert.equal(p.online, true, 'a location update keeps the driver online');

  const photo = await upload(sender.token);
  await call('POST', '/api/requests/shipping', {
    id: 'live-0001', service: 'parcel', vehicle: 'pickup', pickup: { lat: 27.51, lng: 41.7 }, dropoff: { lat: 27.6, lng: 41.8 },
    parcel: { contents: 'كتب', photos: [photo], declared: true, recipientName: 'مستلم', recipientPhone: '0556320003' },
  }, sender.token);
  const r = store.shippingRequests['live-0001'];
  const track = (t) => call('GET', '/api/requests/shipping/live-0001/track', undefined, t);
  assert.equal((await track(recipient.token)).status, 404, 'nothing to follow before a driver accepts');

  old();
  assert.equal((await jobs()).data.locationLive, false);
  assert.equal((await call('POST', '/api/partner/jobs/live-0001/accept', {}, d.token)).data.code, 'DRIVER_LOCATION');
  assert.equal((await call('POST', '/api/partner/jobs/live-0001/offer', { price: r.estimatedCost }, d.token)).data.code, 'DRIVER_LOCATION');
  assert.equal(r.status, 'pending');
  await online({ lat: 27.501, lng: 41.7 });
  assert.equal(await activeTrips(), 0);
  assert.equal((await call('POST', '/api/partner/jobs/live-0001/accept', {}, d.token)).status, 200);
  assert.equal(await activeTrips(), 1);

  // السيارة قادمة: المرسل يرى موقعها ووقتها، والمستلم يراها بلا عنوان المرسل ولا السعر.
  const mine = (await track(sender.token)).data;
  assert.deepEqual([mine.viewer, mine.driver.lat, mine.stale], ['owner', 27.501, false]);
  assert.ok(mine.etaMinutes >= 1 && mine.locationAgeSec <= 5);
  const his = (await track(recipient.token)).data;
  assert.deepEqual([his.viewer, his.driver.lat, his.pickup, his.dropoff.lat, his.pickupCode], ['recipient', 27.501, null, 27.6, '']);
  assert.ok(!('price' in his) && !('parcel' in his));
  assert.equal((await track(stranger.token)).status, 404);
  assert.equal((await call('GET', '/api/requests/shipping/live-0001/track')).status, 401);
  assert.equal((await incoming(recipient.token)).find((x) => x.id === 'live-0001').trackable, true);

  // انقطاع الموقع أثناء الطلب: تنبيه واحد، ولا بدء للتوصيل حتى يعود.
  old();
  const { adminApi } = require('../server');
  adminApi.checkDriversLive();
  adminApi.checkDriversLive();
  assert.equal(notices(d.userId, 'job').filter((n) => n.title.includes('موقعك المباشر متوقف')).length, 1);
  assert.equal((await track(sender.token)).data.stale, true);
  const proof = await upload(d.token);
  const pickup = { status: 'onTheWay', code: r.pickupCode, photos: [proof] };
  assert.equal((await step('live-0001', pickup, d.token)).data.code, 'DRIVER_LOCATION');
  assert.equal(r.status, 'assigned');

  // قطع الاتصال لا يوقف التتبع أثناء الطلب.
  await online({ online: false });
  const beat = await online({ lat: 27.52, lng: 41.72 });
  assert.deepEqual([beat.data.online, beat.data.activeTrips], [false, 1]);
  assert.equal((await step('live-0001', pickup, d.token)).status, 200);
  assert.ok((await track(recipient.token)).data.etaMinutes >= 1);

  assert.equal((await step('live-0001', { status: 'delivered', code: r.deliveryCode, photos: [proof] }, d.token)).status, 200);
  assert.equal((await track(recipient.token)).data.driver, null, 'the location is hidden once delivered');
  assert.equal((await online({ lat: 27.6, lng: 41.8 })).data.activeTrips, 0);

  // المالك يستطيع إيقاف الإلزام وتتبع الأطراف.
  assert.equal((await call('PUT', '/api/admin/control', { changes: { 'rides.liveRequired': false, 'rides.partiesTrack': false } }, owner)).status, 200);
  assert.equal((await online({ online: true })).status, 200);
  assert.equal((await track(recipient.token)).status, 404);
  assert.equal((await track(sender.token)).status, 200);
  await call('PUT', '/api/admin/control', { changes: { 'rides.liveRequired': true, 'rides.partiesTrack': true } }, owner);
  await online({ online: false });
});

test('codes: each service and step can be switched off, and staff can cancel or renew one order', async () => {
  const set = (changes) => call('PUT', '/api/admin/control', { changes }, owner);
  const driver = await driverAt('+966556390001', 27.5, 41.7);
  const sender = await loginUser('+966556390002', 'مرسل');
  const proof = await upload(driver.token);
  const photo = await upload(sender.token);
  const make = async (id) => {
    const r = await call('POST', '/api/requests/shipping', {
      id, service: 'parcel', vehicle: 'pickup', pickup: { lat: 27.5, lng: 41.7 }, dropoff: { lat: 27.6, lng: 41.8 },
      parcel: { contents: 'كتب', photos: [photo], declared: true, recipientName: 'مستلم', recipientPhone: '0556390009' },
    }, sender.token);
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.equal((await call('POST', `/api/partner/jobs/${id}/accept`, {}, driver.token)).status, 200);
    return store.shippingRequests[id];
  };
  const job = async (id) => (await call('GET', '/api/partner/jobs', undefined, driver.token)).data.mine.find((x) => x.id === id);

  // التسليم فقط: الاستلام بالصور، والتسليم برمزه.
  assert.equal((await set({ 'rides.codeSteps': 'delivery' })).status, 200);
  const a = await make('code-0001');
  assert.deepEqual([a.pickupCode, a.deliveryCode.length], [null, 4]);
  assert.deepEqual([(await job('code-0001')).needsCode, (await job('code-0001')).needsPhotos], [false, true]);
  assert.equal((await step('code-0001', { status: 'onTheWay' }, driver.token)).data.code, 'HANDOVER_PHOTOS');
  assert.equal((await step('code-0001', { status: 'onTheWay', photos: [proof] }, driver.token)).status, 200);
  assert.equal((await job('code-0001')).needsCode, true);
  assert.equal((await step('code-0001', { status: 'delivered', photos: [proof] }, driver.token)).data.code, 'WRONG_CODE');
  assert.equal((await step('code-0001', { status: 'delivered', code: a.deliveryCode, photos: [proof] }, driver.token)).status, 200);

  // خدمة الطرود بلا رموز، وبلا صور إجبارية.
  await set({ 'rides.codeSteps': 'both', 'rides.codesParcel': false, 'rides.handoverPhotos': false });
  const b = await make('code-0002');
  assert.deepEqual([b.pickupCode, b.deliveryCode], [null, null]);
  await set({ 'rides.codesParcel': true, 'rides.handoverPhotos': true });
  assert.equal((await step('code-0002', { status: 'onTheWay' }, driver.token)).status, 200, 'الطلب القائم يبقى على ما أُنشئ به');
  assert.equal((await step('code-0002', { status: 'delivered' }, driver.token)).status, 200);

  // إلغاء رموز طلب محدد ثم إصدار غيرها.
  const c = await make('code-0003');
  const old = c.pickupCode;
  const path = '/api/admin/requests/shipping/code-0003/codes';
  assert.equal((await call('POST', path, { on: false, reason: 'هاتف العميل مغلق' })).status, 401);
  assert.equal((await call('POST', path, { on: false, reason: 'هاتف العميل مغلق' }, sender.token)).status, 401);
  assert.equal((await call('POST', path, { on: false }, owner)).status, 400, 'السبب إلزامي');
  const off = await call('POST', path, { on: false, reason: 'هاتف العميل مغلق' }, owner);
  assert.equal(off.status, 200, JSON.stringify(off.data));
  assert.deepEqual(off.data.request.codeSteps, { pickup: false, delivery: false });
  assert.equal((await call('POST', path, { on: false, reason: 'مرة أخرى' }, owner)).status, 409);
  const on = await call('POST', path, { on: true }, owner);
  assert.equal(on.status, 200);
  assert.ok(!('pickupCode' in on.data.request) && !JSON.stringify(on.data).includes(`"${c.pickupCode}"`), 'الرمز لا يظهر للمشرف');
  if (old !== c.pickupCode) assert.equal((await step('code-0003', { status: 'onTheWay', code: old, photos: [proof] }, driver.token)).data.code, 'WRONG_CODE');
  assert.equal((await step('code-0003', { status: 'onTheWay', code: c.pickupCode, photos: [proof] }, driver.token)).status, 200);
  await call('POST', path, { on: false, reason: 'المستلم فقد الرمز' }, owner);
  assert.equal((await step('code-0003', { status: 'delivered', photos: [proof] }, driver.token)).status, 200);
  const mine = (await call('GET', '/api/requests/mine', undefined, sender.token)).data.shipping.find((r) => r.id === 'code-0003');
  assert.ok(!('codesBy' in mine));
});
