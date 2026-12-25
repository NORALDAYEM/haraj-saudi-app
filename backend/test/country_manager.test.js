'use strict';
// لوحة كاملة داخل كل دولة، وحساب «مدير دولة» بكل صلاحياتها وحدها.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { start } = require('./helpers');
const { raw, call, loginUser, loginAdmin, makeAdmin, owner, store, PASSWORD } = start('country-manager');
const { TABLES } = require('../db_schema');
const scope = require('../admin_scope');

async function env(cc, method, path, body, token) {
  const res = await raw(path, { method, headers: { 'content-type': 'application/json', authorization: `Bearer ${token || (await owner())}`, 'x-admin-country': cc }, ...(body ? { body: JSON.stringify(body) } : {}) });
  return { status: res.status, data: await res.json() };
}
const config = async (cc) => (await call('GET', `/api/config?country=${cc}`)).data;
let sa;
let eg;
let boss; // مدير مصر

test('the owner opens every section inside a country, and shared settings keep working there', async () => {
  sa = await loginUser('+966558400031');
  eg = await loginUser('+201012345644');
  for (const path of ['admins', 'roles', 'ids', 'cosmetics', 'badges', 'branding', 'maps', 'versions', 'audit', 'control/history', 'control/schedule', 'control/export', 'stats', 'push', 'sounds', 'themes', 'messages', 'content', 'ambience', 'app-permissions', 'overview', 'library', 'popups', 'orders', 'grants', 'payment-reviews', 'chats', 'driver-dues', 'live-locations', 'moderators', 'ui', 'database']) {
    const [all, one] = [await call('GET', `/api/admin/${path}`, undefined, await owner()), await env('EG', 'GET', `/api/admin/${path}`)];
    assert.equal(one.status, all.status, path);
  }
  const grants = async (t) => (await env('EG', 'POST', '/api/admin/grants', { userId: t.userId, coins: 5 })).status;
  assert.deepEqual([await grants(eg), await grants(sa)], [200, 403], 'country data stays inside the country');
});

test('banners, texts, ambience, permissions, messages and sounds are set for one country', async () => {
  const contact = async (cc) => (await config(cc)).content.supportPhone;
  const before = await contact('SA');
  assert.equal((await env('EG', 'PUT', '/api/admin/content', { supportPhone: '19000' })).status, 200);
  assert.deepEqual([await contact('EG'), await contact('SA')], ['19000', before]);
  assert.equal((await env('EG', 'GET', '/api/admin/overview')).data.content.supportPhone, '19000');
  // بقية المحتوى يتبع «كل الدول».
  await call('PUT', '/api/admin/content', { supportWhatsapp: '+966500000099', supportPhone: '920000099' }, await owner());
  assert.deepEqual([(await config('EG')).content.supportWhatsapp, await contact('EG'), await contact('SA')], ['+966500000099', '19000', '920000099']);
  const cats = store.content.categories.map((c, i) => (i ? c : { ...c, name: 'اسم آخر' }));
  assert.equal((await env('EG', 'PUT', '/api/admin/content', { categories: cats })).data.code, 'SHARED_SETTING');

  const ui = (await env('EG', 'GET', '/api/admin/ui')).data;
  const [section] = Object.keys(ui.sections);
  assert.equal((await env('EG', 'PUT', '/api/admin/ui', { texts: {}, hidden: [section] })).status, 200);
  assert.deepEqual([(await config('EG')).content.ui.hidden, ((await config('SA')).content.ui || {}).hidden || []], [[section], []]);

  const amb = store.ambience;
  assert.equal((await env('EG', 'PUT', '/api/admin/ambience', { effect: { ...amb.effect, enabled: true } })).status, 200);
  assert.deepEqual([(await config('EG')).ambience.effect.enabled, (await config('SA')).ambience.effect.enabled], [true, false]);

  assert.equal((await env('EG', 'PUT', '/api/admin/app-permissions', { enabled: !store.appPermissions.enabled })).status, 200);
  assert.notEqual((await config('EG')).appPermissions.enabled, (await config('SA')).appPermissions.enabled);

  assert.equal((await env('EG', 'PUT', '/api/admin/messages', { settings: { position: 'top' } })).status, 200);
  assert.equal((await env('EG', 'GET', '/api/admin/messages')).data.settings.position, 'top');
  assert.equal((await call('GET', '/api/admin/messages', undefined, await owner())).data.settings.position, 'bottom');

  assert.equal((await env('EG', 'PUT', '/api/admin/sounds/events', { events: { chatOut: { tone: 'pop' } } })).status, 200);
  const tone = async (cc) => (await config(cc)).sounds.events.find((e) => e.id === 'chatOut').tone;
  assert.deepEqual([await tone('EG'), await tone('SA')], ['pop', 'none']);

  const rides = async (cc) => (await env(cc, 'GET', '/api/admin/ride-pricing')).data.pricing;
  const was = await rides('SA');
  const put = await env('EG', 'PUT', '/api/admin/ride-pricing', { commissionPercent: 7, vehicles: { pickup: { label: 'ربع نقل' } } });
  assert.equal(put.status, 200, JSON.stringify(put.data));
  const now = await rides('EG');
  assert.deepEqual([now.commissionPercent, now.vehicles.pickup.label], [7, 'ربع نقل']);
  assert.deepEqual(await rides('SA'), was);

  assert.ok(TABLES.country_settings.rows(store, {}).some((r) => r.country_id === 'EG' && r.kind === 'pages' && r.key === 'content'));
});

