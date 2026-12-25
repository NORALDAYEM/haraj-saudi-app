const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const path = require('path');
const { EventEmitter } = require('events');
const T = require('./helpers').start('control');
const { call, loginUser, owner, makeAdmin, aged, store, control, applyLoadedStore } = T;
const { createControl } = require('../control');
const { DEFS, GROUPS, OPTION_LISTS, validate, ORDERED } = require('../control_schema');
const { DEFAULT_APP_CONFIG, PERMISSIONS } = require('../admin');
const { DEFAULT_RIDE_PRICING } = require('../ride_pricing');
const catalog = require('../control_catalog.json');
const generator = require('../scripts/build_control_catalog');

const user = (n) => loginUser(`+96655800${String(n).padStart(4, '0')}`);
const get = async (p = '') => (await call('GET', `/api/admin/control${p}`, undefined, await owner())).data;
const put = async (changes, extra = {}, token) => call('PUT', '/api/admin/control', { changes, ...extra }, token || (await owner()));
const pub = async () => (await call('GET', '/api/config')).data.control;
const code = (r, status, c, key) => {
  assert.deepEqual([r.status, r.data.code], [status, c], JSON.stringify(r.data));
  assert.match(r.data.error, /[\u0600-\u06FF]/);
  if (key) assert.equal(r.data.key, key);
};
const PHOTOS = { images: [1, 2, 3, 4].map((i) => `https://cdn.example.com/${i}.jpg`), videoUrl: 'https://cdn.example.com/v.mp4' };
const listing = (token, extra = {}) =>
  call('POST', '/api/listings', { ...PHOTOS, title: 'كنب للبيع', description: 'وصف', priceSar: 100, categoryId: 'furniture', condition: 'مستعمل', location: { lat: 24.7, lng: 46.6, city: 'الرياض', region: 'الرياض', district: 'العليا' }, ...extra }, token);

test('registry is consistent: defaults valid, one group each, known permissions, every existing setting covered', () => {
  const groups = new Set(GROUPS.map((g) => g.id));
  for (const d of DEFS) {
    assert.equal(validate(d, d.default).error, undefined, `${d.key} default`);
    assert.ok(groups.has(d.group) && d.label && d.perms.every((p) => PERMISSIONS[p] || p === '#owner'), d.key);
    if (['int', 'number'].includes(d.type)) assert.ok(d.min < d.max, d.key);
  }
  assert.equal(new Set(DEFS.map((d) => d.key)).size, DEFS.length);
  const byKey = new Map(DEFS.map((d) => [d.key, d]));
  for (const [k, v] of Object.entries(DEFAULT_APP_CONFIG)) assert.equal(byKey.get(`appConfig.${k}`)?.default, v, k);
  for (const [k, v] of Object.entries(store.pricingRules)) assert.equal(byKey.get(`pricingRules.${k}`)?.default, v, k);
  for (const [k, v] of Object.entries(DEFAULT_RIDE_PRICING)) if (k !== 'vehicles') assert.equal(byKey.get(`ridePricing.${k}`)?.default, v, k);
  for (const pair of ORDERED) assert.ok(byKey.has(pair[0]) && byKey.has(pair[1]));
});

test('/api/config carries public values only and nothing modified by default', async () => {
  const data = (await call('GET', '/api/config')).data;
  assert.equal(data.control.v, 1);
  assert.deepEqual([data.control.texts, data.control.layouts, data.control.options], [{}, {}, {}]);
  assert.deepEqual(Object.keys(data.control.values).sort(), DEFS.filter((d) => d.public).map((d) => d.key).sort());
  assert.equal(data.control.values['client.homePollSec'], 45);
  assert.ok(!('otp.ttlSec' in data.control.values));
  assert.ok(data.appConfig && data.pricingRules && data.packages, 'old fields stay');
});

test('GET control is filtered by permission and shaped as agreed', async () => {
  const all = await get();
  const f = all.groups.flatMap((g) => g.fields).find((x) => x.key === 'listings.maxActive');
  assert.deepEqual([f.type, f.default, f.value, f.min, f.max, f.sensitive, f.modified], ['int', 50, 50, 1, 500, false, false]);
  assert.equal(all.groups.flatMap((g) => g.fields).length, DEFS.length);
  const limits = await makeAdmin('limits', ['limits.manage']);
  const seen = (await call('GET', '/api/admin/control', undefined, limits)).data.groups.flatMap((g) => g.fields);
  assert.ok(seen.length && seen.every((x) => DEFS.find((d) => d.key === x.key).perms.includes('limits.manage')));
  assert.equal((await call('GET', '/api/admin/control', undefined, await makeAdmin('chatonly', ['support.chat']))).status, 403);
  assert.equal((await call('GET', '/api/admin/control')).status, 401);
});

