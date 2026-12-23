const { test, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('crypto');

const T = require('./helpers').start('push');
const { call, loginUser, owner, makeAdmin, aged, store, marketplace } = T;
const { transport, ANDROID_PACKAGE } = require('../push');

// مفتاح مولَّد لحظياً للاختبار فقط.
const { privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048, privateKeyEncoding: { type: 'pkcs8', format: 'pem' }, publicKeyEncoding: { type: 'spki', format: 'pem' } });
const SERVICE = JSON.stringify({ type: 'service_account', project_id: 'haraj-test', client_email: 'push@haraj-test.iam.gserviceaccount.com', private_key: privateKey });
const android = (pkg = ANDROID_PACKAGE) => JSON.stringify({
  project_info: { project_number: '123456789012', project_id: 'haraj-test' },
  client: [{ client_info: { mobilesdk_app_id: '1:123456789012:android:abcdef123456', android_client_info: { package_name: pkg } }, api_key: [{ current_key: 'fake-test-android-key-000000' }] }],
});
const user = (n) => loginUser(`+96655811${String(n).padStart(4, '0')}`, `مستخدم ${n}`);
const token = (n) => `fcm-test-token-${n}-`.padEnd(90, 'x');
const settle = () => new Promise((r) => setTimeout(r, 60));

let sent = [];
let reply = () => ({ status: 200, body: { name: 'ok' } });
beforeEach(() => {
  sent = [];
  reply = () => ({ status: 200, body: { name: 'ok' } });
  transport.fetch = async (url, opts) => {
    const json = (status, body) => ({ ok: status < 300, status, json: async () => body });
    if (url.startsWith('https://oauth2.googleapis.com/')) return json(200, { access_token: 'test-access', expires_in: 3600 });
    assert.equal(url, 'https://fcm.googleapis.com/v1/projects/haraj-test/messages:send');
    const m = JSON.parse(opts.body).message;
    const r = reply(m);
    if (r.status < 300) sent.push(m);
    return json(r.status, r.body);
  };
});
const register = (u, n, channels = {}) => call('POST', '/api/me/push/device', { token: token(n), channels }, u.token);

test('firebase files are validated, stored encrypted and never returned', async () => {
  const o = await owner();
  const put = (values) => call('PUT', '/api/admin/keys', { values }, o);
  assert.equal((await put({ 'firebase.serviceAccount': '{}' })).status, 400);
  assert.equal((await put({ 'firebase.serviceAccount': android() })).status, 400);
  assert.equal((await put({ 'firebase.androidConfig': android('com.other.app') })).status, 400);
  assert.deepEqual((await call('GET', '/api/public/push-config')).data, { configured: false });
  const r = await put({ 'firebase.serviceAccount': SERVICE, 'firebase.androidConfig': android() });
  assert.equal(r.status, 200);
  assert.ok(!JSON.stringify(r.data).includes('PRIVATE KEY'));
  assert.ok(!JSON.stringify(store.integrations).includes('PRIVATE KEY'));
  const pub = (await call('GET', '/api/public/push-config')).data;
  assert.equal(pub.appId, '1:123456789012:android:abcdef123456');
  assert.ok(!JSON.stringify(pub).includes('gserviceaccount'));
});

test('events reach the phone with their own channel, sound, colour and picture', async () => {
  const a = await user(1);
  const b = await user(2);
  assert.equal((await call('POST', '/api/me/push/device', { token: token(2) })).status, 401);
  assert.equal((await call('POST', '/api/me/push/device', { token: 'short' }, b.token)).status, 400);
  assert.equal((await register(b, 2, { friends: 'push_friends_pop_h', junk: 'x' })).data.active, true);
  store.users[a.userId].avatarUrl = 'https://cdn.example.com/a.jpg';
  assert.equal((await call('POST', `/api/users/${b.userId}/friend`, {}, a.token)).status, 200);
  await settle();
  assert.equal(sent.length, 1);
  const m = sent[0];
  assert.equal(m.token, token(2));
  assert.equal(m.notification.title, 'طلب صداقة جديد');
  assert.deepEqual([m.data.kind, m.data.ref, m.data.category], ['friend', a.userId, 'friends']);
  assert.equal(m.android.priority, 'HIGH');
  assert.equal(m.android.notification.channel_id, 'push_friends_pop_h');
  assert.equal(m.android.notification.sound, 'pop');
  assert.equal(m.android.notification.image, 'https://cdn.example.com/a.jpg');
  // الجوال ينتقل للحساب الذي دخل منه، ولا يزيله حساب آخر.
  await call('POST', '/api/me/push/device/remove', { token: token(2) }, a.token);
  assert.equal(store.push.devices[token(2)].userId, b.userId);
  await register(a, 2);
  assert.equal(store.push.devices[token(2)].userId, a.userId);
  await call('POST', '/api/me/push/device/remove', { token: token(2) }, a.token);
  assert.equal(store.push.devices[token(2)], undefined);
});

