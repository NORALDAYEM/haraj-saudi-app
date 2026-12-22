const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-social-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'social-test-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
delete process.env.DATABASE_URL;
delete process.env.TWILIO_ACCOUNT_SID;

const { app, normalizeStore } = require('../server');
let server;
let base;

before(async () => {
  await new Promise((r) => {
    server = app.listen(0, r);
  });
  base = `http://127.0.0.1:${server.address().port}`;
});
after(() => {
  server.close();
  fs.rmSync(tmpDir, { recursive: true, force: true });
});

const call = async (method, p, body, token, raw) => {
  const res = await fetch(base + p, {
    method,
    headers: {
      'x-app-key': 'app-key',
      ...(raw ? { 'Content-Type': raw.type } : { 'Content-Type': 'application/json' }),
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: raw ? raw.data : body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  let data;
  try {
    data = JSON.parse(text);
  } catch {
    data = text;
  }
  return { status: res.status, data, headers: res.headers };
};

async function loginUser(phone, name) {
  const sent = await call('POST', '/api/auth/otp/send', { phone });
  return (await call('POST', '/api/auth/otp/verify', { phone, code: sent.data.devCode, name })).data;
}

// أصغر JPEG صالح (بايتات بداية JPEG + بيانات).
const jpeg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(200, 7), Buffer.from([0xff, 0xd9])]);
let a;
let b;

test('profiles: edit name, bio, avatar and cover', async () => {
  a = await loginUser('+966552000001', 'سلمان');
  b = await loginUser('+966552000002', 'نورة');
  const bad = await call('PATCH', '/api/me/profile', { avatarUrl: 'http://x.com/a.jpg' }, a.token);
  assert.equal(bad.status, 400);
  const ok = await call(
    'PATCH',
    '/api/me/profile',
    { name: 'سلمان العتيبي', bio: 'معارض سيارات', avatarUrl: 'https://cdn.example.com/a.jpg', coverUrl: 'https://cdn.example.com/c.jpg' },
    a.token,
  );
  assert.equal(ok.status, 200);
  // تغيير الاسم ينتظر موافقة الإدارة.
  assert.equal(ok.data.profile.name, 'سلمان');
  assert.equal(ok.data.profile.pendingName, 'سلمان العتيبي');
  assert.equal(ok.data.profile.isMe, true);
  const pub = await call('GET', `/api/users/${a.userId}`);
  assert.equal(pub.data.profile.bio, 'معارض سيارات');
  assert.equal(pub.data.profile.isMe, false);
  assert.equal(pub.data.profile.phone, undefined, 'phone is never public');
});

test('follow and unfollow update counts and notify', async () => {
  const self = await call('POST', `/api/users/${a.userId}/follow`, {}, a.token);
  assert.equal(self.status, 400);
  const f = await call('POST', `/api/users/${a.userId}/follow`, {}, b.token);
  assert.equal(f.data.profile.followers, 1);
  assert.equal(f.data.profile.isFollowing, true);
  const twice = await call('POST', `/api/users/${a.userId}/follow`, {}, b.token);
  assert.equal(twice.data.profile.followers, 1, 'idempotent');
  const followers = await call('GET', `/api/users/${a.userId}/followers`);
  assert.equal(followers.data.users[0].name, 'نورة');
  const following = await call('GET', `/api/users/${b.userId}/following`);
  assert.equal(following.data.users[0].id, a.userId);
  const notes = await call('GET', '/api/notifications', undefined, a.token);
  assert.ok(notes.data.notifications.some((n) => n.kind === 'follow'));
  const un = await call('DELETE', `/api/users/${a.userId}/follow`, undefined, b.token);
  assert.equal(un.data.profile.followers, 0);
  assert.equal(un.data.profile.isFollowing, false);
});

test('image upload: real bytes only, served back with caching', async () => {
  const anon = await call('POST', '/api/uploads', undefined, null, { type: 'image/jpeg', data: jpeg });
  assert.equal(anon.status, 401);
  const fake = await call('POST', '/api/uploads', undefined, a.token, { type: 'image/jpeg', data: Buffer.from('not an image at all') });
  assert.equal(fake.status, 415);
  const up = await call('POST', '/api/uploads', undefined, a.token, { type: 'image/jpeg', data: jpeg });
  assert.equal(up.status, 201);
  assert.match(up.data.url, /^https:\/\/.+\/api\/media\/[a-f0-9]{32}$/);
  const res = await fetch(`${base}/api/media/${up.data.id}`);
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('content-type'), 'image/jpeg');
  assert.match(res.headers.get('cache-control'), /immutable/);
  assert.deepEqual(Buffer.from(await res.arrayBuffer()), jpeg);
  const missing = await fetch(`${base}/api/images/../../etc`);
  assert.notEqual(missing.status, 200);
});