test('PUT is all-or-nothing, typed, permission checked, and detects conflicts', async () => {
  const { rev } = await get();
  code(await put({ 'listings.maxActive': 5, 'comments.perMinute': 999 }), 400, 'INVALID_CONTROL', 'comments.perMinute');
  code(await put({ 'listings.maxActive': '5' }), 400, 'INVALID_CONTROL', 'listings.maxActive');
  code(await put({ 'listings.maxActive': 5.5 }), 400, 'INVALID_CONTROL');
  code(await put({ nope: 1 }), 400, 'INVALID_CONTROL', 'nope');
  code(await put({ constructor: 1 }), 400, 'INVALID_INPUT');
  code(await put({ 'text:abc': 'x' }), 400, 'INVALID_CONTROL');
  code(await put({ 'appConfig.minPhotos': 11 }), 400, 'INVALID_CONTROL', 'appConfig.minPhotos');
  code(await put({}), 400, 'INVALID_INPUT');
  assert.equal((await get()).rev, rev, 'nothing was saved');

  const limits = await T.loginAdmin('limits');
  code(await put({ 'listings.maxActive': 5, 'pricingRules.bumpCostCoins': 1 }, {}, limits), 403, 'FORBIDDEN', 'pricingRules.bumpCostCoins');
  code(await put({ 'pricingRules.bumpCostCoins': 1 }, {}, aged(await owner())), 428, 'REAUTH_REQUIRED');

  const ok = await put({ 'listings.maxActive': 5 }, { baseRev: rev, note: 'تجربة' }, limits);
  assert.deepEqual([ok.status, ok.data.rev], [200, rev + 1]);
  assert.equal((await pub()).values['listings.maxActive'], 5);
  code(await put({ 'listings.maxActive': 6 }, { baseRev: rev }), 409, 'CONTROL_CONFLICT');
  const again = await put({ 'listings.maxActive': 5 });
  assert.equal(again.data.rev, rev + 1, 'no change, no new revision');
  assert.ok(store.auditLog.some((e) => e.action === 'control.admin' && e.details.note === 'تجربة'));

  // المفاتيح القائمة تُكتب في مكانها الأصلي فتراها الوحدات والتطبيقات القديمة.
  await put({ 'pricingRules.bumpCostCoins': 9, 'appConfig.jobExpiryDays': 40, 'ridePricing.helperFee': 80 });
  assert.deepEqual([store.pricingRules.bumpCostCoins, store.appConfig.jobExpiryDays, store.ridePricing.helperFee], [9, 40, 80]);
  assert.equal((await call('POST', '/api/admin/control/reset', { keys: ['pricingRules.bumpCostCoins', 'appConfig.jobExpiryDays', 'ridePricing.helperFee', 'listings.maxActive'] }, await owner())).status, 200);
  assert.deepEqual([store.pricingRules.bumpCostCoins, store.appConfig.jobExpiryDays, store.ridePricing.helperFee, control.get('listings.maxActive')], [5, 30, 100, 50]);
  assert.ok(!('listings.maxActive' in store.control.values), 'defaults are not stored');
});

test('history lists changes from every route and rolls back safely', async () => {
  const o = await owner();
  await put({ 'comments.perMinute': 10 }, { note: 'رفع الحد' });
  const [h] = (await get('/history?limit=1')).items;
  assert.deepEqual(h.changes, [{ key: 'comments.perMinute', label: 'التعليقات في الدقيقة لكل مستخدم', from: 6, to: 10 }]);
  assert.deepEqual([h.by, h.source, h.note], ['boss', 'admin', 'رفع الحد']);
  const rollback = (id, body = {}, token = o) => call('POST', `/api/admin/control/history/${id}/rollback`, body, token);
  await put({ 'comments.perMinute': 12 });
  code(await rollback(h.id), 409, 'CONTROL_CONFLICT', 'comments.perMinute');
  assert.equal((await rollback(h.id, { force: true })).status, 200);
  assert.equal(control.get('comments.perMinute'), 6);
  assert.equal((await rollback('nope')).status, 404);
  const hist = await makeAdmin('historian', ['control.history', 'control.rollback']);
  code(await rollback(h.id, { force: true }, hist), 403, 'FORBIDDEN');

  // المسارات القديمة تسجل في السجل نفسه.
  await call('PUT', '/api/admin/app-config', { welcomeBonusCoins: 70 }, o);
  await call('PUT', '/api/admin/config', { pricingRules: { bumpCostCoins: 8 } }, o);
  await call('PUT', '/api/admin/ride-pricing', { commissionPercent: 15 }, o);
  const items = (await get('/history?limit=3')).items;
  assert.deepEqual(items.map((x) => x.changes[0].key), ['ridePricing.commissionPercent', 'pricingRules.bumpCostCoins', 'appConfig.welcomeBonusCoins']);
  code(await rollback(items[1].id, {}, aged(o)), 428, 'REAUTH_REQUIRED');
  for (const x of items) assert.equal((await rollback(x.id)).status, 200);
  assert.deepEqual([store.ridePricing.commissionPercent, store.pricingRules.bumpCostCoins, store.appConfig.welcomeBonusCoins], [10, 5, 50]);
  const only = await get('/history?key=comments.perMinute');
  assert.ok(only.total === 3 && only.items.every((x) => x.changes.some((c) => c.key === 'comments.perMinute')));
});

