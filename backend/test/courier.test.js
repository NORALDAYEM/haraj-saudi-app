'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const T = require('./helpers').start('courier');
const { call, loginUser, owner, makeAdmin, store } = T;

const user = (n) => loginUser(`+96655830${String(n).padStart(4, '0')}`);
const PHOTOS = { images: [1, 2, 3, 4].map((i) => `https://cdn.example.com/${i}.jpg`), videoUrl: 'https://cdn.example.com/v.mp4' };
const shopAt = { lat: 24.7, lng: 46.6, city: 'الرياض' };
const home = { lat: 24.73, lng: 46.63, city: 'الرياض' };
const driver = async (n, kind, lat, services) => {
  const u = await user(n);
  store.partners[u.userId] = { userId: u.userId, type: 'driver', status: 'approved', businessName: `مندوب ${n}`, vehicle: { kind, plate: '1' }, services, createdAt: new Date().toISOString() };
  assert.equal((await call('POST', '/api/partner/online', { online: true, lat, lng: 46.6 }, u.token)).status, 200);
  return u;
};
const jobs = async (d) => (await call('GET', '/api/partner/jobs', undefined, d.token)).data;
const off = () => Object.values(store.partners).forEach((p) => (p.online = false));
const dish = async (shop, title, priceSar) => {
  store.partners[shop.userId] = store.partners[shop.userId] || { userId: shop.userId, type: 'restaurant', status: 'approved', businessName: 'مطعم', docs: {}, sections: [], createdAt: new Date().toISOString() };
  return (await call('POST', '/api/listings', { ...PHOTOS, title, description: 'وجبة', priceSar, categoryId: 'food_pizza', storeId: shop.userId, condition: 'جديد', location: shopAt }, shop.token)).data.listing.id;
};
const move = (token, id, status) => call('POST', `/api/requests/cart/${id}/status`, { status }, token);