test('listings show the seller avatar and the following feed', async () => {
  const riyadh = { lat: 24.7, lng: 46.6, city: 'الرياض' };
  const post = await call('POST', '/api/listings', { title: 'جمس يوكن', priceSar: 90000, categoryId: 'cars', location: riyadh, images: ['https://c/1.jpg', 'https://c/2.jpg', 'https://c/3.jpg', 'https://c/4.jpg'], videoUrl: 'https://c/v.mp4' }, a.token);
  assert.equal(post.status, 201);
  assert.equal(post.data.listing.sellerAvatar, 'https://cdn.example.com/a.jpg');
  const none = await call('GET', '/api/listings?following=1', undefined, b.token);
  assert.equal(none.data.total, 0);
  await call('POST', `/api/users/${a.userId}/follow`, {}, b.token);
  const feed = await call('GET', '/api/listings?following=1', undefined, b.token);
  assert.equal(feed.data.total, 1);
  const prof = await call('GET', `/api/users/${a.userId}`, undefined, b.token);
  assert.equal(prof.data.profile.listings, 1);
});

test('stored data keeps listings, chats and follows after a restart', () => {
  const restored = normalizeStore({ listings: { L1: { id: 'L1' } }, follows: { u1: ['u2'] }, chats: { C1: {} }, users: {} });
  assert.ok(restored.listings.L1);
  assert.deepEqual(restored.follows.u1, ['u2']);
  assert.ok(restored.chats.C1);
  assert.ok(restored.pricingRules.standardAdCostCoins >= 0);
});

test('video upload: real MP4 only, size limit, streamed with Range', async () => {
  const mp4 = Buffer.concat([Buffer.from([0, 0, 0, 0x18]), Buffer.from('ftypisom'), Buffer.alloc(4000, 3)]);
  const bad = await call('POST', '/api/uploads/video', undefined, a.token, { type: 'video/mp4', data: Buffer.from('not a video file at all') });
  assert.equal(bad.status, 415);
  const up = await call('POST', '/api/uploads/video', undefined, a.token, { type: 'video/mp4', data: mp4 });
  assert.equal(up.status, 201);
  assert.match(up.data.url, /\/api\/media\/[a-f0-9]{32}$/);
  const part = await fetch(`${base}/api/media/${up.data.id}`, { headers: { Range: 'bytes=0-99' } });
  assert.equal(part.status, 206);
  assert.equal(part.headers.get('content-range'), `bytes 0-99/${mp4.length}`);
  assert.equal(Buffer.from(await part.arrayBuffer()).length, 100);
});