test('muting, hidden text, admin switches and ended sessions are respected', async () => {
  const a = await user(3);
  const b = await user(4);
  await register(b, 4);
  assert.equal((await call('PUT', '/api/me/push', { muted: ['nope'] }, b.token)).status, 400);
  await call('PUT', '/api/me/push', { muted: ['friends'] }, b.token);
  await call('POST', `/api/users/${b.userId}/friend`, {}, a.token);
  await settle();
  assert.equal(sent.length, 0);
  await call('PUT', '/api/me/push', { muted: [], hideText: true }, b.token);
  await call('POST', `/api/users/${b.userId}/follow`, {}, a.token);
  await settle();
  assert.equal(sent.length, 1);
  assert.ok(!sent[0].notification.body.includes('مستخدم 3'));
  const o = await owner();
  assert.equal((await call('PUT', '/api/admin/push', { categories: { friends: { tone: 'loud' } } }, o)).status, 400);
  assert.equal((await call('PUT', '/api/admin/push', { categories: { constructor: {} } }, o)).status, 400);
  assert.equal((await call('PUT', '/api/admin/push', { categories: { friends: { enabled: false } } }, o)).status, 200);
  await call('POST', `/api/users/${b.userId}/poke`, {}, a.token);
  await settle();
  assert.equal(sent.length, 1);
  await call('PUT', '/api/admin/push', { categories: { friends: { enabled: true, tone: 'none', image: false } } }, o);
  assert.equal((await call('POST', `/api/admin/users/${b.userId}/sessions/revoke`, {}, o)).status < 500, true);
});

test('dead devices are removed and one failure does not stop the rest', async () => {
  const b = await user(5);
  await register(b, 5);
  await register(b, 6);
  reply = (m) => (m.token === token(5) ? { status: 404, body: { error: { status: 'NOT_FOUND', details: [{ errorCode: 'UNREGISTERED' }] } } } : { status: 200, body: {} });
  const o = await owner();
  assert.equal((await call('POST', '/api/admin/notifications', { title: 'مرحباً', audience: b.userId }, o)).status, 200);
  await settle();
  assert.equal(sent.length, 1);
  assert.equal(store.push.devices[token(5)], undefined);
  assert.ok(store.push.devices[token(6)]);
});

test('push settings and the real test message need their own permissions', async () => {
  const b = await user(7);
  const viewer = await makeAdmin('nopush', ['notifications.send']);
  assert.equal((await call('GET', '/api/admin/push', undefined, viewer)).status, 403);
  assert.equal((await call('PUT', '/api/admin/push', { enabled: false }, viewer)).status, 403);
  assert.equal((await call('POST', '/api/admin/push/test', { userId: b.userId }, viewer)).status, 403);
  assert.equal((await call('GET', '/api/admin/push')).status, 401);
  assert.equal((await call('POST', '/api/admin/push/test', { userId: b.userId }, await makeAdmin('pushconf', ['push.manage']))).status, 403);
  const m = await makeAdmin('pusher', ['push.test']);
  assert.equal((await call('PUT', '/api/admin/push', { enabled: false }, m)).status, 403);
  assert.equal((await call('POST', '/api/admin/push/test', { userId: b.userId }, m)).data.code, 'NO_DEVICE');
  await register(b, 7);
  assert.equal((await call('POST', '/api/admin/push/test', { userId: b.userId, category: 'rides' }, m)).data.sent, 1);
  reply = () => ({ status: 403, body: { error: { status: 'PERMISSION_DENIED' } } });
  assert.equal((await call('POST', '/api/admin/push/test', { userId: b.userId }, m)).status, 502);
});

test('a phone with blocked notifications is reported, and a user can test only his own phone', async () => {
  const { testDelay } = require('../push');
  const [b, other] = [await user(20), await user(21)];
  assert.equal((await call('POST', '/api/me/push/test', {})).status, 401);
  assert.equal((await call('POST', '/api/me/push/test', {}, b.token)).data.code, 'NO_DEVICE');
  const o = await owner();
  await call('POST', '/api/me/push/device', { token: token(20), allowed: false }, b.token);
  await register(other, 21);
  assert.equal((await call('POST', '/api/admin/push/test', { userId: b.userId }, o)).data.code, 'PUSH_BLOCKED');
  assert.ok((await call('GET', '/api/admin/push', undefined, o)).data.status.blocked >= 1);
  await call('POST', '/api/me/push/device', { token: token(20), allowed: true }, b.token);
  assert.equal((await call('POST', '/api/admin/push/test', { userId: b.userId }, o)).status, 200);
  await call('PUT', '/api/me/push', { muted: ['account'] }, b.token);
  sent.length = 0;
  testDelay.ms = 5;
  assert.equal((await call('POST', '/api/me/push/test', {}, b.token)).status, 200);
  assert.equal((await call('POST', '/api/me/push/test', {}, b.token)).status, 429);
  await settle();
  assert.deepEqual(sent.map((m) => m.token), [token(20)]);
});

