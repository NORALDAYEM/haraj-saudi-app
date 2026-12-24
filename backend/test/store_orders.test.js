'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const T = require('./helpers').start('store-orders');
const { call, loginUser, owner, makeAdmin, store } = T;
const { weekMinute } = require('../store_rules');

const user = (n) => loginUser(`+96655840${String(n).padStart(4, '0')}`);
const PHOTOS = { images: [1, 2, 3, 4].map((i) => `https://cdn.example.com/${i}.jpg`), videoUrl: 'https://cdn.example.com/v.mp4' };
const at = { lat: 24.7, lng: 46.6, city: 'الرياض' };
const set = async (values) => {
  const r = await call('PUT', '/api/admin/control', { changes: values, rev: undefined }, await owner());
  assert.equal(r.status, 200, JSON.stringify(r.data));
};
let shop, buyer, id;
const edit = (body, u = shop) => call('PATCH', `/api/listings/${id}`, body, u.token);
const shopSet = (body, u = shop) => call('PATCH', `/api/business/${shop.userId}`, body, u.token);
const order = (oid, qty, total) => call('POST', '/api/requests/cart', { id: oid, items: [{ id, qty }], total, mode: 'pickup' }, buyer.token);
const move = (oid, status, x = {}, u = shop) => call('POST', `/api/requests/cart/${oid}/status`, { status, ...x }, u.token);
const seen = async () => (await call('GET', `/api/listings/${id}`)).data.listing;

test('stock is reserved with each order and returns when declined', async () => {
  [shop, buyer] = [await user(1), await user(2)];
  store.partners[shop.userId] = { userId: shop.userId, type: 'restaurant', status: 'approved', businessName: 'مطعم', createdAt: new Date().toISOString() };
  const made = await call('POST', '/api/listings', { ...PHOTOS, title: 'برجر لحم', description: 'وجبة', priceSar: 40, categoryId: 'food_pizza', condition: 'جديد', location: at, storeId: shop.userId, stock: 5 }, shop.token);
  assert.equal(made.status, 201, JSON.stringify(made.data));
  id = made.data.listing.id;
  assert.equal((await seen()).stock, 5);
  assert.equal((await edit({ stock: -1 })).status, 400);
  assert.equal((await edit({ stock: 3 }, buyer)).status, 403);
  assert.equal((await order('so1', 4, 160)).status, 200);
  assert.equal((await seen()).stock, 1);
  assert.equal((await order('so2', 2, 80)).data.code, 'OUT_OF_STOCK');
  const wait = (u) => call('GET', '/api/requests/cart/waiting', undefined, u && u.token);
  assert.equal((await wait()).status, 401);
  assert.deepEqual([(await wait(shop)).data.orders.map((o) => o.id), (await wait(buyer)).data.orders.length], [['so1'], 0]);
  await set({ 'store.rejectReason': true });
  assert.equal((await move('so1', 'rejected')).data.code, 'REASON_REQUIRED');
  assert.equal((await move('so1', 'rejected', { reason: 'نفد الخبز' })).status, 200);
  assert.equal((await seen()).stock, 5);
  await set({ 'store.stockOn': false });
  assert.equal((await seen()).stock, null);
  assert.equal((await edit({ stock: 1 })).data.code, 'FEATURE_DISABLED');
  await set({ 'store.stockOn': true });
});

test('item offers and the store discount decide the price the buyer pays', async () => {
  assert.equal((await edit({ sale: { price: 40 } })).status, 400);
  assert.equal((await edit({ sale: { price: 1 } })).status, 400);
  assert.equal((await edit({ sale: { price: 30, until: '2020-01-01T00:00:00Z' } })).status, 400);
  assert.equal((await shopSet({ sale: { percent: 25 } }, buyer)).status, 403);
  assert.equal((await shopSet({ sale: { percent: 25 } })).status, 200);
  assert.deepEqual([(await seen()).priceSar, (await seen()).sale.price, (await seen()).sale.own], [40, 30, false]);
  assert.equal((await edit({ sale: { price: 20 } })).status, 200);
  assert.deepEqual([(await seen()).sale.price, (await seen()).sale.percent], [20, 50]);
  assert.equal((await order('sp1', 1, 40)).data.code, 'CART_CHANGED');
  assert.equal((await order('sp1', 1, 20)).status, 200);
  await set({ 'store.salesOn': false });
  assert.equal((await seen()).sale, null);
  await set({ 'store.salesOn': true });
  assert.equal((await edit({ sale: null })).status, 200);
  assert.equal((await shopSet({ sale: null })).status, 200);
  assert.equal((await seen()).sale, null);
});

test('no orders outside working hours, or while the store is stopped', async () => {
  const day = Math.floor(weekMinute('SA', Date.now()) / 1440);
  const only = (i) => Array.from({ length: 7 }, (_, x) => (x === i ? { from: '00:00', to: '00:00' } : null));
  assert.equal((await shopSet({ hours: [1, 2] })).status, 400);
  assert.equal((await shopSet({ hours: Array(7).fill(null) })).status, 400);
  assert.equal((await shopSet({ hours: only((day + 3) % 7) })).status, 200);
  const shut = await order('sh1', 1, 40);
  assert.deepEqual([shut.status, shut.data.code], [409, 'STORE_CLOSED']);
  assert.match((await seen()).closedText, /يفتح/);
  await shopSet({ hours: only(day) });
  assert.equal((await seen()).closedText, undefined);
  await shopSet({ closed: true });
  assert.equal((await order('sh1', 1, 40)).data.code, 'STORE_CLOSED');
  // الإدارة تعدّل المتجر وصنفه بصلاحيتها فقط.
  const [viewer, manager] = [await makeAdmin('viewer1', ['partners.view']), await makeAdmin('manager1', ['partners.view', 'partners.manage'])];
  const base = `/api/admin/partners/${shop.userId}/store`;
  assert.equal((await call('PATCH', base, { closed: false }, viewer)).status, 403);
  assert.equal((await call('PATCH', base, { closed: false, hours: null, sale: { percent: 10 } }, manager)).status, 200);
  assert.equal((await call('PATCH', `${base}/items/${id}`, { stock: 2, sale: { price: 35 } }, manager)).status, 200);
  assert.equal((await call('PATCH', `${base}/items/nope`, { stock: 2 }, manager)).status, 404);
  assert.deepEqual([(await seen()).stock, (await seen()).sale.price], [2, 35]);
  assert.equal((await call('GET', base, undefined, viewer)).data.list[0].price, 35);
  await set({ 'store.hoursRequired': true });
  assert.equal((await order('sh1', 1, 35)).data.code, 'STORE_CLOSED');
  await set({ 'store.hoursRequired': false });
});

test('preparation time, and an unanswered order is declined after the limit', async () => {
  await set({ 'store.prepTime': 'required' });
  assert.equal((await order('sx1', 1, 35)).status, 200);
  assert.equal((await move('sx1', 'accepted')).data.code, 'PREP_REQUIRED');
  assert.equal((await move('sx1', 'accepted', { prepMinutes: 0 })).status, 400);
  assert.ok((await move('sx1', 'accepted', { prepMinutes: 20 })).data.order.readyAt);
  await order('sx2', 1, 35);
  await set({ 'store.autoRejectMin': 5 });
  store.cartOrders.sx2.createdAt = new Date(Date.now() - 6 * 60000).toISOString();
  T.adminApi.cart.expire();
  assert.deepEqual([store.cartOrders.sx2.status, (await seen()).stock], ['rejected', 1]);
});
