const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-comments-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'comments-test-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
delete process.env.TWILIO_ACCOUNT_SID;
delete process.env.ADMIN_API_KEY;

const { app } = require('../server');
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

const call = (method, p, body, headers = {}) =>
  fetch(base + p, {
    method,
    headers: { 'Content-Type': 'application/json', 'x-app-key': 'app-key', ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });

let adminToken;
let userToken;
let userId;

async function loginUser(phone) {
  const sent = await (await call('POST', '/api/auth/otp/send', { phone })).json();
  const v = await (await call('POST', '/api/auth/otp/verify', { phone, code: sent.devCode, name: 'سعد' })).json();
  return v;
}



const { store } = require('../server');

function addListing(id, ownerId) {
  store.listings[id] = {
    id,
    userId: ownerId,
    title: 'كنبة مستعملة',
    description: '',
    priceSar: 500,
    status: 'active',
    createdAt: new Date().toISOString(),
    bumpedAt: new Date().toISOString(),
    expiresAt: new Date(Date.now() + 86400000).toISOString(),
    images: [],
  };
}

test('comments: post, anonymous, like, reply, delete, owner modes, admin moderation', async () => {
  const seller = await loginUser('+966512300001');
  const buyer = await loginUser('+966512300002');
  const other = await loginUser('+966512300003');
  addListing('LC1', seller.userId);
  const as = (u) => ({ Authorization: `Bearer ${u.token}` });

  // الزائر يرى التعليقات ولا يعلّق.
  const guest = await (await call('GET', '/api/listings/LC1/comments')).json();
  assert.equal(guest.canComment, false);

  const c1 = await (await call('POST', '/api/listings/LC1/comments', { text: 'كم آخر سعر؟' }, as(buyer))).json();
  assert.equal(c1.comment.author.anonymous, false);
  assert.equal(c1.commentsCount, 1);
  const anon = await (await call('POST', '/api/listings/LC1/comments', { text: 'هل يوجد توصيل؟', anonymous: true }, as(other))).json();
  // الآخرون يرون «مستخدم مجهول» وصاحب التعليق يرى نفسه.
  const seen = await (await call('GET', '/api/listings/LC1/comments', undefined, as(buyer))).json();
  const a = seen.comments.find((c) => c.id === anon.comment.id);
  assert.equal(a.author.name, 'مستخدم مجهول');
  assert.equal(a.author.id, null);

  // إعجاب ورد من البائع.
  const like = await (await call('POST', `/api/comments/${c1.comment.id}/like`, {}, as(other))).json();
  assert.equal(like.likes, 1);
  const reply = await (await call('POST', '/api/listings/LC1/comments', { text: '450 آخر سعر', parentId: c1.comment.id }, as(seller))).json();
  assert.equal(reply.comment.bySeller, true);
  const thread = await (await call('GET', '/api/listings/LC1/comments', undefined, as(buyer))).json();
  assert.equal(thread.comments.find((c) => c.id === c1.comment.id).replies.length, 1);

  // البائع يقصر التعليق على المتابعين ثم يغلقه.
  assert.equal((await call('PATCH', '/api/listings/LC1/comments-settings', { mode: 'followers' }, as(buyer))).status, 403);
  await call('PATCH', '/api/listings/LC1/comments-settings', { mode: 'followers' }, as(seller));
  const blocked = await call('POST', '/api/listings/LC1/comments', { text: 'مرحبا' }, as(other));
  assert.equal((await blocked.json()).code, 'FOLLOWERS_ONLY');
  await call('POST', `/api/users/${seller.userId}/follow`, {}, as(other));
  assert.equal((await call('POST', '/api/listings/LC1/comments', { text: 'تابعتك' }, as(other))).status, 201);
  await call('PATCH', '/api/listings/LC1/comments-settings', { mode: 'off' }, as(seller));
  assert.equal((await (await call('POST', '/api/listings/LC1/comments', { text: 'x' }, as(buyer))).json()).code, 'COMMENTS_CLOSED');

  // البائع يحذف تعليقاً على إعلانه، وغيره لا يستطيع.
  assert.equal((await call('DELETE', `/api/comments/${anon.comment.id}`, undefined, as(buyer))).status, 403);
  assert.equal((await call('DELETE', `/api/comments/${anon.comment.id}`, undefined, as(seller))).status, 200);

  // الإدارة ترى الهوية الحقيقية وتخفي التعليق.
  const ol = await (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).json();
  const owner = { Authorization: `Bearer ${ol.token}` };
  const adm = await (await call('GET', '/api/admin/comments', undefined, owner)).json();
  assert.ok(adm.comments.length >= 3);
  assert.equal((await call('PATCH', `/api/admin/comments/${c1.comment.id}`, { hidden: true }, owner)).status, 200);
  const after = await (await call('GET', '/api/listings/LC1/comments')).json();
  assert.equal(after.comments.find((c) => c.id === c1.comment.id).text, 'تم إخفاء هذا التعليق من الإدارة');
  const pub = await (await call('GET', '/api/listings?limit=60')).json();
  void pub;
});

test('comments on an admin-hidden listing are visible to its owner only', async () => {
  const seller = await loginUser('+966512300011');
  const buyer = await loginUser('+966512300012');
  addListing('LC2', seller.userId);
  const as = (u) => ({ Authorization: `Bearer ${u.token}` });
  const c = await (await call('POST', '/api/listings/LC2/comments', { text: 'متوفر؟' }, as(buyer))).json();
  store.listings.LC2.status = 'hidden';
  assert.equal((await call('GET', '/api/listings/LC2/comments', undefined, as(buyer))).status, 404);
  assert.equal((await call('POST', '/api/listings/LC2/comments', { text: 'مرحبا' }, as(buyer))).status, 404);
  assert.equal((await call('POST', `/api/comments/${c.comment.id}/like`, {}, as(buyer))).status, 404);
  assert.equal((await call('GET', '/api/listings/LC2/comments', undefined, as(seller))).status, 200);
});

test('facebook-style posts: reactions on listings and comments, reply mentions, edit, pin, sorting', async () => {
  const seller = await loginUser('+966512300021');
  const a = await loginUser('+966512300022');
  const b = await loginUser('+966512300023');
  addListing('LC3', seller.userId);
  const as = (u) => ({ Authorization: `Bearer ${u.token}` });

  // تفاعل على الإعلان: نفس النوع يلغيه، ونوع آخر يغيّره.
  let r = await (await call('POST', '/api/listings/LC3/react', { type: 'love' }, as(a))).json();
  assert.equal(r.myReaction, 'love');
  assert.equal(r.reactions.total, 1);
  r = await (await call('POST', '/api/listings/LC3/react', { type: 'haha' }, as(b))).json();
  assert.equal(r.reactions.total, 2);
  assert.equal((await call('POST', '/api/listings/LC3/react', { type: 'bogus' }, as(b))).status, 400);
  r = await (await call('POST', '/api/listings/LC3/react', { type: 'haha' }, as(b))).json();
  assert.equal(r.myReaction, null);
  const pub = await (await call('GET', '/api/listings/LC3', undefined, as(a))).json();
  assert.equal(pub.listing.myReaction, 'love');
  assert.equal(pub.listing.reactions.counts.love, 1);

  // تعليقان، تفاعل يرفع الأول في «الأهم».
  const c1 = (await (await call('POST', '/api/listings/LC3/comments', { text: 'أول' }, as(a))).json()).comment;
  const c2 = (await (await call('POST', '/api/listings/LC3/comments', { text: 'ثاني' }, as(b))).json()).comment;
  await call('POST', `/api/comments/${c1.id}/react`, { type: 'wow' }, as(b));
  let top = await (await call('GET', '/api/listings/LC3/comments?sort=top', undefined, as(a))).json();
  assert.equal(top.comments[0].id, c1.id);
  assert.equal(top.comments[0].reactions.counts.wow, 1);
  const newest = await (await call('GET', '/api/listings/LC3/comments?sort=new', undefined, as(a))).json();
  assert.equal(newest.comments[0].id, c2.id);

  // الرد على رد: يوضع تحت التعليق الأصلي مع الإشارة لصاحبه.
  const rep1 = (await (await call('POST', '/api/listings/LC3/comments', { text: 'رد', parentId: c1.id }, as(seller))).json()).comment;
  const rep2 = (await (await call('POST', '/api/listings/LC3/comments', { text: 'رد على الرد', parentId: rep1.id }, as(b))).json()).comment;
  assert.equal(rep2.parentId, c1.id);
  assert.equal(rep2.replyTo.commentId, rep1.id);
  assert.ok(rep2.replyTo.name.length > 0);

  // التعديل لصاحبه فقط.
  assert.equal((await call('PATCH', `/api/comments/${c1.id}`, { text: 'معدّل' }, as(b))).status, 403);
  const ed = await (await call('PATCH', `/api/comments/${c1.id}`, { text: 'أول (معدّل)' }, as(a))).json();
  assert.equal(ed.comment.text, 'أول (معدّل)');
  assert.ok(ed.comment.editedAt);

  // التثبيت لصاحب الإعلان فقط، ويظهر أولاً.
  assert.equal((await call('POST', `/api/comments/${c2.id}/pin`, {}, as(a))).status, 403);
  assert.equal((await call('POST', `/api/comments/${rep1.id}/pin`, {}, as(seller))).status, 400);
  await call('POST', `/api/comments/${c2.id}/pin`, {}, as(seller));
  top = await (await call('GET', '/api/listings/LC3/comments?sort=top', undefined, as(a))).json();
  assert.equal(top.comments[0].id, c2.id);
  assert.equal(top.comments[0].pinned, true);
  await call('DELETE', `/api/comments/${c2.id}`, undefined, as(seller));
  assert.equal(store.listings.LC3.pinnedCommentId, null);

  // الإعجاب القديم ما زال يعمل.
  const like = await (await call('POST', `/api/comments/${c1.id}/like`, {}, as(seller))).json();
  assert.equal(like.likedByMe, true);
  assert.equal(like.myReaction, 'like');
});

test('friend requests: send, accept, status on profile, unfriend', async () => {
  const x = await loginUser('+966512300031');
  const y = await loginUser('+966512300032');
  const as = (u) => ({ Authorization: `Bearer ${u.token}` });
  let p = (await (await call('POST', `/api/users/${y.userId}/friend`, {}, as(x))).json()).profile;
  assert.equal(p.friendStatus, 'outgoing');
  const seenByY = (await (await call('GET', `/api/users/${x.userId}`, undefined, as(y))).json()).profile;
  assert.equal(seenByY.friendStatus, 'incoming');
  const reqs = await (await call('GET', '/api/me/friend-requests', undefined, as(y))).json();
  assert.equal(reqs.incoming.length, 1);
  p = (await (await call('POST', `/api/friend-requests/${reqs.incoming[0].id}/respond`, { accept: true }, as(y))).json()).profile;
  assert.equal(p.friendStatus, 'friends');
  const fl = await (await call('GET', '/api/me/friends', undefined, as(x))).json();
  assert.ok(fl.friends.some((f) => f.id === y.userId && f.isFriend));
  p = (await (await call('DELETE', `/api/users/${y.userId}/friend`, undefined, as(x))).json()).profile;
  assert.equal(p.friendStatus, 'none');
  assert.equal((await call('POST', `/api/users/${x.userId}/friend`, {}, as(x))).status, 400);
});
