const { test } = require('node:test');
const assert = require('node:assert/strict');

// محاكاة PayPal: التوقيع صحيح دائماً، والمهم ما يقبله السيرفر من محتوى الإشعار.
const realFetch = global.fetch;
let orderSeq = 0;
global.fetch = async (url, options) => {
  const u = String(url);
  if (!u.includes('paypal.com')) return realFetch(url, options);
  const json = (status, body) => new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
  if (u.endsWith('/v1/oauth2/token')) return json(200, { access_token: 'tok', expires_in: 3600 });
  if (u.endsWith('/verify-webhook-signature')) return json(200, { verification_status: 'SUCCESS' });
  if (u.endsWith('/v2/checkout/orders')) {
    const id = `ORDER${++orderSeq}00`;
    return json(201, { id, links: [{ rel: 'approve', href: `https://www.sandbox.paypal.com/checkoutnow?token=${id}` }] });
  }
  return json(404, {});
};
const T = require('./helpers').start('sec4', {
  PAYPAL_CLIENT_ID: 'c', PAYPAL_CLIENT_SECRET: 's', PAYPAL_MODE: 'sandbox', PAYPAL_WEBHOOK_ID: 'WH1', PUBLIC_BASE_URL: 'https://example.test',
});
const { call, raw, loginUser, owner, makeAdmin, aged, store, PASSWORD, verifyToken, signToken } = T;
const { MODERATOR_PERMS, PERMS_VERSION, PERMISSIONS, ROLE_TEMPLATES } = require('../admin');
const user = (n, name) => loginUser(`+96655700${String(n).padStart(4, '0')}`, name);
const forbidden = (r, msg) => {
  assert.equal(r.status, 403, `${msg || ''} ${JSON.stringify(r.data)}`);
  assert.equal(r.data.code, 'FORBIDDEN');
};
const PHOTOS = { images: [1, 2, 3, 4].map((i) => `https://cdn.example.com/${i}.jpg`), videoUrl: 'https://cdn.example.com/v.mp4' };
const LOC = { lat: 24.7, lng: 46.6, city: 'الرياض', region: 'الرياض', district: 'العليا' };
const listing = async (token, extra = {}) =>
  call('POST', '/api/listings', { ...PHOTOS, title: 'كنب للبيع', description: 'وصف', priceSar: 100, categoryId: 'furniture', location: LOC, condition: 'مستعمل', ...extra }, token);

test('v4 migration keeps old abilities and never grants the new control powers implicitly', () => {
  const perms = MODERATOR_PERMS({ permissions: ['settings.edit', 'payments.view', 'ids.manage', 'badges.manage', 'jobs.manage', 'users.ban'], permsVersion: 3 });
  for (const p of ['pricing.edit', 'ridePricing.edit', 'app.critical', 'limits.manage', 'control.history', 'options.edit', 'dues.settle', 'ids.grant', 'badges.grant', 'cvs.view', 'users.sessions']) assert.ok(perms.includes(p), p);
  const all = MODERATOR_PERMS({ permissions: Object.keys(PERMISSIONS).filter((p) => !['security.tune', 'control.transfer', 'control.schedule'].includes(p)), permsVersion: 3 });
  for (const p of ['security.tune', 'control.transfer', 'control.schedule']) assert.ok(!all.includes(p), p);
  // ما حُفظ بالإصدار 4 لا يُوسَّع.
  assert.deepEqual(MODERATOR_PERMS({ permissions: ['settings.edit'], permsVersion: 6 }), ['settings.edit']);
  assert.ok(ROLE_TEMPLATES.manager.permissions.includes('control.schedule') && ROLE_TEMPLATES.manager.permissions.includes('control.transfer'));
  assert.ok(!ROLE_TEMPLATES.manager.permissions.includes('security.tune') && !ROLE_TEMPLATES.manager.permissions.includes('admins.manage'));
});

test('canManage: a non-owner admin cannot edit himself, a stronger account, or grant what he lacks', async () => {
  const o = await owner();
  const hr = await makeAdmin('hrm', ['admins.manage', 'users.view', 'users.ban', 'users.phoneEdit']);
  await makeAdmin('strong', ['keys.manage']);
  await makeAdmin('weak', ['users.view']);
  forbidden(await call('PATCH', '/api/admin/admins/hrm', { limits: {} }, hr), 'self');
  forbidden(await call('PATCH', '/api/admin/admins/strong', { active: false }, hr), 'stronger');
  forbidden(await call('DELETE', '/api/admin/admins/strong', undefined, hr));
  forbidden(await call('PATCH', '/api/admin/admins/weak', { permissions: ['coins.grant'] }, hr), 'grant missing');
  forbidden(await call('PATCH', '/api/admin/admins/weak', { permissions: ['admins.manage'] }, hr), 'only the owner grants admins.manage');
  forbidden(await call('PATCH', '/api/admin/admins/weak', { role: 'manager' }, hr), 'role template');
  forbidden(await call('POST', '/api/admin/admins', { username: 'evil', password: PASSWORD, role: 'manager' }, hr));
  assert.equal((await call('PATCH', '/api/admin/admins/weak', { permissions: ['users.view', 'users.ban'] }, hr)).status, 200);
  assert.equal((await call('PATCH', '/api/admin/admins/weak', { permissions: ['admins.manage'] }, o)).status, 200);

  const mod = await user(1, 'مشرف قوي');
  const plain = await user(2, 'مستخدم');
  assert.equal((await call('PUT', `/api/admin/users/${mod.userId}/moderator`, { permissions: ['coins.grant'] }, o)).status, 200);
  forbidden(await call('POST', `/api/admin/users/${mod.userId}/ban`, { banned: true }, hr), 'ban stronger');
  forbidden(await call('PATCH', `/api/admin/users/${mod.userId}/phone`, { phone: '+966557009999' }, hr), 'phone stronger');
  forbidden(await call('PUT', `/api/admin/users/${mod.userId}/moderator`, { active: false }, hr), 'demote stronger');
  forbidden(await call('PUT', `/api/admin/users/${plain.userId}/moderator`, { permissions: ['coins.grant'] }, hr));
  assert.equal((await call('PUT', `/api/admin/users/${plain.userId}/moderator`, { permissions: ['users.view'] }, hr)).status, 200);
  assert.equal(store.users[mod.userId].banned, undefined);
});