test('restaurant order: quoted, taken by the nearest fitting courier, closed by the codes', async () => {
  const [shop, buyer] = [await user(1), await user(2)];
  const id = await dish(shop, 'بيتزا', 30);
  const items = [{ id, qty: 2 }];
  const lorry = await driver(3, 'lorry', 24.7);
  const rider = await driver(4, 'motorcycle', 24.72);
  const body = { items, total: 60, location: home };
  assert.equal((await call('POST', '/api/requests/cart/quote', body)).status, 401);
  const q = (await call('POST', '/api/requests/cart/quote', body, buyer.token)).data;
  assert.equal(q.courier.vehicle, 'motorcycle');
  const send = (deliveryFee, x = {}) => call('POST', '/api/requests/cart', { id: 'cr1', mode: 'delivery', ...body, ...x, deliveryFee }, buyer.token);
  assert.equal((await send(q.courier.fee - 1)).data.code, 'CART_CHANGED');
  const sent = await send(q.courier.fee);
  assert.equal(sent.status, 200, JSON.stringify(sent.data));
  assert.equal(sent.data.order.delivery.status, 'waiting');
  assert.equal(store.shippingRequests.dl_cr1, undefined);

  await move(shop.token, 'cr1', 'accepted');
  // اللوري أقرب لكنه لا يناسب، فيصل الطلب للدباب.
  assert.deepEqual([(await jobs(lorry)).available.length, (await jobs(rider)).available.map((j) => j.id)], [0, ['dl_cr1']]);
  assert.equal((await call('POST', '/api/partner/jobs/dl_cr1/accept', {}, lorry.token)).status, 409);
  const ping = await call('POST', '/api/partner/online', { lat: 24.72, lng: 46.6 }, rider.token);
  assert.equal(ping.data.offer, 'dl_cr1');
  const job = (await jobs(rider)).available[0];
  assert.deepEqual([job.cart.goods, job.cart.collect, job.needsPhotos, job.priceMin === job.priceMax, job.cart.sellerPhone], [60, 60 + q.courier.fee, false, true, '']);
  assert.equal((await call('POST', '/api/partner/jobs/dl_cr1/offer', { price: q.courier.fee + 5 }, rider.token)).data.code, 'PRICE_RANGE');
  assert.equal((await call('POST', '/api/partner/jobs/dl_cr1/accept', {}, rider.token)).status, 200);

  const seen = async (u, side) => (await call('GET', '/api/requests/cart', undefined, u.token)).data[side].find((o) => o.id === 'cr1');
  const r = store.shippingRequests.dl_cr1;
  assert.deepEqual([(await seen(shop, 'incoming')).delivery.code, (await seen(buyer, 'mine')).delivery.code], [r.pickupCode, r.deliveryCode]);
  // البائع لا يُنهي ما مع المندوب، والمشتري لا يلغيه من مسار الشحن.
  assert.equal((await move(shop.token, 'cr1', 'ready')).status, 200);
  assert.equal((await move(shop.token, 'cr1', 'delivered')).status, 409);
  assert.equal((await call('POST', '/api/requests/shipping/dl_cr1/cancel', {}, buyer.token)).status, 409);
  const step = (status, code) => call('POST', '/api/partner/jobs/dl_cr1/status', { status, code }, rider.token);
  assert.equal((await step('onTheWay', '0000')).status, 400);
  const PIC = `https://x.example.com/api/media/${'a'.repeat(32)}`;
  const receipt = (body, who = rider) => call('POST', '/api/partner/jobs/dl_cr1/receipt', body, who.token);
  assert.equal((await receipt({ amount: 60, photos: [PIC] })).status, 409);
  store.control.values['cart.receipt'] = 'required';
  const missing = await step('onTheWay', r.pickupCode);
  assert.deepEqual([missing.status, missing.data.code, r.status], [400, 'RECEIPT_REQUIRED', 'assigned']);
  const withReceipt = (x) => call('POST', '/api/partner/jobs/dl_cr1/status', { status: 'onTheWay', code: r.pickupCode, receipt: x }, rider.token);
  for (const x of [{ amount: 60 }, { amount: 0, photos: [PIC] }, { amount: '60', photos: [PIC] }, { amount: 60, photos: ['https://evil.example.com/x.jpg'] }]) assert.equal((await withReceipt(x)).status, 400);
  assert.equal((await withReceipt({ amount: 60, photos: [PIC] })).status, 200);
  delete store.control.values['cart.receipt'];
  assert.equal((await seen(shop, 'incoming')).delivery.code, '');
  const alerts = () => store.notifications.filter((n) => n.audience === shop.userId && /الفاتورة مختلف/.test(n.title)).length;
  assert.equal(alerts(), 0);
  // التصحيح للمندوب نفسه فقط، والفرق الكبير ينبّه المتجر مرة واحدة.
  assert.equal((await call('POST', '/api/partner/jobs/dl_cr1/receipt', { amount: 60, photos: [PIC] })).status, 401);
  assert.equal((await receipt({ amount: 60, photos: [PIC] }, lorry)).status, 403);
  assert.equal((await receipt({ amount: 75.5, photos: [PIC] })).status, 200);
  assert.equal((await receipt({ amount: 75.5, photos: [PIC] })).status, 200);
  assert.equal(alerts(), 1);
  assert.equal((await seen(buyer, 'mine')).delivery.receipt.amount, 75.5);
  assert.equal((await jobs(rider)).mine[0].cart.receipt.photos.length, 1);
  assert.equal((await step('delivered', r.deliveryCode)).status, 200);
  assert.equal((await seen(buyer, 'mine')).status, 'delivered');
  assert.equal((await receipt({ amount: 60, photos: [PIC] })).status, 409);
  assert.equal(store.shippingRequests.dl_cr1.commissionRecorded, true);
  off();
});

test('the seller delivers it himself before a courier takes it; a new courier after a cancelled one', async () => {
  const [shop, buyer] = [await user(11), await user(12)];
  const id = await dish(shop, 'فطيرة', 10);
  const order = async (oid) => {
    const body = { items: [{ id, qty: 1 }], total: 10, location: home };
    const fee = (await call('POST', '/api/requests/cart/quote', body, buyer.token)).data.courier.fee;
    assert.equal((await call('POST', '/api/requests/cart', { id: oid, mode: 'delivery', ...body, deliveryFee: fee }, buyer.token)).status, 200);
    await move(shop.token, oid, 'accepted');
  };
  await order('cs1');
  await move(shop.token, 'cs1', 'delivered');
  assert.equal(store.shippingRequests.dl_cs1.status, 'cancelled');
  await order('cs2');
  assert.equal((await call('PATCH', '/api/admin/requests/shipping/dl_cs2', { status: 'cancelled' }, await owner())).status, 200);
  await move(shop.token, 'cs2', 'ready');
  assert.equal(store.shippingRequests[store.cartOrders.cs2.shippingId].status, 'pending');
  assert.notEqual(store.cartOrders.cs2.shippingId, 'dl_cs2');
});

