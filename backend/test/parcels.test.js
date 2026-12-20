const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-parcels-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'parcels-test-secret';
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

test('parcels: photos, declaration, handover codes and before/after photos', async () => {
  const driver = await loginUser('+966556300001', 'سائق طرود');
  const sender = await loginUser('+966556300002', 'مرسل');
  const docs = {};
  for (const k of ['car_photo', 'istimara', 'license', 'id_photo']) docs[k] = await upload(driver.token, 'kyc');
  await call('POST', '/api/partner/apply', { type: 'driver', businessName: 'توصيل سريع', docs, vehicle: { kind: 'sedan', plate: '9' } }, driver.token);
  await call('PATCH', `/api/admin/partners/${driver.userId}`, { status: 'approved' }, owner);
  await call('POST', '/api/partner/online', { online: true, lat: 24.7, lng: 46.7 }, driver.token);

  const photo = await upload(sender.token);
  const base = { id: 'parcel-1', service: 'parcel', vehicle: 'sedan', pickup: { lat: 24.7, lng: 46.7 }, dropoff: { lat: 24.8, lng: 46.8 } };
  // بدون صور أو إفصاح أو مستلم: مرفوض.
  let r = await call('POST', '/api/requests/shipping', { ...base, parcel: { contents: 'ملابس' } }, sender.token);
  assert.equal(r.status, 400);
  r = await call('POST', '/api/requests/shipping', { ...base, parcel: { contents: 'ملابس', photos: [photo], recipientName: 'خالد', recipientPhone: '0551112222' } }, sender.token);
  assert.equal(r.status, 400, 'declaration is required');
  // سيارة لا تناسب الطرد.
  r = await call('POST', '/api/requests/shipping', { ...base, vehicle: 'lorry', parcel: { contents: 'ملابس', photos: [photo], declared: true, recipientName: 'خالد', recipientPhone: '0551112222' } }, sender.token);
  assert.equal(r.status, 400);

  r = await call(
    'POST',
    '/api/requests/shipping',
    { ...base, parcel: { contents: 'ملابس وهدية', category: 'clothes', size: 'small', fragile: true, declaredValue: 300, photos: [photo], declared: true, recipientName: 'خالد', recipientPhone: '0551112222' } },
    sender.token,
  );
  assert.equal(r.status, 200);
  assert.equal(r.data.request.service, 'parcel');
  assert.match(r.data.request.pickupCode, /^\d{4}$/);
  assert.match(r.data.request.deliveryCode, /^\d{4}$/);

  // السائق يرى المحتوى والصور، ولا يرى الأكواد ولا المستلم قبل القبول.
  let jobs = (await call('GET', '/api/partner/jobs', undefined, driver.token)).data;
  let job = jobs.available.find((j) => j.id === 'parcel-1');
  assert.ok(job && job.needsCode);
  assert.equal(job.parcel.contents, 'ملابس وهدية');
  assert.equal(job.parcel.recipientPhone, '');
  assert.equal(JSON.stringify(job).includes(r.data.request.pickupCode + '"'), false);
  // الإدارة لا ترى الأكواد.
  const adminList = (await call('GET', '/api/admin/requests?kind=shipping', undefined, owner)).data.requests;
  const adm = adminList.find((x) => x.id === 'parcel-1');
  assert.equal(adm.pickupCode, undefined);
  assert.equal(adm.hasCodes, true);

  await call('POST', '/api/partner/jobs/parcel-1/accept', {}, driver.token);
  jobs = (await call('GET', '/api/partner/jobs', undefined, driver.token)).data;
  job = jobs.mine.find((j) => j.id === 'parcel-1');
  assert.equal(job.parcel.recipientName, 'خالد');

  const track = (await call('GET', '/api/requests/shipping/parcel-1/track', undefined, sender.token)).data;
  assert.equal(track.pickupCode, r.data.request.pickupCode);
  const proof = await upload(driver.token);
  // كود خاطئ.
  let s = await call('POST', '/api/partner/jobs/parcel-1/status', { status: 'onTheWay', code: '0000' === track.pickupCode ? '1111' : '0000', photos: [proof] }, driver.token);
  assert.equal(s.status, 400);
  assert.equal(s.data.code, 'WRONG_CODE');
  // كود صحيح بلا صور.
  s = await call('POST', '/api/partner/jobs/parcel-1/status', { status: 'onTheWay', code: track.pickupCode }, driver.token);
  assert.equal(s.data.code, 'HANDOVER_PHOTOS');
  s = await call('POST', '/api/partner/jobs/parcel-1/status', { status: 'onTheWay', code: track.pickupCode, photos: [proof] }, driver.token);
  assert.equal(s.status, 200);
  s = await call('POST', '/api/partner/jobs/parcel-1/status', { status: 'delivered', code: track.deliveryCode, photos: [proof] }, driver.token);
  assert.equal(s.status, 200);
  const after = (await call('GET', '/api/requests/shipping/parcel-1/track', undefined, sender.token)).data;
  assert.equal(after.status, 'delivered');
  assert.equal(after.pickupPhotos.length, 1);
  assert.equal(after.deliveryPhotos.length, 1);
  assert.equal(after.pickupCode, null);
});

