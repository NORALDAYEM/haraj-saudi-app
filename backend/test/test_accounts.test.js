'use strict';
// حسابات التجربة وعزلها، وترقية المستخدم من الإدارة.
const test = require('node:test');
const assert = require('node:assert');
const S = require('./helpers').start('test-accounts');
const { call, store } = S;

const spot = { lat: 24.7, lng: 46.7, accuracy: 5, label: 'الرياض' };

test('ترقية مستخدم مسجل: بصلاحيتها فقط، وبلا طلبات جارية، ويمكن إعادته', async () => {
  const u = await S.loginUser('+966501230001');
  const path = `/api/admin/users/${u.userId}/account-type`;
  assert.equal((await call('POST', path, { type: 'restaurant' })).status, 401);
  assert.equal((await call('POST', path, { type: 'restaurant' }, u.token)).status, 401);
  assert.equal((await call('POST', path, { type: 'restaurant' }, await S.makeAdmin('viewer1', ['users.view']))).status, 403);
  const admin = await S.makeAdmin('maker1', ['partners.create', 'users.view']);
  assert.equal((await call('POST', path, { type: 'restaurant' }, S.aged(admin))).status, 428, 'تأكيد كلمة المرور');
  assert.equal((await call('POST', path, { type: 'nope' }, admin)).status, 400);
  assert.equal((await call('POST', path, { type: 'customer' }, admin)).status, 409);
  const up = await call('POST', path, { type: 'restaurant', businessName: 'مطعم الواحة' }, admin);
  assert.equal(up.status, 200, JSON.stringify(up.data));
  assert.equal(up.data.account.partnerType, 'restaurant');
  assert.equal((await call('GET', '/api/auth/me', undefined, u.token)).data.user.partner.type, 'restaurant');
  store.cartOrders.busy = { id: 'busy', userId: 'x', sellerId: u.userId, status: 'accepted', items: [], createdAt: new Date().toISOString() };
  assert.equal((await call('POST', path, { type: 'driver' }, admin)).status, 409);
  delete store.cartOrders.busy;
  assert.equal((await call('POST', path, { type: 'driver', vehicle: { kind: 'sedan', plate: 'ABC 1234' } }, admin)).data.account.kind, 'driver');
  assert.equal(store.partners[u.userId].businessName, 'مطعم الواحة');
  assert.equal((await call('POST', path, { type: 'customer' }, admin)).data.account.kind, 'customer');
  const scoped = await S.makeAdmin('maker2', ['partners.create'], { limits: { countries: ['SD'] } });
  assert.equal((await call('POST', path, { type: 'merchant' }, scoped)).status, 403);
});

