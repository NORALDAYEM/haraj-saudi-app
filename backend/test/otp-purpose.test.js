const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-otp-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'test-secret';
process.env.OTP_DEV_MODE = 'true';
delete process.env.TWILIO_ACCOUNT_SID;

const realFetch = global.fetch;
const twilioCalls = [];
const textbeeCalls = [];
const infobipCalls = [];
global.fetch = async (url, options) => {
  const u = String(url);
  if (u.includes('infobip.test')) {
    infobipCalls.push({ url: u, headers: options.headers, body: JSON.parse(options.body) });
    const rejected = infobipCalls[infobipCalls.length - 1].body.messages[0].destinations[0].to === '966559999999';
    return new Response(
      JSON.stringify({
        messages: [
          {
            to: 'x',
            status: rejected
              ? { groupName: 'REJECTED', name: 'REJECTED_DESTINATION_NOT_REGISTERED' }
              : { groupName: 'PENDING', name: 'PENDING_ACCEPTED' },
          },
        ],
      }),
      { status: 200, headers: { 'Content-Type': 'application/json' } }
    );
  }
  if (u.includes('api.textbee.dev')) {
    textbeeCalls.push({ url: u, headers: options.headers, body: JSON.parse(options.body) });
    return new Response(JSON.stringify({ data: { success: true } }), {
      status: 201,
      headers: { 'Content-Type': 'application/json' },
    });
  }
  if (!u.includes('verify.twilio.com')) return realFetch(url, options);
  twilioCalls.push({ url: u, body: String(options.body) });
  const params = new URLSearchParams(String(options.body));
  const json = (status, body) =>
    new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
  if (u.endsWith('/Verifications')) return json(201, { status: 'pending' });
  if (u.endsWith('/VerificationCheck')) {
    return json(200, { status: params.get('Code') === '424242' ? 'approved' : 'pending' });
  }
  return json(404, {});
};

const { app, normalizePhone, verifyToken } = require('../server');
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

const post = (p, body) =>
  realFetch(base + p, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'x-app-key': 'app-key' },
    body: JSON.stringify(body),
  });


test('«مستخدم جديد» برقم مسجل يُرفض، و«نسيت كلمة المرور» برقم غير مسجل يُرفض', async () => {
  const first = await (await post('/api/auth/otp/send', { phone: '0551234567', country: 'SA', purpose: 'register' })).json();
  const v = await post('/api/auth/otp/verify', { phone: '0551234567', country: 'SA', code: first.devCode, name: 'سعد' });
  assert.equal(v.status, 200);
  const dup = await post('/api/auth/otp/send', { phone: '0551234567', country: 'SA', purpose: 'register' });
  assert.equal(dup.status, 409);
  assert.equal((await dup.json()).code, 'ACCOUNT_EXISTS');
  const unknown = await post('/api/auth/otp/send', { phone: '0559998877', country: 'SA', purpose: 'reset' });
  assert.equal(unknown.status, 404);
  assert.equal((await unknown.json()).code, 'ACCOUNT_NOT_FOUND');
  const fresh = await post('/api/auth/otp/send', { phone: '0559998877', country: 'SA', purpose: 'register' });
  assert.equal(fresh.status, 200);
});

test('تغيير رقم الجوال برمز يصل للرقم الجديد مع بقاء الحساب نفسه', async () => {
  const s1 = await (await post('/api/auth/otp/send', { phone: '0551112222', country: 'SA', purpose: 'register' })).json();
  const a = await (await post('/api/auth/otp/verify', { phone: '0551112222', country: 'SA', code: s1.devCode, name: 'أحمد' })).json();
  const authed = (p, body) =>
    realFetch(base + p, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-app-key': 'app-key', Authorization: `Bearer ${a.token}` },
      body: JSON.stringify(body),
    });
  // لا يمكن استخدام رقم حساب آخر.
  const used = await authed('/api/auth/otp/send', { phone: '0551234567', country: 'SA', purpose: 'change' });
  assert.equal(used.status, 409);
  const sent = await (await authed('/api/auth/otp/send', { phone: '0553334444', country: 'SA', purpose: 'change' })).json();
  const changed = await authed('/api/me/phone', { phone: '0553334444', country: 'SA', code: sent.devCode });
  const c = await changed.json();
  assert.equal(changed.status, 200, JSON.stringify(c));
  assert.equal(c.phone, '+966553334444');
  // الدخول بالرقم الجديد يفتح نفس الحساب.
  const s2 = await (await post('/api/auth/otp/send', { phone: '0553334444', country: 'SA' })).json();
  const again = await (await post('/api/auth/otp/verify', { phone: '0553334444', country: 'SA', code: s2.devCode })).json();
  assert.equal(again.userId, a.userId);
  assert.equal(again.name, 'أحمد');
  // الرقم القديم أصبح حراً لحساب جديد منفصل.
  const s3 = await (await post('/api/auth/otp/send', { phone: '0551112222', country: 'SA', purpose: 'register' })).json();
  assert.ok(s3.devCode, JSON.stringify(s3));
  const fresh = await (await post('/api/auth/otp/verify', { phone: '0551112222', country: 'SA', code: s3.devCode, name: 'جديد' })).json();
  assert.notEqual(fresh.userId, a.userId);
});
