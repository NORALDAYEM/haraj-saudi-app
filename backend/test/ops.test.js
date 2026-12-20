const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-ops-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'ops-test-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY', 'PAYPAL_CLIENT_ID', 'PAYPAL_CLIENT_SECRET']) delete process.env[k];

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
const ownerLogin = async () => (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;

test('keys page: owner only, encrypted at rest, masked, drives providers', async () => {
  const owner = await ownerLogin();
  const support = await call('POST', '/api/admin/admins', { username: 'helper', password: 'helper123', role: 'support' }, owner);
  assert.ok([200, 201].includes(support.status));
  const helper = (await call('POST', '/api/admin/login', { username: 'helper', password: 'helper123' })).data.token;
  assert.equal((await call('GET', '/api/admin/keys', undefined, helper)).status, 403);

  const view = await call('GET', '/api/admin/keys', undefined, owner);
  assert.equal(view.status, 200);
  const ids = view.data.groups.flatMap((g) => g.keys.map((k) => k.id));
  for (const id of ['paypal.clientId', 'paypal.clientSecret', 'textbee.apiKey', 'twilio.authToken', 'server.publicBaseUrl']) assert.ok(ids.includes(id), id);
  assert.ok(view.data.groups.every((g) => g.keys.every((k) => k.help.length > 10)), 'every key explained');

  const bad = await call('PUT', '/api/admin/keys', { values: { 'twilio.accountSid': 'nope' } }, owner);
  assert.equal(bad.status, 400);
  const ro = await call('PUT', '/api/admin/keys', { values: { 'server.sessionSecret': 'x'.repeat(40) } }, owner);
  assert.equal(ro.status, 400);

  const secret = 'EFGHsecretValue1234567890abcdXYZ9';
  const ok = await call(
    'PUT',
    '/api/admin/keys',
    { values: { 'paypal.clientId': 'AclientIdValue1234567890abcdef', 'paypal.clientSecret': secret, 'textbee.apiKey': 'tbKey-1234567890' } },
    owner,
  );
  assert.equal(ok.status, 200);
  assert.equal(ok.data.paypalConfigured, true);
  assert.equal(ok.data.smsProvider, 'textbee');
  const sec = ok.data.groups.flatMap((g) => g.keys).find((k) => k.id === 'paypal.clientSecret');
  assert.equal(sec.value, '');
  assert.equal(sec.hint, '••••XYZ9');
  await new Promise((r) => setTimeout(r, 400));
  const raw = fs.readFileSync(process.env.DATA_FILE_PATH, 'utf8');
  assert.ok(!raw.includes(secret), 'secret is not stored in plain text');

  const health = await (await fetch(`${base}/health`)).json();
  assert.equal(health.smsProvider, 'textbee');
  await call('PUT', '/api/admin/keys', { values: { 'textbee.apiKey': '' } }, owner);
  assert.equal((await (await fetch(`${base}/health`)).json()).smsProvider, 'dev');
});

test('telemetry: installs, opens, online and admins', async () => {
  const owner = await ownerLogin();
  const u = await loginUser('+966552000001', 'زائر');
  const id1 = 'install-aaaaaaaaaaaaaaaa';
  const id2 = 'install-bbbbbbbbbbbbbbbb';
  assert.equal((await call('POST', '/api/telemetry', { installId: 'x' })).status, 400);
  await call('POST', '/api/telemetry', { installId: id1, event: 'open', platform: 'android' }, u.token);
  await call('POST', '/api/telemetry', { installId: id1, event: 'open', platform: 'android' }, u.token);
  await call('POST', '/api/telemetry', { installId: id1, event: 'heartbeat' }, u.token);
  await call('POST', '/api/telemetry', { installId: id2, event: 'open', platform: 'ios' });
  const s = await call('GET', '/api/admin/stats', undefined, owner);
  assert.equal(s.status, 200);
  assert.equal(s.data.installs.total, 2);
  assert.equal(s.data.installs.today, 2);
  assert.equal(s.data.opens.today, 3);
  assert.equal(s.data.active.now, 2);
  assert.equal(s.data.users.onlineNow, 1);
  assert.ok(s.data.admins.total >= 1);
  assert.ok(s.data.admins.onlineNow >= 1);
  assert.equal(s.data.platforms.android, 1);
  assert.equal(s.data.days.length, 14);
});

test('support chat: waits for an agent, agent sees the dossier, silent chat monitoring', async () => {
  const owner = await ownerLogin();
  await call('POST', '/api/admin/admins', { username: 'agent1', password: 'agent1234', role: 'support' }, owner);
  await call('POST', '/api/admin/admins', { username: 'fin', password: 'finance12', role: 'finance' }, owner);
  const agent = (await call('POST', '/api/admin/login', { username: 'agent1', password: 'agent1234' })).data.token;
  const fin = (await call('POST', '/api/admin/login', { username: 'fin', password: 'finance12' })).data.token;
  const u = await loginUser('+966552000002', 'عميل الشحن');

  assert.equal((await call('GET', '/api/support/ticket', undefined, u.token)).data.ticket, null);
  const t1 = await call('POST', '/api/support/ticket', { text: 'الشحنة ما وصلت' }, u.token);
  assert.equal(t1.status, 201);
  assert.equal(t1.data.ticket.status, 'waiting');
  const again = await call('POST', '/api/support/ticket', { text: 'متى تصل؟' }, u.token);
  assert.equal(again.data.ticket.id, t1.data.ticket.id, 'one active ticket per user');

  assert.equal((await call('GET', '/api/admin/support', undefined, fin)).status, 403);
  const list = await call('GET', '/api/admin/support?status=waiting', undefined, agent);
  assert.equal(list.data.tickets.length, 1);
  const id = list.data.tickets[0].id;
  const detail = await call('GET', `/api/admin/support/${id}`, undefined, agent);
  assert.equal(detail.data.dossier.user.phone, '+966552000002');
  assert.ok(Array.isArray(detail.data.dossier.pendingShipping));
  assert.equal(detail.data.dossier.user.pw, undefined);

  const claim = await call('POST', `/api/admin/support/${id}/claim`, {}, agent);
  assert.equal(claim.data.ticket.status, 'open');
  const reply = await call('POST', `/api/admin/support/${id}/messages`, { text: 'نتابع مع السائق الآن' }, agent);
  assert.equal(reply.status, 201);
  const mine = await call('GET', '/api/support/ticket', undefined, u.token);
  assert.equal(mine.data.ticket.status, 'open');
  assert.ok(mine.data.ticket.messages.some((m) => m.from === 'agent' && m.agentName));

  // مراقبة الدردشات: لا تُغيّر حالة القراءة.
  assert.equal((await call('GET', '/api/admin/chats', undefined, fin)).status, 403);
  const chats = await call('GET', '/api/admin/chats', undefined, agent);
  assert.equal(chats.status, 200);

  const closed = await call('POST', `/api/admin/support/${id}/close`, {}, agent);
  assert.equal(closed.data.ticket.status, 'closed');
  const after = (await call('GET', '/api/support/ticket', undefined, u.token)).data.ticket;
  assert.equal(after.status, 'closed', 'user still sees the closing message');
  const fresh = await call('POST', '/api/support/ticket', { text: 'مشكلة جديدة' }, u.token);
  assert.notEqual(fresh.data.ticket.id, id, 'a new message opens a new ticket');
  assert.equal(fresh.data.ticket.status, 'waiting');
});

test('after a restart that loads an older database, support and stats keep working', async () => {
  const { store, applyLoadedStore } = require('../server');
  // نسخة قديمة من القاعدة بلا أقسام الدعم والأجهزة والإحصائيات.
  const snapshot = JSON.parse(JSON.stringify(store));
  for (const k of ['support', 'devices', 'dailyStats', 'reports', 'partners']) delete snapshot[k];
  applyLoadedStore(snapshot);
  const login = await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' });
  const auth = login.data.token;
  assert.ok(auth, JSON.stringify(login.data));
  assert.equal((await call('GET', '/api/admin/support', undefined, auth)).status, 200);
  assert.equal((await call('GET', '/api/admin/stats', undefined, auth)).status, 200);
  assert.equal((await call('GET', '/api/admin/reports', undefined, auth)).status, 200);
  assert.equal((await call('GET', '/api/admin/partners', undefined, auth)).status, 200);
});

test('visitors without an account open and follow support tickets with a contact number', async () => {
  const cats = await call('GET', '/api/support/categories');
  assert.ok(cats.data.categories.fraud);
  const bad = await call('POST', '/api/support/guest', { phone: '12', category: 'fraud', text: 'إعلان مزيف' });
  assert.equal(bad.status, 400);
  const created = await call('POST', '/api/support/guest', { name: 'زائر', phone: '+966 55 000 1122', category: 'fraud', text: 'إعلان سيارة مزيف' });
  assert.equal(created.status, 201);
  const { token, ticket } = created.data;
  assert.ok(token && ticket.id);
  assert.equal(ticket.guest, true);
  // بدون الرمز لا يمكن قراءة التذكرة.
  assert.equal((await call('GET', `/api/support/guest/${ticket.id}?token=wrong`)).status, 404);
  const login = await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' });
  const auth = login.data.token;
  const list = await call('GET', '/api/admin/support', undefined, auth);
  const row = list.data.tickets.find((t) => t.id === ticket.id);
  assert.equal(row.phone, '+966550001122');
  assert.equal(row.categoryLabel, 'بلاغ احتيال أو مخالفة');
  assert.equal((await call('POST', `/api/admin/support/${ticket.id}/messages`, { text: 'نراجع البلاغ الآن' }, auth)).status, 201);
  const follow = await call('GET', `/api/support/guest/${ticket.id}?token=${token}`);
  assert.ok(follow.data.ticket.messages.some((m) => m.from === 'agent'));
  const reply = await call('POST', `/api/support/guest/${ticket.id}/messages`, { token, text: 'شكراً' });
  assert.equal(reply.status, 201);
});

test('support tickets get short unique numbers and visitors follow them by number + phone', async () => {
  const a = await call('POST', '/api/support/guest', { phone: '0551110001', category: 'payment', text: 'لم تصل العملات' });
  const b = await call('POST', '/api/support/guest', { phone: '0551110002', category: 'other', text: 'استفسار عام' });
  assert.ok(Number.isInteger(a.data.ticket.number));
  assert.equal(b.data.ticket.number, a.data.ticket.number + 1);
  const wrong = await call('POST', '/api/support/guest/lookup', { number: a.data.ticket.number, phone: '0551110002' });
  assert.equal(wrong.status, 404);
  const found = await call('POST', '/api/support/guest/lookup', { number: String(a.data.ticket.number), phone: '+966551110001' });
  assert.equal(found.status, 200);
  const follow = await call('GET', `/api/support/guest/${found.data.ticket.id}?token=${found.data.token}`);
  assert.equal(follow.status, 200);
});