test('history stays bounded by count and size', () => {
  const s = { appConfig: {}, pricingRules: {} };
  const c = createControl({ store: s, saveStore() {}, events: new EventEmitter(), catalog: { layouts: {}, texts: [] } });
  const req = { admin: { username: 'x' } };
  for (let i = 0; i < 700; i++) {
    const before = c.snapshot();
    s.control.values['listings.maxActive'] = (i % 2) + 1;
    c.recordDiff(req, before);
  }
  assert.equal(s.control.history.length, 500);
  const big = 'ن'.repeat(2000);
  for (let i = 0; i < 100; i++) {
    const before = c.snapshot();
    s.appConfig.releaseNotes = (i % 2 ? 'ا' : 'ب') + big.slice(1);
    c.recordDiff(req, before);
  }
  assert.ok(Buffer.byteLength(JSON.stringify(s.control.history)) <= 257 * 1024);
  assert.equal(s.control.rev, 800);
});

test('schedule: runs on time, reverts what it set, fails safely, can be cancelled', async () => {
  const o = await owner();
  const at = (ms) => new Date(Date.now() + ms).toISOString();
  const add = (body, token = o) => call('POST', '/api/admin/control/schedule', body, token);
  const H = 3600000;
  code(await add({ at: at(-1000), changes: { 'listings.maxActive': 9 } }), 400, 'INVALID_INPUT');
  code(await add({ at: at(H), revertAt: at(H / 2), changes: { 'listings.maxActive': 9 } }), 400, 'INVALID_INPUT');
  code(await add({ at: at(H), changes: { 'listings.maxActive': 9999 } }), 400, 'INVALID_CONTROL');
  code(await add({ at: at(H), changes: { 'pricingRules.bumpCostCoins': 1 } }, aged(o)), 428, 'REAUTH_REQUIRED');
  const planner = await makeAdmin('planner', ['control.schedule', 'limits.manage']);
  code(await add({ at: at(H), changes: { 'pricingRules.bumpCostCoins': 1 } }, planner), 403, 'FORBIDDEN');

  assert.equal((await add({ at: at(H), revertAt: at(2 * H), changes: { 'listings.maxActive': 9, 'comments.perMinute': 9 }, note: 'حملة' }, planner)).status, 201);
  assert.equal(control.runSchedule(Date.now()), false, 'nothing is due');
  assert.equal(control.get('listings.maxActive'), 50);
  assert.equal(control.runSchedule(Date.now() + H + 1000), true);
  assert.equal(control.get('listings.maxActive'), 9);
  await put({ 'comments.perMinute': 20 });
  control.runSchedule(Date.now() + 2 * H + 1000);
  assert.equal(control.get('listings.maxActive'), 50, 'reverted');
  assert.equal(control.get('comments.perMinute'), 20, 'a later manual edit is kept');
  await call('POST', '/api/admin/control/reset', { keys: ['comments.perMinute'] }, o);
  const items = async () => (await get('/schedule')).items;
  assert.deepEqual([(await items())[0].status, (await items())[0].by], ['reverted', 'planner']);

  // فقد صاحب المهمة صلاحيته قبل الموعد.
  await add({ at: at(3 * H), changes: { 'listings.maxActive': 7 } }, planner);
  await call('PATCH', '/api/admin/admins/planner', { permissions: ['control.schedule'] }, o);
  control.runSchedule(Date.now() + 3 * H + 1000);
  const failed = (await items())[0];
  assert.equal(failed.status, 'failed');
  assert.match(failed.error, /لا تملك صلاحية/);
  assert.equal(control.get('listings.maxActive'), 50);

  // فاتت مدته كلها والسيرفر متوقف.
  await add({ at: at(4 * H), revertAt: at(5 * H), changes: { 'listings.maxActive': 7 } });
  control.runSchedule(Date.now() + 6 * H);
  assert.equal((await items())[0].status, 'missed');

  const c = (await add({ at: at(7 * H), changes: { 'listings.maxActive': 7 } })).data.items[0];
  assert.equal((await call('POST', `/api/admin/control/schedule/${c.id}/cancel`, {}, o)).data.items[0].status, 'cancelled');
  code(await call('POST', `/api/admin/control/schedule/${c.id}/cancel`, {}, o), 409, 'CONFLICT');
  control.runSchedule(Date.now() + 8 * H);
  assert.equal(control.get('listings.maxActive'), 50);
});

