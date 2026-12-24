'use strict';
// تغطية الجداول لكل بيانات التطبيق: لا قسم منسي، والروابط صحيحة، والقيم المحمية لا تظهر.
const test = require('node:test');
const assert = require('node:assert/strict');
const { start } = require('./helpers');
const { TABLES, NOT_TABLED } = require('../db_schema');

const t = start('database_full');
const { store, call, owner, makeAdmin, database, control } = t;
const { PERMISSIONS } = require('../admin');
const D = '/api/admin/database';
const rows = (name) => [...database.snap().tables.get(name).values()];

test('كل قسم في التخزين له جدول، أو سبب مكتوب لاستثنائه', () => {
  const read = new Set();
  const watched = new Proxy(store, { get: (o, k) => { read.add(k); return o[k]; } });
  const ctx = { wallet: t.adminApi.wallet, permissions: PERMISSIONS, sensitive: [], permissionsOf: () => [], permissionGroup: () => '' };
  for (const x of Object.values(TABLES)) x.rows(watched, ctx);
  // المحفظة تقرأ حركاتها من فهرسها.
  read.add('grants');
  const missing = Object.keys(store).filter((k) => !read.has(k) && !NOT_TABLED[k]);
  assert.deepEqual(missing, [], 'أضف جدولاً في db_schema.js أو سبباً في NOT_TABLED');
  for (const k of Object.keys(NOT_TABLED)) assert.ok(!read.has(k), k);
});

test('كل جدول بصلاحية معروفة ومربوط بجدول موجود، ولا جدول معزول إلا القوائم العامة', () => {
  const linked = new Set();
  for (const x of Object.values(TABLES)) {
    assert.ok(x.perm === null || PERMISSIONS[x.perm], x.name);
    for (const c of x.cols) if (c.fk) { assert.ok(TABLES[c.fk], `${x.name}.${c.name}`); linked.add(c.fk).add(x.name); }
  }
  assert.deepEqual(Object.keys(TABLES).filter((n) => !linked.has(n)).sort(), ['banners', 'coin_packages', 'daily_stats', 'server_starts', 'text_overrides', 'tiles', 'tones']);
});

test('الإعلان مربوط بدولته ومنطقته ومدينته، والاسم غير المعروف لا يُعد خللاً', () => {
  const at = new Date().toISOString();
  store.users.g1 = { userId: 'g1', name: 'ن', country: 'SA', city: 'الرياض', createdAt: at };
  store.listings.G1 = { id: 'G1', userId: 'g1', title: 'x', country: 'SA', region: 'منطقة الرياض', gov: 'الرياض', district: 'حي الملقا', createdAt: at };
  store.listings.G2 = { id: 'G2', userId: 'g1', title: 'y', country: 'SA', region: 'منطقة الرياض', gov: 'مدينة غير معروفة', createdAt: at };
  const [a, b] = ['G1', 'G2'].map((id) => rows('listings').find((l) => l.id === id));
  const s = database.snap();
  assert.equal(s.tables.get('countries').get(a.country).name, 'السعودية');
  assert.equal(s.tables.get('cities').get(a.city_id).name, 'الرياض');
  assert.equal(s.tables.get('districts').get(a.district_id).name, 'حي الملقا');
  assert.equal(s.tables.get('districts').get(a.district_id).city_id, a.city_id);
  assert.equal(rows('users').find((u) => u.id === 'g1').city_id, a.city_id);
  assert.equal(b.city_id, null);
  assert.equal(b.city, 'مدينة غير معروفة');
  assert.ok(!s.issues.some((i) => i.id === 'G1' || i.id === 'G2'));
});

test('المناطق المعدلة من الإدارة ودولة جديدة تدخل الجداول', () => {
  store.geo.TR = { إسطنبول: { الفاتح: ['حي آق سراي'] } };
  store.listings.G3 = { id: 'G3', userId: 'g1', title: 'z', country: 'TR', region: 'إسطنبول', gov: 'الفاتح', district: 'حي آق سراي', createdAt: new Date().toISOString() };
  const l = rows('listings').find((x) => x.id === 'G3');
  assert.ok(l.region_id && l.city_id && l.district_id);
  delete store.geo.TR;
});

test('المراقبة والأجهزة مربوطة بأصحابها، ومعرّف الجهاز ورمز الإشعارات لا يظهران', async () => {
  const token = await owner();
  const boss = Object.keys(store.admins)[0];
  store.adminDevices = store.adminDevices || {};
  store.adminDevices[boss] = [{ id: 'device-secret-000001', name: 'جوال', status: 'approved', ip: '10.0.0.1' }];
  store.push.devices['push-token-secret-000001'] = { userId: 'g1', allowed: true };
  store.monitor.abuse.push({ id: 'ab1', at: new Date().toISOString(), userId: 'g1', place: 'chat', action: 'log', words: ['ك'], excerpt: 'نص', status: 'open' });
  const snap = database.snap();
  const all = JSON.stringify([...snap.tables.values()].map((m) => [...m.values()]));
  assert.ok(!all.includes('device-secret-000001') && !all.includes('push-token-secret-000001'));
  assert.ok(!all.includes(token));
  assert.equal(rows('admin_devices')[0].admin_id, boss.toLowerCase());
  const rec = await call('GET', `${D}/tables/users/rows/g1`, undefined, token);
  const kids = rec.data.related.map((r) => r.table);
  for (const k of ['abuse_reports', 'push_devices', 'listings']) assert.ok(kids.includes(k), k);
});