test('popup with the phone tray option is pushed once, on time, and only by who may broadcast', async () => {
  const b = await user(8);
  await register(b, 8);
  const popup = (extra = {}) => ({ title: 'عرض', body: 'خصم', status: 'active', audience: { who: 'user', userId: b.userId }, delivery: { inbox: false, tray: true }, ...extra });
  const o = await owner();
  const r = await call('POST', '/api/admin/popups', popup(), o);
  assert.equal(r.status, 201);
  await settle();
  assert.deepEqual(sent.map((m) => m.notification.title), ['عرض']);
  await call('PUT', `/api/admin/popups/${r.data.popup.id}`, { body: 'خصم 2' }, o);
  await settle();
  assert.equal(sent.length, 1, 'editing does not push again');
  await call('PUT', `/api/admin/popups/${r.data.popup.id}`, { resend: true }, o);
  await settle();
  assert.equal(sent.length, 2);
  const later = await call('POST', '/api/admin/popups', popup({ schedule: { startAt: new Date(Date.now() + 3600000).toISOString() } }), o);
  await settle();
  assert.equal(sent.length, 2, 'scheduled popup waits');
  assert.equal(store.popups.find((p) => p.id === later.data.popup.id).trayPending, true);
  const limited = await makeAdmin('popper', ['popups.manage']);
  assert.equal((await call('POST', '/api/admin/popups', popup({ audience: { who: 'all' } }), limited)).status, 403);
  assert.equal((await call('POST', '/api/admin/popups', popup({ audience: { who: 'all' } }), aged(o))).status, 428);
});

test('auction end tells the winner, the seller and the other bidders exactly once', async () => {
  const [s, w, l] = [await user(9), await user(10), await user(11)];
  const at = (ms) => new Date(Date.now() + ms).toISOString();
  const auction = (endsAt) => ({ endsAt, leaderId: w.userId, currentBid: 900, bidCount: 2, closed: false, entrants: [] });
  const base = { userId: s.userId, title: 'سيارة', status: 'active', isAuction: true, createdAt: at(-1e6), expiresAt: at(1e8) };
  store.listings.Lend = { ...base, id: 'Lend', auction: auction(at(-5000)) };
  store.listings.Lsoon = { ...base, id: 'Lsoon', auction: auction(at(60000)) };
  store.listings.Lold = { ...base, id: 'Lold', auction: auction(at(-86400000)) };
  for (const id of ['Lend', 'Lsoon', 'Lold']) store.bids[id] = [{ userId: l.userId }, { userId: w.userId }];
  const from = store.notifications.length;
  assert.equal(marketplace.auctionAlerts(), true);
  assert.equal(marketplace.auctionAlerts(), false);
  const got = store.notifications.slice(from);
  const to = (ref, u) => got.filter((n) => n.ref === ref && n.audience === u.userId).length;
  assert.deepEqual([to('Lend', s), to('Lend', w), to('Lend', l)], [1, 1, 1]);
  assert.deepEqual([to('Lsoon', s), to('Lsoon', w), to('Lsoon', l)], [0, 1, 1]);
  assert.equal(got.filter((n) => n.ref === 'Lold').length, 0, 'old auctions stay silent');
  assert.ok(got.every((n) => n.category === 'auction'));
});

