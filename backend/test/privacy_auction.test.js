const { test } = require('node:test');
const assert = require('node:assert/strict');

const T = require('./helpers').start('privacy');
const { call, loginUser, owner, makeAdmin, store } = T;
const user = (n) => loginUser(`+96655810${String(n).padStart(4, '0')}`, `مستخدم ${n}`);
const is = (r, status, code) => {
  assert.equal(r.status, status, JSON.stringify(r.data));
  if (code) assert.equal(r.data.code, code);
  return r.data;
};
const LOC = { lat: 24.7, lng: 46.6, city: 'الرياض', region: 'الرياض', district: 'العليا' };
const post = (token, extra = {}) =>
  call('POST', '/api/listings', { images: [1, 2, 3, 4].map((i) => `https://cdn.example.com/${i}.jpg`), videoUrl: 'https://cdn.example.com/v.mp4', title: 'كنب للبيع', description: 'وصف', priceSar: 100, categoryId: 'furniture', location: LOC, condition: 'مستعمل', ...extra }, token);
const set = async (changes) => is(await call('PUT', '/api/admin/control', { changes }, await owner()), 200);
const coins = (uid, n) => store.grants.push({ id: `t${Math.random()}`, type: 'ADMIN', userId: uid, coins: n, reason: 'اختبار', recordedAt: new Date().toISOString() });
const AUCTION = { isAuction: true, durationHours: 24, minIncrement: 10 };

test('privacy: closed follow, hidden lists and details are enforced by the server', async () => {
  const [a, b, c] = [await user(1), await user(2), await user(3)];
  is(await call('PATCH', '/api/me/profile', { bio: 'نبذتي', details: { occupation: 'مهندس', visible: true } }, a.token), 200);
  is(await call('POST', `/api/users/${a.userId}/follow`, {}, b.token), 200);
  is(await call('PATCH', '/api/me/profile', { privacy: { follow: 'nobody', followers: 'nobody', following: 'friends', details: 'followers', poke: 'nobody', friend: 'nobody', message: 'nobody' } }, a.token), 200);
  is(await call('POST', `/api/users/${a.userId}/follow`, {}, c.token), 403, 'PRIVACY');
  is(await call('POST', `/api/users/${a.userId}/friend`, {}, c.token), 403, 'PRIVACY');
  is(await call('POST', `/api/users/${a.userId}/poke`, {}, b.token), 403, 'PRIVACY');
  is(await call('GET', `/api/users/${a.userId}/followers`, undefined, b.token), 403, 'PRIVACY');
  is(await call('GET', `/api/users/${a.userId}/following`), 403, 'PRIVACY');
  is(await call('GET', `/api/users/${a.userId}/followers`, undefined, a.token), 200);
  is(await call('POST', '/api/chats/direct', { userId: a.userId, text: 'سلام' }, b.token), 403);
  const seen = async (t) => (await call('GET', `/api/users/${a.userId}`, undefined, t)).data;
  const [byFollower, byStranger, mine] = [await seen(b.token), await seen(c.token), await seen(a.token)].map((d) => d.profile || d.user);
  assert.equal(byFollower.can.details, true);
  assert.ok(byFollower.details);
  assert.equal(byStranger.can.details, false);
  assert.ok(!byStranger.details && !JSON.stringify(byStranger).includes('مهندس'));
  assert.ok(!byStranger.privacy && !byFollower.privacy);
  assert.equal(mine.privacy.follow, 'nobody');
  // إلغاء متابعة قائمة يبقى ممكناً، والقيم الغريبة تُرفض دون حفظ شيء.
  is(await call('POST', `/api/users/${a.userId}/follow`, {}, b.token), 200);
  is(await call('PATCH', '/api/me/profile', { bio: 'جديد', privacy: { follow: 'friends' } }, a.token), 400);
  is(await call('PATCH', '/api/me/profile', { privacy: { constructor: 'x' } }, a.token), 400);
  assert.equal(store.users[a.userId].bio, 'نبذتي');
});