test('schedule: due events run in time order, revert first on a tie; overlapping windows are refused', async () => {
  const o = await owner();
  const H = 3600000;
  const base = Date.now() + 20 * H;
  const at = (h) => new Date(base + h * H).toISOString();
  const key = 'listings.maxActive';
  const add = (from, to, v, k = key) => call('POST', '/api/admin/control/schedule', { at: at(from), ...(to === null ? {} : { revertAt: at(to) }), changes: { [k]: v } }, o);
  assert.equal((await add(10, 20, 11)).status, 201);
  for (const [from, to] of [[5, 11], [19, 30], [12, 13], [5, 30], [10, 20], [10, null], [15, null]]) code(await add(from, to, 12), 409, 'SCHEDULE_CONFLICT', key);
  assert.equal((await add(12, 13, 9, 'comments.perMinute')).status, 201, 'another key is free');
  // المتلاصقة مقبولة. الدائمة عند 20 أُنشئت قبل نافذة 5 إلى 10 عمداً.
  assert.equal((await add(20, null, 22)).status, 201);
  code(await add(18, 21, 12), 409, 'SCHEDULE_CONFLICT');
  code(await add(20, 25, 12), 409, 'SCHEDULE_CONFLICT');
  assert.equal((await add(5, 10, 33)).status, 201);

  control.runSchedule(base + 6 * H);
  assert.equal(control.get(key), 33);
  // عند 10: يُرجع الأول إلى 50 ثم يُنفذ الثاني، فيكون أصله 50 لا 33.
  control.runSchedule(base + 10 * H);
  assert.equal(control.get(key), 11);
  code(await add(15, 16, 12), 409, 'SCHEDULE_CONFLICT');
  // توقف الخادم ثم عاد: الإرجاع والتغيير الدائم معاً عند 20.
  control.runSchedule(base + 40 * H);
  assert.equal(control.get(key), 22);
  const changes = (await get(`/history?key=${key}&limit=5`)).items.map((h) => h.changes[0]).map((c) => [c.from, c.to]);
  assert.deepEqual(changes, [[50, 22], [11, 50], [50, 11], [33, 50], [50, 33]]);
  await call('POST', '/api/admin/control/reset', { keys: [key] }, o);

  // دائمتان متأخرتان أُنشئتا بعكس ترتيبهما.
  await add(60, null, 60);
  await add(50, null, 51);
  control.runSchedule(base + 70 * H);
  assert.equal(control.get(key), 60);
  await call('POST', '/api/admin/control/reset', { keys: [key] }, o);
});

test('reset accepts every key at once and repairs a stored value outside its bounds', async () => {
  const o = await owner();
  store.pricingRules.bumpCostCoins = -5;
  store.appConfig.jobExpiryDays = 9999;
  const field = (await get()).groups.flatMap((g) => g.fields).find((f) => f.key === 'appConfig.jobExpiryDays');
  assert.deepEqual([field.value, field.modified], [30, true]);
  // حفظ صفحة الإعدادات القديمة لا يتعطل بسبب قيمة قديمة لم تتغير.
  assert.equal((await call('PUT', '/api/admin/app-config', { ...store.appConfig, maxCvsPerUser: 6 }, o)).status, 200);
  const r = await call('POST', '/api/admin/control/reset', { keys: DEFS.map((d) => d.key) }, o);
  assert.equal(r.status, 200, JSON.stringify(r.data));
  assert.deepEqual([store.pricingRules.bumpCostCoins, store.appConfig.jobExpiryDays, store.appConfig.maxCvsPerUser], [5, 30, 5]);
  assert.ok((await get()).groups.flatMap((g) => g.fields).every((f) => !f.modified));
  store.appConfig.jobExpiryDays = 9999;
  assert.equal((await put({ 'appConfig.jobExpiryDays': 30 })).data.changed, 1, 'writing the default repairs it too');
  assert.equal(store.appConfig.jobExpiryDays, 30);
});

test('export leaves sensitive settings out; import validates first and applies all or nothing', async () => {
  const o = await owner();
  const file = await get('/export');
  assert.ok('listings.maxActive' in file.values);
  for (const k of ['pricingRules.bumpCostCoins', 'otp.ttlSec', 'appConfig.maintenanceMode']) assert.ok(!(k in file.values), k);
  const imp = (body, token = o) => call('POST', '/api/admin/control/import', body, token);
  const same = await imp({ dryRun: true, values: file.values });
  assert.deepEqual([same.data.changes, same.data.errors], [[], []]);
  const values = { ...file.values, 'listings.maxActive': 33 };
  const dry = await imp({ dryRun: true, values: { ...values, bogus: 1, 'comments.perMinute': 'x' } });
  assert.equal(dry.status, 200);
  assert.deepEqual(dry.data.changes.map((x) => [x.key, x.from, x.to]), [['listings.maxActive', 50, 33]]);
  assert.deepEqual(dry.data.errors.map((e) => e.key).sort(), ['bogus', 'comments.perMinute']);
  code(await imp({ values: { ...values, bogus: 1 } }), 400, 'INVALID_CONTROL');
  assert.equal(control.get('listings.maxActive'), 50);
  code(await imp({ dryRun: 'yes', values }), 400, 'INVALID_INPUT');
  assert.equal((await imp({ values })).status, 200);
  assert.equal(control.get('listings.maxActive'), 33);
  code(await imp({ values: { 'pricingRules.bumpCostCoins': 1 } }, aged(o)), 428, 'REAUTH_REQUIRED');
  const mover = await makeAdmin('mover', ['control.transfer', 'limits.manage']);
  code(await imp({ values: { 'appConfig.jobExpiryDays': 99 } }, mover), 400, 'INVALID_CONTROL');
  assert.equal((await call('GET', '/api/admin/control/export', undefined, await T.loginAdmin('limits'))).status, 403);
  await call('POST', '/api/admin/control/reset', { keys: ['listings.maxActive'] }, o);
});

