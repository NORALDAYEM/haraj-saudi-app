'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const T = require('./helpers').start('section-ops');
const { call, loginUser, owner, makeAdmin, store } = T;
const { TABLES } = require('../db_schema');
const { settle, SECTION_TEMPLATES } = require('../section_ops');

const user = (n) => loginUser(`+96655860${String(n).padStart(4, '0')}`);
const PHOTOS = { images: [1, 2, 3, 4].map((i) => `https://cdn.example.com/${i}.jpg`), videoUrl: 'https://cdn.example.com/v.mp4' };
const at = { lat: 24.7, lng: 46.6, city: 'الرياض' };
const PATH = '/api/admin/control/content/mainSections';
const read = async () => (await call('GET', PATH, undefined, await owner())).data;
const save = async (items) => call('PUT', PATH, { items }, await owner());
const versions = async (id, token) => call('GET', `${PATH}/${id}/versions`, undefined, token || await owner());
const food = async () => (await read()).items.find((m) => m.op === 'store');

test('every section has one operation; old sections get theirs', async () => {
  const { items, ops, templates } = await read();
  assert.deepEqual(Object.keys(ops), ['listing', 'store', 'service', 'job']);
  for (const m of items) assert.equal(m.op, m.kind === 'services' ? 'service' : m.kind === 'jobs' ? 'job' : m.cart ? 'store' : 'listing', m.label);
  const old = settle({ id: 's1', kind: 'market', cart: true, items: ['a'], publish: { auction: true, minPhotos: 2 } });
  assert.deepEqual([old.op, old.publish], ['store', { auction: false, minPhotos: 2, who: 'business' }]);
  assert.equal(templates.length, SECTION_TEMPLATES.length);
});

test('each ready template saves as it is once it has sub-sections', async () => {
  const { items, templates } = await read();
  for (const t of templates) {
    const item = { ...t.item, label: `${t.item.label} ٢`, items: t.item.items || ['phones'] };
    const r = await save([...items.map((m) => ({ ...m, items: m.items.filter((i) => !item.items.includes(i)) })).filter((m) => m.items.length), item]);
    assert.equal(r.status, 200, `${t.id}: ${JSON.stringify(r.data)}`);
    assert.equal(r.data.items.at(-1).op, t.item.op);
  }
  assert.equal((await save(items)).status, 200);
});

test('conflicting mixes are refused with the reason', async () => {
  const { items } = await read();
  const rental = store.content.categories.find((c) => c.rental === true);
  const base = { label: 'تجربة', op: 'listing', kind: 'market', items: ['phones'] };
  const free = items.map((m) => ({ ...m, items: m.items.filter((i) => i !== 'phones' && i !== (rental || {}).id) })).filter((m) => m.items.length);
  for (const [bad, reason] of [
    [{ op: 'x' }, /طريقة عمل/], [{ op: '__proto__' }, /طريقة عمل/], [{ op: 'service' }, /لا يناسب/],
    [{ cart: true }, /السلة/], [{ buttonIcon: 'cart' }, /رمز السلة/],
    [{ op: 'store', publish: { auction: true } }, /المزاد والسلة/], [{ op: 'store', publish: { who: 'all' } }, /حسابات الأعمال|لحسابات/],
    ...(rental ? [[{ op: 'store', items: [rental.id] }, /إيجار/]] : []),
  ]) {
    const r = await save([...free, { ...base, ...bad }]);
    assert.equal(r.status, 400, JSON.stringify(bad));
    assert.match(r.data.error, reason);
  }
  assert.deepEqual((await read()).items, items);
});