test('privacy: the admin can force defaults, and edits it only with its own permission', async () => {
  const [a, b] = [await user(4), await user(5)];
  is(await call('PATCH', '/api/me/profile', { privacy: { follow: 'nobody' } }, a.token), 200);
  await set({ 'privacy.userControl': false });
  is(await call('POST', `/api/users/${a.userId}/follow`, {}, b.token), 200);
  is(await call('PATCH', '/api/me/profile', { privacy: { follow: 'nobody' } }, b.token), 403, 'FEATURE_DISABLED');
  await set({ 'privacy.userControl': true });
  const editor = await makeAdmin('biox', ['users.view', 'users.bio']);
  is(await call('PATCH', `/api/admin/users/${a.userId}/profile`, { bio: 'x', name: store.users[a.userId].name }, editor), 200);
  is(await call('PATCH', `/api/admin/users/${a.userId}/profile`, { name: 'اسم آخر' }, editor), 403);
  is(await call('PATCH', `/api/admin/users/${a.userId}/profile`, { privacy: { follow: 'everyone' } }, editor), 403);
  is(await call('PATCH', `/api/admin/users/${a.userId}/profile`, { privacy: { follow: 'everyone' } }, await owner()), 200);
  assert.equal(store.users[a.userId].privacy.follow, 'everyone');
});

test('read receipts: one check then two, and turning them off hides both ways', async () => {
  const [s, b] = [await user(6), await user(7)];
  const l = is(await post(s.token), 201).listing;
  const chat = (await call('POST', '/api/chats', { listingId: l.id, text: 'متوفر؟' }, b.token)).data;
  const id = (chat.chat || {}).id || chat.chatId;
  assert.ok(id, JSON.stringify(chat));
  const mineRead = async () => (await call('GET', `/api/chats/${id}/messages`, undefined, b.token)).data.messages.filter((m) => m.mine).map((m) => m.read);
  assert.deepEqual(await mineRead(), [false]);
  is(await call('GET', `/api/chats/${id}/messages`, undefined, s.token), 200);
  assert.deepEqual(await mineRead(), [true]);
  const row = (await call('GET', '/api/chats', undefined, b.token)).data.chats.find((x) => x.id === id);
  assert.equal(row.lastMessage.read, true);
  is(await call('PATCH', '/api/me/profile', { privacy: { readReceipts: false } }, s.token), 200);
  assert.deepEqual(await mineRead(), [false]);
  const sent = is(await call('POST', `/api/chats/${id}/messages`, { text: 'x' }, b.token), 201);
  assert.ok(!('readBy' in sent.message));
  // إعادة الإرسال بعد انقطاع الشبكة لا تكرر الرسالة، والمعرّف خاص بمرسله.
  const again = { text: 'مرة واحدة', clientId: 'retry-000001' };
  const first = is(await call('POST', `/api/chats/${id}/messages`, again, b.token), 201).message.id;
  assert.equal(is(await call('POST', `/api/chats/${id}/messages`, again, b.token), 200).message.id, first);
  assert.notEqual(is(await call('POST', `/api/chats/${id}/messages`, again, s.token), 201).message.id, first);
});

test('auction: top bidder on the card, names hidden by the seller or forced by the admin', async () => {
  const [s, b1, b2] = [await user(8), await user(9), await user(10)];
  const l = is(await post(s.token, AUCTION), 201).listing;
  is(await call('POST', `/api/listings/${l.id}/bids`, { amount: 100 }, b1.token), 200);
  is(await call('POST', `/api/listings/${l.id}/bids`, { amount: 150 }, b2.token), 200);
  const card = async (t) => (await call('GET', `/api/listings/${l.id}`, undefined, t)).data.listing.auction;
  assert.equal((await card()).topBidder.userId, b2.userId);
  let bids = is(await call('GET', `/api/listings/${l.id}/bids`), 200);
  assert.deepEqual([bids.bids[0].userId, bids.bidders, bids.hidden], [b2.userId, 2, false]);
  is(await call('PATCH', `/api/listings/${l.id}`, { hideBidders: true }, b1.token), 403);
  is(await call('PATCH', `/api/listings/${l.id}`, { hideBidders: true }, s.token), 200);
  bids = is(await call('GET', `/api/listings/${l.id}/bids`, undefined, b1.token), 200);
  assert.ok(!JSON.stringify(bids).includes(b2.userId) && !JSON.stringify(bids).includes('مستخدم 10'));
  assert.equal(bids.bids[1].userId, b1.userId, 'المزايد يرى نفسه');
  assert.deepEqual([(await card()).topBidder.name, (await card()).topBidder.userId], ['مزايد 2', '']);
  assert.equal((await card(s.token)).topBidder.userId, b2.userId);
  is(await call('GET', `/api/admin/listings/${l.id}/bids`, undefined, await makeAdmin('nobids', ['listings.view'])), 403);
  assert.equal(is(await call('GET', `/api/admin/listings/${l.id}/bids`, undefined, await makeAdmin('bids', ['auctions.bidders'])), 200).bids[0].userId, b2.userId);
  await set({ 'auction.bidderNames': 'show' });
  assert.equal((await card()).topBidder.userId, b2.userId);
  is(await call('PATCH', `/api/listings/${l.id}`, { hideBidders: true }, s.token), 403, 'FEATURE_DISABLED');
  await set({ 'auction.bidderNames': 'seller', 'auction.topBidder': false });
  assert.equal((await card()).topBidder, null);
  await set({ 'auction.topBidder': true });
});

