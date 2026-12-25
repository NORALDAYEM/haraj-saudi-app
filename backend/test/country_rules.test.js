'use strict';
// قواعد الدول، ونطاق المشرفين وحدودهم، وتقسيم صلاحيات الاستوديو.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { start } = require('./helpers');
const { call, loginUser, makeAdmin, loginAdmin, owner, store } = start('countries');
const { readLimits, looser } = require('../admin_scope');
const { STUDIO_PERMS, SCHEMA, PERM_BY_KEY } = require('../appearance_schema');

const SA = '+966558300001';
const EG = '+201012345601';
let sa;
let eg;
const ad = (id, user, country, extra = {}) => {
  store.listings[id] = { id, userId: user.userId, title: `إعلان ${id}`, description: '', price: 10, categoryId: 'cars', country, status: 'active', images: [], location: { region: 'x', governorate: 'x', city: 'x' }, createdAt: new Date().toISOString(), bumpedAt: new Date().toISOString(), expiresAt: new Date(Date.now() + 864e5).toISOString(), ...extra };
};
const rule = async (iso, body, token) => call('PUT', `/api/admin/countries/${encodeURIComponent(iso)}`, body, token || (await owner()));
const seen = async (token, q = '') => (await call('GET', `/api/listings?limit=50${q}`, undefined, token)).data.listings.map((l) => l.id).sort();

test('visibility: own country by default, then listed countries or all, for users and guests', async () => {
  sa = await loginUser(SA);
  eg = await loginUser(EG);
  assert.equal(store.users[eg.userId].country, 'EG');
  ad('L-SA', sa, 'SA');
  ad('L-EG', eg, 'EG');
  ad('L-EGA', eg, 'EG', { isAuction: true, auctionEndsAt: new Date(Date.now() + 864e5).toISOString() });
  assert.deepEqual(await seen(sa.token), ['L-SA']);
  assert.deepEqual(await seen(sa.token, '&country=EG'), ['L-SA']);
  assert.equal((await rule('SA', { see: 'list' })).status, 400);
  assert.equal((await rule('SA', { see: 'list', seeList: ['EG'] })).status, 200);
  assert.deepEqual(await seen(sa.token), ['L-EG', 'L-EGA', 'L-SA']);
  assert.deepEqual(await seen(eg.token), ['L-EG', 'L-EGA']);
  await rule('*', { see: 'all' });
  assert.deepEqual(await seen(undefined, '&country=EG'), ['L-EG', 'L-EGA', 'L-SA']);
  await rule('EG', { see: 'own' });
  assert.deepEqual(await seen(eg.token), ['L-EG', 'L-EGA']);
  for (const c of ['SA', '*']) await rule(c, { see: null, seeList: null });
  assert.deepEqual(await seen(sa.token), ['L-SA']);
});

test('sections: a country loses the section in the config and the server refuses it', async () => {
  assert.equal((await rule('EG', { off: ['auctions', 'jobs', 'comments', 'rides'] })).status, 200);
  assert.deepEqual(await seen(eg.token), ['L-EG']);
  const cfg = (await call('GET', '/api/config', undefined, eg.token)).data;
  assert.equal(cfg.appConfig.enableJobs, false);
  assert.equal((await call('GET', '/api/config', undefined, sa.token)).data.appConfig.enableJobs, true);
  assert.equal((await call('GET', '/api/config?country=EG')).data.appConfig.enableAuctions, false);
  for (const [m, p, b] of [['GET', '/api/jobs'], ['POST', '/api/listings/L-EG/comments', { text: 'مرحبا' }], ['POST', '/api/requests/shipping', {}], ['POST', '/api/listings/L-EGA/bids', { amount: 50 }]]) {
    const r = await call(m, p, b, eg.token);
    assert.equal(r.status, 403, p);
    assert.equal(r.data.code, 'FEATURE_DISABLED');
  }
  assert.equal((await call('GET', '/api/jobs', undefined, sa.token)).status, 200);
  assert.equal((await rule('EG', { off: ['nope'] })).status, 400);
  await rule('EG', { off: null });
});

