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

test('phone numbers from many countries are normalized to E.164', () => {
  assert.equal(normalizePhone('0551234567', 'SA').e164, '+966551234567');
  assert.equal(normalizePhone('+20 100 123 4567').e164, '+201001234567');
  assert.equal(normalizePhone('07911 123456', 'GB').e164, '+447911123456');
  assert.equal(normalizePhone('(201) 555-0123', 'US').e164, '+12015550123');
  assert.equal(normalizePhone('12345', 'SA'), null);
  assert.equal(normalizePhone('0112345678', 'SA'), null); // خط أرضي لا يستقبل SMS
});

test('dev mode: send, wrong code, right code, token', async () => {
  const sent = await post('/api/auth/otp/send', { phone: '0551234567', country: 'SA' });
  const s = await sent.json();
  assert.equal(sent.status, 200);
  assert.equal(s.phone, '+966551234567');
  assert.equal(s.devMode, true);
  assert.match(s.devCode, /^\d{6}$/);

  const again = await post('/api/auth/otp/send', { phone: '+966551234567' });
  assert.equal(again.status, 429);
  assert.equal((await again.json()).code, 'OTP_COOLDOWN');

  const wrong = await post('/api/auth/otp/verify', {
    phone: '+966551234567',
    code: s.devCode === '000000' ? '111111' : '000000',
  });
  const w = await wrong.json();
  assert.equal(wrong.status, 400);
  assert.equal(w.code, 'OTP_INVALID');
  assert.equal(w.attemptsLeft, 4);

  const ok = await post('/api/auth/otp/verify', { phone: '0551234567', country: 'SA', code: s.devCode });
  const v = await ok.json();
  assert.equal(ok.status, 200);
  assert.equal(v.verified, true);
  assert.match(v.userId, /^u[0-9a-f]{20}$/);
  assert.equal(verifyToken(v.token).phone, '+966551234567');

  const me = await realFetch(base + '/api/auth/me', {
    headers: { 'x-app-key': 'app-key', Authorization: `Bearer ${v.token}` },
  });
  assert.equal(me.status, 200);
  assert.equal((await me.json()).user.phone, '+966551234567');

  const stored = JSON.parse(fs.readFileSync(process.env.DATA_FILE_PATH, 'utf8'));
  assert.ok(stored.users[v.userId]);
});

test('invalid phone is rejected', async () => {
  const res = await post('/api/auth/otp/send', { phone: 'abc', country: 'SA' });
  assert.equal(res.status, 400);
  assert.equal((await res.json()).code, 'INVALID_PHONE');
});

test('too many wrong attempts are blocked', async () => {
  const sent = await post('/api/auth/otp/send', { phone: '+201001234567' });
  const s = await sent.json();
  const bad = s.devCode === '999999' ? '888888' : '999999';
  for (let i = 0; i < 5; i++) {
    await post('/api/auth/otp/verify', { phone: '+201001234567', code: bad });
  }
  const blocked = await post('/api/auth/otp/verify', { phone: '+201001234567', code: s.devCode });
  assert.equal(blocked.status, 429);
  assert.equal((await blocked.json()).code, 'OTP_TOO_MANY_ATTEMPTS');
});

test('twilio provider is used when configured and never leaks a code', async () => {
  process.env.TWILIO_ACCOUNT_SID = 'AC1';
  process.env.TWILIO_AUTH_TOKEN = 'tok';
  process.env.TWILIO_VERIFY_SERVICE_SID = 'VA1';
  try {
    const sent = await post('/api/auth/otp/send', { phone: '07911 123456', country: 'GB' });
    const s = await sent.json();
    assert.equal(sent.status, 200);
    assert.equal(s.devCode, undefined);
    assert.equal(s.devMode, undefined);
    assert.ok(twilioCalls[0].body.includes('To=%2B447911123456'));

    const ok = await post('/api/auth/otp/verify', { phone: '+447911123456', code: '424242' });
    assert.equal(ok.status, 200);
    assert.equal((await ok.json()).verified, true);
  } finally {
    delete process.env.TWILIO_ACCOUNT_SID;
  }
});

test('verification is refused when no SMS provider is configured', async () => {
  process.env.OTP_DEV_MODE = 'false';
  try {
    const res = await post('/api/auth/otp/send', { phone: '+966551234568' });
    assert.equal(res.status, 503);
    assert.equal((await res.json()).code, 'SMS_NOT_CONFIGURED');
  } finally {
    process.env.OTP_DEV_MODE = 'true';
  }
});

test('textbee provider sends our own code from the Android gateway', async () => {
  process.env.TEXTBEE_API_KEY = 'tb-key';
  process.env.TEXTBEE_DEVICE_ID = 'dev1';
  try {
    const health = await realFetch(base + '/health');
    assert.equal((await health.json()).smsProvider, 'textbee');

    const sent = await post('/api/auth/otp/send', { phone: '+971501234567' });
    const s = await sent.json();
    assert.equal(sent.status, 200);
    assert.equal(s.devCode, undefined);
    const call = textbeeCalls[textbeeCalls.length - 1];
    assert.ok(call.url.endsWith('/devices/dev1/send-sms'));
    assert.equal(call.headers['x-api-key'], 'tb-key');
    assert.deepEqual(call.body.recipients, ['+971501234567']);
    const code = call.body.message.match(/\d{6}/)[0];

    const ok = await post('/api/auth/otp/verify', { phone: '+971501234567', code });
    assert.equal(ok.status, 200);
    assert.equal((await ok.json()).verified, true);
  } finally {
    delete process.env.TEXTBEE_API_KEY;
    delete process.env.TEXTBEE_DEVICE_ID;
  }
});

test('infobip provider sends our code and reports rejected numbers', async () => {
  process.env.INFOBIP_API_KEY = 'ib-key';
  process.env.INFOBIP_BASE_URL = 'abc123.infobip.test/';
  try {
    const health = await realFetch(base + '/health');
    assert.equal((await health.json()).smsProvider, 'infobip');

    const sent = await post('/api/auth/otp/send', { phone: '+96550012345' });
    assert.equal(sent.status, 200);
    const call = infobipCalls[infobipCalls.length - 1];
    assert.equal(call.url, 'https://abc123.infobip.test/sms/2/text/advanced');
    assert.equal(call.headers.Authorization, 'App ib-key');
    assert.equal(call.body.messages[0].destinations[0].to, '96550012345');
    assert.equal(call.body.messages[0].from, 'InfoSMS');
    const code = call.body.messages[0].text.match(/\d{6}/)[0];
    const ok = await post('/api/auth/otp/verify', { phone: '+96550012345', code });
    assert.equal(ok.status, 200);

    const rejected = await post('/api/auth/otp/send', { phone: '+966559999999' });
    assert.equal(rejected.status, 400);
    assert.equal((await rejected.json()).code, 'INVALID_PHONE');
  } finally {
    delete process.env.INFOBIP_API_KEY;
    delete process.env.INFOBIP_BASE_URL;
  }
});