test('a rejected admin update leaves the account untouched', async () => {
  const o = await owner();
  await makeAdmin('atomic', ['users.view']);
  const r = await call('PATCH', '/api/admin/admins/atomic', { permissions: ['users.view', 'users.ban'], password: 'x' }, o);
  assert.equal(r.status, 400);
  assert.deepEqual(store.admins.atomic.permissions, ['users.view']);
});

test('sessions: old tokens keep working; password change keeps the requesting device only', async () => {
  const a = await user(3);
  const { sv, sid, ...legacyPayload } = verifyToken(a.token);
  const legacy = signToken(legacyPayload);
  assert.equal((await call('GET', '/api/auth/me', undefined, legacy)).status, 200, 'a token issued before this release');
  const other = (await user(3)).token;
  const r = await call('POST', '/api/auth/password', { password: 'secret1' }, legacy);
  assert.equal(r.status, 200);
  assert.equal((await call('GET', '/api/auth/me', undefined, legacy)).status, 200, 'requesting session survives');
  assert.equal((await call('GET', '/api/auth/me', undefined, r.data.token)).status, 200, 'new token works');
  assert.equal((await call('GET', '/api/auth/me', undefined, other)).status, 401, 'other device is signed out');
  const me = (await call('GET', '/api/auth/me', undefined, legacy)).data.user;
  assert.ok(!('sessionVersion' in me) && !('keptSessions' in me) && !('pw' in me));
  // الرمز الجديد لا يفتح إعادة تعيين كلمة المرور بلا الحالية.
  assert.equal((await call('POST', '/api/auth/password', { password: 'secret2' }, r.data.token)).status, 403);
});

test('sessions: manual revoke and phone change by an admin end every session, including the kept one', async () => {
  const o = await owner();
  const u = await user(4);
  await call('POST', '/api/auth/password', { password: 'secret1' }, u.token);
  const viewer = await makeAdmin('viewer', ['users.view']);
  forbidden(await call('POST', `/api/admin/users/${u.userId}/sessions/revoke`, {}, viewer));
  assert.equal((await call('GET', '/api/auth/me', undefined, u.token)).status, 200);
  assert.equal((await call('POST', `/api/admin/users/${u.userId}/sessions/revoke`, {}, o)).status, 200);
  assert.equal((await call('GET', '/api/auth/me', undefined, u.token)).status, 401);
  assert.equal((await call('POST', '/api/admin/users/nobody/sessions/revoke', {}, o)).status, 404);

  const again = await user(4);
  assert.equal((await call('GET', '/api/auth/me', undefined, again.token)).status, 200);
  assert.equal((await call('PATCH', `/api/admin/users/${u.userId}/phone`, { phone: '+966557004444' }, o)).status, 200);
  assert.equal((await call('GET', '/api/auth/me', undefined, again.token)).status, 401);

  const t = await makeAdmin('revokeme', ['users.view']);
  assert.equal((await call('POST', '/api/admin/admins/revokeme/sessions/revoke', {}, aged(o))).status, 428);
  assert.equal((await call('POST', '/api/admin/admins/revokeme/sessions/revoke', {}, o)).status, 200);
  assert.equal((await call('GET', '/api/admin/me', undefined, t)).status, 401);
});

test('a moderator sets his first password only right after an SMS code', async () => {
  const m = await user(5);
  assert.equal((await call('PUT', `/api/admin/users/${m.userId}/moderator`, { permissions: ['users.view'] }, await owner())).status, 200);
  const old = await call('POST', '/api/auth/password', { password: 'secret1' }, aged(m.token));
  assert.equal(old.status, 403);
  assert.equal(old.data.code, 'OTP_REQUIRED');
  assert.equal((await call('POST', '/api/auth/password', { password: 'secret1' }, m.token)).status, 200);
});

test('PayPal webhook credits only the exact amount and currency of the order', async () => {
  const u = await user(6);
  const headers = { 'paypal-transmission-id': '1', 'paypal-transmission-time': 't', 'paypal-transmission-sig': 's', 'paypal-cert-url': 'https://api.paypal.com/c', 'paypal-auth-algo': 'a' };
  const hook = (orderId, id, value, currency_code = 'USD') =>
    call('POST', '/api/paypal/webhook', { event_type: 'PAYMENT.CAPTURE.COMPLETED', resource: { id, custom_id: `coins_1000|user_${u.userId}`, amount: { value, currency_code }, supplementary_data: { related_ids: { order_id: orderId } } } }, undefined, headers);
  const credited = () => store.grants.filter((g) => g.userId === u.userId && g.type === 'CREDIT').reduce((s, g) => s + g.coins, 0);
  const order = (await call('POST', '/api/paypal/create-order', { coins: 50, userId: u.userId }, u.token)).data;
  const amount = store.packages[50].amount;
  assert.equal((await hook(order.orderId, 'CAP1', '0.01')).status, 200);
  await hook(order.orderId, 'CAP1', amount, 'EUR');
  await hook('UNKNOWN1', 'CAP2', '0.01');
  assert.equal(credited(), 0);
  await hook(order.orderId, 'CAP3', amount);
  await hook(order.orderId, 'CAP3', amount);
  assert.equal(credited(), 50, 'credited once');
  // طلب لم يعد محفوظاً: يُقارن بسعر الباقة.
  await hook('UNKNOWN2', 'CAP4', store.packages[1000].amount);
  assert.equal(credited(), 1050);
});