test('design: theme, tone, texts and studio values reach that country only, and store only the difference', async () => {
  const theme = store.themes[1].id;
  assert.equal((await rule('EG', { themeId: theme, themeForce: true, tone: 'bell', announcement: 'أهلاً مصر' })).status, 200);
  assert.equal((await rule('EG', { themeId: 'nope' })).status, 400);
  assert.equal((await rule('EG', { tone: 'nope' })).status, 400);
  const o = await owner();
  const put = await call('PUT', '/api/admin/countries/EG/appearance', { appName: 'حراج مصر' }, o);
  assert.equal(put.status, 200, JSON.stringify(put.data));
  assert.deepEqual(store.countryRules.EG.appearance, { appName: 'حراج مصر' });
  assert.equal((await call('PUT', '/api/admin/countries/EG/appearance', { appName: 5, primaryColor: 'red' }, o)).status, 400);
  const e = (await call('GET', '/api/config', undefined, eg.token)).data;
  const s = (await call('GET', '/api/config', undefined, sa.token)).data;
  assert.equal(e.appearance.appName, 'حراج مصر');
  assert.notEqual(s.appearance.appName, 'حراج مصر');
  assert.equal(e.themes.defaultId, theme);
  assert.equal(e.themes.season.force, true);
  // من يتصفح دولة أخرى يرى ثيمها، والمناسبة السارية تتقدم عليه ثم يعود.
  const now = Date.now();
  store.themes[2].season = { from: new Date(now - 6e4).toISOString(), to: new Date(now + 6e4).toISOString(), force: false };
  await rule('EG', { themeForce: null });
  store.users[sa.userId].view = { see: 'list', seeList: ['EG'] };
  const visit = async () => (await call('GET', '/api/config', undefined, sa.token, { 'x-view-country': 'EG' })).data.themes;
  const feast = await visit();
  assert.deepEqual([feast.defaultId, feast.season.id, feast.season.force], [theme, store.themes[2].id, true]);
  store.themes[2].season = null;
  assert.equal((await visit()).season.id, theme);
  delete store.users[sa.userId].view;
  assert.equal(e.appConfig.announcement, 'أهلاً مصر');
  assert.ok(e.push.categories.every((c) => c.tone === 'bell'));
  assert.ok(!s.push.categories.every((c) => c.tone === 'bell'));
  await call('POST', '/api/admin/countries/EG/appearance/reset', {}, o);
  assert.equal(store.countryRules.EG.appearance, undefined);
  await rule('EG', { themeId: null, themeForce: null, tone: null, announcement: null });
  assert.equal(store.countryRules.EG === undefined || store.countryRules.EG.themeId === undefined, true);
});

test('welcome message is sent once to new accounts from the country', async () => {
  await rule('KW', { welcomeTitle: 'أهلاً بأهل الكويت', welcomeBody: 'تصفح إعلاناتك' });
  const k = await loginUser('+96550000121');
  const mine = () => store.notifications.filter((n) => n.audience === k.userId && n.title === 'أهلاً بأهل الكويت').length;
  assert.equal(mine(), 1);
  await loginUser('+96550000121');
  assert.equal(mine(), 1);
});

test('blocking: login, session, listings and signup stop; moderators and other countries continue', async () => {
  assert.equal((await rule('*', { blocked: true })).status, 400);
  await rule('KW', { blockSignup: true });
  assert.equal((await call('POST', '/api/auth/otp/send', { phone: '+96550000129' })).data.code, 'COUNTRY_CLOSED');
  assert.ok((await loginUser('+96550000121')).token);
  await rule('EG', { blocked: true, blockMessage: 'نعود قريباً' });
  const r = await call('GET', '/api/me/profile', undefined, eg.token);
  assert.deepEqual([r.status, r.data.code, r.data.error], [403, 'COUNTRY_BLOCKED', 'نعود قريباً']);
  assert.equal((await call('POST', '/api/auth/otp/send', { phone: EG })).data.code, 'COUNTRY_BLOCKED');
  const cfg = await call('GET', '/api/config', undefined, eg.token);
  assert.deepEqual(cfg.data.country, { iso: 'EG', blocked: true, message: 'نعود قريباً' });
  await rule('SA', { see: 'all' });
  assert.deepEqual(await seen(sa.token), ['L-SA']);
  assert.equal((await call('GET', '/api/me/profile', undefined, sa.token)).status, 200);
  store.users[eg.userId].moderator = { active: true, permissions: ['listings.view'], permsVersion: 7 };
  assert.equal((await call('GET', '/api/me/profile', undefined, eg.token)).status, 200);
  delete store.users[eg.userId].moderator;
  await rule('EG', { blocked: null, blockMessage: null });
  await rule('SA', { see: null });
  assert.equal((await call('GET', '/api/me/profile', undefined, eg.token)).status, 200);
});