test('a store section takes items from business accounts only, and its orders keep their version', async () => {
  const [shop, buyer] = [await user(1), await user(2)];
  const s = await food();
  const body = { ...PHOTOS, title: 'بيتزا', description: 'وجبة', priceSar: 20, categoryId: s.items[0], condition: 'جديد', location: at };
  assert.equal((await call('POST', '/api/listings', body, buyer.token)).data.code, 'STORE_ONLY');
  store.partners[shop.userId] = { userId: shop.userId, type: 'restaurant', status: 'approved', businessName: 'مطعم', docs: {}, sections: [], createdAt: new Date().toISOString() };
  assert.equal((await call('POST', '/api/listings', body, shop.token)).data.code, 'STORE_ONLY');
  const made = await call('POST', '/api/listings', { ...body, storeId: shop.userId }, shop.token);
  assert.equal(made.status, 201, JSON.stringify(made.data));
  const send = (id) => call('POST', '/api/requests/cart', { id, items: [{ id: made.data.listing.id, qty: 1 }], total: 20, mode: 'pickup' }, buyer.token);
  assert.equal((await send('op1')).status, 200);
  const first = store.cartOrders.op1.sectionVersion;
  assert.deepEqual([store.cartOrders.op1.sectionId, store.sectionVersions[first].data.label], [s.id, s.label]);

  const { items } = await read();
  assert.equal((await save(items.map((m) => (m.id === s.id ? { ...m, label: 'مأكولات' } : m)))).status, 200);
  assert.equal((await send('op2')).status, 200);
  assert.notEqual(store.cartOrders.op2.sectionVersion, first);
  assert.equal(store.cartOrders.op1.sectionVersion, first);

  // عليه طلبات: يُوقف ولا يُحذف.
  const gone = await save(items.filter((m) => m.id !== s.id));
  assert.deepEqual([gone.status, /لا يُحذف/.test(gone.data.error)], [400, true]);
});

test('versions: who and when, restore, and who may do it', async () => {
  const s = await food();
  assert.equal(s.label, 'مأكولات');
  const list = (await versions(s.id)).data.versions;
  assert.deepEqual([list[0].current, list[0].label, list[1].label, list[1].current], [true, 'مأكولات', 'مطاعم', false]);
  assert.ok(list[0].by && list[0].at);
  const weak = await makeAdmin('sections_no', ['texts.edit']);
  const can = await makeAdmin('sections_yes', ['categories.edit']);
  const back = (versionId, token, id = s.id) => call('POST', `${PATH}/${id}/restore`, { versionId }, token);
  assert.equal((await call('GET', `${PATH}/${s.id}/versions`)).status, 401);
  assert.equal((await versions(s.id, weak)).status, 403);
  assert.equal((await back(list[1].id, weak)).status, 403);
  assert.equal((await back('all:none:1', can)).status, 404);
  assert.equal((await back(list[1].id, can, 's0000000001')).status, 404);
  const r = await back(list[1].id, can);
  assert.equal(r.status, 200, JSON.stringify(r.data));
  assert.equal((await food()).label, 'مطاعم');
  const after = (await versions(s.id)).data.versions;
  assert.deepEqual([after.length, after[0].by], [list.length + 1, 'sections_yes']);
  // حفظ بلا تغيير لا ينشئ نسخة.
  await save((await read()).items);
  assert.equal((await versions(s.id)).data.versions.length, after.length);
});

test('tables: operations, one per section and country, versions and their fields', async () => {
  const rows = (n) => TABLES[n].rows(store, {});
  const [ops, of, vs, fields] = ['operations', 'section_operations', 'section_versions', 'section_fields'].map(rows);
  const has = (list) => new Set(list.map((x) => x.id));
  for (const list of [ops, of, vs, fields]) assert.equal(has(list).size, list.length);
  assert.equal(new Set(of.map((x) => `${x.section_id}|${x.country_id}`)).size, of.length);
  assert.ok(of.length && of.every((x) => has(ops).has(x.operation_id) && has(vs).has(x.version_id)));
  assert.ok(fields.length && fields.every((x) => has(vs).has(x.version_id)));
  const order = rows('cart_orders').find((x) => x.id === 'op1');
  assert.ok(has(vs).has(order.section_version_id));
  assert.ok(fields.some((f) => f.key === 'title' && f.required));
});