test('enablePayPal=false stops new orders on the server but not running payments', async () => {
  const u = await user(7);
  const o = await owner();
  await call('PUT', '/api/admin/app-config', { enablePayPal: false }, o);
  const r = await call('POST', '/api/paypal/create-order', { coins: 50, userId: u.userId }, u.token);
  assert.equal(r.status, 403);
  assert.equal(r.data.code, 'FEATURE_DISABLED');
  assert.notEqual((await call('POST', '/api/paypal/capture-order', { orderId: 'ORDERX1' }, u.token)).data.code, 'FEATURE_DISABLED');
  await call('PUT', '/api/admin/app-config', { enablePayPal: true }, o);
  assert.equal((await call('POST', '/api/paypal/create-order', { coins: 50, userId: u.userId }, u.token)).status, 200);
});

test('maintenance mode is enforced with the exits kept open', async () => {
  const o = await owner();
  const u = await user(8);
  const m = await user(9);
  await call('PUT', `/api/admin/users/${m.userId}/moderator`, { permissions: ['users.view'] }, o);
  await call('PUT', '/api/admin/app-config', { maintenanceMode: true, maintenanceMessage: 'نعود بعد ساعة' }, o);
  try {
    const r = await call('GET', '/api/me/profile', undefined, u.token);
    assert.equal(r.status, 503);
    assert.deepEqual([r.data.code, r.data.error], ['MAINTENANCE', 'نعود بعد ساعة']);
    assert.equal((await call('GET', '/api/listings')).status, 503);
    assert.equal((await call('GET', '/api/config')).status, 200);
    assert.equal((await call('GET', '/api/auth/me', undefined, u.token)).status, 200);
    assert.equal((await call('GET', '/api/admin/overview', undefined, o)).status, 200);
    assert.equal((await call('GET', '/api/me/profile', undefined, m.token)).status, 200, 'moderators keep working');
    assert.equal((await raw('/health')).status, 200);
  } finally {
    await call('PUT', '/api/admin/app-config', { maintenanceMode: false }, o);
  }
  assert.equal((await call('GET', '/api/me/profile', undefined, u.token)).status, 200);
});

test('CV files are private: owner, the employer it was sent to, cvs.view, or a signed link', async () => {
  const o = await owner();
  const seeker = await user(10, 'باحث');
  const boss = await user(11, 'صاحب عمل');
  const stranger = await user(12, 'غريب');
  const up = await raw('/api/uploads/document', {
    method: 'POST',
    headers: { 'Content-Type': 'application/pdf', 'x-app-key': 'app-key', Authorization: `Bearer ${seeker.token}` },
    body: Buffer.concat([Buffer.from('%PDF-1.4\n'), Buffer.alloc(64, 32)]),
  });
  const { id, url } = await up.json();
  const get = async (token, qs = '') => {
    const r = await raw(`/api/media/${id}${qs}`, { headers: token ? { Authorization: `Bearer ${token}` } : {} });
    if (r.status === 200) assert.match(r.headers.get('cache-control'), /private, no-store/);
    return r.status;
  };
  const qs = (u) => '?' + String(u).split('?')[1];
  assert.equal(await get(null), 404);
  assert.equal(await get(stranger.token), 404);
  assert.equal(await get(seeker.token), 200);
  assert.equal(await get(null, qs(url)), 200, 'signed link opens without a login header');
  assert.equal(await get(null, qs(url).replace(/exp=\d+/, 'exp=9999999999999')), 404, 'tampered expiry');
  assert.equal(await get(null, qs(url).replace('sig=', 'sig=x')), 404);

  // التطبيق يعيد الرابط الموقّع كما وصله، ويُحفظ بلا توقيع.
  const cv = await call('POST', '/api/me/cvs', { fullName: 'سالم', headline: 'محاسب', fileUrl: url, public: false }, seeker.token);
  assert.equal(cv.status, 201, JSON.stringify(cv.data));
  assert.match(cv.data.cv.fileUrl, /\?exp=\d+&sig=/);
  assert.ok(!store.cvs[seeker.userId][0].fileUrl.includes('?'));
  const edited = await call('PATCH', `/api/me/cvs/${cv.data.cv.id}`, { fullName: 'سالم', headline: 'محاسب أول', fileUrl: cv.data.cv.fileUrl }, seeker.token);
  assert.ok(edited.data.cv.fileUrl.includes(id));

  assert.equal(await get(boss.token), 404, 'employer before the application');
  const job = await call('POST', '/api/jobs', { title: 'محاسب', company: 'شركة', description: 'نبحث عن محاسب خبرة سنتين في الرياض براتب جيد.', category: 'accounting', type: 'full', experience: 'junior', city: 'الرياض' }, boss.token);
  assert.equal(job.status, 201, JSON.stringify(job.data));
  const jobId = job.data.job.id;
  const applied = await call('POST', `/api/jobs/${jobId}/apply`, { message: 'أرغب في العمل لديكم' }, seeker.token);
  assert.equal(applied.status, 201, JSON.stringify(applied.data));
  assert.equal(await get(boss.token), 200);
  const apps = (await call('GET', `/api/jobs/${jobId}/applications`, undefined, boss.token)).data.applications;
  assert.equal(await get(null, qs(apps[0].cvUrl)), 200);
  assert.equal(await get(null, qs(apps[0].cv.fileUrl)), 200);
  assert.ok(!Object.values(store.jobApplications)[0].cvUrl.includes('?'));

  const cvAdmin = await makeAdmin('cvadmin', ['cvs.view']);
  const jobsAdmin = await makeAdmin('jobsadmin', ['jobs.manage']);
  assert.equal(await get(cvAdmin), 200);
  assert.equal(await get(jobsAdmin), 404);
  assert.equal((await call('GET', '/api/admin/cvs', undefined, cvAdmin)).status, 200);
  forbidden(await call('GET', '/api/admin/cvs', undefined, jobsAdmin));

  await call('PATCH', `/api/me/cvs/${cv.data.cv.id}`, { public: true }, seeker.token);
  assert.equal(await get(stranger.token), 200, 'public CV for signed-in users');
  assert.equal(await get(null), 404);
  const bad = await call('PATCH', `/api/admin/jobs/${jobId}`, { status: 'whatever' }, o);
  assert.equal(bad.status, 400);
});

