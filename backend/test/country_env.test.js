'use strict';
// بيئة مستقلة لكل دولة: إعداداتها ونصوصها وشاشاتها وأقسامها فوق «كل الدول»، ومدير محصور بدوله لا يمس غيرها.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { start } = require('./helpers');
const { raw, call, loginUser, makeAdmin, owner, store } = start('country-env');
const { TABLES } = require('../db_schema');

/** طلب إدارة داخل بيئة دولة. */
async function env(cc, method, path, body, token) {
  const t = token || (await owner());
  const res = await raw(path, { method, headers: { 'content-type': 'application/json', authorization: `Bearer ${t}`, 'x-admin-country': cc }, ...(body ? { body: JSON.stringify(body) } : {}) });
  return { status: res.status, data: await res.json() };
}
const reauthed = async () => owner();
const config = async (token, q = '') => (await call('GET', `/api/config${q}`, undefined, token)).data;
let sa;
let eg;

test('a country value reaches only its users, is enforced by the server, and follows all countries again', async () => {
  sa = await loginUser('+966558400021');
  eg = await loginUser('+201012345633');
  const put = await env('EG', 'PUT', '/api/admin/control', { changes: { 'listings.titleMax': 30, 'pricingRules.standardAdCostCoins': 3, 'appConfig.enablePokes': false } }, await reauthed());
  assert.equal(put.status, 200, JSON.stringify(put.data));
  const [a, b] = [await config(sa.token), await config(eg.token)];
  assert.deepEqual([a.control.values['listings.titleMax'] === 30, b.control.values['listings.titleMax']], [false, 30]);
  assert.deepEqual([a.pricingRules.standardAdCostCoins === 3, b.pricingRules.standardAdCostCoins], [false, 3]);
  assert.deepEqual([a.appConfig.enablePokes, b.appConfig.enablePokes], [true, false]);
  assert.equal((await config(undefined, '?country=EG')).pricingRules.standardAdCostCoins, 3, 'a guest gets the chosen country');
  assert.equal(store.pricingRules.standardAdCostCoins === 3, false, 'the shared price is untouched');
  assert.deepEqual([(await call('POST', `/api/users/${sa.userId}/poke`, {}, eg.token)).data.code, (await call('POST', `/api/users/${eg.userId}/poke`, {}, sa.token)).data.code === 'FEATURE_DISABLED'], ['FEATURE_DISABLED', false]);

  const view = (await env('EG', 'GET', '/api/admin/control')).data;
  const f = view.groups.flatMap((g) => g.fields).find((x) => x.key === 'listings.titleMax');
  assert.deepEqual([f.value, f.modified, f.default], [30, true, a.control.values['listings.titleMax']]);
  assert.ok(!view.groups.some((g) => ['critical', 'security', 'monitor', 'adminApp', 'versions'].includes(g.id)));

  // تعديل «كل الدول» يصل لمن لم تُخصَّص له قيمة فقط.
  await call('PUT', '/api/admin/control', { changes: { 'listings.titleMax': 90 } }, await owner());
  assert.deepEqual([(await config(sa.token)).control.values['listings.titleMax'], (await config(eg.token)).control.values['listings.titleMax']], [90, 30]);
  assert.equal((await env('EG', 'POST', '/api/admin/control/reset', { keys: ['listings.titleMax'] })).status, 200);
  assert.equal((await config(eg.token)).control.values['listings.titleMax'], 90);

  for (const key of ['appConfig.maintenanceMode', 'otp.ttlSec', 'pricingRules.coinPriceHalalas', 'monitor.slowMs', 'appConfig.enableAuctions']) {
    const def = require('../control_schema').DEF_BY_KEY.get(key);
    const r = await env('EG', 'PUT', '/api/admin/control', { changes: { [key]: def.default } });
    assert.deepEqual([r.status, r.data.code], [400, 'INVALID_CONTROL'], key);
  }
});