test('feature days: free number inside the limits, priced by the server, old apps unchanged', async () => {
  const u = await user(11);
  const l = is(await post(u.token), 201).listing;
  coins(u.userId, 1000);
  const feature = (body) => call('POST', `/api/listings/${l.id}/feature`, body, u.token);
  const { featuredAdCostCoins: base, featuredDurationDays: span } = store.pricingRules;
  let r = is(await feature({}), 200);
  assert.deepEqual([r.charged, r.days], [base, span]);
  r = is(await feature({ featuredDays: 3, maxCost: 1000 }), 200);
  assert.deepEqual([r.charged, r.days], [Math.ceil((base * 3) / span), 3]);
  for (const d of [0, -1, 1.5, '5', 91, 1e9]) is(await feature({ featuredDays: d }), 400);
  await set({ 'feature.dayCostCoins': 9 });
  is(await feature({ featuredDays: 2, maxCost: 5 }), 409, 'PRICE_CHANGED');
  assert.equal(is(await feature({ featuredDays: 2, maxCost: 18 }), 200).charged, 18);
  await set({ 'feature.freeDays': false });
  assert.equal(is(await feature({ featuredDays: 2 }), 200).days, span);
  await set({ 'feature.freeDays': true, 'feature.dayCostCoins': 0 });
});

test('fine permissions: hide without restore, price without text, ban without unban, close without reply', async () => {
  const u = await user(12);
  const l = is(await post(u.token), 201).listing;
  const p = (t, body) => call('PATCH', `/api/admin/listings/${l.id}`, body, t);
  const hide = await makeAdmin('hide1', ['listings.manage']);
  is(await p(hide, { status: 'hidden', adminNote: 'مخالف' }), 200);
  assert.equal(store.listings[l.id].adminNote, 'مخالف');
  is(await p(hide, { status: 'active' }), 403);
  is(await p(await makeAdmin('show1', ['listings.restore']), { status: 'active' }), 200);
  const price = await makeAdmin('price1', ['listings.price']);
  is(await p(price, { priceSar: 250, title: l.title }), 200);
  is(await p(price, { title: 'عنوان آخر' }), 403);
  const ban = await makeAdmin('ban1', ['users.ban']);
  is(await call('POST', `/api/admin/users/${u.userId}/ban`, { banned: true, reason: 'x' }, ban), 200);
  is(await call('POST', `/api/admin/users/${u.userId}/ban`, { banned: false }, ban), 403);
  is(await call('POST', `/api/admin/users/${u.userId}/ban`, { banned: false }, await makeAdmin('unban1', ['users.unban'])), 200);
  store.kyc[u.userId] = { userId: u.userId, status: 'verified', idHash: 'z', maskedId: '*', documentUrl: '/api/media/secretdoc', submittedAt: new Date().toISOString() };
  const review = await makeAdmin('kyc1', ['kyc.review']);
  assert.ok(!JSON.stringify((await call('GET', '/api/admin/kyc?status=all', undefined, review)).data).includes('secretdoc'));
  is(await call('PATCH', `/api/admin/kyc/${u.userId}`, { status: 'rejected' }, review), 403);
  is(await call('PATCH', `/api/admin/kyc/${u.userId}`, { status: 'rejected' }, await makeAdmin('kyc2', ['kyc.revoke'])), 200);
});
