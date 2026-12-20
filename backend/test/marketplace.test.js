const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-market-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'market-test-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
delete process.env.TWILIO_ACCOUNT_SID;
delete process.env.ADMIN_API_KEY;

const { app, store } = require('../server');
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

const call = async (method, p, body, token) => {
  const res = await fetch(base + p, {
    method,
    headers: {
      'Content-Type': 'application/json',
      'x-app-key': 'app-key',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: res.status, data: await res.json() };
};

async function loginUser(phone, name) {
  const sent = await call('POST', '/api/auth/otp/send', { phone });
  const v = await call('POST', '/api/auth/otp/verify', { phone, code: sent.data.devCode, name });
  return v.data;
}

const MEDIA = { images: ['https://cdn.example.com/1.jpg', 'https://cdn.example.com/2.jpg', 'https://cdn.example.com/3.jpg', 'https://cdn.example.com/4.jpg'], videoUrl: 'https://cdn.example.com/v.mp4' };
const riyadh = { lat: 24.7136, lng: 46.6753, district: 'العليا', city: 'الرياض', region: 'منطقة الرياض' };
let seller;
let buyer;
let buyer2;
let admin;
let listingId;
let auctionId;

test('setup: users, admin and coins', async () => {
  seller = await loginUser('+966551000001', 'البائع');
  buyer = await loginUser('+966551000002', 'المشتري');
  buyer2 = await loginUser('+966551000003', 'مزايد ثاني');
  admin = (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;
  const wallet = await call('GET', '/api/wallet', undefined, seller.token);
  assert.equal(wallet.data.balance, 50, 'welcome bonus');
});

test('posting a listing needs a session, valid data and location', async () => {
  const anon = await call('POST', '/api/listings', { title: 'كنب' });
  assert.equal(anon.status, 401);
  const noLoc = await call('POST', '/api/listings', { title: 'كنب مستعمل', priceSar: 500, categoryId: 'furniture' }, seller.token);
  assert.equal(noLoc.status, 400);
  assert.equal(noLoc.data.code, 'LOCATION_REQUIRED');
  const badCat = await call('POST', '/api/listings', { title: 'كنب', priceSar: 5, categoryId: 'nope', location: riyadh }, seller.token);
  assert.equal(badCat.status, 400);
  const badImg = await call(
    'POST',
    '/api/listings',
    { ...MEDIA, title: 'كنب', priceSar: 5, categoryId: 'furniture', location: riyadh, images: ['http://x.com/a.jpg', 'https://a/2.jpg', 'https://a/3.jpg', 'https://a/4.jpg'] },
    seller.token,
  );
  assert.equal(badImg.status, 400);
});

test('posting charges coins from the server wallet', async () => {
  const res = await call(
    'POST',
    '/api/listings',
    { ...MEDIA, title: 'كنب زاوية نظيف', description: 'استخدام خفيف', priceSar: 900, categoryId: 'furniture', condition: 'مستعمل نظيف', location: riyadh },
    seller.token,
  );
  assert.equal(res.status, 201);
  assert.equal(res.data.charged, 15);
  assert.equal(res.data.balance, 35);
  assert.equal(res.data.listing.mine, true);
  assert.equal(res.data.listing.district, 'العليا');
  listingId = res.data.listing.id;

  const tooExpensive = await call(
    'POST',
    '/api/listings',
    { ...MEDIA, title: 'إعلان مميز', priceSar: 100, categoryId: 'phones', location: riyadh, featured: true },
    seller.token,
  );
  assert.equal(tooExpensive.status, 402);
  assert.equal(tooExpensive.data.code, 'INSUFFICIENT_COINS');
});

test('listings are public, searchable and editable only by the owner', async () => {
  const all = await call('GET', '/api/listings?category=furniture&q=زاوية');
  assert.equal(all.data.total, 1);
  assert.equal(all.data.listings[0].mine, false);
  const mine = await call('GET', '/api/listings?mine=1', undefined, seller.token);
  assert.equal(mine.data.listings.length, 1);

  const notMine = await call('PATCH', `/api/listings/${listingId}`, { priceSar: 1 }, buyer.token);
  assert.equal(notMine.status, 403);
  const edit = await call('PATCH', `/api/listings/${listingId}`, { priceSar: 850 }, seller.token);
  assert.equal(edit.data.listing.priceSar, 850);

  const bump = await call('POST', `/api/listings/${listingId}/bump`, {}, seller.token);
  assert.equal(bump.status, 200);
  assert.equal(bump.data.balance, 30);
});

test('buyer and seller chat about a listing', async () => {
  const own = await call('POST', '/api/chats', { listingId, text: 'مرحبا' }, seller.token);
  assert.equal(own.status, 400);
  const first = await call('POST', '/api/chats', { listingId, text: 'السلام عليكم، متوفر؟' }, buyer.token);
  assert.equal(first.status, 201);
  const chatId = first.data.chat.id;
  const again = await call('POST', '/api/chats', { listingId, text: 'كم آخر سعر؟' }, buyer.token);
  assert.equal(again.data.chat.id, chatId, 'same thread per buyer and listing');

  const sellerList = await call('GET', '/api/chats', undefined, seller.token);
  assert.equal(sellerList.data.chats.length, 1);
  assert.equal(sellerList.data.chats[0].unread, 2);
  assert.equal(sellerList.data.chats[0].iAmSeller, true);

  const msgs = await call('GET', `/api/chats/${chatId}/messages`, undefined, seller.token);
  assert.equal(msgs.data.messages.length, 2);
  const reply = await call('POST', `/api/chats/${chatId}/messages`, { text: 'متوفر، 800 آخر سعر' }, seller.token);
  assert.equal(reply.status, 201);
  const after = await call('GET', '/api/chats', undefined, seller.token);
  assert.equal(after.data.chats[0].unread, 0);

  const stranger = await call('GET', `/api/chats/${chatId}/messages`, undefined, buyer2.token);
  assert.equal(stranger.status, 404);

  const notes = await call('GET', '/api/notifications', undefined, buyer.token);
  assert.ok(notes.data.notifications.some((n) => n.kind === 'chat'));
});

test('auctions: entry fee, minimum bid, outbid notifications', async () => {
  const auth = { Authorization: `Bearer ${admin}` };
  await fetch(`${base}/api/admin/grants`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...auth },
    body: JSON.stringify({ userId: seller.userId, coins: 100 }),
  });
  const created = await call(
    'POST',
    '/api/listings',
    { ...MEDIA, title: 'ساعة فاخرة', priceSar: 1000, categoryId: 'auctions', location: riyadh, isAuction: true, durationHours: 24, minIncrement: 50 },
    seller.token,
  );
  assert.equal(created.status, 201);
  auctionId = created.data.listing.id;
  assert.equal(created.data.listing.auction.open, true);

  const own = await call('POST', `/api/listings/${auctionId}/bids`, { amount: 2000 }, seller.token);
  assert.equal(own.status, 403);
  const low = await call('POST', `/api/listings/${auctionId}/bids`, { amount: 900 }, buyer.token);
  assert.equal(low.data.code, 'BID_TOO_LOW');

  const b1 = await call('POST', `/api/listings/${auctionId}/bids`, { amount: 1000 }, buyer.token);
  assert.equal(b1.status, 200);
  assert.equal(b1.data.charged, 10);
  assert.equal(b1.data.listing.auction.leading, true);
  const again = await call('POST', `/api/listings/${auctionId}/bids`, { amount: 1100 }, buyer.token);
  assert.equal(again.data.code, 'ALREADY_LEADING');

  const tooLow = await call('POST', `/api/listings/${auctionId}/bids`, { amount: 1020 }, buyer2.token);
  assert.equal(tooLow.data.minimum, 1050);
  const b2 = await call('POST', `/api/listings/${auctionId}/bids`, { amount: 1050 }, buyer2.token);
  assert.equal(b2.status, 200);

  const b3 = await call('POST', `/api/listings/${auctionId}/bids`, { amount: 1200 }, buyer.token);
  assert.equal(b3.data.charged, 0, 'entry fee is paid once');

  const bids = await call('GET', `/api/listings/${auctionId}/bids`);
  assert.deepEqual(bids.data.bids.map((b) => b.amount), [1200, 1050, 1000]);
  const notes = await call('GET', '/api/notifications', undefined, buyer2.token);
  assert.ok(notes.data.notifications.some((n) => n.title === 'تم تجاوز مزايدتك'));
});

test('KYC: submit, admin review, verified badge, no raw id stored', async () => {
  const noDoc = await call('POST', '/api/kyc', { docType: 'national_id', idNumber: '1098765432' }, seller.token);
  assert.equal(noDoc.data.code, 'KYC_DOCUMENT_REQUIRED');
  const jpeg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(300, 9)]);
  const docUp = await fetch(`${base}/api/uploads?purpose=kyc`, {
    method: 'POST',
    headers: { 'Content-Type': 'image/jpeg', 'x-app-key': 'app-key', Authorization: `Bearer ${seller.token}` },
    body: jpeg,
  }).then((r) => r.json());
  assert.ok(docUp.url);
  // صورة الهوية خاصة: لا تظهر للعامة ولا لمستخدم آخر.
  const pub = await fetch(`${base}/api/media/${docUp.id}`);
  assert.equal(pub.status, 404);
  const other = await fetch(`${base}/api/media/${docUp.id}`, { headers: { Authorization: `Bearer ${buyer.token}` } });
  assert.equal(other.status, 404);
  const own = await fetch(`${base}/api/media/${docUp.id}`, { headers: { Authorization: `Bearer ${seller.token}` } });
  assert.equal(own.status, 200);
  const adminView = await fetch(`${base}/api/media/${docUp.id}`, { headers: { Authorization: `Bearer ${admin}` } });
  assert.equal(adminView.status, 200);
  const foreign = await call(
    'POST',
    '/api/kyc',
    { docType: 'national_id', idNumber: '1098765432', documentUrl: 'https://evil.example.com/x.jpg' },
    seller.token,
  );
  assert.equal(foreign.data.code, 'KYC_DOCUMENT_REQUIRED', 'only uploaded media is accepted');
  const sub = await call('POST', '/api/kyc', { docType: 'national_id', idNumber: '1098765432', documentUrl: docUp.url }, seller.token);
  assert.equal(sub.status, 201);
  assert.equal(sub.data.kyc.maskedId.endsWith('5432'), true);
  assert.ok(!JSON.stringify(store.kyc).includes('1098765432'));

  const userCannot = await call('GET', '/api/admin/kyc', undefined, seller.token);
  assert.equal(userCannot.status, 401);
  const pending = await call('GET', '/api/admin/kyc', undefined, admin);
  assert.equal(pending.data.items.length, 1);
  assert.equal(pending.data.items[0].documentUrl, docUp.url);
  const ok = await call('PATCH', `/api/admin/kyc/${seller.userId}`, { status: 'verified' }, admin);
  assert.equal(ok.status, 200);
  const me = await call('GET', '/api/kyc/me', undefined, seller.token);
  assert.equal(me.data.kyc.status, 'verified');
  const listing = await call('GET', `/api/listings/${listingId}`);
  assert.equal(listing.data.listing.sellerVerified, true);
});