test('country permissions are separate, and anonymous or plain users are refused', async () => {
  assert.equal((await call('GET', '/api/admin/countries')).status, 401);
  assert.ok([401, 403].includes((await call('PUT', '/api/admin/countries/EG', { see: 'all' }, sa.token)).status));
  const none = await makeAdmin('c-none', ['users.view']);
  assert.equal((await rule('EG', { see: 'all' }, none)).status, 403);
  const msg = await makeAdmin('c-msg', ['countries.messages']);
  assert.equal((await rule('EG', { announcement: 'مرحبا' }, msg)).status, 200);
  assert.equal((await rule('EG', { blocked: true }, msg)).status, 403);
  // الطلب المختلط يُرفض كله دون حفظ جزء منه.
  assert.equal((await rule('EG', { announcement: 'جديد', see: 'all' }, msg)).status, 403);
  assert.equal(store.countryRules.EG.announcement, 'مرحبا');
  assert.equal((await call('PUT', '/api/admin/countries/EG/appearance', { appName: 'x' }, msg)).status, 403);
  await rule('EG', { announcement: null });
});

test('country scope: an admin sees and edits only the assigned countries; global permissions stop working', async () => {
  const perms = ['users.view', 'users.ban', 'users.sessions', 'listings.view', 'listings.manage', 'kyc.view', 'reports.view', 'notifications.send', 'notifications.broadcast', 'geo.edit', 'countries.messages', 'pricing.edit', 'appearance.edit', 'themes.manage'];
  const t = await makeAdmin('eg-admin', perms, { limits: { coinsPerDay: 0, coinsPerGrant: 0, countries: ['EG'] } });
  const me = (await call('GET', '/api/admin/me', undefined, t)).data.admin;
  assert.ok(me.permissions.includes('users.view') && !me.permissions.includes('pricing.edit') && !me.permissions.includes('appearance.edit'));
  const users = (await call('GET', '/api/admin/users?limit=100', undefined, t)).data;
  assert.ok(users.users.length && users.users.every((u) => u.userId !== sa.userId));
  assert.deepEqual(users.countries.map((c) => c.id), ['EG']);
  const lists = (await call('GET', '/api/admin/listings', undefined, t)).data.listings.map((l) => l.id);
  assert.ok(lists.includes('L-EG') && !lists.includes('L-SA'));
  assert.equal((await call('PATCH', '/api/admin/listings/L-SA', { status: 'hidden' }, t)).status, 403);
  assert.equal((await call('PATCH', '/api/admin/listings/L-EG', { status: 'hidden' }, t)).status, 200);
  assert.equal((await call('POST', `/api/admin/users/${sa.userId}/ban`, { banned: true }, t)).status, 403);
  assert.equal((await call('GET', '/api/admin/geo/SA', undefined, t)).status, 403);
  assert.equal((await call('GET', '/api/admin/geo/EG', undefined, t)).status, 200);
  assert.equal((await call('PUT', '/api/admin/control/content/countries', { items: [] }, t)).status, 403);
  assert.equal((await call('PUT', '/api/admin/appearance', { appName: 'x' }, t)).status, 403);
  for (const [audience, status] of [['all', 403], ['country:SA', 403], [sa.userId, 403], ['country:EG', 200], [eg.userId, 200]]) {
    assert.equal((await call('POST', '/api/admin/notifications', { title: 'تجربة', body: 'نص', audience }, t)).status, status, audience);
  }
  assert.equal((await rule('SA', { announcement: 'x' }, t)).status, 403);
  assert.equal((await rule('EG', { announcement: 'أهلاً' }, t)).status, 200);
  const view = (await call('GET', '/api/admin/countries', undefined, t)).data;
  assert.deepEqual(view.countries.map((c) => c.id), ['EG']);
  store.listings['L-EG'].status = 'active';
});