test('texts, screen order, lists and main sections of one country', async () => {
  const text = (await call('GET', '/api/admin/control/texts?limit=1', undefined, await owner())).data.items[0];
  assert.equal((await env('EG', 'PUT', '/api/admin/control/texts', { changes: { [text.id]: 'نص مصر' } })).status, 200);
  const one = (await env('EG', 'GET', '/api/admin/control/texts?modified=1')).data;
  assert.deepEqual(one.items.map((x) => [x.id, x.value]), [[text.id, 'نص مصر']]);
  assert.equal((await call('GET', '/api/admin/control/texts?modified=1', undefined, await owner())).data.total, 0);

  const { layouts } = (await env('EG', 'GET', '/api/admin/control/layouts')).data;
  const l = layouts.find((x) => x.items.filter((i) => !i.locked).length > 1);
  assert.equal((await env('EG', 'PUT', `/api/admin/control/layouts/${l.id}`, { items: [...l.items].reverse().map(({ id, visible }) => ({ id, visible })) })).status, 200);
  assert.equal(l.id in (await config(eg.token)).control.layouts, true);
  assert.notDeepEqual((await config(eg.token)).control.layouts[l.id], (await config(sa.token)).control.layouts[l.id]);

  const list = (await env('EG', 'GET', '/api/admin/control/options')).data.lists.find((x) => x.id === 'jobs.types');
  assert.equal((await env('EG', 'PUT', '/api/admin/control/options/jobs.types', { items: [...list.items, { label: 'نوع جديد', active: true }] })).status, 400, 'a new choice is shared first');
  assert.equal((await env('EG', 'PUT', '/api/admin/control/options/jobs.types', { items: list.items.map((x, i) => ({ ...x, active: i > 0 })) })).status, 200);
  assert.ok(!(await config(sa.token)).control.options['jobs.types']);

  const url = '/api/admin/control/content/mainSections';
  const items = (await env('EG', 'GET', url)).data.items;
  const mine = items.map((m, i) => (i ? m : { ...m, label: 'سوق مصر' }));
  assert.equal((await env('EG', 'PUT', url, { items: mine })).status, 200);
  assert.equal((await config(eg.token)).control.mainSections[0].label, 'سوق مصر');
  assert.notEqual((await config(sa.token)).control.mainSections[0].label, 'سوق مصر');
  assert.equal((await env('EG', 'PUT', url, { items: mine.map((m, i) => (i ? m : { ...m, items: [...m.items, 'new-1'], newItems: [{ id: 'new-1', name: 'قسم جديد' }] })) })).status, 400);
  assert.equal((await env('EG', 'PUT', '/api/admin/control/content/countries', { items: [] })).status, 400);
  const p = (await env('EG', 'GET', '/api/admin/preview')).data;
  assert.equal(p.control.mainSections[0].label, 'سوق مصر');
  assert.equal((await env('EG', 'GET', url)).data.modified, true);
  assert.equal((await env('EG', 'PUT', url, { items: null })).status, 200);
  assert.notEqual((await config(eg.token)).control.mainSections[0].label, 'سوق مصر');

  const rows = TABLES.country_settings.rows(store, {});
  assert.ok(rows.some((r) => r.country_id === 'EG' && r.kind === 'texts') && rows.some((r) => r.kind === 'values') && rows.some((r) => r.kind === 'layouts'));
});

test('a notification uses the text of the receiver country', async () => {
  const find = async (q) => (await call('GET', `/api/admin/control/texts?limit=100&q=${encodeURIComponent(q)}`, undefined, await owner())).data.items;
  const last = () => Object.values(store.notifications).filter((n) => n.audience === eg.userId).at(-1);
  await env('EG', 'PUT', '/api/admin/control', { changes: { 'appConfig.enablePokes': true } });
  const title = last().title; // نكزة الاختبار الأول
  const text = (await find(title)).find((x) => x.text === title);
  assert.ok(text, title);
  assert.equal((await env('EG', 'PUT', '/api/admin/control/texts', { changes: { [text.id]: 'عنوان مصر' } })).status, 200);
  const other = await loginUser('+966558400022');
  assert.equal((await call('POST', `/api/users/${eg.userId}/poke`, {}, other.token)).status, 200);
  assert.equal(last().title, 'عنوان مصر');
});

test('history keeps the country, and rollback restores it there only', async () => {
  await env('EG', 'PUT', '/api/admin/control', { changes: { 'listings.descMax': 700 } });
  const h = (await call('GET', '/api/admin/control/history?key=listings.descMax', undefined, await owner())).data.items[0];
  assert.equal(h.country, 'EG');
  const shared = (await config(sa.token)).control.values['listings.descMax'];
  assert.equal((await call('POST', `/api/admin/control/history/${h.id}/rollback`, {}, await owner())).status, 200);
  assert.deepEqual([(await config(eg.token)).control.values['listings.descMax'], (await config(sa.token)).control.values['listings.descMax']], [shared, shared]);
});