test('user records and dossiers show each section only to its permission', async () => {
  const o = await owner();
  const u = await user(13, 'له بيانات');
  Object.assign(store.users[u.userId], { liveLocation: { lat: 1, lng: 2, sharing: true, at: new Date().toISOString() }, locationTrail: [{ lat: 1, lng: 2 }], location: { lat: 1, lng: 2 } });
  store.orders.ORDPRIV = { orderId: 'ORDPRIV', userId: u.userId, coins: 5, amount: '1.00' };
  store.chats.CPRIV = { id: 'CPRIV', listingId: 'x', buyerId: u.userId, sellerId: 'z', messages: [{ from: u.userId, text: 'سر', at: '2026-01-01' }], updatedAt: '2026-01-01' };
  store.shippingRequests.SPRIV = { id: 'SPRIV', userId: u.userId, status: 'pending', phone: '+966557000013', pickupCode: '1111', deliveryCode: '2222', parcel: { recipientPhone: '+966551234567' }, createdAt: '2026-01-01' };
  const agent = await makeAdmin('agent', ['users.view', 'users.dossier', 'support.chat', 'users.ban', 'users.unban']);
  const text = async (p, t) => JSON.stringify((await call('GET', p, undefined, t)).data);
  const d = (await call('GET', `/api/admin/users/${u.userId}/dossier`, undefined, agent)).data;
  assert.deepEqual([d.chats, d.payments, d.pendingShipping], [[], [], []]);
  assert.ok(!('liveLocation' in d.user) && !('locationTrail' in d.user) && !('location' in d.user));
  assert.ok(d.user.phoneMasked && !d.user.phone.includes('557000013'));
  assert.ok(!(await text(`/api/admin/users?q=${encodeURIComponent('له بيانات')}`, agent)).includes('liveLocation'));
  const full = (await call('GET', `/api/admin/users/${u.userId}/dossier`, undefined, o)).data;
  assert.deepEqual([full.chats.length, full.payments.length, full.pendingShipping.length], [1, 1, 1]);
  assert.ok(full.user.liveLocation);
  assert.ok(!JSON.stringify(full).includes('1111'), 'delivery codes are never shown');
  const ban = (await call('POST', `/api/admin/users/${u.userId}/ban`, { banned: false }, agent)).data.user;
  assert.ok(!('liveLocation' in ban) && ban.phoneMasked);

  const reqViewer = await makeAdmin('reqviewer', ['requests.view']);
  const list = await text('/api/admin/requests?kind=shipping', reqViewer);
  assert.ok(list.includes('SPRIV') && !list.includes('557000013') && !list.includes('551234567') && !list.includes('1111'));
});

test('moderators and user lists return effective permissions, so saving them back loses nothing', async () => {
  const u = await user(14);
  store.users[u.userId].moderator = { active: true, permissions: ['settings.edit'], permsVersion: 3 };
  const m = (await call('GET', '/api/admin/moderators', undefined, await owner())).data.moderators.find((x) => x.userId === u.userId);
  assert.ok(m.permissions.includes('pricing.edit'));
  await call('PUT', `/api/admin/users/${u.userId}/moderator`, { permissions: m.permissions }, await owner());
  assert.equal(store.users[u.userId].moderator.permsVersion, PERMS_VERSION);
  assert.ok(MODERATOR_PERMS(store.users[u.userId].moderator).includes('pricing.edit'));
});

