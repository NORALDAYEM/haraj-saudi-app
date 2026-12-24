const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-search-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'search-secret';
process.env.OTP_DEV_MODE = 'true';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY', 'E2_ENDPOINT']) delete process.env[k];

const { app, store } = require('../server');
const { fold, terms, samePlace, parse } = require('../listing_search');

const RIYADH = { lat: 24.7136, lng: 46.6753 };
let server;
let base;
const day = 86400000;
const add = (id, o) => {
  store.listings[id] = {
    id, userId: 'u1', title: id, description: '', categoryId: 'cars', condition: 'مستعمل', priceSar: 100, country: 'SA', status: 'active',
    region: 'منطقة الرياض', gov: 'الرياض', district: 'حي النرجس', location: { ...RIYADH }, images: [], attributes: {},
    createdAt: new Date().toISOString(), bumpedAt: new Date(Date.now() - 1000).toISOString(), expiresAt: new Date(Date.now() + day).toISOString(), ...o,
  };
};
before(async () => {
  store.users.u1 = { userId: 'u1', name: 'أبو فهد', country: 'SA' };
  store.users.u2 = { userId: 'u2', name: 'سارة', country: 'SA' };
  store.kyc.u2 = { status: 'verified' };
  for (let i = 0; i < 130; i++) add(`new${i}`, { title: `إعلان عام ${i}` });
  // أقدم إعلان: خارج أحدث 120.
  add('old', { title: 'لاندكروزر ٢٠٢٢ فُل', description: 'سيّارة نظيفة', priceSar: 285000, bumpedAt: new Date(Date.now() - 20 * day).toISOString() });
  add('near', { title: 'كنبة قريبة', categoryId: 'furniture', userId: 'u2', priceSar: 900, condition: 'جديد', location: { lat: 24.75, lng: 46.70 } });
  add('far', { title: 'كنبة جدة', categoryId: 'furniture', priceSar: 700, region: 'منطقة مكة المكرمة', gov: 'جدة', district: 'حي الشاطئ', location: { lat: 21.59, lng: 39.10 } });
  add('noplace', { title: 'كنبة بلا موقع', categoryId: 'furniture', location: null });
  add('hidden', { title: 'كنبة مخفية', categoryId: 'furniture', status: 'hidden' });
  add('ae', { title: 'كنبة دبي', categoryId: 'furniture', country: 'AE' });
  await new Promise((r) => {
    server = app.listen(0, r);
  });
  base = `http://127.0.0.1:${server.address().port}`;
});
after(() => {
  server.close();
  fs.rmSync(tmpDir, { recursive: true, force: true });
});
const find = async (query, headers = { 'x-app-key': 'app-key' }) => {
  const res = await fetch(`${base}/api/listings?${new URLSearchParams(query)}`, { headers });
  const data = await res.json();
  return { status: res.status, ...data, ids: (data.listings || []).map((l) => l.id) };
};

test('النص العربي يُوحّد قبل المقارنة', () => {
  assert.equal(fold('أُثاثٌ مـستعملة ٢٠'), 'اثاث مستعمله 20');
  assert.deepEqual(terms('  السيارة، سيارة  2022 '), ['سياره', '2022']);
  assert.ok(samePlace('منطقة الرياض', 'الرياض'));
  assert.ok(!samePlace('', 'الرياض'));
  assert.equal(parse({ lat: '95', lng: '46', radiusKm: '5', sort: 'nearest' }).value.sort, 'newest');
});

test('البحث يصل إلى أقدم إعلان، بأي ترتيب للكلمات وأي شكل للحروف', async () => {
  assert.ok(!(await find({ limit: '120' })).ids.includes('old'));
  for (const q of ['لاندكروزر', '2022 لاندكروزر', 'سيارة نظيفه', 'اللاندكروزر']) assert.deepEqual((await find({ q })).ids, ['old'], q);
  assert.deepEqual((await find({ q: 'لاندكروزر حمراء' })).ids, []);
  // الحي والبائع أيضاً.
  assert.deepEqual((await find({ q: 'كنبة الشاطئ' })).ids, ['far']);
  assert.deepEqual((await find({ q: 'كنبه ساره' })).ids, ['near']);
});

test('البحث لا يُظهر المخفي ولا إعلانات دولة أخرى', async () => {
  assert.deepEqual((await find({ q: 'كنبة' })).ids.sort(), ['far', 'near', 'noplace']);
  assert.equal((await find({ q: 'كنبة' }, {})).status, 401);
});

test('التصفية: السعر والحالة والتوثيق والمكان', async () => {
  assert.deepEqual((await find({ category: 'furniture', minPrice: '800', maxPrice: '1000' })).ids, ['near']);
  assert.deepEqual((await find({ category: 'furniture', condition: 'جديد' })).ids, ['near']);
  assert.deepEqual((await find({ verified: '1' })).ids, ['near']);
  assert.deepEqual((await find({ region: 'مكة المكرمة', gov: 'جدة' })).ids, ['far']);
  assert.deepEqual((await find({ category: 'furniture', sort: 'priceHigh' })).ids, ['near', 'far', 'noplace']);
});

test('القريبة مني: داخل النطاق فقط، والأقرب أولاً', async () => {
  const at = { lat: '24.7136', lng: '46.6753' };
  assert.deepEqual((await find({ ...at, category: 'furniture', radiusKm: '10' })).ids, ['near']);
  assert.deepEqual((await find({ ...at, category: 'furniture', radiusKm: '2000', sort: 'nearest' })).ids, ['near', 'far']);
  // بلا نطاق: ما ليس له موقع يبقى آخراً.
  assert.deepEqual((await find({ ...at, category: 'furniture', sort: 'nearest' })).ids, ['near', 'far', 'noplace']);
});

test('حدود الخريطة: ما بداخلها فقط، والخطأ يُرفض', async () => {
  assert.deepEqual((await find({ category: 'furniture', bbox: '21,38,22,40' })).ids, ['far']);
  assert.deepEqual((await find({ category: 'furniture', located: '1', sort: 'priceLow' })).ids, ['far', 'near']);
  for (const bbox of ['1,2,3', '30,40,20,50', 'a,b,c,d', '1,,3,4', '0,-999,1,0']) assert.equal((await find({ bbox })).status, 400, bbox);
});

test('الصفحات: كل الإعلانات تصل مرة واحدة', async () => {
  const first = await find({ limit: '100' });
  const second = await find({ limit: '100', offset: '100' });
  assert.equal(first.total, 134);
  assert.equal(new Set([...first.ids, ...second.ids]).size, 134);
});