test('drivers receive only the kinds of orders they chose', async () => {
  off();
  const [a, b, customer] = [await driver(21, 'sedan', 24.7), await driver(22, 'sedan', 24.75), await user(23)];
  const set = (services) => call('PATCH', '/api/partner/me', { services }, a.token);
  assert.equal((await set([])).status, 400);
  assert.equal((await set(['junk'])).status, 400);
  assert.deepEqual((await set(['delivery', 'parcel'])).data.partner.services, ['parcel', 'delivery']);
  await call('POST', '/api/requests/shipping', { id: 'rd-1', service: 'ride', vehicle: 'sedan', pickup: shopAt, dropoff: home }, customer.token);
  const has = async (d) => (await jobs(d)).available.some((j) => j.id === 'rd-1');
  assert.deepEqual([await has(a), await has(b)], [false, true]);
  off();
});

test('support: each party about its order, routed to the agents of that section', async () => {
  const [buyer, stranger] = [await user(2), await user(31)];
  const say = (u, body) => call('POST', '/api/support/ticket', body, u.token);
  assert.equal((await say(stranger, { text: 'مشكلة', ref: { kind: 'cart', id: 'cr1' } })).status, 404);
  const rider = await user(4);
  const mine = (await say(buyer, { text: 'الطلب ناقص', ref: { kind: 'cart', id: 'cr1' } })).data.ticket;
  const his = (await say(rider, { text: 'العميل لا يرد', ref: { kind: 'shipping', id: 'dl_cr1' } })).data.ticket;
  assert.deepEqual([mine.category, mine.partyLabel, his.category, his.partyLabel], ['orders', 'العميل', 'shipping', 'المندوب']);
  // عن الطلب نفسه: المحادثة نفسها. والعامة منفصلة.
  assert.equal((await say(buyer, { text: 'أين الرد', ref: { kind: 'cart', id: 'cr1' } })).data.ticket.id, mine.id);
  const general = (await say(buyer, { text: 'سؤال عام', category: 'listing' })).data.ticket;
  assert.notEqual(general.id, mine.id);
  assert.equal((await call('GET', '/api/support/tickets', undefined, buyer.token)).data.tickets.length, 2);
  assert.equal((await call('GET', `/api/support/ticket?id=${mine.id}`, undefined, stranger.token)).data.ticket, null);

  const orders = await makeAdmin('orders1', ['support.chat', 'support.close']);
  store.admins.orders1.limits = { support: ['orders', 'shipping'] };
  const list = async () => (await call('GET', '/api/admin/support', undefined, orders)).data;
  assert.deepEqual((await list()).tickets.map((t) => t.id).sort(), [mine.id, his.id].sort());
  assert.deepEqual(Object.keys((await list()).categories).sort(), ['orders', 'shipping']);
  for (const [m, p] of [['GET', ''], ['POST', '/claim'], ['POST', '/close'], ['POST', '/messages']]) assert.equal((await call(m, `/api/admin/support/${general.id}${p}`, m === 'GET' ? undefined : { text: 'x' }, orders)).status, 404);
  assert.equal((await call('POST', `/api/admin/support/${mine.id}/claim`, {}, orders)).status, 200);
  // التحويل يخرجها من قسمه.
  assert.equal((await call('POST', `/api/admin/support/${mine.id}/transfer`, { category: 'nope' }, orders)).status, 400);
  assert.equal((await call('POST', `/api/admin/support/${mine.id}/transfer`, { category: 'payment' }, orders)).status, 200);
  assert.equal((await call('GET', `/api/admin/support/${mine.id}`, undefined, orders)).status, 404);
  assert.deepEqual([store.support[mine.id].status, store.support[mine.id].agent], ['waiting', null]);
  assert.equal((await call('POST', '/api/support/ticket/close', { ticketId: his.id }, buyer.token)).status, 404);
});