test('closing a report cannot ban or hide without the matching permission', async () => {
  const o = await owner();
  const [a, b] = [await user(15), await user(16)];
  const l = (await listing(a.token)).data.listing;
  await call('POST', '/api/reports', { targetType: 'listing', targetId: l.id, reason: 'spam' }, b.token);
  const rid = Object.values(store.reports).find((r) => r.targetId === l.id).id;
  const rep = await makeAdmin('reports', ['reports.manage']);
  forbidden(await call('PATCH', `/api/admin/reports/${rid}`, { status: 'resolved', action: 'hide_listing' }, rep));
  forbidden(await call('PATCH', `/api/admin/reports/${rid}`, { status: 'resolved', action: 'ban_user' }, rep));
  assert.equal(store.listings[l.id].status, 'active');
  assert.equal(store.reports[rid].status, 'open');
  const both = await makeAdmin('reports2', ['reports.manage', 'users.ban']);
  store.users[a.userId].moderator = { active: true, permissions: ['coins.grant'], permsVersion: 4 };
  forbidden(await call('PATCH', `/api/admin/reports/${rid}`, { status: 'resolved', action: 'ban_user' }, both), 'protected moderator');
  delete store.users[a.userId].moderator;
  assert.equal((await call('PATCH', `/api/admin/reports/${rid}`, { status: 'resolved', action: 'ban_user' }, both)).status, 200);
  assert.equal(store.users[a.userId].banned, true);
  assert.ok(store.auditLog.some((e) => e.action === 'user.ban' && e.details.userId === a.userId));
});

test('app-config: field permissions, strict types, and unchanged fields never block', async () => {
  const s = await makeAdmin('settings', ['settings.edit']);
  const cfg = (await call('GET', '/api/config')).data.appConfig;
  const same = await call('PUT', '/api/admin/app-config', { ...cfg, jobExpiryDays: 31 }, s);
  assert.equal(same.status, 200, JSON.stringify(same.data));
  for (const [k, v] of [['maintenanceMode', true], ['welcomeBonusCoins', 7], ['minBuild', 5]]) {
    const r = await call('PUT', '/api/admin/app-config', { [k]: v }, s);
    forbidden(r, k);
    assert.equal(r.data.key, k);
  }
  const o = await owner();
  for (const body of [{ maintenanceMode: 'true' }, { jobExpiryDays: '30' }, { jobExpiryDays: null }, { videoMode: 'x' }, { updateUrl: 'http://x.com' }, { announcement: 5 }]) {
    assert.equal((await call('PUT', '/api/admin/app-config', body, o)).status, 400, JSON.stringify(body));
  }
  assert.equal((await call('PUT', '/api/admin/app-config', { minPhotos: 9, maxPhotos: 5 }, o)).status, 400);
  assert.equal((await call('PUT', '/api/admin/app-config', { welcomeBonusCoins: 60 }, aged(o))).status, 428);
  assert.equal((await call('PUT', '/api/admin/app-config', { jobExpiryDays: 30 }, aged(o))).status, 200);
});

test('pricing: own permission, reauth, audit, all-or-nothing and min<=max', async () => {
  const o = await owner();
  const settings = await makeAdmin('nopricing', ['settings.edit']);
  forbidden(await call('PUT', '/api/admin/config', { pricingRules: { bumpCostCoins: 6 } }, settings));
  forbidden(await call('PUT', '/api/admin/config', { packages: { 10: { coins: 10, amount: '1.00' } } }, settings));
  // النسخ المثبتة ترسل كل الحقول دون تغيير، ولو بصيغة أخرى للسعر وبعد دقائق من الدخول.
  const asIs = { pricingRules: store.pricingRules, packages: Object.fromEntries(Object.entries(store.packages).map(([k, p]) => [k, { ...p, amount: Number(p.amount) }])) };
  const logged = store.auditLog.length;
  assert.equal((await call('PUT', '/api/admin/config', asIs, aged(settings))).status, 200);
  assert.equal(store.auditLog.length, logged);
  forbidden(await call('PUT', '/api/admin/config', asIs, await makeAdmin('noconfig', ['users.view'])));
  assert.equal((await call('PUT', '/api/admin/config', { pricingRules: { bumpCostCoins: 6 } }, aged(o))).status, 428);
  const before = JSON.stringify([store.packages, store.pricingRules]);
  const mixed = await call('PUT', '/api/admin/config', { packages: { 10: { coins: 10, amount: '1.00' } }, pricingRules: { adDurationDays: 0 } }, o);
  assert.equal(mixed.status, 400);
  assert.equal((await call('PUT', '/api/admin/config', { pricingRules: { customMinCoins: 500, customMaxCoins: 100 } }, o)).status, 400);
  assert.equal((await call('PUT', '/api/admin/config', { pricingRules: { bumpCostCoins: '' } }, o)).status, 400);
  assert.equal((await call('PUT', '/api/admin/config', { pricingRules: { bumpCostCoins: null } }, o)).status, 400);
  assert.equal(JSON.stringify([store.packages, store.pricingRules]), before);
  assert.equal((await call('PUT', '/api/admin/config', { pricingRules: { bumpCostCoins: 0 } }, o)).status, 200);
  assert.equal(store.pricingRules.bumpCostCoins, 0);
  assert.ok(store.auditLog.some((e) => e.action === 'pricing.update' && e.details.bumpCostCoins === 0));
});

