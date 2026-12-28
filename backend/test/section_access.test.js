'use strict';
// من يرى كل قسم رئيسي أو فرعي ومن ينشر فيه، وخانات نشره: تُحفظ من الإدارة ويفرضها الخادم.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { start } = require('./helpers');
const { call, loginUser, makeAdmin, owner, store } = start('section-access');
const { TABLES } = require('../db_schema');

const URL = '/api/admin/control/content/mainSections';
const saved = async () => (await call('GET', URL, undefined, await owner())).data;
/** يعدّل القسم الذي يضم السيارات. */
const setMarket = async (patch, token) => {
  const { items } = await saved();
  return call('PUT', URL, { items: items.map((m) => (m.items.includes('cars') ? { ...m, ...patch, publish: { ...m.publish, ...patch.publish } } : m)) }, token || (await owner()));
};
const config = async (token, q = '') => (await call('GET', `/api/config${q}`, undefined, token)).data;
const cats = async (token, q) => (await config(token, q)).content.categories.map((c) => c.id);
const sees = async (token, q) => (await cats(token, q)).includes('cars');
const publish = (token, extra = {}) =>
  call('POST', '/api/listings', { title: 'سيارة للبيع', description: 'وصف كاف للإعلان', priceSar: 100, categoryId: 'cars', condition: 'مستعمل', location: { lat: 24.7, lng: 46.7 }, images: ['https://cdn.example.com/a.webp', 'https://cdn.example.com/b.webp', 'https://cdn.example.com/c.webp', 'https://cdn.example.com/d.webp'], videoUrl: 'https://cdn.example.com/v.mp4', ...extra }, token);
let a;
let b;
let shop;

test('a sub-section for chosen countries, account types, verified users or named users', async () => {
  a = await loginUser('+966558400011');
  b = await loginUser('+201012345622');
  shop = await loginUser('+966558400012');
  store.partners[shop.userId] = { userId: shop.userId, type: 'store', status: 'approved', businessName: 'معرض' };
  const only = (rule) => setMarket({ subs: { cars: rule } });
  assert.equal((await only({ countries: ['EG'] })).status, 200);
  assert.deepEqual([await sees(a.token), await sees(b.token), await sees(undefined, '?country=EG'), await sees()], [false, true, true, false]);
  assert.deepEqual([(await publish(a.token)).data.code, (await publish(b.token)).data.code === 'FEATURE_DISABLED'], ['FEATURE_DISABLED', false], 'the server refuses too');

  await only({ accounts: ['business'] });
  assert.deepEqual([await sees(a.token), await sees(shop.token), await sees()], [false, true, false]);
  await only({ countries: ['EG'], accounts: ['business'] });
  assert.deepEqual([await sees(shop.token), await sees(b.token)], [false, false], 'conditions add up');
  await only({ verified: true });
  assert.equal(await sees(a.token), false);
  store.kyc[a.userId] = { userId: a.userId, status: 'verified' };
  assert.equal(await sees(a.token), true);
  delete store.kyc[a.userId];
  await only({ users: [a.userId] });
  assert.deepEqual([await sees(a.token), await sees(b.token)], [true, false], 'named users alone');
  await only({ users: [a.userId], countries: ['EG'] });
  assert.deepEqual([await sees(a.token), await sees(b.token), await sees(shop.token)], [true, true, false]);

  const text = JSON.stringify(await config(b.token));
  assert.ok(!text.includes(a.userId), 'the list of users is not published');
  const admin = await saved();
  assert.equal(typeof admin.people[a.userId], 'string');
  assert.ok(!JSON.stringify(admin.people).includes('558400011'));
  const rows = TABLES.main_section_access.rows(store);
  assert.deepEqual(rows.map((r) => [r.rule, r.country || r.user_id]), [['country', 'EG'], ['user', a.userId]]);
  assert.ok(rows.every((r) => TABLES.main_section_items.rows(store).some((i) => i.id === r.item_id)));
  await setMarket({ subs: {} });
});

