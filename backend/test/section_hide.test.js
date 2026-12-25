'use strict';
// إخفاء قسم رئيسي أو فرعي أو خدمة أو نوع وظائف عن دولة أو عن مستخدم واحد: يغيب من الإعدادات ويرفضه الخادم.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { start } = require('./helpers');
const { call, loginUser, makeAdmin, owner, store } = start('section-hide');
const { TABLES } = require('../db_schema');

const ad = (id, user, categoryId, country) => {
  store.listings[id] = { id, userId: user.userId, title: `إعلان ${id}`, description: '', price: 10, priceSar: 10, categoryId, country, status: 'active', images: [], location: { lat: 24.7, lng: 46.7 }, createdAt: new Date().toISOString(), bumpedAt: new Date().toISOString(), expiresAt: new Date(Date.now() + 864e5).toISOString() };
};
const country = async (iso, body, token) => call('PUT', `/api/admin/countries/${encodeURIComponent(iso)}`, body, token || (await owner()));
const forUser = async (u, body, token) => call('PUT', `/api/admin/users/${u.userId}/sections`, body, token || (await owner()));
const seen = async (token, q = '') => (await call('GET', `/api/listings?limit=50${q}`, undefined, token)).data.listings.map((l) => l.id).sort();
const config = async (token, q = '') => (await call('GET', `/api/config${q}`, undefined, token)).data;
let sa;
let sb;
let eg;

test('a country loses a sub-section: config, search, direct link, publishing and buying', async () => {
  sa = await loginUser('+966558300011');
  sb = await loginUser('+966558300012');
  eg = await loginUser('+201012345611');
  await country('*', { see: 'all' });
  ad('L-CAR', sa, 'cars', 'SA');
  ad('L-FUR', sa, 'furniture', 'SA');
  ad('L-MINE', eg, 'cars', 'EG');
  assert.deepEqual(await seen(eg.token), ['L-CAR', 'L-FUR', 'L-MINE']);
  assert.equal((await country('EG', { hide: ['c:cars'] })).status, 200);
  assert.deepEqual(await seen(eg.token), ['L-FUR']);
  assert.deepEqual(await seen(eg.token, '&mine=1'), ['L-MINE'], 'the owner keeps the listing');
  assert.deepEqual(await seen(undefined, '&country=EG'), ['L-FUR'], 'guests of that country too');
  assert.deepEqual(await seen(sa.token), ['L-CAR', 'L-FUR', 'L-MINE']);
  assert.ok(!(await config(eg.token)).content.categories.some((c) => c.id === 'cars'));
  assert.ok(!(await config(undefined, '?country=EG')).content.categories.some((c) => c.id === 'cars'));
  assert.ok((await config(sa.token)).content.categories.some((c) => c.id === 'cars'));
  assert.equal((await call('GET', '/api/listings/L-CAR', undefined, eg.token)).status, 404);
  assert.equal((await call('GET', '/api/listings/L-MINE', undefined, eg.token)).status, 200);
  for (const [m, p, b] of [
    ['POST', '/api/listings', { categoryId: 'cars', title: 'سيارة للبيع' }],
    ['PATCH', '/api/listings/L-MINE', { categoryId: 'cars', title: 'x' }, 'own'],
    ['POST', '/api/requests/purchase', { id: 'P-1', listingId: 'L-CAR' }],
    ['POST', '/api/listings/L-CAR/comments', { text: 'مرحبا' }],
  ]) {
    const r = await call(m, p, b, eg.token);
    if (m === 'PATCH') assert.notEqual(r.data.code, 'FEATURE_DISABLED', 'editing inside its own section');
    else assert.deepEqual([r.status, r.data.code], [403, 'FEATURE_DISABLED'], p);
  }
  await country('EG', { hide: null });
  assert.deepEqual(await seen(eg.token), ['L-CAR', 'L-FUR', 'L-MINE']);
});

test('one user: a whole main section, a service, a kind of job and an app feature', async () => {
  const d = (await call('GET', `/api/admin/users/${sb.userId}/sections`, undefined, await owner())).data;
  const market = d.hideGroups.find((g) => g.items.some((x) => x.id === 'c:cars'));
  const services = d.hideGroups.find((g) => g.items.some((x) => x.id === 's:ride'));
  assert.equal((await forUser(sb, { off: ['comments'], hide: [market.id, 's:ride', 'j:seeker'] })).status, 200);
  assert.deepEqual(await seen(sb.token), []);
  assert.equal((await seen(sa.token)).length, 3, 'nobody else is affected');
  const c = await config(sb.token);
  assert.ok(!c.control.mainSections.some((m) => `m:${m.id}` === market.id));
  assert.deepEqual([c.appConfig.enableRides, c.appConfig.enableComments, c.appConfig.enableJobs], [false, false, true]);
  assert.ok(c.appConfig.hiddenItems.includes('j:seeker'));
  for (const [m, p, b] of [['GET', '/api/jobs?kind=seeker'], ['POST', '/api/requests/shipping', { service: 'ride', vehicle: 'sedan' }], ['POST', '/api/listings/L-CAR/comments', { text: 'x' }]]) {
    assert.equal((await call(m, p, b, sb.token)).data.code, 'FEATURE_DISABLED', p);
  }
  assert.equal((await call('GET', '/api/jobs', undefined, sb.token)).status, 200);
  assert.notEqual((await call('POST', '/api/requests/shipping', { service: 'transport' }, sb.token)).data.code, 'FEATURE_DISABLED');
  await forUser(sb, { off: [], hide: [services.id] });
  assert.equal((await config(sb.token)).appConfig.enableShipping, false);
  const rows = (id) => TABLES[id].rows(store);
  assert.deepEqual(rows('user_hidden_sections').map((r) => [r.user_id, r.main_section_id]), [[sb.userId, services.id.slice(2)]]);
  await forUser(sb, { off: [], hide: [] });
  assert.equal(store.users[sb.userId].sections, undefined);
});

test('who may hide: permissions, country scope and unknown sections', async () => {
  const body = { off: [], hide: ['c:cars'] };
  assert.equal((await call('PUT', `/api/admin/users/${sb.userId}/sections`, body)).status, 401);
  assert.ok((await call('PUT', `/api/admin/users/${sb.userId}/sections`, body, sa.token)).status >= 401);
  assert.equal((await forUser(sb, body, await makeAdmin('nohide', ['users.view']))).status, 403);
  const egypt = await makeAdmin('egypt', ['users.view', 'users.restrict', 'countries.sections'], { limits: { countries: ['EG'] } });
  assert.equal((await forUser(sb, body, egypt)).status, 403);
  assert.equal((await forUser(eg, body, egypt)).status, 200);
  assert.equal((await country('SA', { hide: ['c:cars'] }, egypt)).status, 403);
  for (const hide of [['c:nope'], ['toString'], 'c:cars', [5]]) assert.equal((await forUser(sb, { off: [], hide })).status, 400);
  assert.equal((await forUser(sb, { off: ['nope'], hide: [] })).status, 400);
  assert.equal((await country('EG', { hide: ['nope'] })).status, 400);
  assert.equal((await country('EG', { hide: ['c:cars'] }, await makeAdmin('msgs', ['countries.messages']))).status, 403);
  assert.ok(store.auditLog.some((a) => a.action === 'user.sections'));
});