test('texts: search, override, publish by original text, reset, history', async () => {
  const o = await owner();
  const editor = await makeAdmin('texts', ['texts.edit']);
  const page = (await call('GET', '/api/admin/control/texts?limit=5', undefined, editor)).data;
  assert.equal(page.items.length, 5);
  assert.equal(page.total, catalog.texts.length);
  assert.ok(page.groups.length > 3);
  const sample = catalog.texts.find((x) => !x.vars && !x.server);
  const t = (await call('GET', `/api/admin/control/texts?q=${encodeURIComponent(sample.text)}&limit=100`, undefined, editor)).data.items.find((x) => x.id === sample.id);
  assert.deepEqual([t.value, t.modified], [t.text, false]);
  const set = (changes, token = editor) => call('PUT', '/api/admin/control/texts', { changes }, token);
  assert.equal((await set({ [t.id]: 'نص جديد' })).status, 200);
  assert.deepEqual((await pub()).texts, { [t.text]: 'نص جديد' });
  const mod = (await call('GET', '/api/admin/control/texts?modified=1', undefined, editor)).data;
  assert.deepEqual([mod.total, mod.items[0].value], [1, 'نص جديد']);
  assert.ok((await call('GET', `/api/admin/control/texts?q=${encodeURIComponent('نص جديد')}`, undefined, editor)).data.total >= 1);
  assert.ok((await call('GET', `/api/admin/control/texts?group=${encodeURIComponent(t.group)}&limit=100`, undefined, editor)).data.items.every((x) => x.group === t.group));
  for (const bad of [{ zzz: 'x' }, { [t.id]: '' }, { [t.id]: 5 }, { [t.id]: 'x'.repeat(1001) }]) code(await set(bad), 400, 'INVALID_CONTROL');
  assert.equal((await set({ [t.id]: 'x' }, await makeAdmin('notexts', ['content.edit']))).status, 403);
  const [h] = (await get('/history?limit=1')).items;
  assert.deepEqual(h.changes[0], { key: `text:${t.id}`, label: t.text.slice(0, 80), from: null, to: 'نص جديد' });
  await call('POST', `/api/admin/control/history/${h.id}/rollback`, {}, o);
  assert.deepEqual((await pub()).texts, {});
  await set({ [t.id]: 'نص جديد' });
  await set({ [t.id]: null });
  assert.deepEqual((await pub()).texts, {});
});

test('layouts: order, locked items, default-hidden items, new items in later versions, rollback', async () => {
  // كتالوج ثابت: الملف المولّد يتغير مع تطبيق المستخدم.
  const { parseLayouts } = generator;
  const layouts = parseLayouts(`
    ControlItem('nav.tabs', 'home', 'الرئيسية', locked: true),
    ControlItem('nav.tabs', 'auctions', 'المزاد', locked: false),
    ControlItem('nav.tabs', 'partners', 'انضم', locked: false, visible: false),
    ControlItem('nav.tabs', 'profile', 'حسابي', locked: true),`);
  assert.deepEqual(layouts['nav.tabs'].items[2], { id: 'partners', label: 'انضم', locked: false, visible: false });
  assert.ok(!('visible' in layouts['nav.tabs'].items[0]));

  const express = require('express');
  const s = { appConfig: {}, pricingRules: {} };
  const c = createControl({ store: s, saveStore() {}, events: new EventEmitter(), catalog: { layouts, texts: [] } });
  const app = express();
  app.use(express.json());
  const pass = (req, res, next) => ((req.admin = { username: 'x', role: 'owner' }), next());
  c.register(app, { requirePerm: () => pass, hasPerm: () => true, reauthOk: () => true, audit() {}, actorCan: () => true });
  const server = await new Promise((r) => {
    const srv = app.listen(0, () => r(srv));
  });
  try {
    const url = `http://127.0.0.1:${server.address().port}/api/admin/control`;
    const send = async (method, p, body) => {
      const r = await T.raw(url + p, { method, headers: { 'Content-Type': 'application/json' }, body: body && JSON.stringify(body) });
      return { status: r.status, data: await r.json() };
    };
    const first = (await send('GET', '/layouts')).data.layouts[0];
    assert.deepEqual([first.id, first.title, first.modified], ['nav.tabs', 'أزرار التنقل السفلي', false]);
    assert.deepEqual(first.items.map((x) => x.visible), [true, true, false, true]);
    const set = (items) => send('PUT', '/layouts/nav.tabs', { items });
    // حفظ الافتراضي كما هو لا يُعد تعديلاً.
    assert.equal((await set(first.items.map(({ id, visible }) => ({ id, visible })))).data.layout.modified, false);
    assert.deepEqual(c.publicControl().layouts, {});
    code(await set([{ id: 'home', visible: false }]), 400, 'INVALID_CONTROL', 'layout:nav.tabs');
    code(await set([{ id: 'x', visible: true }]), 400, 'INVALID_CONTROL');
    code(await set([{ id: 'home', visible: true }, { id: 'home', visible: true }]), 400, 'INVALID_CONTROL');
    code(await send('PUT', '/layouts/none', { items: null }), 404, 'NOT_FOUND');
    code(await send('PUT', '/layouts/nav.tabs', {}), 400, 'INVALID_CONTROL');
    const order = [['profile', true], ['partners', true], ['auctions', false], ['home', true]].map(([id, visible]) => ({ id, visible }));
    assert.equal((await set(order)).data.layout.modified, true);
    assert.deepEqual(c.publicControl().layouts, { 'nav.tabs': order });
    // عنصر أضافته نسخة أحدث من التطبيق يظهر بعد سابقه الافتراضي.
    layouts['nav.tabs'].items.splice(2, 0, { id: 'chats', label: 'الرسائل', locked: false });
    assert.deepEqual(c.publicControl().layouts['nav.tabs'].map((x) => x.id), ['profile', 'partners', 'auctions', 'chats', 'home']);
    const h = s.control.history.at(-1);
    assert.equal((await send('POST', `/history/${h.id}/rollback`, {})).status, 200);
    assert.deepEqual(c.publicControl().layouts, {});
  } finally {
    server.close();
  }
});