test('مظهر القسم وفروعه يُنشر ويُسجَّل في جدوله، والخطأ مرفوض', async () => {
  assert.equal((await setMarket({ look: { pickBg: '#0a7d3b', text: 16 }, subLook: { radius: 20 }, subLooks: { cars: { bg: '#FFEEDD', hideIcon: true }, ghost: { bg: '#000000' } } })).status, 200);
  const m = (await config(a.token)).control.mainSections.find((x) => x.items.includes('cars'));
  assert.deepEqual([m.look, m.subLook, m.subLooks], [{ pickBg: '#0A7D3B', text: 16 }, { radius: 20 }, { cars: { bg: '#FFEEDD', hideIcon: true } }]);
  const rows = require('../db_schema').TABLES.section_looks.rows(store).filter((r) => r.section_id === m.id);
  assert.deepEqual(rows.map((r) => [r.scope, r.category_id]), [['main', null], ['strip', null], ['cars', 'cars']]);
  for (const look of ['x', { bg: 'red' }, { text: 99 }, { icon: '20' }, { hideName: true, hideIcon: true }]) assert.equal((await setMarket({ look })).status, 400, JSON.stringify(look));
  assert.equal((await setMarket({ look: null, subLook: null, subLooks: {} })).status, 200);
});

test('a whole main section, and a deleted user never opens it to everyone', async () => {
  const market = (await saved()).items.find((m) => m.items.includes('cars'));
  assert.equal((await setMarket({ access: { countries: ['EG'] } })).status, 200);
  const c = await config(a.token);
  assert.ok(!c.control.mainSections.some((m) => m.id === market.id));
  assert.ok(!c.content.categories.some((x) => market.items.includes(x.id)));
  assert.ok((await config(b.token)).control.mainSections.some((m) => m.id === market.id));
  await setMarket({ access: { users: ['U-GONE'] } });
  assert.deepEqual([await sees(a.token), await sees(b.token)], [false, false]);
  await setMarket({ access: null });
  assert.equal(await sees(a.token), true);
});

test('who publishes, the description, featuring and the order of the fields', async () => {
  assert.equal((await setMarket({ sort: 'priceLow', subStyle: 'panel', hideParts: ['banner'], publish: { who: 'business', description: 'required', feature: false, fields: ['price', 'title'] } })).status, 200);
  const mine = async (t) => (await config(t)).control.mainSections.find((m) => m.items.includes('cars'));
  const m = await mine(a.token);
  assert.deepEqual([m.publish.allowed, (await mine(shop.token)).publish.allowed, (await mine()).publish.allowed], [false, true, undefined]);
  assert.deepEqual([m.sort, m.subStyle, m.hideParts, m.publish.fields], ['priceLow', 'panel', ['banner'], ['price', 'title']]);
  assert.deepEqual([(await publish(a.token)).status, (await publish(a.token)).data.code], [403, 'PUBLISH_LIMITED']);
  assert.equal((await publish(shop.token, { description: '' })).status, 400);
  assert.equal((await publish(shop.token, { featured: true })).data.code, 'FEATURE_DISABLED');
  store.appConfig.listingsPaid = false;
  store.appConfig.partnerListingCostCoins = 0;
  const ok = await publish(shop.token);
  assert.equal(ok.status, 201, JSON.stringify(ok.data));
  assert.equal((await call('POST', `/api/listings/${ok.data.listing.id}/feature`, {}, shop.token)).data.code, 'FEATURE_DISABLED');
  await setMarket({ publish: { who: 'all', description: 'off', feature: true } });
  const free = await publish(a.token);
  assert.deepEqual([free.status, store.listings[free.data.listing.id].description], [201, '']);
  assert.deepEqual(TABLES.main_section_parts.rows(store).filter((r) => r.kind === 'field').map((r) => r.part), ['price', 'title']);
});

test('refused: bad values, no session, no permission', async () => {
  for (const bad of [{ access: 'x' }, { access: { countries: ['ZZ'] } }, { access: { accounts: ['__proto__'] } }, { access: { users: 'x' } }, { subs: [] }, { subs: { cars: { countries: [1] } } }, { sort: 'x' }, { subStyle: 'constructor' }, { hideParts: ['mains'] },
    { publish: { who: 'x' } }, { publish: { description: 'x' } }, { publish: { fields: ['title', 'title'] } }, { publish: { fields: ['x'] } }]) {
    assert.equal((await setMarket(bad)).status, 400, JSON.stringify(bad));
  }
  assert.equal((await setMarket({ sort: 'newest' }, await makeAdmin('noaccess', ['tiles.edit']))).status, 403);
  assert.equal((await call('PUT', URL, { items: [] })).status, 401);
});