test('device and location info: saved for the admin, never public', async () => {
  const admin = (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;
  const u = await loginUser('+966551000077', 'جهاز');
  const bad = await call('POST', '/api/me/device', { device: { model: 'x' } });
  assert.equal(bad.status, 401);
  const ok = await call(
    'POST',
    '/api/me/device',
    {
      device: { platform: 'android', brand: 'samsung', model: 'SM-A536E', osVersion: 'Android 14', appVersion: '1.0.0' },
      location: { lat: 24.7136123, lng: 46.6753456, city: 'الرياض', district: 'العليا', country: 'السعودية' },
    },
    u.token,
  );
  assert.equal(ok.status, 200);
  const users = await call('GET', '/api/admin/users?q=966551000077', undefined, admin);
  const rec = users.data.users[0];
  assert.equal(rec.device.model, 'SM-A536E');
  assert.equal(rec.location.city, 'الرياض');
  assert.equal(rec.location.lat, 24.71361);
  assert.equal(rec.country, 'SA');
  const pub = await call('GET', `/api/users/${u.userId}`);
  assert.equal(pub.data.profile?.device, undefined);
  assert.equal(pub.data.profile?.location, undefined);
});

test('live location sharing: opt-in, throttled, visible to admins only, can stop', async () => {
  const admin = (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;
  const u = await loginUser('+966551000088', 'سائق');
  assert.equal((await call('POST', '/api/me/location', { lat: 24.7, lng: 46.6 })).status, 401);
  assert.equal((await call('POST', '/api/me/location', { lat: 200, lng: 46.6 }, u.token)).status, 400);
  const first = await call('POST', '/api/me/location', { lat: 24.71, lng: 46.67, speed: 10 }, u.token);
  assert.equal(first.status, 200);
  const second = await call('POST', '/api/me/location', { lat: 24.72, lng: 46.68 }, u.token);
  assert.equal(second.data.throttled, true);
  assert.equal((await call('GET', '/api/admin/live-locations')).status, 401);
  const live = await call('GET', '/api/admin/live-locations', undefined, admin);
  const me = live.data.users.find((x) => x.userId === u.userId);
  assert.equal(me.lat, 24.71);
  assert.equal(me.speed, 36);
  const pub = await call('GET', `/api/users/${u.userId}`);
  assert.equal(pub.data.profile.liveLocation, undefined);
  await call('POST', '/api/me/location/stop', {}, u.token);
  const after = await call('GET', '/api/admin/live-locations', undefined, admin);
  assert.ok(!after.data.users.some((x) => x.userId === u.userId));
});

test('phone visibility: hidden by default, everyone, followers, contacts', async () => {
  const owner = await loginUser('+966551000091', 'صاحب الرقم');
  const viewer = await loginUser('+966551000092', 'زائر');
  const view = async (token) => (await call('GET', `/api/users/${owner.userId}`, undefined, token)).data.profile;
  assert.equal((await view(viewer.token)).phone, undefined, 'hidden by default');
  assert.equal((await view(owner.token)).phone, '+966551000091');
  assert.equal((await view(owner.token)).phoneVisibility, 'nobody');
  assert.equal((await call('PATCH', '/api/me/profile', { phoneVisibility: 'all' }, owner.token)).status, 400);
  await call('PATCH', '/api/me/profile', { phoneVisibility: 'everyone' }, owner.token);
  assert.equal((await view(viewer.token)).phone, '+966551000091');
  assert.equal((await view()).phone, '+966551000091');
  await call('PATCH', '/api/me/profile', { phoneVisibility: 'followers' }, owner.token);
  assert.equal((await view(viewer.token)).phone, undefined);
  await call('POST', `/api/users/${owner.userId}/follow`, {}, viewer.token);
  assert.equal((await view(viewer.token)).phone, '+966551000091');
  await call('PATCH', '/api/me/profile', { phoneVisibility: 'contacts' }, owner.token);
  assert.equal((await view(viewer.token)).phone, undefined, 'no chat yet');
});

test('voice notes upload: m4a only', async () => {
  const u = await loginUser('+966551000093', 'صوت');
  const m4a = Buffer.concat([Buffer.from([0, 0, 0, 0x18]), Buffer.from('ftypM4A '), Buffer.alloc(200, 1)]);
  const bad = await fetch(`${base}/api/uploads/audio`, {
    method: 'POST',
    headers: { 'Content-Type': 'audio/mp4', 'x-app-key': 'app-key', Authorization: `Bearer ${u.token}` },
    body: Buffer.alloc(100, 1),
  });
  assert.equal(bad.status, 415);
  const ok = await (
    await fetch(`${base}/api/uploads/audio`, {
      method: 'POST',
      headers: { 'Content-Type': 'audio/mp4', 'x-app-key': 'app-key', Authorization: `Bearer ${u.token}` },
      body: m4a,
    })
  ).json();
  assert.match(ok.url, /\/api\/media\/[a-f0-9]{32}$/);
  const res = await fetch(`${base}/api/media/${ok.id}`);
  assert.equal(res.headers.get('content-type'), 'audio/mp4');
});

test('friends list shows who is online and users can hide their online status', async () => {
  // b يتابع a من الاختبار السابق؛ a يتابع b هنا.
  await call('POST', `/api/users/${b.userId}/follow`, {}, a.token);
  await call('GET', '/api/me/profile', undefined, b.token); // نشاط حديث لـ b
  const fr = await call('GET', '/api/me/friends', undefined, a.token);
  assert.equal(fr.status, 200);
  const nb = fr.data.friends.find((f) => f.id === b.userId);
  assert.equal(nb.online, true);
  assert.equal(nb.mutual, true);
  const hide = await call('PATCH', '/api/me/profile', { hideOnline: true }, b.token);
  assert.equal(hide.data.profile.hideOnline, true);
  const fr2 = await call('GET', '/api/me/friends', undefined, a.token);
  assert.equal(fr2.data.friends.find((f) => f.id === b.userId).online, false);
  await call('PATCH', '/api/me/profile', { hideOnline: false }, b.token);
});

test('signing in again with OTP never bypasses name approval', async () => {
  const again = await loginUser('+966552000001', 'اسم آخر');
  assert.equal(again.name, 'سلمان');
});