test('parcels: wrong codes lock the handover temporarily', async () => {
  const driver = await loginUser('+966556300011', 'سائق 2');
  const sender = await loginUser('+966556300012', 'مرسل 2');
  const docs = {};
  for (const k of ['car_photo', 'istimara', 'license', 'id_photo']) docs[k] = await upload(driver.token, 'kyc');
  await call('POST', '/api/partner/apply', { type: 'driver', businessName: 'سائق', docs, vehicle: { kind: 'pickup', plate: '3' } }, driver.token);
  await call('PATCH', `/api/admin/partners/${driver.userId}`, { status: 'approved' }, owner);
  await call('POST', '/api/partner/online', { online: true, lat: 21.4, lng: 39.1 }, driver.token);
  const photo = await upload(sender.token);
  await call(
    'POST',
    '/api/requests/shipping',
    { id: 'parcel-2', service: 'parcel', vehicle: 'pickup', pickup: { lat: 21.4, lng: 39.1 }, dropoff: { lat: 21.5, lng: 39.2 }, parcel: { contents: 'أوراق رسمية', photos: [photo], declared: true, recipientName: 'سعد', recipientPhone: '+966551113333' } },
    sender.token,
  );
  await call('POST', '/api/partner/jobs/parcel-2/accept', {}, driver.token);
  const { store } = require('../server');
  const real = store.shippingRequests['parcel-2'].pickupCode;
  const wrong = real === '1234' ? '4321' : '1234';
  let last;
  for (let i = 0; i < 5; i += 1) last = await call('POST', '/api/partner/jobs/parcel-2/status', { status: 'onTheWay', code: wrong }, driver.token);
  assert.equal(last.data.attemptsLeft, 0);
  const locked = await call('POST', '/api/partner/jobs/parcel-2/status', { status: 'onTheWay', code: real }, driver.token);
  assert.equal(locked.status, 429);
  assert.equal(locked.data.code, 'CODE_LOCKED');
});

test('rides: batch transport quotes for furniture purchases', async () => {
  const r = await call('POST', '/api/rides/quotes', { pickup: { lat: 24.7, lng: 46.7 }, dropoff: { lat: 24.75, lng: 46.75 } });
  assert.equal(r.status, 200);
  assert.deepEqual(r.data.quotes.map((q) => q.vehicle), ['pickup', 'dyna', 'lorry', 'carCarrier']);
  assert.ok(r.data.quotes.every((q) => q.price > 0 && q.measured));
  const pricing = (await call('GET', '/api/rides/pricing')).data;
  assert.ok(pricing.services.find((s) => s.id === 'parcel').vehicles.includes('sedan'));
  assert.ok(pricing.parcelCategories.length >= 5);
});
