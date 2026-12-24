const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-accounts-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'accounts-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY']) delete process.env[k];

const { app, store, signToken, verifyToken } = require('../server');
let server;
let base;
let owner;
let helper;
const req = async (method, p, body, token, headers = {}) => {
  const res = await fetch(base + p, {
    method,
    headers: { 'Content-Type': 'application/json', 'x-app-key': 'app-key', ...(token ? { Authorization: `Bearer ${token}` } : {}), ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: res.status, data: await res.json().catch(() => ({})) };
};
/** جلسة إدارة سُجّل دخولها قبل ساعات: تحتاج تأكيد كلمة المرور. */
const aged = (token) => {
  const p = verifyToken(token);
  return signToken({ ...p, iat: Date.now() - 6 * 3600000, ...(p.authAt ? { authAt: Date.now() - 6 * 3600000 } : {}) });
};
const login = (phone, password) => req('POST', '/api/auth/login', { phone, country: 'SA', password });
const biz = (extra) => ({ phone: '0551112201', country: 'SA', type: 'merchant', businessName: 'متجر النور', city: 'جدة', ...extra });

before(async () => {
  await new Promise((r) => { server = app.listen(0, r); });
  base = `http://127.0.0.1:${server.address().port}`;
  owner = (await req('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;
  await req('POST', '/api/admin/admins', { username: 'helper1', password: 'H3lper!pass', name: 'مساعد', role: 'support' }, owner);
  helper = (await req('POST', '/api/admin/login', { username: 'helper1', password: 'H3lper!pass' })).data.token;
});
after(() => {
  server.close();
  fs.rmSync(tmpDir, { recursive: true, force: true });
});

test('business account: created approved with a generated password shown once', async () => {
  const url = '/api/admin/accounts/business';
  assert.equal((await req('POST', url, biz())).status, 401);
  assert.equal((await req('POST', url, biz(), helper)).status, 403);
  assert.equal((await req('POST', url, biz(), aged(owner))).status, 428, 'password confirmation is required');
  for (const b of [biz({ phone: '12' }), biz({ type: 'nope' }), biz({ type: '__proto__' }), biz({ password: '123' })]) {
    assert.equal((await req('POST', url, b, owner)).status, 400, JSON.stringify(b));
  }
  assert.equal(Object.keys(store.users).length, 0);
  const r = await req('POST', url, biz(), owner);
  assert.equal(r.status, 201, JSON.stringify(r.data));
  assert.match(r.data.password, /^[A-Za-z2-9]{10}$/);
  assert.equal(r.data.account.kind, 'business');
  assert.equal((await login('0551112201', r.data.password)).data.mustChangePassword, true);
  assert.equal((await login('0551112201', 'wrong-one')).status, 401);
  const saved = JSON.stringify(store);
  assert.ok(!saved.includes(r.data.password), 'never stored or logged in clear');
  assert.equal((await req('POST', url, biz(), owner)).status, 409);
  // السائق يحتاج لوحة.
  const d = await req('POST', url, biz({ phone: '0551112202', type: 'driver', businessName: 'أبو فهد', vehicle: { kind: 'dyna', plate: 'أ ب ج 123' }, password: 'my-pass-77' }), owner);
  assert.equal(d.data.account.kind, 'driver');
  assert.equal(d.data.password, 'my-pass-77');
  // الإدارة تتجاوز الخانات: الجوال والنوع يكفيان.
  const bare = await req('POST', url, { phone: '0551112209', country: 'SA', type: 'driver' }, owner);
  assert.equal(bare.status, 201, JSON.stringify(bare.data));
  assert.ok(store.partners[bare.data.userId].businessName.length >= 2);
});

test('existing customer is upgraded without touching the password', async () => {
  const phone = '0551112203';
  await req('POST', '/api/admin/accounts/business', biz({ phone, password: 'first-pass' }), owner);
  const id = Object.values(store.users).find((u) => u.phone === '+966551112203').userId;
  delete store.partners[id];
  const r = await req('POST', '/api/admin/accounts/business', biz({ phone, password: 'second-pass' }), owner);
  assert.equal(r.status, 201);
  assert.equal(r.data.newUser, false);
  assert.equal(r.data.password, '');
  assert.equal((await login(phone, 'first-pass')).status, 200);
});

test('new password for a user: signs out old sessions, needs its own permission', async () => {
  const u = Object.values(store.users).find((x) => x.phone === '+966551112202');
  const old = (await login('0551112202', 'my-pass-77')).data.token;
  const url = `/api/admin/users/${u.userId}/password`;
  assert.equal((await req('POST', url, {}, helper)).status, 403);
  assert.equal((await req('POST', url, {}, aged(owner))).status, 428);
  assert.equal((await req('POST', url, {}, old)).status, 401);
  assert.equal((await req('POST', '/api/admin/users/none/password', {}, owner)).status, 404);
  const r = await req('POST', url, {}, owner);
  assert.equal(r.status, 200);
  assert.equal((await login('0551112202', 'my-pass-77')).status, 401);
  assert.equal((await login('0551112202', r.data.password)).status, 200);
  assert.notEqual((await req('GET', '/api/me/blocks', undefined, old)).status, 200);
  assert.ok(!JSON.stringify(store).includes(r.data.password));
});

test('users list: account type, filters and counts', async () => {
  store.users.uC = { userId: 'uC', name: 'عميل', phone: '+966551112299', createdAt: new Date().toISOString() };
  store.users.uP = { userId: 'uP', name: 'مقدم', phone: '+966551112298', createdAt: new Date().toISOString() };
  store.partners.uP = { userId: 'uP', type: 'driver', status: 'pending', businessName: 'مقدم' };
  const all = (await req('GET', '/api/admin/users', undefined, owner)).data;
  assert.deepEqual(all.counts, { all: 6, customer: 2, driver: 2, business: 2, moderator: 0, pending: 1 });
  const names = async (t) => (await req('GET', `/api/admin/users?type=${t}`, undefined, owner)).data.users.map((u) => u.account.label);
  assert.deepEqual(await names('customer'), ['عميل', 'عميل']);
  assert.equal((await names('driver')).length, 2);
  assert.equal((await names('pending')).length, 1);
  assert.equal((await names('merchant')).length, 2);
  const d = (await req('GET', '/api/admin/users/uP/dossier', undefined, owner)).data;
  assert.equal(d.user.account.partnerStatus, 'pending');
});

test('countries: added by the admin, published, and can limit new sign ups', async () => {
  const url = '/api/admin/control/content/countries';
  assert.equal((await req('GET', url, undefined, helper)).status, 403);
  const page = (await req('GET', url, undefined, owner)).data;
  assert.equal(page.all.length, 245);
  assert.equal((await req('PUT', url, { items: [{ id: 'XX' }] }, owner)).status, 400);
  assert.equal((await req('PUT', url, { items: [{ id: 'SA' }, { id: 'SA' }] }, owner)).status, 400);
  const items = [{ id: 'SA' }, { id: 'TR', label: 'تركيا الجميلة', imageUrl: 'https://c.x/tr.png' }, { id: 'IQ', active: false }];
  assert.equal((await req('PUT', url, { items }, owner)).status, 200);
  const c = (await req('GET', '/api/config')).data.control.countries;
  assert.deepEqual(c.map((x) => [x.id, x.label, x.active]), [['SA', 'السعودية', true], ['TR', 'تركيا الجميلة', true], ['IQ', 'العراق', false]]);
  // مناطق دولة جديدة.
  assert.equal((await req('PUT', '/api/admin/geo/TR', { regions: { 'إسطنبول': { 'الفاتح': ['حي آق سراي'] } } }, owner)).status, 200);
  assert.deepEqual((await req('GET', '/api/geo?country=TR')).data.regions, { 'إسطنبول': { 'الفاتح': ['حي آق سراي'] } });
  assert.ok((await req('GET', '/api/admin/geo/TR', undefined, owner)).data.countries.includes('TR'));
  const send = (phone, country) => req('POST', '/api/auth/otp/send', { phone, country, purpose: 'register' });
  store.control.values['countries.onlyListed'] = true;
  const no = await send('01012345678', 'EG');
  assert.equal(no.status, 403);
  assert.equal(no.data.code, 'COUNTRY_CLOSED');
  assert.equal((await send('0551119988', 'SA')).status, 200);
  store.control.values['countries.onlyListed'] = false;
  assert.equal((await send('01012345678', 'EG')).status, 200);
});

test('user added by the admin: temporary password must be changed before the account works', async () => {
  const url = '/api/admin/accounts/user';
  const body = { phone: '0551112290', country: 'SA', name: 'نورة' };
  assert.equal((await req('POST', url, body)).status, 401);
  assert.equal((await req('POST', url, body, helper)).status, 403);
  assert.equal((await req('POST', url, body, aged(owner))).status, 428);
  assert.equal((await req('POST', url, { ...body, phone: '12' }, owner)).status, 400);
  assert.equal((await req('POST', url, { ...body, password: '123' }, owner)).status, 400);
  const r = await req('POST', url, body, owner);
  assert.equal(r.status, 201, JSON.stringify(r.data));
  assert.ok(!JSON.stringify(store).includes(r.data.password));
  assert.equal((await req('POST', url, body, owner)).data.code, 'USER_EXISTS');

  const s = (await login(body.phone, r.data.password)).data;
  assert.equal(s.mustChangePassword, true);
  assert.equal((await req('GET', '/api/auth/me', undefined, s.token)).data.user.mustChangePassword, true);
  for (const [m, p] of [['GET', '/api/me/blocks'], ['GET', '/api/requests/mine'], ['POST', '/api/me/phone']]) {
    const x = await req(m, p, m === 'POST' ? { phone: '0551112291', code: '1234' } : undefined, s.token);
    assert.equal(x.status, 403, p);
    assert.equal(x.data.code, 'PASSWORD_CHANGE_REQUIRED', p);
  }
  const set = (b) => req('POST', '/api/auth/password', b, s.token);
  assert.equal((await set({ password: 'my-own-pass' })).data.code, 'WRONG_PASSWORD', 'a stolen session is not enough');
  assert.equal((await set({ password: r.data.password, currentPassword: r.data.password })).data.code, 'SAME_PASSWORD');
  const done = await set({ password: 'my-own-pass', currentPassword: r.data.password });
  assert.equal(done.status, 200);
  assert.equal((await req('GET', '/api/me/blocks', undefined, done.data.token)).status, 200);
  assert.equal((await login(body.phone, 'my-own-pass')).data.mustChangePassword, false);
  assert.equal((await login(body.phone, r.data.password)).status, 401);
});

test('adding users follows its own permission, the admin countries, and the password-login switch', async () => {
  const make = async (username, extra) => {
    const r = await req('POST', '/api/admin/admins', { username, password: 'Add3r!pass', name: username, role: 'custom', permissions: ['users.create'], ...extra }, owner);
    assert.equal(r.status, 200, JSON.stringify(r.data));
    return (await req('POST', '/api/admin/login', { username, password: 'Add3r!pass' })).data.token;
  };
  const url = '/api/admin/accounts/user';
  const uae = await make('adder-ae', { limits: { countries: ['AE'] } });
  assert.equal((await req('POST', url, { phone: '0551112292', country: 'SA' }, uae)).status, 403);
  assert.equal((await req('POST', url, { phone: '+971501112292' }, uae)).status, 201);
  const any = await make('adder-all', {});
  const kinds = async (t) => (await req('GET', '/api/admin/accounts/options', undefined, t)).data.types.map((x) => x.id);
  assert.deepEqual(await kinds(any), ['customer'], 'business kinds need their own permission');
  assert.ok((await kinds(owner)).includes('driver') && (await kinds(owner)).includes('customer'));
  assert.equal((await req('POST', '/api/admin/accounts/business', biz({ phone: '0551112294' }), any)).status, 403);
  const r = await req('POST', url, { phone: '0551112293', country: 'SA', password: 'temp-pass-1' }, any);
  assert.equal(r.status, 201);
  const token = (await login('0551112293', 'temp-pass-1')).data.token;
  store.appConfig.passwordLogin = false;
  try {
    assert.equal((await req('GET', '/api/me/blocks', undefined, token)).status, 200, 'nobody is locked out when passwords are off');
  } finally {
    store.appConfig.passwordLogin = true;
  }
});

test('an added phone is read with the chosen country, and without one as a Saudi number', async () => {
  const add = async (phone, country) => (await req('POST', '/api/admin/accounts/user', { phone, country }, owner));
  assert.equal((await add('0551119901')).data.phone, '+966551119901');
  assert.equal((await add('0912345678', 'SD')).data.phone, '+249912345678');
  assert.equal((await add('249912345679', 'SA')).data.phone, '+249912345679');
  assert.equal((await add('01001234567', 'EG')).data.phone, '+201001234567');
  assert.equal((await add('123', 'SD')).data.code, 'INVALID_PHONE');
  const { countries } = (await req('GET', '/api/admin/accounts/options', undefined, owner)).data;
  assert.ok(countries.some((c) => c.iso === 'SD' && c.dial === '249'));
});