test('a country admin edits the environments of the assigned countries only', async () => {
  const perms = ['users.view', 'settings.edit', 'limits.manage', 'texts.edit', 'layout.edit', 'categories.edit', 'pricing.edit', 'app.critical', 'countries.sections', 'countries.design', 'database.browse'];
  const t = await makeAdmin('nile', perms, { limits: { countries: ['EG', 'SD'] } });
  const me = (await call('GET', '/api/admin/me', undefined, t)).data;
  assert.ok(me.admin.envPermissions.includes('texts.edit') && !me.admin.permissions.includes('texts.edit') && !me.admin.envPermissions.includes('app.critical'));
  assert.deepEqual(me.admin.limits.countries, ['EG', 'SD']);
  assert.ok(me.countryPermissions.env.includes('texts.edit') && me.countryPermissions.always.includes('users.view'));

  // محرر الحسابات يستلم كل ما مُنح، فلا يسقط شيء عند تعديل الحساب.
  const row = (await call('GET', '/api/admin/admins', undefined, await owner())).data.admins.find((a) => a.username.toLowerCase() === 'nile');
  assert.ok(perms.every((p) => row.permissions.includes(p)));

  const change = { changes: { 'listings.descMin': 5 } };
  for (const cc of ['EG', 'SD']) assert.equal((await env(cc, 'PUT', '/api/admin/control', change, t)).status, 200, cc);
  assert.equal((await env('SA', 'PUT', '/api/admin/control', change, t)).status, 403);
  assert.equal((await call('PUT', '/api/admin/control', change, t)).status, 403, 'never all countries');
  assert.equal((await env('EG', 'PUT', '/api/admin/control', { changes: { 'appConfig.maintenanceMode': true } }, t)).status, 400);
  // الصلاحية نفسها لا تفتح مساراً عاماً بإرسال رمز الدولة.
  for (const [m, path, body] of [['PUT', '/api/admin/content', { categories: [] }], ['PUT', '/api/admin/config', { pricingRules: { standardAdCostCoins: 1 } }], ['PUT', '/api/admin/app-config', { minPhotos: 1 }], ['GET', '/api/admin/control/export'], ['GET', '/api/admin/control/history'], ['PUT', '/api/admin/countries/SA', { off: ['jobs'] }], ['PUT', '/api/admin/countries/*', { off: ['jobs'] }]]) {
    assert.ok([400, 403, 404].includes((await env('EG', m, path, body, t)).status), path);
  }
  assert.equal((await env('EG', 'PUT', '/api/admin/countries/EG', { off: ['jobs'] }, t)).status, 200);
  assert.equal((await env('SD', 'PUT', '/api/admin/countries/EG', { off: [] }, t)).status, 403, 'one country at a time');
  await env('EG', 'PUT', '/api/admin/countries/EG', { off: null }, t);
  assert.equal((await env('EG', 'PUT', '/api/admin/control/content/countries', { items: [] }, await makeAdmin('geo1', ['geo.edit'], { limits: { countries: ['EG'] } }))).status, 400, 'the shared country list');
  assert.equal((await env('XX', 'GET', '/api/admin/control', undefined, t)).status, 403);
  assert.equal((await env('EG', 'GET', '/api/admin/control')).status, 200);

  // المالك داخل بيئة دولة يرى مستخدميها وحدهم.
  const users = (await env('EG', 'GET', '/api/admin/users?limit=100')).data.users.map((u) => u.userId);
  assert.ok(users.includes(eg.userId) && !users.includes(sa.userId));
  assert.equal((await env('EG', 'POST', `/api/admin/users/${sa.userId}/ban`, { banned: true })).status, 403);
});