test('options: disable, rename, add, never delete, and server validation follows', async () => {
  const o = await owner();
  const u = await user(1);
  await put({ 'appConfig.listingsPaid': false });
  const set = (id, items) => call('PUT', `/api/admin/control/options/${id}`, { items }, o);
  const list = async (id) => (await get('/options')).lists.find((l) => l.id === id).items;
  assert.deepEqual((await get('/options')).lists.map((l) => l.id).sort(), Object.keys(OPTION_LISTS).sort());

  // حالة السلعة
  const old = (await listing(u.token, { condition: 'يحتاج صيانة' })).data.listing;
  const r = await set('listing.conditions', [{ id: 'جديد', label: 'جديد', active: true }, { id: 'مستعمل', label: 'مستعمل', active: true }, { label: 'مجدّد', active: true }]);
  assert.equal(r.status, 200, JSON.stringify(r.data));
  const now = await list('listing.conditions');
  assert.deepEqual(now.map((x) => [x.id, x.active, x.builtin]), [['جديد', true, true], ['مستعمل', true, true], ['مجدّد', true, false], ['مستعمل نظيف', false, true], ['يحتاج صيانة', false, true]]);
  assert.deepEqual((await pub()).options['listing.conditions'].map((x) => x.id), now.map((x) => x.id));
  assert.equal((await listing(u.token, { condition: 'مجدّد' })).data.listing.condition, 'مجدّد');
  assert.equal((await listing(u.token, { condition: 'يحتاج صيانة' })).status, 400, 'disabled for new listings');
  assert.equal((await listing(u.token, { condition: undefined })).data.listing.condition, 'مستعمل');
  const keep = await call('PATCH', `/api/listings/${old.id}`, { title: 'عنوان معدل', condition: 'يحتاج صيانة' }, u.token);
  assert.deepEqual([keep.status, keep.data.listing.condition], [200, 'يحتاج صيانة'], 'old listing keeps its value');
  assert.equal((await call('PATCH', `/api/listings/${old.id}`, { condition: 'مستعمل نظيف' }, u.token)).status, 400);
  await set('listing.conditions', null);
  const reset = await list('listing.conditions');
  assert.ok(reset.filter((x) => x.builtin).every((x) => x.active));
  assert.equal(reset.find((x) => x.id === 'مجدّد').active, false, 'an added value survives a reset, disabled');

  // الإيجار
  await set('listing.rentalPeriods', [{ id: 'شهري', label: 'شهري', active: true }, { label: 'أسبوعي', active: true }]);
  assert.equal((await listing(u.token, { isRental: true, rentalPeriod: 'أسبوعي' })).data.listing.rentalPeriod, 'أسبوعي');
  assert.equal((await listing(u.token, { isRental: true, rentalPeriod: 'يومي' })).status, 400);

  // البلاغات والدعم: الشكل نفسه للنسخ المثبتة، والمعدل فقط يظهر.
  const reasons = Object.entries((await call('GET', '/api/reports/reasons')).data.reasons);
  await set('report.reasons', [...reasons.filter(([id]) => id !== 'spam').map(([id, label]) => ({ id, label: id === 'fake' ? 'مزيف' : label, active: true })), { label: 'سعر وهمي', active: true }]);
  const after = (await call('GET', '/api/reports/reasons')).data.reasons;
  assert.ok(!('spam' in after) && after.fake === 'مزيف' && Object.values(after).includes('سعر وهمي'));
  const other = await user(2);
  const report = (reason) => call('POST', '/api/reports', { targetType: 'listing', targetId: old.id, reason }, other.token);
  assert.equal((await report('spam')).status, 400);
  const custom = Object.keys(after).find((k) => after[k] === 'سعر وهمي');
  assert.equal((await report(custom)).status, 201);
  store.reports.ROLD = { ...Object.values(store.reports)[0], id: 'ROLD', reason: 'spam' };
  const shown = (await call('GET', '/api/admin/reports', undefined, o)).data.reports;
  assert.equal(shown.find((x) => x.id === 'ROLD').reasonLabel, 'إزعاج أو تكرار', 'old reports keep their label');

  await set('support.categories', [{ id: 'account', label: 'الحساب', active: true }]);
  assert.deepEqual((await call('GET', '/api/support/categories')).data.categories, { account: 'الحساب' });
  const guest = (category) => call('POST', '/api/support/guest', { phone: '0551234567', category, text: 'مشكلة في الدخول' });
  assert.equal((await guest('payment')).status, 400);
  assert.equal((await guest('account')).status, 201);

  await set('kyc.documents', [{ id: 'iqama', label: 'إقامة', active: true }]);
  const kyc = (docType) => call('POST', '/api/kyc', { docType, idNumber: '1234567890', documentUrl: `https://x.com/api/media/${'a'.repeat(32)}` }, u.token);
  assert.equal((await kyc('passport')).status, 400);
  assert.ok([200, 201].includes((await kyc('iqama')).status));

  for (const bad of [[], [{ id: 'iqama', label: 'إ', active: true }], [{ id: 'iqama', label: 'إقامة', active: false }], [{ id: 'iqama', label: 'إقامة', active: 'yes' }], [{ id: '__proto__', label: 'خطر', active: true }], 'x']) {
    code(await set('kyc.documents', bad), 400, bad[0] && bad[0].id === '__proto__' ? 'INVALID_INPUT' : 'INVALID_CONTROL', bad[0] && bad[0].id === '__proto__' ? undefined : 'options:kyc.documents');
  }
  code(await set('nothing', []), 404, 'NOT_FOUND');
  assert.equal((await call('PUT', '/api/admin/control/options/kyc.documents', { items: null }, await T.loginAdmin('limits'))).status, 403);
  const [h] = (await get('/history?limit=1')).items;
  assert.equal(h.source, 'options');
  assert.equal((await call('POST', `/api/admin/control/history/${h.id}/rollback`, {}, o)).status, 200);
  assert.equal((await kyc('passport')).data.code === 'INVALID_INPUT', false, 'rolled back');
  for (const id of ['listing.rentalPeriods', 'report.reasons', 'support.categories']) await set(id, null);
});

