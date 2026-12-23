'use strict';
// «من يستطيع ماذا» وتقييد مستخدم محدد، والصلاحيات التي تفتح صفحتها وحدها.
const { test } = require('node:test');
const assert = require('node:assert/strict');

const T = require('./helpers').start('useractions');
const { call, loginUser, owner, makeAdmin, store } = T;
const { ACTIONS, check } = require('../user_actions');
const user = (n) => loginUser(`+96655830${String(n).padStart(4, '0')}`, `مستخدم ${n}`);
const is = (r, status, code) => {
  assert.equal(r.status, status, JSON.stringify(r.data));
  if (code) assert.equal(r.data.code, code);
  return r.data;
};
const LOC = { lat: 24.7, lng: 46.6, city: 'الرياض', region: 'الرياض', district: 'العليا' };
const body = (title) => ({ images: [1, 2, 3, 4].map((i) => `https://cdn.example.com/${i}.jpg`), videoUrl: 'https://cdn.example.com/v.mp4', title, description: 'وصف', priceSar: 100, categoryId: 'furniture', location: LOC, condition: 'مستعمل' });
const set = async (changes, token) => call('PUT', '/api/admin/control', { changes }, token || (await owner()));

test('an action can be open, for verified accounts only, or off; path case and trailing slash do not bypass it', async () => {
  const u = await user(1);
  is(await call('POST', '/api/listings', body('أول'), u.token), 201);
  is(await set({ 'act.publish': 'off' }), 200);
  assert.match(is(await call('POST', '/api/listings', body('ثانٍ'), u.token), 403, 'FEATURE_DISABLED').error, /نشر إعلان جديد/);
  is(await call('POST', '/API/Listings/', body('ثانٍ'), u.token), 403, 'FEATURE_DISABLED');
  is(await set({ 'act.publish': 'verified' }), 200);
  is(await call('POST', '/api/listings', body('ثانٍ'), u.token), 403, 'KYC_REQUIRED');
  store.kyc[u.userId] = { status: 'verified' };
  is(await call('POST', '/api/listings', body('ثانٍ'), u.token), 201);
  is(await set({ 'act.publish': 'nobody' }), 400);
  is(await set({ 'act.publish': 'everyone' }), 200);
});

test('switching off name, edit or media leaves the related everyday steps working', async () => {
  const [a, b] = [await user(2), await user(3)];
  const l = is(await call('POST', '/api/listings', body('كنب'), a.token), 201).listing;
  const { chat } = is(await call('POST', '/api/chats', { listingId: l.id, text: 'متوفر؟' }, b.token), 201);
  is(await set({ 'act.changeName': 'off', 'act.editListing': 'off', 'act.chatMedia': 'off', 'act.follow': 'off' }), 200);
  is(await call('PATCH', '/api/me/profile', { name: 'اسم جديد' }, a.token), 403, 'FEATURE_DISABLED');
  is(await call('PATCH', '/api/me/profile', { name: 'مستخدم 2', bio: 'نبذة' }, a.token), 200);
  is(await call('PATCH', `/api/listings/${l.id}`, { title: 'عنوان آخر' }, a.token), 403, 'FEATURE_DISABLED');
  is(await call('PATCH', `/api/listings/${l.id}`, { status: 'paused' }, a.token), 200);
  is(await call('POST', `/api/chats/${chat.id}/messages`, { attachment: { type: 'image', url: 'https://cdn.example.com/1.jpg' } }, b.token), 403);
  is(await call('POST', `/api/chats/${chat.id}/messages`, { text: 'نص' }, b.token), 201);
  is(await call('POST', `/api/users/${a.userId}/follow`, {}, b.token), 403);
  // أول اسم عند التسجيل ليس تغييراً.
  const control = { get: () => 'off' };
  assert.equal(check({ store, control, user: { userId: 'x' }, method: 'PATCH', path: '/api/me/profile', body: { name: 'أول' } }), null);
  is(await set({ 'act.changeName': 'everyone', 'act.editListing': 'everyone', 'act.chatMedia': 'everyone', 'act.follow': 'everyone' }), 200);
});

test('each action permission edits its own group only', async () => {
  for (const perm of new Set(ACTIONS.map((a) => a.perm))) {
    const token = await makeAdmin(perm.replace('.', ''), [perm]);
    for (const a of ACTIONS) is(await set({ [`act.${a.id}`]: 'everyone' }, token), a.perm === perm ? 200 : 403);
  }
  is(await call('PUT', '/api/admin/control', { changes: { 'act.publish': 'off' } }), 401);
});

test('one user can be stopped from chosen actions for some days without a ban', async () => {
  const [u, other] = [await user(4), await user(5)];
  const url = `/api/admin/users/${u.userId}/restrict`;
  const token = await makeAdmin('limiter', ['users.restrict']);
  is(await call('POST', url, { ids: ['publish'] }), 401);
  is(await call('POST', url, { ids: ['publish'] }, u.token), 401);
  is(await call('POST', url, { ids: ['publish'] }, await makeAdmin('viewer', ['users.view'])), 403);
  is(await call('POST', url, { ids: ['constructor'] }, token), 400);
  is(await call('POST', url, { ids: ['publish'], days: 1.5 }, token), 400);
  is(await call('POST', '/api/admin/users/unknown/restrict', { ids: ['publish'] }, token), 404);
  const done = is(await call('POST', url, { ids: ['publish', 'social'], days: 3, reason: 'مخالفة' }, token), 200).user;
  assert.deepEqual([done.restriction.ids, done.phoneMasked], [['publish', 'social'], true]);
  assert.match(is(await call('POST', '/api/listings', body('ممنوع'), u.token), 403, 'USER_RESTRICTED').error, /مخالفة/);
  is(await call('POST', `/api/users/${other.userId}/follow`, {}, u.token), 403, 'USER_RESTRICTED');
  is(await call('PATCH', '/api/me/profile', { bio: 'مسموح' }, u.token), 200);
  is(await call('POST', '/api/listings', body('غيره'), other.token), 201);
  assert.ok(store.notifications.some((n) => n.audience === u.userId && n.title === 'قيود على حسابك'));
  // انتهت المدة: يعود كل شيء دون تدخل.
  store.users[u.userId].restriction.until = new Date(Date.now() - 1000).toISOString();
  is(await call('POST', '/api/listings', body('بعد المدة'), u.token), 201);
  is(await call('POST', url, { ids: ['publish'] }, token), 200);
  is(await call('POST', url, { ids: [] }, token), 200);
  assert.equal(store.users[u.userId].restriction, undefined);
});

test('a permission that works on users, requests or CVs opens its list alone, phones stay masked', async () => {
  const u = await user(6);
  const open = { 'users.ban': '/api/admin/users', 'users.password': '/api/admin/users', 'users.restrict': '/api/admin/users', 'users.bio': `/api/admin/users/${u.userId}/profile`, 'requests.assign': '/api/admin/requests', 'cvs.manage': '/api/admin/cvs', 'partners.create': '/api/admin/partners' };
  for (const [perm, path] of Object.entries(open)) {
    const token = await makeAdmin(`only${perm.replace('.', '')}`, [perm]);
    const d = is(await call('GET', path, undefined, token), 200);
    assert.ok(!JSON.stringify(d).includes('966558300006'), perm);
  }
  is(await call('GET', '/api/admin/users', undefined, await makeAdmin('texts', ['texts.edit'])), 403);
});