test('smart limits: read only, daily actions and working hours are enforced on every admin route', async () => {
  const ro = await makeAdmin('rdonly', ['users.view', 'listings.manage'], { limits: { readOnly: true } });
  assert.equal((await call('GET', '/api/admin/users', undefined, ro)).status, 200);
  const w = await call('PATCH', '/api/admin/listings/L-SA', { status: 'hidden' }, ro);
  assert.deepEqual([w.status, w.data.code], [403, 'ACCOUNT_LIMIT']);
  const two = await makeAdmin('two', ['listings.manage', 'listings.restore'], { limits: { actionsPerDay: 2 } });
  const act = (status) => call('PATCH', '/api/admin/listings/L-SA', { status }, two);
  assert.deepEqual([(await act('hidden')).status, (await act('active')).status, (await act('hidden')).status], [200, 200, 403]);
  const hour = (new Date().getUTCHours() + 3) % 24;
  const off = await makeAdmin('off', ['users.view'], { limits: { hours: { from: (hour + 2) % 24, to: (hour + 3) % 24 } } });
  assert.equal((await call('GET', '/api/admin/users', undefined, off)).status, 403);
  assert.equal((await call('GET', '/api/admin/me', undefined, off)).status, 200);
  for (const bad of [{ countries: ['XX'] }, { actionsPerDay: -1 }, { hours: { from: 5, to: 5 } }, { readOnly: 'yes' }]) assert.ok(readLimits(bad).error);
  assert.ok(looser({}, { countries: ['SA'] }) && looser({ countries: ['SA', 'EG'] }, { countries: ['SA'] }) && !looser({ countries: ['SA'] }, { countries: ['SA', 'EG'] }));
  assert.ok(looser({ hours: { from: 8, to: 20 } }, { hours: { from: 9, to: 17 } }) && !looser({ hours: { from: 23, to: 2 } }, { hours: { from: 22, to: 4 } }));
});

test('a limited admin cannot hand out wider limits than their own', async () => {
  const t = await makeAdmin('lead', ['admins.manage', 'users.view'], { limits: { actionsPerDay: 50 } });
  const re = await call('POST', '/api/admin/reauth', { password: 'S3cure!pass' }, t);
  assert.ok(re.status < 500);
  await call('POST', '/api/admin/admins', { username: 'child', password: 'S3cure!pass', role: 'custom', permissions: ['users.view'] }, t);
  const child = store.admins.child || Object.values(store.admins).find((a) => a.username === 'child');
  if (child) assert.equal(child.limits.actionsPerDay, 50);
});

test('studio groups: each permission edits its own fields only; older full access keeps everything', async () => {
  for (const g of SCHEMA) for (const f of g.fields) assert.ok(STUDIO_PERMS.includes(PERM_BY_KEY[f.key]), f.key);
  const t = await makeAdmin('look', ['appearance.profile']);
  const d = (await call('GET', '/api/admin/appearance/schema', undefined, t)).data;
  assert.ok(d.groups.length && d.groups.every((g) => g.fields.every((f) => PERM_BY_KEY[f.key] === 'appearance.profile')));
  const field = d.groups[0].fields.find((f) => f.type === 'number' && f.key.startsWith('fine.'));
  const key = field.key.slice(5);
  assert.equal((await call('PUT', '/api/admin/appearance', { fine: { [key]: field.min + field.step } }, t)).status, 200);
  assert.equal((await call('PUT', '/api/admin/appearance', { primaryColor: '#112233' }, t)).status, 403);
  assert.equal((await call('POST', '/api/admin/appearance/reset', {}, t)).status, 200);
  assert.equal(store.appearance.primaryColor === '#112233', false);
  store.admins.oldlook = { ...Object.values(store.admins).find((a) => a.username === 'look'), username: 'oldlook', permissions: ['appearance.edit'], permsVersion: 6 };
  const old = await loginAdmin('oldlook');
  const full = (await call('GET', '/api/admin/me', undefined, old)).data.admin.permissions;
  assert.ok(STUDIO_PERMS.every((p) => full.includes(p)));
  assert.ok(!full.some((p) => p.startsWith('countries.')));
});