test('limits take effect at once in the modules, after a store reload too', async () => {
  const o = await owner();
  const u = await user(3);
  await put({ 'appConfig.listingsPaid': false });
  await put({ 'listings.maxActive': 1, 'listings.titleMin': 6, 'auction.maxHours': 24 });
  assert.equal((await listing(u.token, { title: 'كنبة' })).status, 400);
  assert.equal((await listing(u.token, { isAuction: true, durationHours: 48, minIncrement: 5 })).status, 400);
  assert.equal((await listing(u.token)).status, 201);
  assert.equal((await listing(u.token)).data.code, 'LISTING_LIMIT');
  applyLoadedStore(JSON.parse(JSON.stringify(store)));
  assert.equal(control.get('listings.maxActive'), 1);
  store.control.values['listings.maxActive'] = 'خراب';
  assert.equal(control.get('listings.maxActive'), 50, 'a corrupt value falls back to the default');
  applyLoadedStore({ ...JSON.parse(JSON.stringify(store)), control: undefined });
  assert.equal(control.get('listings.titleMin'), 6);
  await call('POST', '/api/admin/control/reset', { keys: ['listings.maxActive', 'listings.titleMin', 'auction.maxHours'] }, o);

  await put({ 'otp.ttlSec': 120, 'otp.maxAttempts': 3, 'session.userDays': 1 });
  const phone = '+966558009999';
  const ip = { 'x-forwarded-for': '10.9.9.9' };
  const sent = await call('POST', '/api/auth/otp/send', { phone }, undefined, ip);
  assert.equal(sent.data.expiresInSec, 120);
  const wrong = sent.data.devCode === '000000' ? '111111' : '000000';
  const verify = (c) => call('POST', '/api/auth/otp/verify', { phone, code: c }, undefined, ip);
  assert.equal((await verify(wrong)).data.attemptsLeft, 2);
  await verify(wrong);
  await verify(wrong);
  assert.equal((await verify(sent.data.devCode)).data.code, 'OTP_TOO_MANY_ATTEMPTS');
  const t = T.verifyToken((await user(4)).token);
  assert.ok(t.exp - t.iat === 86400000);
  code(await put({ 'otp.ttlSec': 601 }), 400, 'INVALID_CONTROL');
  code(await put({ 'otp.resendSec': 10 }), 400, 'INVALID_CONTROL');
  code(await put({ 'session.userDays': 31 }), 400, 'INVALID_CONTROL');
  await call('POST', '/api/admin/control/reset', { keys: ['otp.ttlSec', 'otp.maxAttempts', 'session.userDays'] }, o);
});

