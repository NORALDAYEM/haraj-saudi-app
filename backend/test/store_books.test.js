'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const T = require('./helpers').start('store-books');
const { call, loginUser, owner, store } = T;
const { TABLES } = require('../db_schema');

const user = (n) => loginUser(`+96655841${String(n).padStart(4, '0')}`);
const PHOTOS = { images: [1, 2, 3, 4].map((i) => `https://cdn.example.com/${i}.jpg`), videoUrl: 'https://cdn.example.com/v.mp4' };
const at = { lat: 24.7, lng: 46.6, city: 'الرياض' };
const set = async (values) => assert.equal((await call('PUT', '/api/admin/control', { changes: values, rev: undefined }, await owner())).status, 200);
let shop, buyer, clerk, other, id;
const biz = (method, path, body, u = shop) => call(method, `/api/business/${shop.userId}${path}`, body, u && u.token);
const edit = (body, u = shop) => call('PATCH', `/api/listings/${id}`, body, u.token);
const sell = (sid, qty, total, x = {}, u = shop) => biz('POST', '/sales', { id: sid, items: [{ id, qty }], total, ...x }, u);
const books = async (u = shop, q = '') => (await biz('GET', `/books${q}`, undefined, u)).data;
const add = (body, u = shop) => call('POST', '/api/listings', { ...PHOTOS, title: 'أرز بسمتي', description: 'كيس', priceSar: 1, categoryId: 'food_pizza', condition: 'جديد', location: at, storeId: shop.userId, stock: 10, ...body }, u.token);

test('the sale price comes from cost and margin, and only the store owner ever sees the cost', async () => {
  [shop, buyer, clerk, other] = [await user(1), await user(2), await user(3), await user(4)];
  store.partners[shop.userId] = { userId: shop.userId, type: 'restaurant', status: 'approved', businessName: 'بقالة', createdAt: new Date().toISOString() };
  store.storeStaff.m1 = { id: 'm1', ownerId: shop.userId, userId: clerk.userId, phone: clerk.phone, perms: ['items', 'prices'], status: 'active', createdAt: new Date().toISOString() };
  assert.equal((await add({ cost: 20, margin: 25 }, clerk)).status, 403);
  assert.equal((await add({ margin: 25 })).status, 400);
  assert.equal((await add({ cost: -1 })).status, 400);
  const made = await add({ cost: 20, margin: 25 });
  assert.equal(made.status, 201, JSON.stringify(made.data));
  id = made.data.listing.id;
  assert.equal(made.data.listing.priceSar, 25);
  assert.deepEqual((await biz('GET', '')).data.costs[id], { cost: 20, margin: 25, auto: true });
  assert.equal((await edit({ cost: 10 }, clerk)).status, 403);
  assert.equal((await edit({ cost: 10 }, buyer)).status, 403);
  assert.equal((await biz('GET', '', undefined, clerk)).data.costs, undefined);
  const admin = await owner();
  for (const r of [await call('GET', `/api/listings/${id}`), await biz('GET', '', undefined, clerk), await call('GET', '/api/listings'), await call('GET', `/api/admin/partners/${shop.userId}/store`, undefined, admin), await call('GET', `/api/admin/listings/${id}`, undefined, admin)]) {
    assert.ok(!/"(cost|margin|costs)":/.test(JSON.stringify(r.data).replace(/"itemCost":/g, '')), 'cost leaked');
  }
  // سعر يدوي يلغي النسبة المحفوظة ويُحسب الربح منه.
  assert.equal((await edit({ priceSar: 30 })).status, 200);
  assert.deepEqual((await biz('GET', '')).data.costs[id], { cost: 20, margin: 50, auto: false });
  assert.equal((await edit({ cost: 20, margin: 50 })).data.listing.priceSar, 30);
});