test('admin can hide a listing and the owner is notified', async () => {
  const hide = await call('PATCH', `/api/admin/listings/${listingId}`, { status: 'hidden', adminNote: 'صور غير واضحة' }, admin);
  assert.equal(hide.status, 200);
  const pub = await call('GET', `/api/listings/${listingId}`);
  assert.equal(pub.status, 404);
  const ownerView = await call('GET', `/api/listings/${listingId}`, undefined, seller.token);
  assert.equal(ownerView.status, 200);
  const notes = await call('GET', '/api/notifications', undefined, seller.token);
  assert.ok(notes.data.notifications.some((n) => n.kind === 'listing'));
  const feat = await call('PATCH', `/api/admin/listings/${auctionId}`, { featuredDays: 3 }, admin);
  assert.equal(feat.data.listing.isFeatured, true);
});

test('banned users cannot post, bid or chat', async () => {
  const auth = { Authorization: `Bearer ${admin}` };
  const ban = await fetch(`${base}/api/admin/users/${buyer2.userId}/ban`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...auth },
    body: JSON.stringify({ banned: true }),
  });
  assert.equal(ban.status, 200);
  const res = await call('POST', `/api/listings/${auctionId}/bids`, { amount: 5000 }, buyer2.token);
  assert.equal(res.status, 403);
  assert.equal(res.data.code, 'USER_BANNED');
});

