'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const T = require('./helpers').start('cart-orders');
const { call, loginUser, owner, makeAdmin, store } = T;
const { TABLES } = require('../db_schema');

const user = (n) => loginUser(`+96655820${String(n).padStart(4, '0')}`);
const PHOTOS = { images: [1, 2, 3, 4].map((i) => `https://cdn.example.com/${i}.jpg`), videoUrl: 'https://cdn.example.com/v.mp4' };
const at = { lat: 24.7, lng: 46.6, city: 'الرياض' };
const dish = async (u, title, priceSar, categoryId = 'food_pizza') => {
  // أصناف قسم المتاجر من حساب أعمال فقط.
  store.partners[u.userId] = store.partners[u.userId] || { userId: u.userId, type: 'restaurant', status: 'approved', businessName: 'مطعم', docs: {}, sections: [], createdAt: new Date().toISOString() };
  const r = await call('POST', '/api/listings', { ...PHOTOS, title, description: 'وجبة', priceSar, categoryId, condition: 'جديد', location: at, storeId: u.userId }, u.token);
  assert.equal(r.status, 201, JSON.stringify(r.data));
  return r.data.listing.id;
};
const send = (token, id, items, total, extra = {}) => call('POST', '/api/requests/cart', { id, items, total, mode: 'delivery', location: at, ...extra }, token);
const move = (token, id, status) => call('POST', `/api/requests/cart/${id}/status`, { status }, token);
const notes = (uid) => store.notifications.filter((n) => n.kind === 'cart' && n.audience === uid).map((n) => n.title);

test('cart order: priced by the server, accepted by the seller, seen by both sides only', async () => {
  const [shop, buyer, other] = [await user(1), await user(2), await user(3)];
  const [a, b] = [await dish(shop, 'بيتزا خضار', 25), await dish(shop, 'عصير', 7.5, 'food_juice')];
  const items = [{ id: a, qty: 2 }, { id: b, qty: 1 }];
  assert.equal((await send(undefined, 'ct1', items, 57.5)).status, 401);
  // سعر من الجوال لا يطابق الخادم.
  const wrong = await send(buyer.token, 'ct1', items, 5);
  assert.deepEqual([wrong.status, wrong.data.code], [409, 'CART_CHANGED']);
  const ok = await send(buyer.token, 'ct1', items, 57.5, { note: 'بلا بصل', address: 'شقة 4' });
  assert.equal(ok.status, 200, JSON.stringify(ok.data));
  assert.deepEqual([ok.data.order.total, ok.data.order.status, ok.data.order.items.map((i) => i.price)], [57.5, 'pending', [25, 7.5]]);
  // إعادة الإرسال لا تنشئ طلباً ثانياً ولا إشعاراً ثانياً.
  assert.equal((await send(buyer.token, 'ct1', items, 57.5)).data.duplicate, true);
  assert.equal((await send(other.token, 'ct1', items, 57.5)).status, 409);
  assert.deepEqual(notes(shop.userId), ['طلب جديد من السلة 🛒']);

  const incoming = async () => (await call('GET', '/api/requests/cart', undefined, shop.token)).data.incoming[0];
  assert.equal((await incoming()).phone, undefined);
  assert.equal((await move(other.token, 'ct1', 'accepted')).status, 404);
  assert.equal((await move(buyer.token, 'ct1', 'accepted')).status, 409);
  assert.equal((await move(shop.token, 'ct1', 'delivered')).status, 409);
  assert.equal((await move(shop.token, 'ct1', 'accepted')).status, 200);
  assert.equal((await incoming()).phone, '+966558200002');
  // بعد القبول لا يلغي المشتري، ولا من مسار الإلغاء العام.
  assert.equal((await move(buyer.token, 'ct1', 'cancelled')).status, 409);
  assert.equal((await call('POST', '/api/requests/cart/ct1/cancel', {}, buyer.token)).status, 404);
  assert.equal((await move(shop.token, 'ct1', 'ready')).status, 200);
  assert.equal((await move(shop.token, 'ct1', 'delivered')).status, 200);
  assert.equal((await incoming()).phone, undefined);
  assert.deepEqual(notes(buyer.userId), ['قُبل طلبك ✅', 'طلبك جاهز 🍽️', 'اكتمل طلبك']);
  assert.equal((await call('GET', '/api/requests/cart', undefined, other.token)).data.mine.length, 0);

  // الجداول: الطلب وأصنافه مرتبطة.
  assert.deepEqual(TABLES.cart_orders.rows(store).map((r) => [r.id, r.user_id, r.seller_id, r.total]), [['ct1', buyer.userId, shop.userId, 57.5]]);
  assert.deepEqual(TABLES.cart_order_items.rows(store).map((r) => [r.order_id, r.listing_id, r.qty]), [['ct1', a, 2], ['ct1', b, 1]]);
});