test('new narrow permissions guard dues, ids, badges, broadcast, ride pricing and library upload', async () => {
  const o = await owner();
  const u = await user(18);
  const old = await makeAdmin('narrow', ['partners.manage', 'payments.view', 'ids.manage', 'badges.manage', 'notifications.send', 'settings.edit', 'storage.view', 'popups.manage']);
  store.driverDues = { [u.userId]: { due: 50, total: 50, settled: 0, items: [] } };
  forbidden(await call('POST', `/api/admin/driver-dues/${u.userId}/settle`, { amount: 10 }, old));
  forbidden(await call('POST', '/api/admin/ids/assign', { userId: u.userId, id: '777' }, old));
  const badges = (await call('GET', '/api/admin/badges', undefined, o)).data.badges;
  const normal = badges.find((x) => x.kind !== 'staff');
  const staff = badges.find((x) => x.kind === 'staff');
  forbidden(await call('POST', `/api/admin/badges/${normal.id}/grant`, { userId: u.userId }, old));
  forbidden(await call('POST', '/api/admin/notifications', { title: 'للجميع' }, old));
  assert.equal((await call('POST', '/api/admin/notifications', { title: 'له', audience: u.userId }, old)).status, 200);
  forbidden(await call('PUT', '/api/admin/ride-pricing', { commissionPercent: 11 }, old));
  forbidden(await call('POST', '/api/admin/popups', { title: 'x', body: 'y', status: 'active', delivery: { inbox: true }, audience: { who: 'all' } }, old));
  assert.equal((await call('POST', '/api/admin/popups', { title: 'x', body: 'y', status: 'active', delivery: { inbox: true }, audience: { who: 'user', userId: 'ghost' } }, o)).status, 400);
  const viewer = await makeAdmin('libviewer', ['storage.view']);
  assert.equal((await call('GET', '/api/admin/library', undefined, viewer)).status, 200);
  const up = await raw('/api/admin/library', { method: 'POST', headers: { 'Content-Type': 'application/octet-stream', Authorization: `Bearer ${viewer}` }, body: Buffer.from('x') });
  assert.equal(up.status, 403);

  const neu = await makeAdmin('narrow2', ['dues.settle', 'ids.grant', 'badges.grant', 'ridePricing.edit']);
  assert.equal((await call('POST', `/api/admin/driver-dues/${u.userId}/settle`, { amount: 10 }, neu)).status, 200);
  assert.equal((await call('POST', '/api/admin/ids/assign', { userId: u.userId, id: '777' }, neu)).status, 200);
  assert.equal((await call('POST', `/api/admin/badges/${normal.id}/grant`, { userId: u.userId }, neu)).status, 200);
  assert.ok(staff);
  {
    forbidden(await call('POST', `/api/admin/badges/${staff.id}/grant`, { userId: u.userId }, neu), 'staff badge');
    assert.equal((await call('POST', `/api/admin/badges/${staff.id}/grant`, { userId: u.userId }, o)).status, 200);
    forbidden(await call('DELETE', `/api/admin/badges/${staff.id}/grant/${u.userId}`, undefined, neu));
  }
  assert.equal((await call('PUT', '/api/admin/ride-pricing', { commissionPercent: 11 }, neu)).status, 200);
  assert.equal((await call('PUT', '/api/admin/ride-pricing', { commissionPercent: 12 }, aged(neu))).status, 428);
  assert.equal((await call('POST', '/api/admin/versions/use-latest', {}, aged(o))).status, 428);
  assert.equal((await call('PUT', '/api/admin/integrations', {}, aged(o))).status, 428);
});

test('prices reject empty values instead of turning them into zero; explicit zero is fine', async () => {
  const o = await owner();
  const item = (await call('GET', '/api/admin/cosmetics', undefined, o)).data.items[0];
  const tier = (await call('GET', '/api/admin/ids', undefined, o)).data.tiers[0].id;
  for (const v of [null, '', 'abc', '12abc', true, -1]) {
    assert.equal((await call('PUT', `/api/admin/cosmetics/${item.id}`, { price: v }, o)).status, 400, `cosmetic ${v}`);
    assert.equal((await call('PUT', '/api/admin/ids/settings', { tiers: { [tier]: { price: v } } }, o)).status, 400, `id ${v}`);
    assert.equal((await call('PUT', '/api/admin/ride-pricing', { vehicles: { pickup: { base: v } } }, o)).status, 400, `vehicle ${v}`);
    assert.equal((await call('PUT', '/api/admin/ride-pricing', { helperFee: v }, o)).status, 400, `ride ${v}`);
  }
  assert.equal((await call('PUT', `/api/admin/cosmetics/${item.id}`, { price: 0 }, o)).data.item.price, 0);
  assert.equal((await call('PUT', '/api/admin/ids/settings', { tiers: { [tier]: { price: 0 } } }, o)).data.tiers[tier].price, 0);
  assert.equal((await call('PUT', '/api/admin/ride-pricing', { helperFee: 0 }, o)).data.pricing.helperFee, 0);
});

test('custom roles: owner only, live for holders, protected while in use', async () => {
  const o = await owner();
  const hr = await makeAdmin('hr2', ['admins.manage', 'users.view']);
  forbidden(await call('POST', '/api/admin/roles', { name: 'دور', permissions: ['users.view'] }, hr));
  assert.equal((await call('POST', '/api/admin/roles', { name: 'دور', permissions: ['users.view'] }, aged(o))).status, 428);
  assert.equal((await call('POST', '/api/admin/roles', { name: 'دور', permissions: ['nope'] }, o)).status, 400);
  const role = (await call('POST', '/api/admin/roles', { name: 'مراقب', permissions: ['users.view'] }, o)).data.role;
  assert.equal((await call('POST', '/api/admin/roles', { name: 'مراقب', permissions: ['users.view'] }, o)).status, 409);
  const t = await makeAdmin('holder', undefined, { roleId: role.id });
  const m = await user(19);
  assert.equal((await call('PUT', `/api/admin/users/${m.userId}/moderator`, { roleId: role.id }, o)).status, 200);
  assert.equal((await call('GET', '/api/admin/users', undefined, t)).status, 200);
  assert.equal((await call('GET', '/api/admin/reports', undefined, t)).status, 403);
  assert.equal((await call('PATCH', `/api/admin/roles/${role.id}`, { permissions: ['reports.manage'] }, o)).status, 200);
  assert.equal((await call('GET', '/api/admin/reports', undefined, t)).status, 200, 'role edits reach admins at once');
  assert.equal((await call('GET', '/api/admin/reports', undefined, m.token)).status, 200, 'and moderators');
  assert.equal((await call('GET', '/api/admin/users', undefined, t)).status, 403);
  const list = (await call('GET', '/api/admin/roles', undefined, o)).data.roles;
  assert.equal(list.find((r) => r.id === role.id).members, 2);
  const used = await call('DELETE', `/api/admin/roles/${role.id}`, undefined, o);
  assert.deepEqual([used.status, used.data.code], [409, 'ROLE_IN_USE']);
  assert.equal((await call('PATCH', '/api/admin/admins/holder', { roleId: null }, o)).status, 200);
  assert.deepEqual(store.admins.holder.permissions, ['reports.manage'], 'leaving a role keeps its last permissions');
  await call('PUT', `/api/admin/users/${m.userId}/moderator`, { active: false }, o);
  assert.equal((await call('DELETE', `/api/admin/roles/${role.id}`, undefined, o)).status, 200);
  assert.equal((await call('DELETE', `/api/admin/roles/${role.id}`, undefined, o)).status, 404);
  assert.equal((await call('POST', '/api/admin/admins', { username: 'ghost', password: PASSWORD, roleId: 'r404' }, o)).status, 400);
});