test('a page value is written only through its page, rolls back, copies, and follows all countries again', async () => {
  assert.equal((await env('EG', 'PUT', '/api/admin/control', { changes: { 'page:content': { supportPhone: 'x' } } })).status, 400);
  assert.equal((await env('JO', 'POST', '/api/admin/control/copy', { from: 'EG' })).status, 200);
  assert.equal((await config('JO')).content.supportPhone, '19000');
  await env('EG', 'PUT', '/api/admin/content', { supportPhone: '19111' });
  const h = store.control.history.at(-1);
  assert.deepEqual([h.country, h.changes[0].key], ['EG', 'page:content']);
  assert.equal((await call('POST', `/api/admin/control/history/${h.id}/rollback`, {}, await owner())).status, 200);
  assert.equal((await config('EG')).content.supportPhone, '19000');
  assert.equal((await env('EG', 'POST', '/api/admin/control/reset', { keys: ['page:content'] })).status, 200);
  assert.equal((await config('EG')).content.supportPhone, '920000099');
  assert.equal((await call('POST', '/api/admin/control/reset', { keys: ['page:content'] }, await owner())).status, 400);
});

test('a library theme is worn by one country', async () => {
  const base = (await config('SA')).themes.defaultId;
  const pick = store.themes.find((t) => t.enabled && t.id !== base).id;
  assert.equal((await env('EG', 'POST', `/api/admin/themes/${pick}/default`)).status, 200);
  assert.deepEqual([(await config('EG')).themes.defaultId, (await config('SA')).themes.defaultId, store.countryRules.EG.themeId], [pick, base, pick]);
  assert.equal((await env('EG', 'GET', '/api/admin/themes')).data.defaultId, pick);
  await env('EG', 'POST', `/api/admin/themes/${base}/default`);
  assert.equal((store.countryRules.EG || {}).themeId, undefined);
});