test('catalog generator: joins adjacent strings, skips variables, comments and excluded files; the file is current', () => {
  const src = `
    // 'تعليق عربي'
    /* 'تعليق ثان' */
    Text('مرحبا ' 'بك'), Text("قال \\'نعم\\'"), Text('لديك $n رسالة'), Text('أ' '\${x}'),
    Text('\${ok ? 'موافق' : 'ملغي'} الآن'), Text(r'خام \\n'), Text('سطر\\nثان'), Text('hello'),`;
  assert.deepEqual(generator.dartStrings(src).filter((s) => /[\u0600-\u06FF]/.test(s)), ['مرحبا بك', "قال 'نعم'", 'خام \\n', 'سطر\nثان']);
  assert.deepEqual(generator.scanTexts(src).filter((t) => t.vars.length).map((t) => t.text), ['لديك {قيمة} رسالة', 'أ{قيمة}', '{قيمة} الآن']);
  // نص داخل متغير يُعرض وحده فقط إن كان هو كل الجملة.
  assert.deepEqual(generator.dartStrings("Text('${ok ? 'موافق' : 'ملغي'}')"), ['موافق', 'ملغي']);
  const js = generator.serverTexts("notify({ title: 'عنوان', body: `«${l.title}» بسعر ${price} ريال`, audience: u }); res.json({ error: x ? 'خطأ' : `بقي ${n}`, code: 'لا' });");
  assert.deepEqual(js.notices.map((t) => t.text), ['عنوان', '«{العنوان}» بسعر {المبلغ} ريال']);
  assert.deepEqual(js.errors.map((t) => t.text), ['خطأ', 'بقي {قيمة}']);
  assert.throws(() => generator.serverTexts("notify({ title: 'مرحبا ' + name })"), /قالب/);
  const built = generator.build();
  assert.ok(built.texts.length > 1000);
  assert.equal(new Set(built.texts.map((t) => t.id)).size, built.texts.length);
  assert.ok(!built.texts.some((t) => /countries|core\/geo|moderation|live_edit/.test(t.file)));
  assert.deepEqual(JSON.parse(fs.readFileSync(generator.OUT, 'utf8')), built, 'run: node scripts/build_control_catalog.js');
  assert.deepEqual(generator.build(path.join(__dirname, 'no-such-dir-parent', '..')).layouts, {}, 'works without control_layouts.dart');
});

test('the compact home reaches a store saved with the older order, once', () => {
  const EventEmitter = require('node:events');
  const { createControl } = require('../control');
  const order = (s) => s.control.layouts['home.sections'].map((x) => x.id);
  const old = ['search', 'banner', 'categories', 'tiles'].map((id) => ({ id, visible: id !== 'tiles' }));
  const events = new EventEmitter();
  const s = { control: {}, appearance: { topBarHeight: 66, listingCardSpacing: 20 } };
  createControl({ store: s, saveStore() {}, events });
  // ما في القاعدة يحل محل القسم عند الإقلاع
  s.control = { layouts: { 'home.sections': old } };
  s.appearance = { topBarHeight: 66, listingCardSpacing: 20 };
  events.emit('store.loaded');
  assert.deepEqual(order(s), ['banner', 'categories', 'search', 'tiles']);
  assert.equal(s.control.layouts['home.sections'][3].visible, false);
  assert.deepEqual(s.appearance, { topBarHeight: 54, listingCardSpacing: 20 });
  // اختيار لاحق من الإدارة لا يُمس
  s.control.layouts['home.sections'] = old;
  s.appearance.topBarHeight = 66;
  events.emit('store.loaded');
  assert.deepEqual(order(s), ['search', 'banner', 'categories', 'tiles']);
  assert.equal(s.appearance.topBarHeight, 66);
});

test('pull-to-refresh look moves once from the control centre to the studio, keeping saved values', () => {
  const events = new (require('node:events'))();
  const fresh = { control: { values: { 'refresh.style': 'ring', 'refresh.size': 40 } }, appearance: { fine: { refSize: 50 } } };
  require('../control').createControl({ store: fresh, saveStore() {}, events });
  assert.deepEqual(fresh.appearance.fine, { refShape: 'ring', refSize: 50 });
  assert.deepEqual(fresh.control.values, {});
  events.emit('store.loaded');
  assert.deepEqual(fresh.appearance.fine, { refShape: 'ring', refSize: 50 });
});