test('account limits: expiry closes access, grant limits count per Riyadh day', async () => {
  const o = await owner();
  const u = await user(20);
  assert.equal((await call('POST', '/api/admin/admins', { username: 'past', password: PASSWORD, permissions: ['users.view'], accessExpiresAt: '2020-01-01T00:00:00Z' }, o)).status, 400);
  assert.equal((await call('POST', '/api/admin/admins', { username: 'past', password: PASSWORD, permissions: ['users.view'], limits: { coinsPerDay: -1 } }, o)).status, 400);
  const t = await makeAdmin('teller', ['coins.grant', 'users.view'], { limits: { coinsPerGrant: 100, coinsPerDay: 150 }, accessExpiresAt: new Date(Date.now() + 3600000).toISOString() });
  const grant = (coins, token = t, userId = u.userId) => call('POST', '/api/admin/grants', { userId, coins, reason: 'مكافأة' }, token);
  const over = await grant(101);
  assert.deepEqual([over.status, over.data.code, over.data.limit], [429, 'GRANT_LIMIT', 100]);
  assert.equal((await grant(100)).status, 200);
  const day = await grant(51);
  assert.deepEqual([day.status, day.data.limit, day.data.used], [429, 150, 100]);
  assert.equal((await grant(50)).status, 200);
  assert.equal((await grant(1)).status, 429);
  // منحة الأمس لا تُحسب.
  for (const g of store.grants) if (g.by === 'teller') g.recordedAt = new Date(Date.now() - 25 * 3600000).toISOString();
  assert.equal((await grant(100)).status, 200);
  assert.equal((await grant(5000, o)).status, 200, 'the owner is not limited');

  const m = await user(21);
  await call('PUT', `/api/admin/users/${m.userId}/moderator`, { permissions: ['coins.grant'], limits: { coinsPerDay: 10 } }, o);
  forbidden(await grant(5, m.token, m.userId), 'granting to himself');
  assert.equal((await grant(11, m.token)).status, 429);

  store.admins.teller.accessExpiresAt = new Date(Date.now() - 1000).toISOString();
  assert.equal((await call('GET', '/api/admin/users', undefined, t)).status, 401);
  assert.equal((await call('POST', '/api/admin/login', { username: 'teller', password: PASSWORD })).data.code, 'ADMIN_ACCESS_EXPIRED');
  store.users[m.userId].moderator.accessExpiresAt = store.admins.teller.accessExpiresAt;
  assert.equal((await call('GET', '/api/admin/me', undefined, m.token)).status, 401);
});

test('users lookup: narrow permissions, masked phones, full number needed without users.phone', async () => {
  const u = await user(22, 'ناصر العتيبي');
  const t = await makeAdmin('picker', ['notifications.send']);
  const find = async (q, token = t) => (await call('GET', `/api/admin/users/lookup?q=${encodeURIComponent(q)}`, undefined, token)).data.users;
  const [hit] = await find('ناصر');
  assert.deepEqual(Object.keys(hit).sort(), ['avatarUrl', 'name', 'phone', 'userId']);
  assert.equal(hit.userId, u.userId);
  assert.ok(!hit.phone.includes('557000022'));
  assert.equal((await find('5570000')).length, 0, 'partial number reveals nothing');
  assert.equal((await find('0557000022'))[0].userId, u.userId);
  assert.equal((await find('+966557000022'))[0].userId, u.userId);
  assert.ok((await find('5570000', await owner())).length > 0);
  assert.ok((await find('55', await owner())).length <= 20);
  assert.equal((await find('')).length, 0);
  forbidden(await call('GET', '/api/admin/users/lookup?q=x', undefined, await makeAdmin('nopick', ['texts.edit'])));
});