test('media rules: minimum photos and a required video, controlled by the admin', async () => {
  const riyadh2 = { lat: 24.7, lng: 46.6 };
  const few = await call(
    'POST',
    '/api/listings',
    { title: 'جوال', priceSar: 500, categoryId: 'phones', location: riyadh2, images: ['https://a/1.jpg'], videoUrl: 'https://a/v.mp4' },
    seller.token,
  );
  assert.equal(few.data.code, 'PHOTOS_REQUIRED');
  assert.equal(few.data.minPhotos, 4);
  const noVideo = await call(
    'POST',
    '/api/listings',
    { title: 'جوال', priceSar: 500, categoryId: 'phones', location: riyadh2, images: MEDIA.images },
    seller.token,
  );
  assert.equal(noVideo.data.code, 'VIDEO_REQUIRED');

  const cfg = await call('PUT', '/api/admin/app-config', { minPhotos: 1, videoMode: 'optional' }, admin);
  assert.equal(cfg.status, 200);
  const bad = await call('PUT', '/api/admin/app-config', { minPhotos: 9, maxPhotos: 3 }, admin);
  assert.equal(bad.status, 400);
  const publicCfg = await call('GET', '/api/config');
  assert.equal(publicCfg.data.appConfig.minPhotos, 1);
  assert.equal(publicCfg.data.appConfig.videoMode, 'optional');
  const ok = await call(
    'POST',
    '/api/listings',
    { title: 'جوال مستعمل', priceSar: 500, categoryId: 'phones', location: riyadh2, images: ['https://a/1.jpg'] },
    seller.token,
  );
  assert.equal(ok.status, 201);
  assert.deepEqual(ok.data.listing.images, ['https://a/1.jpg']);
  await call('PUT', '/api/admin/app-config', { minPhotos: 4, videoMode: 'required' }, admin);
});