test('instant sale: server price, stock, credit, returns and permissions', async () => {
  assert.equal((await biz('GET', '/books', undefined, null)).status, 401);
  assert.equal((await biz('GET', '/books', undefined, buyer)).status, 403);
  assert.equal((await sell('ins1', 1, 30, {}, clerk)).status, 403);
  store.storeStaff.m1.perms = ['sales'];
  assert.equal((await sell('ins1', 1, 5)).data.code, 'CART_CHANGED');
  assert.equal((await sell('ins1', 11, 330)).data.code, 'OUT_OF_STOCK');
  assert.equal((await sell('ins1', 2, 60, {}, clerk)).status, 201);
  assert.equal((await sell('ins1', 2, 60, {}, clerk)).data.duplicate, true);
  assert.equal(store.listings[id].stock, 8);
  assert.equal((await sell('ins2', 1, 25, { discount: 5 }, clerk)).status, 403);
  assert.equal((await sell('ins2', 1, 30, { credit: true, customer: { name: 'سالم' } }, clerk)).status, 403);
  assert.equal((await sell('ins2', 2, 50, { discount: 10 })).status, 201);
  const credit = await sell('ins3', 1, 30, { credit: true, paid: 10, customer: { name: 'سالم', phone: '0558419999' } });
  assert.equal(credit.status, 201, JSON.stringify(credit.data));
  const b = await books();
  const row = b.items.find((x) => x.id === id);
  assert.deepEqual([row.sold, row.stock, row.soldTotal, row.profit], [5, 5, 140, 40]);
  assert.deepEqual([b.summary.revenue, b.summary.profit, b.summary.debts, b.summary.stockCost], [140, 40, 20, 100]);
  const seen = await books(clerk);
  assert.ok(!/"(cost|margin|profit|stockCost|debts)":/.test(JSON.stringify(seen)), 'owner numbers leaked to staff');
  // تغيير التكلفة لاحقاً لا يغير ربح ما بيع.
  await new Promise((ok) => setTimeout(ok, 5));
  assert.equal((await edit({ cost: 28 })).status, 200);
  assert.equal((await books()).summary.profit, 40);
  assert.equal((await biz('POST', '/sales/ins3/return', {}, buyer)).status, 403);
  assert.equal((await biz('POST', '/sales/ins3/return', {})).status, 200);
  assert.equal((await biz('POST', '/sales/ins3/return', {})).status, 409);
  assert.equal(store.listings[id].stock, 6);
  assert.equal((await books()).summary.debts, 0);
  await set({ 'store.instantOn': false });
  assert.equal((await sell('ins4', 1, 30)).data.code, 'FEATURE_DISABLED');
  await set({ 'store.instantOn': true });
});

test('debts ledger: entries, payments, limits and ownership', async () => {
  const debt = (body, u) => biz('POST', '/debts', body, u);
  assert.equal((await biz('GET', '/debts', undefined, clerk)).status, 403);
  assert.equal((await debt({ type: 'debt', amount: 0, entryId: 'e100', customer: { name: 'هند' } })).status, 400);
  assert.equal((await debt({ type: 'debt', amount: 50, entryId: 'e100', customer: { name: 'هند', phone: '12' } })).status, 400);
  const made = await debt({ type: 'debt', amount: 50, entryId: 'e100', customer: { name: 'هند' }, note: 'بضاعة سابقة' });
  assert.equal(made.status, 201);
  const cid = made.data.customer.id;
  assert.equal((await debt({ type: 'debt', amount: 50, entryId: 'e100', customer: { id: cid } })).data.customer.balance, 50);
  assert.equal((await debt({ type: 'payment', amount: 60, entryId: 'e101', customer: { id: cid } })).status, 400);
  assert.equal((await biz('DELETE', `/debts/${cid}`)).status, 409);
  assert.equal((await debt({ type: 'payment', amount: 50, entryId: 'e101', customer: { id: cid } })).data.customer.balance, 0);
  // عميل متجر آخر لا يُستخدم هنا.
  store.partners[other.userId] = { userId: other.userId, type: 'store', status: 'approved', businessName: 'آخر', createdAt: new Date().toISOString() };
  assert.equal((await call('POST', `/api/business/${other.userId}/debts`, { type: 'debt', amount: 5, entryId: 'e102', customer: { id: cid } }, other.token)).status, 404);
  for (const t of ['store_costs', 'store_debtors', 'store_debt_entries', 'store_instant_sales', 'store_instant_items']) assert.ok(TABLES[t].rows(store).length, t);
  assert.equal((await biz('DELETE', `/debts/${cid}`)).status, 200);
  await set({ 'store.debtsOn': false });
  assert.equal((await biz('GET', '/debts')).data.code, 'FEATURE_DISABLED');
  await set({ 'store.debtsOn': true });
});

test('delivery can be stopped by the store or by the administration', async () => {
  const order = (oid, mode) => call('POST', '/api/requests/cart', { id: oid, items: [{ id, qty: 1 }], total: 30, mode, location: at }, buyer.token);
  assert.equal((await biz('PATCH', '', { delivery: false }, clerk)).status, 403);
  assert.equal((await biz('PATCH', '', { delivery: false })).data.delivery, false);
  assert.equal((await call('GET', `/api/listings/${id}`)).data.listing.pickupOnly, true);
  assert.equal((await order('dl1', 'delivery')).data.code, 'DELIVERY_OFF');
  assert.equal((await order('dl1', 'pickup')).status, 200);
  assert.equal((await call('PATCH', `/api/admin/partners/${shop.userId}/store`, { delivery: true }, await owner())).status, 200);
  assert.equal((await order('dl2', 'delivery')).status, 200);
  await set({ 'cart.delivery': false });
  assert.equal((await order('dl3', 'delivery')).data.code, 'DELIVERY_OFF');
  await set({ 'cart.delivery': true });
});