test('a country manager holds every permission of that country and nothing outside it', async () => {
  const add = async (body) => call('POST', '/api/admin/admins', { username: 'cairo', password: PASSWORD, role: 'country', ...body }, await owner());
  assert.equal((await add({})).status, 400, 'a country is required');
  assert.equal((await add({ limits: { countries: [] } })).status, 400);
  assert.equal((await add({ limits: { countries: ['EG'] } })).status, 200);
  assert.equal((await call('PATCH', '/api/admin/admins/cairo', { limits: { countries: [] } }, await owner())).status, 400, 'never becomes global');
  boss = await loginAdmin('cairo');
  const me = (await call('GET', '/api/admin/me', undefined, boss)).data.admin;
  assert.deepEqual([...me.permissions, ...me.envPermissions].sort(), [...scope.COUNTRY_PERMS].sort());

  const ok = async (m, path, body) => assert.equal((await env('EG', m, path, body, boss)).status, 200, `${m} ${path}`);
  await ok('PUT', '/api/admin/content', { supportPhone: '19222' });
  await ok('GET', '/api/admin/overview');
  await ok('GET', '/api/admin/library');
  await ok('GET', '/api/admin/themes');
  await ok('PUT', '/api/admin/control', { changes: { 'listings.titleMax': 33 } });
  await ok('PUT', '/api/admin/countries/EG', { off: [] });
  await ok('POST', '/api/admin/grants', { userId: eg.userId, coins: 3, reason: 'هدية' });
  assert.equal((await config('EG')).content.supportPhone, '19222');
  assert.notEqual((await config('SA')).content.supportPhone, '19222');

  const no = async (cc, m, path, body) => assert.ok([400, 403].includes((await env(cc, m, path, body, boss)).status), `${cc} ${m} ${path}`);
  await no('SA', 'PUT', '/api/admin/content', { supportPhone: '1' });
  for (const p of ['admins', 'control/export', 'versions', 'branding', 'storage', 'backups', 'database']) await no('EG', 'GET', `/api/admin/${p}`);
  await no('EG', 'PUT', '/api/admin/config', { packages: [] });
  await no('EG', 'POST', '/api/admin/themes', { name: 'x' });
  await no('EG', 'POST', '/api/admin/grants', { userId: sa.userId, coins: 3 });
  await no('EG', 'GET', `/api/admin/wallets/${sa.userId}`);
  await no('EG', 'POST', '/api/admin/ids/assign', { userId: sa.userId, id: '77' });
  await no('EG', 'POST', '/api/admin/push/test', { userId: sa.userId });
  await no('EG', 'PATCH', `/api/admin/users/${eg.userId}/phone`, { phone: '0558400039', country: 'SA' });
  await no('EG', 'POST', '/api/admin/accounts/business', { phone: '0558400038', country: 'SA', type: 'driver' });
  // بلا رمز الدولة لا يصل إلى إعدادات «كل الدول».
  assert.equal((await call('PUT', '/api/admin/content', { supportPhone: '1' }, boss)).status, 403);
});

test('lists of a country manager hold the country only', async () => {
  const t = (buyerId, sellerId) => ({ id: `${buyerId}-${sellerId}`.slice(0, 60), buyerId, sellerId, messages: [], updatedAt: '2026-01-01' });
  store.chats.CH_SA = { ...t(sa.userId, sa.userId), id: 'CH_SA' };
  store.chats.CH_EG = { ...t(sa.userId, eg.userId), id: 'CH_EG' };
  store.orders.O_SA = { orderId: 'O_SA', userId: sa.userId, status: 'CREATED', createdAt: '2026-01-01' };
  store.orders.O_EG = { orderId: 'O_EG', userId: eg.userId, status: 'CREATED', createdAt: '2026-01-01' };
  store.paymentReviews.push({ id: 'prsa', userId: sa.userId, status: 'open' });
  for (const u of [sa, eg]) store.users[u.userId].liveLocation = { sharing: true, lat: 1, lng: 1, at: new Date().toISOString() };
  const get = async (p) => (await env('EG', 'GET', `/api/admin/${p}`, undefined, boss)).data;
  assert.deepEqual((await get('orders')).orders.map((o) => o.orderId), ['O_EG']);
  assert.ok((await get('grants')).grants.every((g) => g.userId === eg.userId));
  assert.equal((await get('payment-reviews')).reviews.length, 0);
  assert.equal((await env('EG', 'POST', '/api/admin/payment-reviews/prsa/resolve', { note: 'تمت' }, boss)).status, 403);
  assert.deepEqual((await get('chats')).chats.map((c) => c.id), ['CH_EG']);
  assert.deepEqual([(await env('EG', 'GET', '/api/admin/chats/CH_EG', undefined, boss)).status, (await env('EG', 'GET', '/api/admin/chats/CH_SA', undefined, boss)).status], [200, 403]);
  assert.deepEqual((await get('live-locations')).users.map((u) => u.userId), [eg.userId]);
  const log = (await get('audit')).entries;
  assert.ok(log.length && log.every((e) => e.country === 'EG' || (e.details || {}).country === 'EG' || (e.details || {}).userId === eg.userId));
});