test('assigning an approved driver links the request and records the commission once', async () => {
  const o = await owner();
  const [c, d] = [await user(23), await user(24)];
  store.partners[d.userId] = { userId: d.userId, type: 'driver', status: 'pending', businessName: 'أبو فهد' };
  store.shippingRequests.DRV1 = { id: 'DRV1', userId: c.userId, status: 'pending', estimatedCost: 200, itemTitle: 'كنب', createdAt: new Date().toISOString() };
  const patch = (body) => call('PATCH', '/api/admin/requests/shipping/DRV1', body, o);
  assert.equal((await patch({ status: 'assigned', driverId: d.userId })).data.code, 'INVALID_DRIVER');
  assert.equal(store.shippingRequests.DRV1.status, 'pending', 'nothing changed');
  store.partners[d.userId].status = 'approved';
  assert.equal((await patch({ driverId: c.userId })).status, 400);
  const ok = await patch({ status: 'assigned', driverId: d.userId, finalCost: 300 });
  assert.equal(ok.data.request.driverName, 'أبو فهد');
  const dues = () => (store.driverDues[d.userId] || { due: 0 }).due;
  const pct = store.ridePricing.commissionPercent;
  await patch({ status: 'delivered' });
  assert.equal(dues(), 3 * pct);
  await patch({ status: 'onTheWay' });
  await patch({ status: 'delivered' });
  assert.equal(dues(), 3 * pct, 'only once');
  store.shippingRequests.DRV2 = { ...store.shippingRequests.DRV1, id: 'DRV2', status: 'pending', driverId: undefined, commissionRecorded: undefined };
  assert.equal((await call('PATCH', '/api/admin/requests/shipping/DRV2', { status: 'assigned', driverName: 'سائق خارجي', driverPhone: '0551' }, o)).status, 200);
});

test('removing a driver: assigned goes back to pending, on the way is refused; linked name wins; completed once', async () => {
  const o = await owner();
  const [c, d] = [await user(27), await user(28)];
  store.partners[d.userId] = { userId: d.userId, type: 'driver', status: 'approved', businessName: 'أبو سعد' };
  const r = (store.shippingRequests.DRV3 = { id: 'DRV3', userId: c.userId, status: 'pending', estimatedCost: 100, itemTitle: 'كنب', createdAt: new Date().toISOString() });
  const patch = (body) => call('PATCH', '/api/admin/requests/shipping/DRV3', body, o);
  await patch({ driverId: d.userId, driverName: 'اسم آخر', driverPhone: '000' });
  assert.deepEqual([r.status, r.driverName, r.driverPhone], ['assigned', 'أبو سعد', '+966557000028']);
  await patch({ driverId: d.userId, driverName: 'اسم آخر' });
  assert.equal(r.driverName, 'أبو سعد', 'same driver sent again');
  assert.equal((await patch({ driverId: null })).status, 200);
  assert.deepEqual([r.status, r.driverId, r.driverName], ['pending', null, '']);
  await patch({ driverId: d.userId });
  assert.equal((await patch({ status: 'assigned', driverId: null, driverName: 'سائق خارجي' })).status, 200);
  assert.deepEqual([r.status, r.driverId, r.driverName], ['assigned', null, 'سائق خارجي']);
  await patch({ driverId: d.userId });
  await patch({ status: 'onTheWay' });
  assert.deepEqual([(await patch({ driverId: null })).status, r.driverId, r.status], [409, d.userId, 'onTheWay']);

  const deliver = () => call('POST', '/api/partner/jobs/DRV3/status', { status: 'delivered' }, d.token);
  const first = await deliver();
  assert.equal(first.status, 200, JSON.stringify(first.data));
  assert.equal(store.partners[d.userId].completedJobs, 1);
  await patch({ status: 'onTheWay' });
  assert.equal((await deliver()).status, 200);
  assert.equal(store.partners[d.userId].completedJobs, 1, 'the same ride is not counted twice');
});

test('featuring a listing is not blocked by an unchanged or empty note', async () => {
  const u = await user(25);
  const l = (await listing(u.token)).data.listing;
  const f = await makeAdmin('featurer', ['listings.feature']);
  store.listings[l.id].adminNote = 'ملاحظة';
  const patch = (body) => call('PATCH', `/api/admin/listings/${l.id}`, body, f);
  assert.equal((await patch({ featuredDays: 3, adminNote: '' })).status, 200);
  assert.equal((await patch({ featuredDays: 3, adminNote: 'ملاحظة' })).status, 200);
  assert.equal(store.listings[l.id].adminNote, 'ملاحظة');
  forbidden(await patch({ featuredDays: 3, adminNote: 'جديدة' }));
  forbidden(await patch({ status: 'hidden' }));
});

test('profile edit works for a nameless user when the name is not sent; users.edit opens the picker', async () => {
  const u = await user(26, '');
  store.users[u.userId].name = '';
  const t = await makeAdmin('editor', ['users.edit', 'users.bio']);
  assert.equal((await call('PATCH', `/api/admin/users/${u.userId}/profile`, { city: 'جدة' }, t)).status, 200);
  assert.equal((await call('PATCH', `/api/admin/users/${u.userId}/profile`, { name: '' }, t)).status, 400);
  assert.equal((await call('GET', '/api/admin/library', undefined, t)).status, 200);
});

test('overview: settings parts follow the edit permission, statistics need dashboard.view', async () => {
  const s = (await call('GET', '/api/admin/overview', undefined, await makeAdmin('onlycontent', ['content.edit']))).data;
  assert.ok(s.content && s.appearance);
  assert.ok(!('users' in s) && !('payments' in s) && !('pricingRules' in s));
  const p = (await call('GET', '/api/admin/overview', undefined, await makeAdmin('onlyprice', ['pricing.edit']))).data;
  assert.ok(p.packages && p.pricingRules && !('recentAudit' in p));
  forbidden(await call('GET', '/api/admin/overview', undefined, await makeAdmin('nothing', ['support.chat'])));
  const full = (await call('GET', '/api/admin/overview', undefined, await owner())).data;
  assert.ok(full.users && full.appConfig && full.recentAudit);
});
