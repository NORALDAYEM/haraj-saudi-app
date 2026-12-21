const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-social-x-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'social-x-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY']) delete process.env[k];

const { app } = require('../server');
let server;
let base;
let owner;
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
before(async () => {
  await new Promise((r) => {
    server = app.listen(0, r);
  });
  base = `http://127.0.0.1:${server.address().port}`;
  owner = (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;
});
after(() => {
  server.close();
  fs.rmSync(tmpDir, { recursive: true, force: true });
});

test('direct chats between friends, pokes and gender mark', async () => {
  const a = await loginUser('+966558800001', 'أحمد');
  const b = await loginUser('+966558800002', 'سارة');
  // بدون علاقة: لا مراسلة خاصة.
  let r = await call('POST', '/api/chats/direct', { userId: b.userId }, a.token);
  assert.equal(r.status, 403);
  await call('POST', `/api/users/${b.userId}/follow`, {}, a.token);
  r = await call('POST', '/api/chats/direct', { userId: b.userId, text: 'مرحبا' }, a.token);
  assert.equal(r.status, 200);
  assert.equal(r.data.chat.direct, true);
  assert.equal(r.data.chat.listingActive, true);
  const id = r.data.chat.id;
  // نفس المحادثة من الطرفين، والطرف الآخر يرد.
  const again = await call('POST', '/api/chats/direct', { userId: a.userId }, b.token);
  assert.equal(again.data.chat.id, id);
  const reply = await call('POST', `/api/chats/${id}/messages`, { text: 'أهلاً' }, b.token);
  assert.equal(reply.status, 201);
  const msgs = (await call('GET', `/api/chats/${id}/messages`, undefined, a.token)).data.messages;
  assert.deepEqual(msgs.map((m) => m.text), ['مرحبا', 'أهلاً']);

  // النكز مرة كل 10 دقائق.
  assert.equal((await call('POST', `/api/users/${b.userId}/poke`, {}, a.token)).status, 200);
  assert.equal((await call('POST', `/api/users/${b.userId}/poke`, {}, a.token)).data.code, 'POKE_COOLDOWN');
  const notes = (await call('GET', '/api/notifications', undefined, b.token)).data;
  const list = notes.notifications || notes.items || [];
  assert.ok(list.some((n) => n.kind === 'poke'));

  // علامة الجنس.
  assert.equal((await call('PATCH', '/api/me/profile', { gender: 'female' }, b.token)).status, 200);
  assert.equal((await call('GET', `/api/users/${b.userId}`)).data.profile.gender, 'female');
  assert.equal((await call('PATCH', '/api/me/profile', { gender: 'x' }, b.token)).status, 400);
});

test('auth/me returns effective moderator permissions only', async () => {
  const m = await loginUser('+966558800003', 'مشرف');
  let me = (await call('GET', '/api/auth/me', undefined, m.token)).data;
  assert.deepEqual(me.user.permissions, []);
  await call('PUT', `/api/admin/users/${m.userId}/moderator`, { permissions: ['appearance.edit'], title: 'مصمم' }, owner);
  me = (await call('GET', '/api/auth/me', undefined, m.token)).data;
  assert.deepEqual(me.user.permissions, ['appearance.edit']);
});