test('a country manager publishes popups to the country only', async () => {
  const popup = { title: 'عرض', body: 'خصم', status: 'active', audience: { who: 'all' } };
  const all = await call('POST', '/api/admin/popups', popup, await owner());
  assert.equal(all.status, 201, JSON.stringify(all.data));
  const mine = await env('EG', 'POST', '/api/admin/popups', popup, boss);
  assert.equal(mine.status, 201, JSON.stringify(mine.data));
  assert.deepEqual([mine.data.popup.audience.who, mine.data.popup.audience.country], ['country', 'EG']);
  assert.deepEqual((await env('EG', 'GET', '/api/admin/popups', undefined, boss)).data.popups.map((p) => p.id), [mine.data.popup.id]);
  for (const [m, body] of [['PUT', { title: 'تغيير' }], ['DELETE']]) assert.equal((await env('EG', m, `/api/admin/popups/${all.data.popup.id}`, body, boss)).status, 403, m);
  assert.equal((await env('EG', 'POST', '/api/admin/popups', { ...popup, audience: { who: 'country', country: 'SA' } }, boss)).status, 403);
  assert.equal((await env('EG', 'DELETE', `/api/admin/popups/${mine.data.popup.id}`, undefined, boss)).status, 200);
});

test('a manager of two countries, and an account without the permissions', async () => {
  const two = await makeAdmin('twins', ['dashboard.view', 'users.view', 'content.edit'], { limits: { countries: ['EG', 'SD'] } });
  assert.equal((await call('GET', '/api/admin/overview', undefined, two)).status, 200);
  assert.deepEqual([(await env('SD', 'PUT', '/api/admin/content', { supportPhone: '5' }, two)).status, (await env('JO', 'PUT', '/api/admin/content', { supportPhone: '5' }, two)).status], [200, 403]);
  assert.equal((await env('SD', 'PUT', '/api/admin/ambience', {}, two)).status, 403);
  assert.equal((await env('SD', 'GET', '/api/admin/orders', undefined, two)).status, 403);
});

test('a moderator appointed by a country manager stays inside that country', async () => {
  const more = await loginUser('+201012345655');
  const put = (id, body) => env('EG', 'PUT', `/api/admin/users/${id}/moderator`, { title: 'مشرف', ...body }, boss);
  assert.equal((await put(sa.userId, { permissions: ['users.view'] })).status, 403, 'a user of another country');
  assert.equal((await put(more.userId, { permissions: ['keys.manage'] })).status, 403, 'a permission the manager lacks');
  // طلب دولة أخرى يعود إلى دولة المدير نفسها.
  await put(more.userId, { permissions: ['users.view'], limits: { countries: ['SA'] } });
  assert.deepEqual(store.users[more.userId].moderator.limits.countries, ['EG']);
  const ok = await put(more.userId, { permissions: ['users.view', 'payments.view'] });
  assert.equal(ok.status, 200, JSON.stringify(ok.data));
  assert.deepEqual(store.users[more.userId].moderator.limits.countries, ['EG']);
});