test('cart order: one seller, live items, sane quantities, not your own', async () => {
  const [s1, s2, buyer] = [await user(11), await user(12), await user(13)];
  const [a, b, sofa] = [await dish(s1, 'فطيرة', 10), await dish(s2, 'شاورما', 12), await dish(s1, 'كنب', 300, 'furniture')];
  const bad = async (items, total, extra, status = 400, token = buyer.token) => assert.equal((await send(token, 'cx1', items, total, extra)).status, status);
  await bad([], 0);
  await bad([{ id: a, qty: 1 }, { id: b, qty: 1 }], 22);
  for (const qty of [0, -1, 1.5, 51, '2', null]) await bad([{ id: a, qty }], 10);
  await bad([{ id: a, qty: 1 }, { id: a, qty: 1 }], 20);
  await bad([{ id: a, qty: 1 }], 10, { location: null });
  await bad([{ id: a, qty: 1 }], 10, {}, 400, s1.token);
  // قسم بلا سلة، ومعرّف موروث، وإعلان محذوف.
  await bad([{ id: sofa, qty: 1 }], 300, {}, 409);
  await bad([{ id: 'constructor', qty: 1 }], 10);
  await bad([{ id: 'missing1', qty: 1 }], 10, {}, 409);
  store.listings[a].status = 'hidden';
  await bad([{ id: a, qty: 1 }], 10, {}, 409);
  store.listings[a].status = 'active';
  await call('POST', `/api/users/${buyer.userId}/block`, {}, s1.token);
  store.blocks[s1.userId] = [buyer.userId];
  await bad([{ id: a, qty: 1 }], 10, {}, 403);
  store.blocks[s1.userId] = [];
  assert.equal((await send(buyer.token, 'cx1', [{ id: a, qty: 1 }], 10, { mode: 'pickup', location: null })).status, 200);
  assert.equal((await move(buyer.token, 'cx1', 'cancelled')).status, 200);
  assert.equal((await move(s1.token, 'cx1', 'accepted')).status, 409);
});

test('cart order: admin sees and moves it with the requests permissions', async () => {
  const [shop, buyer] = [await user(21), await user(22)];
  const a = await dish(shop, 'بيتزا جبن', 20);
  assert.equal((await send(buyer.token, 'ca1', [{ id: a, qty: 1 }], 20)).status, 200);
  const viewer = await makeAdmin('cartviewer', ['requests.view']);
  const none = await makeAdmin('cartnone', ['listings.view']);
  assert.equal((await call('GET', '/api/admin/requests?kind=cart', undefined, none)).status, 403);
  const seen = (await call('GET', '/api/admin/requests?kind=cart', undefined, viewer)).data.requests.find((r) => r.id === 'ca1');
  assert.notEqual(seen.phone, '+966558200022');
  assert.equal((await call('PATCH', '/api/admin/requests/cart/ca1', { status: 'cancelled' }, viewer)).status, 403);
  assert.equal((await call('PATCH', '/api/admin/requests/cart/ca1', { status: 'onTheWay' }, await owner())).status, 400);
  assert.equal((await call('PATCH', '/api/admin/requests/cart/ca1', { status: 'cancelled', adminNote: 'المطعم مغلق' }, await owner())).status, 200);
  assert.deepEqual([notes(buyer.userId), notes(shop.userId)], [['أُلغي الطلب'], ['طلب جديد من السلة 🛒', 'أُلغي الطلب']]);
});