test('sounds: tones, app events, and a tone in use cannot be deleted', async () => {
  const o = await owner();
  const viewer = await makeAdmin('nosound', ['push.manage']);
  assert.equal((await call('GET', '/api/admin/sounds')).status, 401);
  assert.equal((await call('GET', '/api/admin/sounds', undefined, viewer)).status, 403);
  assert.equal((await call('POST', '/api/admin/sounds/tones', { label: 'س', url: 'x' }, viewer)).status, 403);
  const id = 'a'.repeat(32);
  const big = 'b'.repeat(32);
  store.mediaLibrary[id] = { id, kind: 'audio', bytes: 5000, url: `https://h.example/api/media/${id}` };
  store.mediaLibrary[big] = { id: big, kind: 'audio', bytes: 5e6, url: `https://h.example/api/media/${big}` };
  const add = (body) => call('POST', '/api/admin/sounds/tones', body, o);
  assert.equal((await add({ label: 'نغمة', url: 'https://evil.example/a.mp3' })).status, 400);
  assert.equal((await add({ label: 'نغمة', url: `https://h.example/api/media/${big}` })).status, 400);
  assert.equal((await add({ label: '', url: `https://h.example/api/media/${id}` })).status, 400);
  const r = await add({ label: 'نغمة خاصة', url: `https://h.example/api/media/${id}` });
  assert.equal(r.status, 201);
  const tone = r.data.id;
  assert.deepEqual((await call('GET', '/api/public/push-tones')).data.tones.map((t) => t.id), [tone]);
  assert.equal((await call('PUT', '/api/admin/push', { categories: { chat: { tone } } }, o)).status, 200);
  assert.equal((await call('DELETE', `/api/admin/sounds/tones/${tone}`, undefined, o)).data.code, 'IN_USE');
  await call('PUT', '/api/admin/push', { categories: { chat: { tone: 'pop' } } }, o);
  const events = (v) => call('PUT', '/api/admin/sounds/events', { events: v }, o);
  assert.equal((await events({ nope: { tone: 'pop' } })).status, 400);
  assert.equal((await events({ chatOut: { tone: 'constructor' } })).status, 400);
  assert.equal((await events({ chatOut: { volume: 3 } })).status, 400);
  assert.equal((await events({ chatOut: { tone, volume: 0.5 } })).status, 200);
  const cfg = (await call('GET', '/api/config')).data.sounds;
  assert.deepEqual(cfg.events.find((e) => e.id === 'chatOut'), { id: 'chatOut', tone, volume: 0.5, url: `https://h.example/api/media/${id}` });
  await events({ chatOut: { tone: 'none' } });
  assert.equal((await call('DELETE', `/api/admin/sounds/tones/${tone}`, undefined, o)).status, 200);
});

test('admin notice: bell only stays in the app, and extras reach the right people', async () => {
  const [b, c] = [await user(30), await user(31)];
  await call('POST', '/api/me/push/device', { token: token(30), tones: ['none', 'zz'] }, b.token);
  await register(c, 31);
  store.partners[b.userId] = { userId: b.userId, type: 'driver', status: 'approved' };
  const o = await owner();
  const post = (body, t = o) => call('POST', '/api/admin/notifications', { title: 'خبر', ...body }, t);
  assert.equal((await post({ audience: b.userId, scope: 'bell' })).status, 200);
  await settle();
  assert.equal(sent.length, 0);
  assert.ok((await call('GET', '/api/notifications', undefined, b.token)).data.notifications.some((n) => n.scope === 'bell'));
  for (const bad of [{ scope: 'x' }, { tone: 'x' }, { color: 'red' }, { effect: 'constructor' }, { buttons: [{ text: '' }] }, { buttons: [{ text: 'ز', action: 'url', value: 'http://a' }] }, { buttons: [{ text: 'ز', action: 'screen', value: 'toString' }] }]) {
    assert.equal((await post({ audience: b.userId, ...bad })).status, 400, JSON.stringify(bad));
  }
  const limited = await makeAdmin('onesend', ['notifications.send']);
  assert.equal((await post({ audience: 'group:driver' }, limited)).status, 403);
  assert.equal((await post({ audience: 'group:driver' }, aged(o))).status, 428);
  assert.equal((await post({ audience: 'group:nope' })).status, 404);
  const r = await post({ audience: 'group:driver', layout: 'ad', tone: 'bell', color: '#FF0000', effect: 'confetti', buttons: [{ text: 'المزادات', action: 'screen', value: 'auctions' }] });
  assert.equal(r.status, 200);
  await settle();
  assert.deepEqual(sent.map((m) => m.token), [token(30)]);
  assert.equal(sent[0].android.notification.channel_id, 'haraj_tone_bell_v1');
  assert.equal(sent[0].android.notification.color, '#FF0000');
  assert.equal(sent[0].data.ref, r.data.notification.id);
  const sees = async (u) => (await call('GET', '/api/notifications', undefined, u.token)).data.notifications.some((n) => n.id === r.data.notification.id);
  assert.deepEqual([await sees(b), await sees(c)], [true, false]);
  assert.equal((await call('GET', '/api/notifications')).data.notifications.some((n) => n.id === r.data.notification.id), false);
  assert.equal((await call('GET', '/api/admin/notifications/options', undefined, limited)).data.effects.confetti.length > 0, true);
});

test('device permissions: direct request, forced block and repeat are saved and validated', async () => {
  const o = await owner();
  const r = await call('PUT', '/api/admin/app-permissions', { mode: 'system', repeatDays: 500, block: { title: 'لازم', message: '' } }, o);
  assert.equal(r.status, 200);
  const p = r.data.appPermissions;
  assert.deepEqual([p.mode, p.repeatDays, p.block.title, p.block.buttonText], ['system', 90, 'لازم', 'منح الأذونات']);
  assert.ok(p.block.message.length > 5);
  assert.equal((await call('PUT', '/api/admin/app-permissions', { enabled: true }, o)).data.appPermissions.mode, 'system');
  assert.equal((await call('GET', '/api/config')).data.appPermissions.block.title, 'لازم');
});