test('قيمة الإعداد لمن يملك صلاحيته فقط، وفي السجل أيضاً', async () => {
  const token = await owner();
  store.control.history.push({ id: 'h1', at: new Date().toISOString(), by: 'x', source: 'admin', changes: [{ key: 'adminApp.ipAllow', label: 'الشبكات', from: '', to: '10.9.8.7' }] });
  store.control.values['adminApp.ipAllow'] = '';
  const reader = await makeAdmin('setreader', ['database.browse', 'control.export', 'control.history']);
  const url = `${D}/tables/setting_changes?q=ipAllow`;
  const mine = await call('GET', url, undefined, reader);
  assert.equal(mine.status, 200, JSON.stringify(mine.data));
  assert.equal(mine.data.total, 1);
  assert.equal(mine.data.rows[0].new_value, null);
  assert.ok(!JSON.stringify(mine.data).includes('10.9.8.7'));
  const rec = await call('GET', `${D}/tables/settings/rows/adminApp.ipAllow`, undefined, reader);
  assert.equal(rec.status, 200);
  assert.equal(rec.data.row.value, null);
  assert.ok(!JSON.stringify(rec.data).includes('10.9.8.7'));
  assert.ok(JSON.stringify((await call('GET', url, undefined, token)).data).includes('10.9.8.7'));
  assert.equal(control.get('adminApp.ipAllow'), '');
});

test('الدول بيانات عامة لمن يتصفح، وبقية الجداول بصلاحية قسمها', async () => {
  const reader = await makeAdmin('georeader', ['database.browse']);
  const r = await call('GET', `${D}/tables/countries?q=${encodeURIComponent('السعودية')}`, undefined, reader);
  assert.equal(r.status, 200);
  assert.ok(r.data.rows.some((x) => x.id === 'SA'));
  for (const n of ['abuse_reports', 'user_locations', 'settings', 'admin_devices']) assert.equal((await call('GET', `${D}/tables/${n}`, undefined, reader)).status, 403, n);
  const none = await makeAdmin('norecords', ['database.records']);
  assert.equal((await call('GET', `${D}/tables/countries`, undefined, none)).status, 403);
  assert.equal((await call('GET', `${D}/tables/countries`)).status, 401);
});

test('كل خيار تصميم وكل زر في الشاشات سجل مستقل يتغير في الجدول مع تغييره من الإدارة', async () => {
  const token = await owner();
  const D2 = `${D}/tables`;
  const { FIELDS } = require('../appearance_schema');
  const rows = async (t, q, who = token) => (await call('GET', `${D2}/${t}?q=${encodeURIComponent(q)}`, undefined, who)).data.rows;
  const one = async (t, id, who = token) => (await call('GET', `${D2}/${t}/rows/${encodeURIComponent(id)}`, undefined, who)).data.row;
  // قيم الإعدادات تُعرض بصيغة JSON.
  const value = async (id, who) => { const v = (await one('settings', id, who)).value; return v === null ? null : JSON.parse(v); };
  assert.equal((await value('appearance.fine.topSkin')), 'theme');
  store.appearance = { ...store.appearance, fine: { ...(store.appearance || {}).fine, topSkin: 'gold' } };
  assert.equal((await value('appearance.fine.topSkin')), 'gold');
  assert.equal((await one('settings', 'appearance.fine.topSkin')).label, FIELDS.find((f) => f.key === 'fine.topSkin').label);
  for (const f of FIELDS.filter((x) => x.key.startsWith('fine.nav'))) assert.ok(await one('settings', `appearance.${f.key}`), f.key);
  assert.equal((await one('screen_items', 'nav.tabs:deliver')).visible, true);
  store.control.layouts['nav.tabs'] = [{ id: 'deliver', visible: false }];
  assert.equal((await one('screen_items', 'nav.tabs:deliver')).visible, false);
  assert.ok((await rows('screen_items', 'توصيل')).length > 0);
  assert.equal((await value('layout.nav.tabs')).length, 1);
  store.control.history.push({ id: 'h-layout', at: new Date().toISOString(), by: 'x', source: 'layout', changes: [{ key: 'layout:nav.tabs', label: 'الشريط', from: null, to: [] }] });
  assert.equal((await one('setting_changes', 'h-layout:0')).setting_id, 'layout.nav.tabs');
  // القيمة لمن يملك صلاحية مجموعتها في الاستوديو فقط
  const home = await makeAdmin('homelook', ['database.browse', 'control.export', 'appearance.home']);
  const other = await makeAdmin('nolook', ['database.browse', 'control.export']);
  assert.equal((await value('appearance.fine.topSkin', home)), 'gold');
  assert.equal((await value('appearance.fine.topSkin', other)), null);
});