test('حساب التجربة: التنقل لصاحبه فقط، وعالمه معزول عن المستخدمين', async () => {
  const t = await S.loginUser('+966501230002', 'المختبر');
  const real = await S.loginUser('+966501230003', 'عميل حقيقي');
  const go = (role, token) => call('POST', '/api/test/switch', { role }, token);
  assert.equal((await go('driver', t.token)).status, 403, 'قبل التفعيل');
  const path = `/api/admin/users/${t.userId}/tester`;
  assert.equal((await call('POST', path, { on: true }, await S.makeAdmin('viewer2', ['users.view']))).status, 403);
  assert.equal((await call('POST', path, { on: true }, await S.owner())).status, 200);
  assert.equal((await go('driver')).status, 401);
  assert.equal((await go('driver', real.token)).status, 403);
  assert.equal((await go('owner', t.token)).status, 403);
  const p = {};
  for (const r of ['customer', 'driver', 'merchant', 'restaurant']) {
    const s = await go(r, t.token);
    assert.equal(s.status, 200, JSON.stringify(s.data));
    p[r] = s.data;
    const me = (await call('GET', '/api/auth/me', undefined, s.data.token)).data.user;
    assert.equal(me.test.role, r);
    assert.equal(me.hasPassword, true);
    if (r !== 'customer') assert.deepEqual([me.partner.type, me.partner.status], [r, 'approved']);
  }
  assert.equal((await go('me', p.driver.token)).data.userId, t.userId);
  assert.equal((await call('GET', '/api/auth/me', undefined, real.token)).data.user.test, null);

  // إعلان متجر التجربة لا يراه الزائر ولا المستخدم الحقيقي، ويراه عميل التجربة.
  const at = new Date().toISOString();
  store.listings.tl1 = { id: 'tl1', userId: p.restaurant.userId, title: 'وجبة تجربة', priceSar: 10, status: 'active', categoryId: store.content.categories[0].id, images: [], createdAt: at, updatedAt: at, expiresAt: new Date(Date.now() + 9e7).toISOString(), country: 'SA', location: spot };
  store.listings.rl1 = { ...store.listings.tl1, id: 'rl1', userId: real.userId, title: 'إعلان حقيقي' };
  const ids = async (token) => (await call('GET', '/api/listings?limit=50', undefined, token)).data.listings.map((l) => l.id);
  assert.deepEqual([await ids(), await ids(real.token), await ids(p.customer.token)], [['rl1'], ['rl1'], ['tl1']]);
  for (const token of [undefined, real.token, t.token]) assert.equal((await call('GET', '/api/listings/tl1', undefined, token)).status, 404);
  assert.equal((await call('GET', '/api/listings/tl1', undefined, p.customer.token)).status, 200);
  assert.equal((await call('GET', `/api/users/${p.driver.userId}`)).status, 404);
  assert.equal((await call('GET', `/api/users/${p.driver.userId}`, undefined, real.token)).status, 404);
  const stores = (await call('GET', '/api/stores')).data.stores.map((x) => x.userId);
  assert.ok(!stores.includes(p.restaurant.userId));

  // إجراء عبر الحدود مرفوض من الجهتين.
  for (const [token, id] of [[real.token, 'tl1'], [p.customer.token, 'rl1']]) {
    assert.equal((await call('POST', `/api/listings/${id}/comments`, { text: 'مرحبا' }, token)).data.code, 'TEST_ONLY');
    assert.equal((await call('POST', '/api/requests/purchase', { id: `px_${id}`, listingId: id, offerPrice: 5, location: spot }, token)).data.code, 'TEST_ONLY');
  }
  assert.equal((await call('POST', `/api/users/${real.userId}/follow`, {}, p.customer.token)).data.code, 'TEST_ONLY');

  // مشوار التجربة لسائق التجربة وحده، والمشوار الحقيقي لا يصله.
  const live = { lat: 24.7, lng: 46.7, at: new Date().toISOString() };
  store.partners[real.userId] = { userId: real.userId, type: 'driver', status: 'approved', online: true, lastLocation: live, vehicle: { kind: 'sedan' } };
  Object.assign(store.partners[p.driver.userId], { online: true, lastLocation: live });
  const ride = (id) => ({ id, vehicle: 'sedan', service: 'ride', pickup: spot, dropoff: { ...spot, lat: 24.75 } });
  const third = await S.loginUser('+966501230004');
  assert.equal((await call('POST', '/api/requests/shipping', ride('ride_test'), p.customer.token)).status, 200);
  assert.equal((await call('POST', '/api/requests/shipping', ride('ride_real'), third.token)).status, 200);
  const jobs = async (token) => (await call('GET', '/api/partner/jobs', undefined, token)).data.available.map((j) => j.id);
  assert.deepEqual([await jobs(real.token), await jobs(p.driver.token)], [['ride_real'], ['ride_test']]);
  assert.equal((await call('POST', '/api/partner/jobs/ride_real/accept', {}, p.driver.token)).status, 409);
  assert.equal((await call('POST', '/api/partner/jobs/ride_test/accept', {}, real.token)).status, 409);
  assert.equal((await call('POST', '/api/partner/jobs/ride_test/accept', {}, p.driver.token)).status, 200);

  // الإيقاف ينهي جلسات حساباته ويمنع التنقل.
  assert.equal((await call('POST', path, { on: false }, await S.owner())).status, 200);
  assert.equal((await call('GET', '/api/auth/me', undefined, p.driver.token)).status, 401);
  assert.equal((await go('driver', t.token)).status, 403);
});