test('chats report whether the listing is still active', async () => {
  const list = await call('GET', '/api/chats', undefined, buyer.token);
  assert.equal(typeof list.data.chats[0].listingActive, 'boolean');
  assert.ok(['active', 'hidden', 'sold', 'expired', 'deleted'].includes(list.data.chats[0].listingStatus));
});

test('password login: set after first OTP, login without SMS, lockout, reset via OTP', async () => {
  const fresh = await loginUser('+966551000009', 'مستخدم كلمة مرور');
  const me0 = await call('GET', '/api/auth/me', undefined, fresh.token);
  assert.equal(me0.data.user.hasPassword, false);
  assert.equal(me0.data.user.pw, undefined, 'password hash is never returned');
  const weak = await call('POST', '/api/auth/password', { password: '123' }, fresh.token);
  assert.equal(weak.data.code, 'WEAK_PASSWORD');
  const set = await call('POST', '/api/auth/password', { password: 'Haraj2026' }, fresh.token);
  assert.equal(set.status, 200);

  const wrong = await call('POST', '/api/auth/login', { phone: '+966551000009', password: 'nope' });
  assert.equal(wrong.data.code, 'BAD_CREDENTIALS');
  const unknown = await call('POST', '/api/auth/login', { phone: '+966551999999', password: 'Haraj2026' });
  assert.equal(unknown.data.code, 'BAD_CREDENTIALS', 'same message for unknown numbers');
  const ok = await call('POST', '/api/auth/login', { phone: '0551000009', country: 'SA', password: 'Haraj2026' });
  assert.equal(ok.status, 200);
  assert.ok(ok.data.token);
  const me = await call('GET', '/api/auth/me', undefined, ok.data.token);
  assert.equal(me.data.user.hasPassword, true);

  // جلسة كلمة المرور لا تغيّر كلمة المرور بدون الحالية.
  const noCurrent = await call('POST', '/api/auth/password', { password: 'Other123' }, ok.data.token);
  assert.equal(noCurrent.data.code, 'WRONG_PASSWORD');
  const withCurrent = await call('POST', '/api/auth/password', { password: 'Other123', currentPassword: 'Haraj2026' }, ok.data.token);
  assert.equal(withCurrent.status, 200);

  // نسيت كلمة المرور: التحقق برمز SMS ثم كلمة جديدة.
  const reset = await loginUser('+966551000009', '');
  assert.equal(reset.hasPassword, true);
  const newPw = await call('POST', '/api/auth/password', { password: 'Reset2026' }, reset.token);
  assert.equal(newPw.status, 200);
  const relog = await call('POST', '/api/auth/login', { phone: '+966551000009', password: 'Reset2026' });
  assert.equal(relog.status, 200);

  for (let i = 0; i < 5; i++) await call('POST', '/api/auth/login', { phone: '+966551000009', password: 'bad' });
  const locked = await call('POST', '/api/auth/login', { phone: '+966551000009', password: 'Reset2026' });
  assert.equal(locked.data.code, 'LOGIN_LOCKED');

  const users = await call('GET', '/api/admin/users?q=966551000009', undefined, admin);
  assert.equal(users.data.users[0].hasPassword, true);
  assert.equal(users.data.users[0].pw, undefined);

  await call('PUT', '/api/admin/app-config', { passwordLogin: false }, admin);
  const disabled = await call('POST', '/api/auth/login', { phone: '+966551000002', password: 'x' });
  assert.equal(disabled.data.code, 'FEATURE_DISABLED');
  await call('PUT', '/api/admin/app-config', { passwordLogin: true }, admin);
});

