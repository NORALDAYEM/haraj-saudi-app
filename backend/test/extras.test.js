const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-extras-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'extras-test-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY']) delete process.env[k];

const { app } = require('../server');
let server;
let base;
before(async () => {
  await new Promise((r) => {
    server = app.listen(0, r);
  });
  base = `http://127.0.0.1:${server.address().port}`;
  await setup();
});
after(() => {
  server.close();
  fs.rmSync(tmpDir, { recursive: true, force: true });
});
const call = async (method, p, body, token) => {
  const res = await fetch(base + p, {
    method,
    headers: { 'Content-Type': 'application/json', 'x-app-key': 'app-key', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  return { status: res.status, data: text ? JSON.parse(text) : {} };
};
async function loginUser(phone, name) {
  const sent = await call('POST', '/api/auth/otp/send', { phone });
  return (await call('POST', '/api/auth/otp/verify', { phone, code: sent.data.devCode, name })).data;
}
const MEDIA = { images: ['https://c.x/1.jpg', 'https://c.x/2.jpg', 'https://c.x/3.jpg', 'https://c.x/4.jpg'], videoUrl: 'https://c.x/v.mp4' };
const riyadh = { lat: 24.7136, lng: 46.6753, district: 'العليا', city: 'الرياض', region: 'منطقة الرياض' };
let owner;
let seller;
let buyer;
async function setup() {
  owner = (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;
  seller = await loginUser('+966555000001', 'البائع');
  buyer = await loginUser('+966555000002', 'المشتري');
  for (const u of [seller, buyer]) {
    await call('POST', '/api/admin/grants', { userId: u.userId, coins: 5000, reason: 'test' }, owner);
  }
}

test('auction buy-now price closes the auction and sends buyer contact to the seller', async () => {
  const bad = await call(
    'POST',
    '/api/listings',
    { ...MEDIA, title: 'ساعة', priceSar: 500, categoryId: 'auctions', type: 'auction', isAuction: true, durationHours: 24, minIncrement: 10, buyNowPrice: 400, location: riyadh },
    seller.token,
  );
  assert.equal(bad.data.code, 'INVALID_BUY_NOW');
  const ok = await call(
    'POST',
    '/api/listings',
    { ...MEDIA, title: 'ساعة فاخرة', priceSar: 500, categoryId: 'auctions', type: 'auction', isAuction: true, durationHours: 24, minIncrement: 10, buyNowPrice: 1000, location: riyadh },
    seller.token,
  );
  assert.equal(ok.status, 201, JSON.stringify(ok.data));
  const l = ok.data.listing;
  assert.equal(l.auction.buyNowPrice, 1000);
  const bid1 = await call('POST', `/api/listings/${l.id}/bids`, { amount: 600 }, buyer.token);
  assert.equal(bid1.status, 200, JSON.stringify(bid1.data));
  assert.notEqual(bid1.data.won, true);
  const third = await loginUser('+966555000003', 'منافس');
  await call('POST', '/api/admin/grants', { userId: third.userId, coins: 500, reason: 'test' }, owner);
  await call('POST', `/api/listings/${l.id}/bids`, { amount: 700 }, third.token);
  const win = await call('POST', `/api/listings/${l.id}/bids`, { amount: 1000 }, buyer.token);
  assert.equal(win.data.won, true);
  assert.equal(win.data.listing.auction.open, false);
  const late = await call('POST', `/api/listings/${l.id}/bids`, { amount: 1200 }, third.token);
  assert.equal(late.data.code, 'AUCTION_CLOSED');
  const chats = await call('GET', '/api/chats', undefined, seller.token);
  const t = (chats.data.chats || chats.data.threads).find((x) => x.listingId === l.id);
  assert.ok(t);
  assert.ok(t.lastMessage.text.includes('+966555000002'), 'seller receives buyer phone');
  const notes = await call('GET', '/api/notifications', undefined, seller.token);
  assert.ok(notes.data.notifications.some((n) => n.body.includes('المشتري')));
});

test('monetization: free listings toggle, name change fee, chat media fee', async () => {
  await call('PUT', '/api/admin/app-config', { listingsPaid: false }, owner);
  const before = (await call('GET', '/api/wallet', undefined, seller.token)).data.balance;
  const free = await call('POST', '/api/listings', { ...MEDIA, title: 'كرسي', priceSar: 50, categoryId: 'furniture', location: riyadh }, seller.token);
  assert.equal(free.status, 201);
  assert.equal(free.data.charged, 0);
  await call('PUT', '/api/admin/app-config', { listingsPaid: true }, owner);

  await call('PUT', '/api/admin/config', { pricingRules: { nameChangeCostCoins: 50, chatMediaCostCoins: 5 } }, owner);
  const renamed = await call('PATCH', '/api/me/profile', { name: 'بائع جديد' }, seller.token);
  assert.equal(renamed.status, 200);
  const after = (await call('GET', '/api/wallet', undefined, seller.token)).data.balance;
  assert.equal(before - after, 50);
  // الاسم لا يتغير قبل موافقة الإدارة، والرفض يسترد الرسوم.
  const q = await call('GET', '/api/admin/name-requests', undefined, owner);
  const reqd = q.data.requests.find((r) => r.userId === seller.userId);
  assert.equal(reqd.name, 'بائع جديد');
  assert.equal((await call('POST', `/api/admin/users/${seller.userId}/name-request`, { approve: false, note: 'اسم غير لائق' }, owner)).status, 200);
  assert.equal((await call('GET', '/api/wallet', undefined, seller.token)).data.balance, before);
  await call('PATCH', '/api/me/profile', { name: 'بائع موثوق' }, seller.token);
  await call('POST', `/api/admin/users/${seller.userId}/name-request`, { approve: true }, owner);
  const prof = await call('GET', '/api/me/profile', undefined, seller.token);
  assert.equal(prof.data.profile.name, 'بائع موثوق');
  assert.equal(prof.data.profile.pendingName, undefined);
  const poor = await loginUser('+966555000009', 'فقير');
  await call('PATCH', '/api/me/profile', { name: 'فقير' }, poor.token);
  const sameName = await call('PATCH', '/api/me/profile', { name: 'فقير' }, poor.token);
  assert.equal(sameName.status, 200, 'same name is free');
  await call('PUT', '/api/admin/config', { pricingRules: { nameChangeCostCoins: 0, chatMediaCostCoins: 0 } }, owner);
});

test('reports: users report fake listings/users, admin hides and closes all related reports', async () => {
  const l = (await call('POST', '/api/listings', { ...MEDIA, title: 'آيفون رخيص جداً', priceSar: 100, categoryId: 'phones', location: riyadh }, seller.token)).data.listing;
  assert.equal((await call('POST', '/api/reports', { targetType: 'listing', targetId: l.id, reason: 'bad' }, buyer.token)).status, 400);
  const r1 = await call('POST', '/api/reports', { targetType: 'listing', targetId: l.id, reason: 'fake', details: 'سعر غير منطقي' }, buyer.token);
  assert.equal(r1.status, 201);
  assert.equal((await call('POST', '/api/reports', { targetType: 'listing', targetId: l.id, reason: 'scam' }, buyer.token)).data.code, 'ALREADY_REPORTED');
  const third = await loginUser('+966555000004', 'مبلّغ');
  await call('POST', '/api/reports', { targetType: 'listing', targetId: l.id, reason: 'scam' }, third.token);
  assert.equal((await call('POST', '/api/reports', { targetType: 'user', targetId: third.userId, reason: 'spam' }, third.token)).status, 400);

  const list = await call('GET', '/api/admin/reports', undefined, owner);
  const rep = list.data.reports.find((r) => r.targetId === l.id);
  assert.equal(rep.sameTarget, 2);
  assert.equal(rep.target.ownerPhone, '+966555000001');
  const done = await call('PATCH', `/api/admin/reports/${rep.id}`, { status: 'resolved', action: 'hide_listing' }, owner);
  assert.equal(done.status, 200);
  assert.equal((await call('GET', '/api/admin/reports', undefined, owner)).data.open, 0);
  const pub = await call('GET', `/api/listings/${l.id}`);
  assert.notEqual(pub.status, 200);
});

test('profile decoration store: buy with coins, equip, shown on the public profile, admin pricing', async () => {
  const cat = await call('GET', '/api/cosmetics', undefined, buyer.token);
  assert.ok(cat.data.items.some((i) => i.id === 'frame_royal'));
  const royal = cat.data.items.find((i) => i.id === 'frame_royal');
  const gold = cat.data.items.find((i) => i.id === 'frame_gold');
  assert.ok(royal.price > gold.price, 'more luxurious costs more');

  const poor = await loginUser('+966555000005', 'بدون رصيد');
  assert.equal((await call('POST', '/api/cosmetics/frame_royal/buy', {}, poor.token)).data.code, 'INSUFFICIENT_COINS');
  assert.equal((await call('POST', '/api/cosmetics/equip', { type: 'frame', id: 'frame_gold' }, poor.token)).data.code, 'NOT_OWNED');

  const bought = await call('POST', '/api/cosmetics/frame_gold/buy', {}, buyer.token);
  assert.equal(bought.status, 200);
  assert.equal(bought.data.equipped.frame, 'frame_gold');
  await call('POST', '/api/cosmetics/badge_crown/buy', {}, buyer.token);
  const pub = (await call('GET', `/api/users/${buyer.userId}`)).data.profile;
  assert.equal(pub.cosmetics.frame.id, 'frame_gold');
  assert.equal(pub.cosmetics.nameBadge.emoji, '👑');
  assert.equal((await call('POST', '/api/cosmetics/frame_gold/buy', {}, buyer.token)).data.code, 'ALREADY_OWNED');
  await call('POST', '/api/cosmetics/equip', { type: 'frame', id: null }, buyer.token);
  assert.equal((await call('GET', `/api/users/${buyer.userId}`)).data.profile.cosmetics.frame, undefined);

  const priced = await call('PUT', '/api/admin/cosmetics/frame_gold', { price: 999, imageUrl: 'https://evil.x/f.png' }, owner);
  assert.equal(priced.data.code, 'MEDIA_REQUIRED');
  const created = await call('PUT', '/api/admin/cosmetics/frame_legend', { type: 'frame', name: 'إطار أسطوري', price: 9000, rarity: 5, colors: ['#FF0000', '#FFD700'], effect: 'rainbow' }, owner);
  assert.equal(created.status, 200);
  const admin = await call('GET', '/api/admin/cosmetics', undefined, owner);
  assert.equal(admin.data.items.find((i) => i.id === 'frame_gold').sold, 1);
});

test('animated decorations: cover effects, per-type effects, and animated badges', async () => {
  const cat = await call('GET', '/api/cosmetics', undefined, buyer.token);
  const types = new Set(cat.data.items.map((i) => i.type));
  assert.ok(types.has('coverEffect'));
  assert.equal(cat.data.items.find((i) => i.id === 'frame_royal').effect, 'crown');
  assert.equal(cat.data.items.find((i) => i.id === 'badge_crown').effect, 'crown');
  assert.ok(cat.data.effectLabels.wings);
  // الأفخم أولاً.
  const frames = cat.data.items.filter((i) => i.type === 'frame');
  assert.ok(frames[0].rarity >= frames[frames.length - 1].rarity);

  // حركة لا تناسب النوع تُرفض بصمت إلى الافتراضي.
  const bad = await call('PUT', '/api/admin/cosmetics/cover_test', { type: 'coverEffect', name: 'تجربة', price: 10, colors: ['#FFFFFF'], effect: 'crown' }, owner);
  assert.equal(bad.status, 200);
  assert.equal(bad.data.item.effect, 'goldRain');
  const ok = await call('PUT', '/api/admin/cosmetics/frame_test', { type: 'frame', name: 'تجربة', price: 10, colors: ['#FFFFFF'], effect: 'wings' }, owner);
  assert.equal(ok.data.item.effect, 'wings');

  // تأثير الغلاف يظهر في الملف العام بعد الشراء.
  const rich = await loginUser('+966555000077', 'غني');
  await call('POST', '/api/admin/grants', { userId: rich.userId, coins: 5000, reason: 'test' }, owner);
  assert.equal((await call('POST', '/api/cosmetics/cover_snow/buy', {}, rich.token)).status, 200);
  const pub = (await call('GET', `/api/users/${rich.userId}`)).data.profile;
  assert.equal(pub.cosmetics.coverEffect.effect, 'snow');
});

test('decoration purchases persist after the store is reloaded from the database', async () => {
  const { store, applyLoadedStore } = require('../server');
  const snapshot = JSON.parse(JSON.stringify(store));
  // محاكاة إعادة تشغيل: نسخة القاعدة تحل محل الكائنات في الذاكرة.
  applyLoadedStore(snapshot);
  const rich = await loginUser('+966555000078', 'بعد التحميل');
  await call('POST', '/api/admin/grants', { userId: rich.userId, coins: 5000, reason: 'test' }, owner);
  assert.equal((await call('POST', '/api/cosmetics/cover_stars/buy', {}, rich.token)).status, 200);
  assert.ok(store.cosmetics.owned[rich.userId].includes('cover_stars'));
  assert.ok(store.badges.defs && Object.keys(store.badges.defs).length > 0);
});
