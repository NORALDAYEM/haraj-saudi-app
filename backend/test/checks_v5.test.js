const { test } = require('node:test');
const assert = require('node:assert/strict');

// محاكاة PayPal: التوقيع صحيح دائماً، والمهم ما يقبله السيرفر من محتوى الإشعار.
const realFetch = global.fetch;
global.fetch = async (url, options) => {
  const u = String(url);
  if (!u.includes('paypal.com')) return realFetch(url, options);
  const json = (status, body) => new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
  if (u.endsWith('/v1/oauth2/token')) return json(200, { access_token: 'tok', expires_in: 3600 });
  if (u.endsWith('/verify-webhook-signature')) return json(200, { verification_status: 'SUCCESS' });
  return json(404, {});
};
const T = require('./helpers').start('checks5', {
  PAYPAL_CLIENT_ID: 'c', PAYPAL_CLIENT_SECRET: 's', PAYPAL_MODE: 'sandbox', PAYPAL_WEBHOOK_ID: 'WH1', PUBLIC_BASE_URL: 'https://example.test',
});
const { call, raw, loginUser, loginAdmin, owner, makeAdmin, aged, store, control, PASSWORD, verifyToken, signToken } = T;
const { own, isReserved } = require('../safe');
const { MODERATOR_PERMS } = require('../admin');
const phoneOf = (n) => `+96655800${String(n).padStart(4, '0')}`;
const user = (n, name) => loginUser(phoneOf(n), name);
const is = (r, status, code, msg = '') => assert.deepEqual([r.status, r.data.code], [status, code], `${msg} ${JSON.stringify(r.data)}`);
let ip = 0;
// الرمز لم يُستهلك بعد رفض الطلب، وإعادة الإرسال لها مهلة، فيُعاد استعماله.
const codes = {};
const sms = async (phone) => (codes[phone] = codes[phone] || (await call('POST', '/api/auth/otp/send', { phone }, undefined, { 'x-forwarded-for': `10.9.0.${(ip += 1)}` })).data.devCode);
const setPhone = (token, phone, code, extra = {}) => call('POST', '/api/me/phone', { phone, code, ...extra }, token, { 'x-forwarded-for': `10.8.0.${(ip += 1)}` });
const promote = async (userId, body) => call('PUT', `/api/admin/users/${userId}/moderator`, body, await owner());

test('own() ignores inherited names', () => {
  assert.equal(own({ a: 1 }, 'a'), 1);
  for (const k of ['__proto__', 'constructor', 'toString', 'hasOwnProperty']) assert.equal(own({}, k), undefined);
  assert.equal(own(undefined, 'a'), undefined);
  assert.ok(isReserved('Constructor') && isReserved('__proto__\u0000') && !isReserved('constructor of houses'));
});

