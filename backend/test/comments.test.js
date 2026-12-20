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