test('owner picks the listing cover photo', async () => {
  const created = await call(
    'POST',
    '/api/listings',
    { ...MEDIA, title: 'طاولة خشب', priceSar: 150, categoryId: 'furniture', location: riyadh },
    seller.token,
  );
  assert.equal(created.status, 201);
  const id = created.data.listing.id;
  const foreign = await call('PATCH', `/api/listings/${id}`, { coverUrl: 'https://evil.example.com/x.jpg' }, seller.token);
  assert.equal(foreign.status, 400);
  const notOwner = await call('PATCH', `/api/listings/${id}`, { coverUrl: MEDIA.images[2] }, buyer.token);
  assert.notEqual(notOwner.status, 200);
  const ok = await call('PATCH', `/api/listings/${id}`, { coverUrl: MEDIA.images[2] }, seller.token);
  assert.equal(ok.status, 200);
  assert.equal(ok.data.listing.imageUrl, MEDIA.images[2]);
  assert.equal(ok.data.listing.images[0], MEDIA.images[2]);
  assert.equal(ok.data.listing.images.length, 4);
});

test('chat attachments: uploaded images/video/voice only, previewed in the list', async () => {
  const created = await call(
    'POST',
    '/api/listings',
    { ...MEDIA, title: 'جوال للبيع', priceSar: 800, categoryId: 'phones', location: riyadh },
    seller.token,
  );
  assert.equal(created.status, 201, JSON.stringify(created.data));
  const listingId = created.data.listing.id;
  const start = await call('POST', '/api/chats', { listingId, text: 'السلام عليكم' }, buyer.token);
  assert.equal(start.status, 201, JSON.stringify(start.data));
  const threadId = start.data.chat.id;
  assert.ok(threadId);
  const ext = await call('POST', `/api/chats/${threadId}/messages`, { attachment: { type: 'image', url: 'https://x.com/a.jpg' } }, buyer.token);
  assert.equal(ext.data.code, 'MEDIA_REQUIRED');
  const url = `https://cdn.local/api/media/${'a'.repeat(32)}`;
  const voice = await call('POST', `/api/chats/${threadId}/messages`, { attachment: { type: 'audio', url, durationSec: 7.4 } }, buyer.token);
  assert.equal(voice.status, 201);
  assert.equal(voice.data.message.attachment.durationSec, 7);
  const msgs = await call('GET', `/api/chats/${threadId}/messages`, undefined, seller.token);
  assert.equal(msgs.data.messages.at(-1).attachment.type, 'audio');
  const list = await call('GET', '/api/chats', undefined, seller.token);
  const t = (list.data.chats || list.data.threads).find((x) => x.id === threadId);
  assert.equal(t.lastMessage.text, '🎤 رسالة صوتية');
});

test('each country sees only its own listings', async () => {
  const sa = await call('GET', '/api/listings?country=SA');
  const sd = await call('GET', '/api/listings?country=SD');
  assert.equal(sa.status, 200);
  assert.ok(sa.data.listings.every((l) => l.country === 'SA'));
  assert.equal(sd.data.listings.length, 0, 'no Saudi listings shown in Sudan');
});
