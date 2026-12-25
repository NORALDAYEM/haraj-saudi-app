'use strict';
// تقرير الرئيسية: الأرقام صحيحة، ومحصورة بدول الحساب والدولة المفتوحة، وتطابق ما تعرضه الصفحات عند الضغط.
const { test } = require('node:test');
const assert = require('node:assert');
const { start } = require('./helpers');

const { store, call, owner, makeAdmin, loginUser } = start('dashboard');
const DAY = 86400000;
const ago = (d) => new Date(Date.now() - d * DAY).toISOString();
const report = async (token, q = '', cc) => (await call('GET', `/api/admin/dashboard${q}`, undefined, token, cc ? { 'x-admin-country': cc } : {}));

test('the report counts each country alone and matches the page it opens', async () => {
  const sa = (await loginUser('+966500000901'));
  const eg = (await loginUser('+201000000902'));
  const old = (await loginUser('+201000000903'));
  store.users[old.userId].createdAt = ago(10);
  const ad = (id, uid, country, x = {}) => { store.listings[id] = { id, userId: uid, title: id, country, status: 'active', categoryId: 'cars', images: [], createdAt: ago(1), expiresAt: ago(-5), ...x }; };
  ad('s1', sa.userId, 'SA');
  ad('e1', eg.userId, 'EG', { featuredUntil: ago(-2) });
  ad('e2', eg.userId, 'EG', { expiresAt: ago(1) });
  ad('e3', eg.userId, 'EG', { status: 'hidden' });
  store.shippingRequests.r1 = { id: 'r1', userId: eg.userId, status: 'delivered', createdAt: ago(1), deliveredAt: new Date(Date.parse(ago(1)) + 3600000).toISOString() };
  store.shippingRequests.r2 = { id: 'r2', userId: sa.userId, status: 'pending', createdAt: ago(2), late: { stage: 'pickup' } };

  const all = (await report(await owner())).data;
  assert.equal(all.users.total, 3);
  assert.equal(all.users.fresh, 2);
  assert.equal(all.market.active, 2);
  assert.deepEqual(all.countries.map((c) => [c.id, c.users, c.listings, c.orders]).sort(), [['EG', 2, 1, 1], ['SA', 1, 1, 1]]);
  assert.equal(all.todo.find((t) => t.id === 'late').count, 1);
  assert.equal(all.flows[0].minutes, 60);
  assert.equal(all.series.users.reduce((a, b) => a + b, 0), 2);
  assert.ok(all.system && all.app && all.money);

  assert.equal(all.hours.reduce((a, b) => a + b, 0), 6, 'four ads and two orders');
  assert.equal(all.market.nophoto, 2);
  assert.ok(all.care.tickets && all.care.reports);

  const one = (await report(await owner(), '', 'EG')).data;
  assert.deepEqual([one.users.total, one.market.active, one.market.hidden, one.flows[0].total, one.countries.length], [2, 1, 1, 1, 1]);
  assert.deepEqual([one.system, one.app, one.audit], [null, null, []], 'what belongs to no country is left out');
  assert.equal(one.todo.some((t) => t.id === 'late'), false);

  // الرقم في الرئيسية هو نفسه عدد ما تعرضه الصفحة بتصفيته.
  const list = async (p) => (await call('GET', p, undefined, await owner())).data;
  assert.equal((await list('/api/admin/listings?only=live')).listings.length, all.market.active);
  assert.equal((await list('/api/admin/listings?only=live&country=EG')).listings.length, 1);
  assert.equal((await list('/api/admin/listings?only=featured')).listings.length, all.market.featured);
  for (const only of ['expiring', 'nophoto', 'noplace']) assert.equal((await list(`/api/admin/listings?only=${only}`)).listings.length, all.market[only], only);
  store.users[old.userId].lastSeenAt = ago(40);
  store.users[eg.userId].restriction = { ids: ['comment'], until: ago(-1), reason: 'اختبار' };
  const now = (await report(await owner())).data.users;
  for (const f of ['idle', 'restricted']) {
    assert.equal(now[f], 1, f);
    assert.equal((await list(`/api/admin/users?filter=${f}`)).users.length, 1, f);
  }
  const [service] = Object.keys(all.services);
  assert.equal((await list(`/api/admin/requests?kind=shipping&service=${service}`)).requests.length, all.services[service]);
  assert.equal((await list('/api/admin/users?filter=new&days=7')).users.length, all.users.fresh);
  assert.equal((await list('/api/admin/requests?kind=shipping&country=EG')).requests.length, 1);
});

test('a country admin sees its countries only, sections follow permissions, and others are refused', async () => {
  const t = await makeAdmin('nile', ['dashboard.view', 'listings.view']);
  store.admins.nile.limits = { countries: ['EG'] };
  const d = (await report(t)).data;
  assert.deepEqual([d.users.total, d.countries.map((c) => c.id), d.money, d.system, d.care], [2, ['EG'], null, null, {}]);
  assert.equal((await report(t, '', 'SA')).status, 403);
  // المسار القديم يجمع كل الدول، فلا أرقام فيه لحساب محصور.
  assert.equal((await call('GET', '/api/admin/overview', undefined, t)).data.users, undefined);
  assert.equal((await report(await makeAdmin('nodash', ['listings.view']))).status, 403);
  assert.equal((await call('GET', '/api/admin/dashboard')).status, 401);
  assert.equal((await report(await owner(), '?days=5')).status, 400);
});