test('permission to see other countries is granted to one user', async () => {
  const url = `/api/admin/users/${eg.userId}/sections`;
  store.listings['L-SA1'] = { id: 'L-SA1', userId: sa.userId, title: 'سعودي', description: '', categoryId: 'cars', priceSar: 5, images: [], status: 'active', country: 'SA', createdAt: new Date().toISOString(), bumpedAt: new Date().toISOString(), expiresAt: new Date(Date.now() + 9e8).toISOString() };
  const sees = async () => (await call('GET', '/api/listings', undefined, eg.token)).data.listings.some((l) => l.id === 'L-SA1');
  assert.equal(await sees(), false);
  const body = { off: [], hide: [] };
  assert.equal((await call('PUT', url, { ...body, see: 'list', seeList: [] }, await owner())).status, 400);
  assert.equal((await call('PUT', url, { ...body, see: 'list', seeList: ['SA'] }, await owner())).status, 200);
  assert.equal(await sees(), true);
  assert.deepEqual(TABLES.user_seen_countries.rows(store).map((r) => [r.user_id, r.country_id]), [[eg.userId, 'SA']]);
  const t = await makeAdmin('restr', ['users.view', 'users.restrict']);
  assert.equal((await call('PUT', url, { ...body, see: 'all' }, t)).status, 403);
  assert.equal((await call('PUT', url, body, t)).status, 200, 'the rest stays editable');
  assert.equal(await sees(), true);
  assert.equal((await call('PUT', url, { ...body, see: '' }, await owner())).status, 200);
  assert.equal(await sees(), false);
});

test('an environment is copied from another country, reset to all countries, and never beyond the account scope', async () => {
  const own = await owner();
  await call('PUT', '/api/admin/countries/EG', { off: ['jobs'], blockSignup: true }, own);
  await env('EG', 'PUT', '/api/admin/control', { changes: { 'listings.titleMax': 44 } });
  await call('PUT', '/api/admin/countries/JO', { blockSignup: true, welcomeTitle: 'أهلا' }, own);
  await env('JO', 'PUT', '/api/admin/control', { changes: { 'listings.descMin': 7 } });

  assert.equal((await call('POST', '/api/admin/control/copy', { from: 'EG' }, own)).status, 400, 'needs a target country');
  assert.equal((await env('JO', 'POST', '/api/admin/control/copy', { from: 'JO' })).status, 400);
  assert.equal((await env('JO', 'POST', '/api/admin/control/copy', { from: 'XX' })).status, 400);
  const eg = JSON.stringify(store.countryControl.EG);
  const r = await env('JO', 'POST', '/api/admin/control/copy', { from: 'EG' });
  assert.equal(r.status, 200, JSON.stringify(r.data));
  assert.deepEqual(store.countryControl.JO.values, store.countryControl.EG.values);
  assert.equal(store.countryControl.JO.values['listings.titleMax'], 44);
  assert.deepEqual(store.countryRules.JO, { off: ['jobs'], blockSignup: true }, 'blocking stays as it was');
  assert.equal(JSON.stringify(store.countryControl.EG), eg, 'the source is untouched');
  assert.ok(r.data.countries.find((c) => c.id === 'JO').env > 0);

  // مدير محصور بالأردن لا ينسخ من خارج دوله، ومن لا يملك كل الصلاحيات لا ينفذ جزءاً منها.
  const jo = await makeAdmin('petra', ['countries.visibility', 'countries.sections', 'countries.messages', 'countries.design', 'limits.manage']);
  store.admins.petra.limits = { countries: ['JO'] };
  assert.equal((await env('JO', 'POST', '/api/admin/control/copy', { from: 'EG' }, jo)).status, 403);
  assert.equal((await env('EG', 'POST', '/api/admin/control/copy', { from: '' }, jo)).status, 403);
  store.countryControl.JO.texts = { [require('../control_catalog.json').texts[0].id]: 'نص' };
  const before = JSON.stringify([store.countryControl.JO, store.countryRules.JO]);
  assert.equal((await env('JO', 'POST', '/api/admin/control/copy', { from: '' }, jo)).status, 403, 'no text permission');
  assert.equal(JSON.stringify([store.countryControl.JO, store.countryRules.JO]), before);

  assert.equal((await env('JO', 'POST', '/api/admin/control/copy', { from: '' })).status, 200);
  assert.deepEqual([require('../country_env').BOXES.some((b) => Object.keys(store.countryControl.JO[b] || {}).length), store.countryRules.JO], [false, { blockSignup: true }]);
});

test('every country link in the tables is enforced', () => {
  const links = Object.values(TABLES).flatMap((t) => t.cols.filter((c) => c.fk === 'countries').map((c) => [t.name, c.soft]));
  assert.ok(links.length >= 12);
  assert.deepEqual(links.filter(([, soft]) => soft), []);
});
