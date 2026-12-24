'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const T = require('./helpers').start('order-screens');
const { call, loginUser, owner, store } = T;

const user = (n) => loginUser(`+96655850${String(n).padStart(4, '0')}`);
const PHOTOS = { images: [1, 2, 3, 4].map((i) => `https://cdn.example.com/${i}.jpg`), videoUrl: 'https://cdn.example.com/v.mp4' };
const at = { lat: 24.7, lng: 46.6, city: 'الرياض' };
const set = async (changes) => assert.equal((await call('PUT', '/api/admin/control', { changes }, await owner())).status, 200);
let shop, other, buyer, item, screen, token;
const own = (method, path = '', body, u = shop) => call(method, `/api/business/${shop.userId}/screens${path}`, body, u && u.token);
const board = (t = token) => call('GET', '/api/screen', undefined, t);
const order = (id) => call('POST', '/api/requests/cart', { id, items: [{ id: item, qty: 1 }], total: 40, mode: 'delivery', location: at, address: 'شقة 4' }, buyer.token);
const move = (id, body, t = token) => call('POST', `/api/screen/orders/${id}/status`, body, t);
const activate = async () => {
  const c = await own('POST', `/${screen}/code`);
  assert.equal(c.status, 200, JSON.stringify(c.data));
  assert.match(c.data.code, /^\d{8}$/);
  return c.data.code;
};

test('only the store owner creates screens, and a one-time code links one device', async () => {
  [shop, other, buyer] = [await user(1), await user(2), await user(3)];
  for (const u of [shop, other]) store.partners[u.userId] = { userId: u.userId, type: 'restaurant', status: 'approved', businessName: 'مطعم', createdAt: new Date().toISOString() };
  const made = await call('POST', '/api/listings', { ...PHOTOS, title: 'برجر لحم', description: 'وجبة', priceSar: 40, categoryId: 'food_pizza', condition: 'جديد', location: at, storeId: shop.userId }, shop.token);
  assert.equal(made.status, 201, JSON.stringify(made.data));
  item = made.data.listing.id;
  assert.equal((await own('POST', '', { name: 'المطبخ', perms: ['reply'] }, null)).status, 401);
  assert.equal((await own('POST', '', { name: 'المطبخ', perms: ['reply'] }, other)).status, 403);
  assert.equal((await own('POST', '', { name: 'المطبخ', perms: ['owner'] })).status, 400);
  const r = await own('POST', '', { name: 'المطبخ', perms: ['reply', 'progress'] });
  assert.equal(r.status, 201, JSON.stringify(r.data));
  screen = r.data.screen.id;
  const code = await activate();
  assert.ok(!JSON.stringify(store.orderScreens).includes(code));
  assert.equal((await call('POST', '/api/screen/activate', { code: '1' })).status, 401);
  const a = await call('POST', '/api/screen/activate', { code });
  assert.equal(a.status, 200, JSON.stringify(a.data));
  token = a.data.token;
  assert.equal((await call('POST', '/api/screen/activate', { code })).status, 401, 'the code works once');
  assert.ok(!/codeHash|session/.test(JSON.stringify((await own('GET')).data)));
});

test('a screen sees and moves its own store orders within its permissions', async () => {
  assert.equal((await order('sc1')).status, 200);
  assert.equal((await order('sc2')).status, 200);
  assert.equal((await board('x')).status, 401);
  assert.equal((await board(shop.token)).status, 401);
  // رمز الشاشة لا يفتح أي مسار آخر.
  for (const p of ['/api/auth/me', '/api/requests/cart', `/api/business/${shop.userId}`]) assert.equal((await call('GET', p, undefined, token)).status, 401, p);
  assert.equal((await call('GET', '/api/admin/users', undefined, token)).status, 401);
  let b = (await board()).data;
  assert.deepEqual([b.orders.map((o) => o.no), b.orders[0].address, b.orders[0].location], [[1, 2], undefined, undefined]);
  assert.equal((await move('sc1', { status: 'accepted', prepMinutes: 15 })).status, 200);
  assert.equal((await move('sc2', { status: 'rejected', reason: 'ازدحام' })).status, 200);
  assert.equal((await move('sc2', { status: 'accepted' })).status, 409);
  assert.equal(store.cartOrders.sc1.handledBy.name, 'المطبخ');
  b = (await board()).data;
  assert.deepEqual([b.orders.length, b.done.length, b.orders[0].phone], [1, 0, undefined]);
  assert.equal((await call('PATCH', '/api/screen', { closed: true }, token)).status, 403);
  assert.equal((await call('GET', '/api/screen/items', undefined, token)).status, 403);
  assert.equal((await own('PATCH', `/${screen}`, { perms: ['reply', 'progress', 'pause', 'stock', 'history', 'contact'] })).status, 200);
  b = (await board()).data;
  assert.deepEqual([b.done.length, b.orders[0].address, Boolean(b.orders[0].phone)], [1, 'شقة 4', true]);
  assert.equal((await call('PATCH', '/api/screen', { closed: true }, token)).data.closed, true);
  assert.equal((await call('PATCH', '/api/screen', { closed: false }, token)).status, 200);
  assert.equal((await call('PATCH', `/api/screen/items/${item}`, { active: false }, token)).data.items[0].active, false);
  assert.equal((await call('PATCH', '/api/screen/items/nope', { active: false }, token)).status, 404);
  // طلب متجر آخر لا تصله الشاشة.
  store.cartOrders.zz = { ...store.cartOrders.sc1, id: 'zz', sellerId: other.userId };
  assert.equal((await move('zz', { status: 'ready' })).status, 404);
  delete store.cartOrders.zz;
});

test('the same board opens from the owner account, and stopping cuts the device at once', async () => {
  const mine = (u) => call('GET', `/api/business/${shop.userId}/board`, undefined, u.token);
  assert.equal((await mine(shop)).data.orders.length, 1);
  assert.equal((await mine(other)).status, 403);
  const stop = async (stopped, t) => call('PATCH', `/api/admin/partners/${shop.userId}/screens/${screen}`, { stopped }, t);
  assert.equal((await stop(true, shop.token)).status, 401);
  assert.equal((await stop(true, await owner())).status, 200);
  assert.equal((await board()).data.code, 'SCREEN_STOPPED');
  assert.equal((await own('DELETE', `/${screen}`)).status, 403);
  assert.equal((await stop(false, await owner())).status, 200);
  await set({ 'store.screensOn': false });
  assert.equal((await board()).status, 403);
  await set({ 'store.screensOn': true });
  assert.equal((await board()).status, 200);
  // جهاز جديد يخرج السابق.
  const next = await call('POST', '/api/screen/activate', { code: await activate() });
  assert.equal((await board()).status, 401);
  token = next.data.token;
  assert.equal((await call('POST', '/api/screen/logout', {}, token)).status, 200);
  assert.equal((await board()).status, 401);
  assert.equal((await own('DELETE', `/${screen}`)).status, 200);
});