test('reserved ids are refused everywhere and never touch shared objects', async () => {
  const o = await owner();
  const u = await user(1, 'مستخدم');
  for (const id of ['__proto__', 'constructor', 'prototype', 'toString', 'valueOf', '%5F%5Fproto%5F%5F', 'CONSTRUCTOR',
    '%C2%A0__proto__', '%EF%BB%BF__proto__', `${'%20'.repeat(200)}__proto__`, '__proto__%E2%80%8B', '%C2%A0hasOwnProperty']) {
    for (const [m, p, b, t] of [
      ['POST', `/api/admin/users/${id}/ban`, { banned: true }, o],
      ['POST', `/api/admin/users/${id}/sessions/revoke`, {}, o],
      ['POST', `/api/admin/admins/${id}/sessions/revoke`, {}, o],
      ['PATCH', `/api/admin/users/${id}/phone`, { phone: phoneOf(99) }, o],
      ['PUT', `/api/admin/users/${id}/moderator`, { permissions: ['users.view'] }, o],
      ['PATCH', `/api/admin/admins/${id}`, { active: false }, o],
      ['DELETE', `/api/admin/admins/${id}`, undefined, o],
      ['PUT', `/api/admin/badges/${id}`, { name: 'شارة' }, o],
      ['PATCH', `/api/listings/${id}`, { title: 'عنوان جديد' }, u.token],
      ['GET', `/api/users/${id}`, undefined, u.token],
      ['GET', `/api/jobs/${id}`, undefined, u.token],
      ['POST', `/api/listings/${id}/comments`, { text: 'تعليق للاختبار' }, u.token],
      ['POST', `/api/users/${id}/block`, {}, u.token],
      ['DELETE', `/api/admin/badges/${id}/grant/${id}`, undefined, o],
      ['POST', `/api/admin/driver-dues/${id}/settle`, { amount: 5 }, o],
    ]) {
      const r = await call(m, p, b, t);
      assert.ok(r.status >= 400 && r.status < 500, `${m} ${p} -> ${r.status}`);
    }
  }
  is(await call('POST', '/api/admin/grants', { userId: '__proto__', coins: 5, reason: 'اختبار' }, o), 400, 'INVALID_INPUT');
  is(await call('POST', '/api/admin/ids/assign', { userId: 'constructor', id: '777' }, o), 400, 'INVALID_INPUT');
  is(await call('POST', '/api/admin/admins', { username: 'constructor', password: PASSWORD, permissions: ['users.view'] }, o), 400, 'INVALID_INPUT');
  // المفتاح نفسه داخل المحتوى مهما كان عمقه.
  const deep = await raw('/api/admin/grants', { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${o}` }, body: '{"a":[{"__proto__":{"banned":true}}]}' });
  assert.equal(deep.status, 400);
  // النص الحر لا يُمنع.
  assert.equal((await call('GET', '/api/admin/users?q=constructor', undefined, o)).status, 200);
  const clean = {};
  for (const k of ['banned', 'sessionVersion', 'moderator', 'keptSessions', 'tokenVersion', 'active', 'phone']) {
    assert.equal(clean[k], undefined, k);
    assert.equal(Object[k], undefined, k);
  }
});

test('moderator phone change needs the password; other devices leave; the new token proves nothing new', async () => {
  const m = await user(2, 'مشرف');
  await call('POST', '/api/auth/password', { password: 'secret-pass' }, m.token);
  const other = await user(2, 'مشرف');
  await promote(m.userId, { permissions: ['coins.grant', 'users.view'] });
  const old = aged(m.token);
  // الرمز القديم المزاح ليس جلسة محفوظة، فنستعمل جلسة دخول جديدة ونقدّم وقتها.
  const cur = aged(other.token);
  const next = phoneOf(1002);
  is(await setPhone(cur, next, await sms(next)), 403, 'PASSWORD_REQUIRED');
  is(await setPhone(cur, next, '123456', { currentPassword: 'wrong-pass' }), 403, 'WRONG_PASSWORD');
  assert.equal(store.users[m.userId].phone, phoneOf(2));
  const ok = await setPhone(cur, next, await sms(next), { currentPassword: 'secret-pass' });
  assert.equal(ok.status, 200, JSON.stringify(ok.data));
  const p = verifyToken(ok.data.token);
  assert.equal(p.otp, undefined);
  assert.equal(p.authAt, verifyToken(cur).authAt);
  is(await call('POST', '/api/admin/grants', { userId: m.userId, coins: 1, reason: 'اختبار' }, ok.data.token), 428, 'REAUTH_REQUIRED');
  is(await call('POST', '/api/auth/password', { password: 'another-pass' }, ok.data.token), 403, 'WRONG_PASSWORD');
  assert.equal((await call('GET', '/api/auth/me', undefined, cur)).status, 200, 'current session stays');
  assert.equal((await call('GET', '/api/auth/me', undefined, old)).status, 401, 'other sessions end');
});

test('moderator without a password: a code to the old number', async () => {
  const m = await user(3, 'مشرف بلا كلمة مرور');
  await promote(m.userId, { permissions: ['users.view'] });
  const next = phoneOf(1003);
  is(await setPhone(m.token, next, await sms(next)), 403, 'PASSWORD_REQUIRED');
  const oldPhoneCode = await sms(phoneOf(3));
  const ok = await setPhone(m.token, next, await sms(next), { oldPhoneCode });
  assert.equal(ok.status, 200, JSON.stringify(ok.data));
});

test('ordinary user: installed versions keep working, a sent password is checked, attempts are locked', async () => {
  const u = await user(4, 'عادي');
  await call('POST', '/api/auth/password', { password: 'secret-pass' }, u.token);
  const a = phoneOf(1004);
  is(await setPhone(u.token, a, await sms(a), { currentPassword: 'nope-nope' }), 403, 'WRONG_PASSWORD');
  assert.equal((await setPhone(u.token, a, await sms(a))).status, 200);
  const old = (() => { const p = verifyToken(u.token); return signToken({ ...p, otp: undefined }); })();
  for (let i = 0; i < 4; i += 1) is(await call('POST', '/api/auth/password', { password: 'another-pass', currentPassword: `bad${i}` }, old), 403, 'WRONG_PASSWORD');
  is(await call('POST', '/api/auth/password', { password: 'another-pass', currentPassword: 'secret-pass' }, old), 429, 'LOGIN_LOCKED');
});

test('a CV can only carry and sign its owner file', async () => {
  const [a, b] = [await user(5, 'صاحب الملف'), await user(6, 'آخر')];
  const upload = async (t) => (await raw('/api/uploads/document', {
    method: 'POST',
    headers: { 'Content-Type': 'application/pdf', 'x-app-key': 'app-key', Authorization: `Bearer ${t}` },
    body: Buffer.concat([Buffer.from('%PDF-1.4\n'), Buffer.alloc(64, 32)]),
  })).json();
  const file = await upload(a.token);
  const bare = file.url.split('?')[0];
  const cv = { fullName: 'سالم', headline: 'محاسب', public: false };
  is(await call('POST', '/api/me/cvs', { ...cv, fileUrl: bare }, b.token), 400, 'MEDIA_REQUIRED');
  const mine = await call('POST', '/api/me/cvs', { ...cv, fileUrl: (await upload(b.token)).url }, b.token);
  assert.equal(mine.status, 201, JSON.stringify(mine.data));
  is(await call('PATCH', `/api/me/cvs/${mine.data.cv.id}`, { ...cv, fileUrl: bare }, b.token), 400, 'MEDIA_REQUIRED');
  const job = await call('POST', '/api/jobs', { title: 'محاسب', company: 'شركة', description: 'نبحث عن محاسب خبرة سنتين في الرياض براتب جيد.', category: 'accounting', type: 'full', experience: 'junior', city: 'الرياض' }, a.token);
  is(await call('POST', `/api/jobs/${job.data.job.id}/apply`, { message: 'أرغب في العمل لديكم', cvUrl: bare }, b.token), 400, 'MEDIA_REQUIRED');
  // ولو وصل الرابط إلى البيانات المحفوظة، فالتوقيع باسم غير المالك لا يفتح الملف.
  store.cvs[b.userId][0].fileUrl = bare;
  const signed = (await call('GET', '/api/me/cvs', undefined, b.token)).data.cvs[0].fileUrl;
  const open = (url) => raw(`/api/media/${file.id}?${url.split('?')[1]}`).then((r) => r.status);
  assert.equal(await open(signed), 404);
  assert.equal(await open(file.url), 200);
});

test('account limits are inherited and only the owner loosens them', async () => {
  const o = await owner();
  const end = new Date(Date.now() + 5 * 86400000).toISOString();
  const late = new Date(Date.now() + 50 * 86400000).toISOString();
  const hr = await makeAdmin('hr5', ['admins.manage', 'users.view', 'coins.grant'], { accessExpiresAt: end, limits: { coinsPerDay: 100, coinsPerGrant: 50 } });
  const acc = (name) => store.admins[name];
  let r = await call('POST', '/api/admin/admins', { username: 'kid1', password: PASSWORD, permissions: ['coins.grant'] }, hr);
  assert.equal(r.status, 200, JSON.stringify(r.data));
  assert.deepEqual([acc('kid1').accessExpiresAt, acc('kid1').limits], [end, { coinsPerDay: 100, coinsPerGrant: 50 }]);
  await call('POST', '/api/admin/admins', { username: 'kid2', password: PASSWORD, permissions: ['coins.grant'], accessExpiresAt: late, limits: { coinsPerDay: 9999, coinsPerGrant: 10 } }, hr);
  assert.deepEqual([acc('kid2').accessExpiresAt, acc('kid2').limits], [end, { coinsPerDay: 100, coinsPerGrant: 10 }]);
  // المحصور في قسم دعم يورّث حصره لمن يضيفه، ولا يمنح أوسع منه.
  acc('hr5').limits.support = ['orders'];
  await call('POST', '/api/admin/admins', { username: 'kid3', password: PASSWORD, permissions: ['users.view'], limits: { support: ['payment'] } }, hr);
  assert.deepEqual(acc('kid3').limits.support, ['orders']);
  assert.ok((await call('GET', '/api/admin/roles', undefined, hr)).data.supportCategories.orders);
  delete acc('hr5').limits.support;
  is(await call('PATCH', '/api/admin/admins/kid2', { limits: { coinsPerDay: 100, coinsPerGrant: 40 } }, hr), 403, 'FORBIDDEN', 'loosening');
  is(await call('PATCH', '/api/admin/admins/kid2', { accessExpiresAt: null }, hr), 403, 'FORBIDDEN');
  assert.equal((await call('PATCH', '/api/admin/admins/kid2', { limits: { coinsPerDay: 20, coinsPerGrant: 5 } }, hr)).status, 200);
  await makeAdmin('wide5', ['coins.grant']);
  is(await call('PATCH', '/api/admin/admins/wide5', { active: false }, hr), 403, 'FORBIDDEN', 'wider account');
  is(await call('DELETE', '/api/admin/admins/wide5', undefined, hr), 403, 'FORBIDDEN');
  assert.equal((await call('PATCH', '/api/admin/admins/kid2', { accessExpiresAt: null, limits: { coinsPerDay: 0, coinsPerGrant: 0 } }, o)).status, 200);
  assert.deepEqual([acc('kid2').accessExpiresAt, acc('kid2').limits.coinsPerDay], [null, 0]);

  // المشرف داخل تطبيق المستخدمين، ومنها إنهاء الإشراف ثم إعادته.
  const free = await makeAdmin('free5', ['admins.manage', 'coins.grant']);
  const m = await user(7, 'مشرف محدود');
  const put = (body, t) => call('PUT', `/api/admin/users/${m.userId}/moderator`, body, t);
  await put({ permissions: ['coins.grant'], limits: { coinsPerDay: 30, coinsPerGrant: 0 } }, o);
  is(await put({ permissions: ['coins.grant'], limits: { coinsPerDay: 0, coinsPerGrant: 0 } }, free), 403, 'FORBIDDEN');
  assert.equal((await put({ active: false }, free)).status, 200);
  is(await put({ permissions: ['coins.grant'], limits: { coinsPerDay: 500, coinsPerGrant: 0 } }, free), 403, 'FORBIDDEN', 'via remove and add');
  assert.equal((await put({ permissions: ['coins.grant'] }, free)).status, 200);
  assert.equal(store.users[m.userId].moderator.limits.coinsPerDay, 30);
});

test('a recreated admin does not revive old tokens', async () => {
  const o = await owner();
  const t = await makeAdmin('again5', ['users.view']);
  await call('DELETE', '/api/admin/admins/again5', undefined, o);
  await new Promise((r) => setTimeout(r, 5));
  await makeAdmin('again5', ['users.view']);
  assert.equal((await call('GET', '/api/admin/users', undefined, t)).status, 401);
});

test('storage lists private files only to their permission', async () => {
  const lib = await makeAdmin('files5', ['storage.manage']);
  const cvs = await makeAdmin('files5b', ['storage.manage', 'cvs.view']);
  const all = await makeAdmin('files5c', ['storage.manage', 'cvs.view', 'kyc.review', 'chats.monitor', 'users.view']);
  const types = async (t, q = '') => {
    const r = await call('GET', `/api/admin/storage/files${q}`, undefined, t);
    assert.equal(r.status, 200, JSON.stringify(r.data));
    return [...new Set(r.data.items.map((x) => x.type))].sort();
  };
  const u = await user(8);
  const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64');
  const up = await raw('/api/uploads', { method: 'POST', headers: { 'Content-Type': 'image/png', 'x-app-key': 'app-key', Authorization: `Bearer ${u.token}` }, body: png });
  assert.ok(up.status < 300, `upload ${up.status}`);
  assert.deepEqual(await types(lib), []);
  assert.deepEqual(await types(cvs), ['cv']);
  assert.deepEqual(await types(all), ['cv', 'user']);
  for (const type of ['cv', 'kyc', 'chat', 'user']) is(await call('GET', `/api/admin/storage/files?type=${type}`, undefined, lib), 403, 'FORBIDDEN', type);
});

test('integrations, notifications list and chat search reveal nothing beyond the permission', async () => {
  const o = await owner();
  process.env.TEXTBEE_API_KEY = 'fake-test-key-0000';
  process.env.TEXTBEE_DEVICE_ID = 'fake-device-0000';
  try {
    const settings = await makeAdmin('set5', ['settings.edit']);
    const keys = await makeAdmin('keys5', ['keys.manage']);
    const view = async (t) => (await call('GET', '/api/admin/integrations', undefined, t)).data.integrations.textbee;
    assert.deepEqual([(await view(settings)).configured, (await view(settings)).keyHint, (await view(settings)).deviceId], [true, '', '']);
    assert.equal((await view(keys)).deviceId, 'fake-device-0000');
  } finally {
    delete process.env.TEXTBEE_API_KEY;
    delete process.env.TEXTBEE_DEVICE_ID;
  }
  store.notifications.push({ id: 'n1', title: 'خاص', body: 'رسالة خاصة', audience: 'u1', kind: 'chat', createdAt: new Date().toISOString() });
  const list = (await call('GET', '/api/admin/notifications', undefined, o)).data.notifications;
  assert.ok(list.length && list.every((n) => n.kind === 'admin'));

  const [a, b] = [await user(9, 'بائع'), await user(10, 'مشتري')];
  store.chats.t5 = { id: 't5', sellerId: a.userId, buyerId: b.userId, listingId: '', messages: [], createdAt: new Date().toISOString(), updatedAt: new Date().toISOString() };
  const narrow = await makeAdmin('chat5', ['chats.monitor']);
  const phones = await makeAdmin('chat5b', ['chats.monitor', 'users.phone']);
  const find = async (t, q) => (await call('GET', `/api/admin/chats?q=${q}`, undefined, t)).data.chats.length;
  assert.equal(await find(narrow, '0009'), 0, 'partial digits');
  assert.equal(await find(phones, '8000009'), 1);
  assert.equal(await find(narrow, encodeURIComponent('بائع')), 1);
});

test('staff badges are owner only; dues, ids and broadcast ask for the password again', async () => {
  const o = await owner();
  const t = await makeAdmin('badge5', ['badges.manage', 'badges.grant', 'ids.grant', 'dues.settle', 'notifications.send', 'notifications.broadcast']);
  is(await call('PUT', '/api/admin/badges/fake5', { name: 'شارة', kind: 'staff' }, t), 403, 'FORBIDDEN');
  const staff = (await call('GET', '/api/admin/badges', undefined, o)).data.badges.find((x) => x.kind === 'staff');
  is(await call('PUT', `/api/admin/badges/${staff.id}`, { name: 'اسم آخر', kind: 'manual' }, t), 403, 'FORBIDDEN');
  is(await call('DELETE', `/api/admin/badges/${staff.id}`, undefined, t), 403, 'FORBIDDEN');
  assert.equal((await call('PUT', '/api/admin/badges/fake6', { name: 'شارة', kind: 'manual' }, t)).status, 200);
  const old = aged(t);
  const u = await user(11);
  is(await call('POST', `/api/admin/driver-dues/${u.userId}/settle`, { amount: 1 }, old), 428, 'REAUTH_REQUIRED');
  is(await call('POST', '/api/admin/ids/assign', { userId: u.userId, id: '5' }, old), 428, 'REAUTH_REQUIRED');
  is(await call('POST', '/api/admin/notifications', { title: 'عنوان', body: 'نص الإشعار', audience: 'all' }, old), 428, 'REAUTH_REQUIRED');
  assert.equal((await call('POST', '/api/admin/notifications', { title: 'عنوان', body: 'نص الإشعار', audience: u.userId }, old)).status, 200);
});

test('a genuine payment without a stored order waits for review instead of vanishing', async () => {
  const o = await owner();
  const u = await user(12, 'مشترٍ');
  const headers = { 'paypal-transmission-id': '1', 'paypal-transmission-time': 't', 'paypal-transmission-sig': 's', 'paypal-cert-url': 'https://api.paypal.com/c', 'paypal-auth-algo': 'a' };
  const hook = () => call('POST', '/api/paypal/webhook', { event_type: 'PAYMENT.CAPTURE.COMPLETED', resource: { id: 'CAPX5', custom_id: `coins_777|user_${u.userId}`, amount: { value: '7.77', currency_code: 'USD' }, supplementary_data: { related_ids: { order_id: 'LOST5' } } } }, undefined, headers);
  assert.equal((await hook()).status, 200);
  await hook();
  const list = async (q = '') => (await call('GET', `/api/admin/payment-reviews${q}`, undefined, o)).data.reviews;
  const [x, ...rest] = await list();
  assert.equal(rest.length, 0, 'once per payment');
  assert.deepEqual([x.orderId, x.amount, x.coins, x.userId, x.reason, x.userName], ['LOST5', '7.77', 777, u.userId, 'unknown_order', 'مشترٍ']);
  assert.ok(!store.grants.some((g) => g.userId === u.userId && g.type === 'CREDIT'));
  const alerts = async () => (await call('GET', '/api/admin/overview', undefined, o)).data.alerts.map((a) => a.id);
  assert.ok((await alerts()).includes('paymentReviews'));
  const viewer = await makeAdmin('pay5', ['payments.view']);
  is(await call('POST', `/api/admin/payment-reviews/${x.id}/resolve`, { note: 'تمت المعالجة' }, viewer), 403, 'FORBIDDEN');
  is(await call('POST', `/api/admin/payment-reviews/${x.id}/resolve`, {}, o), 400, 'INVALID_INPUT');
  assert.equal((await call('POST', `/api/admin/payment-reviews/${x.id}/resolve`, { note: 'منحت العملات يدوياً' }, o)).status, 200);
  assert.equal((await list()).length, 0);
  assert.equal((await list('?status=all'))[0].resolvedBy, 'boss');
  assert.ok(!(await alerts()).includes('paymentReviews'));
});

test('public pages stay open during maintenance', async () => {
  store.appConfig.maintenanceMode = true;
  try {
    assert.equal((await raw('/health')).status, 200);
    assert.notEqual((await raw('/api/public/anything')).status, 503);
    assert.notEqual((await raw('/l/none')).status, 503);
    assert.equal((await call('GET', '/api/listings')).status, 503);
  } finally {
    store.appConfig.maintenanceMode = false;
  }
});

test('identity requirements follow settings.edit, not feature switches', async () => {
  const flags = MODERATOR_PERMS({ permissions: ['features.toggle'], permsVersion: 3 });
  const t = await makeAdmin('flags5', flags);
  is(await call('PUT', '/api/admin/app-config', { kycSelfieVideo: 'off' }, t), 403, 'FORBIDDEN');
  is(await call('PUT', '/api/admin/control', { changes: { 'appConfig.kycDocumentPhoto': 'off' } }, t), 403, 'FORBIDDEN');
});

test('history hides values the reader cannot edit; a failed revert is recorded and flagged', async () => {
  const o = await owner();
  const reader = await makeAdmin('hist5', ['control.history', 'limits.manage']);
  await call('PUT', '/api/admin/control', { changes: { 'listings.maxActive': 33, 'pricingRules.bumpCostCoins': 12 } }, o);
  const changes = async (t) => (await call('GET', '/api/admin/control/history', undefined, t)).data.items[0].changes;
  const by = Object.fromEntries((await changes(reader)).map((c) => [c.key, c]));
  assert.equal(by['listings.maxActive'].to, 33);
  assert.deepEqual([by['pricingRules.bumpCostCoins'].to, by['pricingRules.bumpCostCoins'].from, by['pricingRules.bumpCostCoins'].hidden], [null, null, true]);
  assert.ok((await changes(o)).every((c) => !c.hidden));

  const H = 3600000;
  const at = (ms) => new Date(Date.now() + ms).toISOString();
  const made = await call('POST', '/api/admin/control/schedule', { at: at(H), revertAt: at(2 * H), changes: { 'listings.maxActive': 9 } }, o);
  assert.equal(made.status, 201, JSON.stringify(made.data));
  control.runSchedule(Date.now() + H + 1000);
  const task = store.control.scheduled.find((x) => x.status === 'active');
  const applied = task.applied;
  task.applied = 'تالف';
  control.runSchedule(Date.now() + 2 * H + 1000);
  assert.equal(task.status, 'failed');
  assert.match(task.error, /تعذر الإرجاع/);
  assert.ok(store.auditLog.some((x) => x.action === 'control.schedule.failed' && x.details.step === 'revert'));
  task.applied = applied;
  const overview = (await call('GET', '/api/admin/overview', undefined, o)).data;
  assert.ok(overview.alerts.some((a) => a.id === 'scheduleFailed'));
});
