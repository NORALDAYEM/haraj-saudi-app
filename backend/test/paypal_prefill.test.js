'use strict';
const test = require('node:test');
const assert = require('node:assert');

const sent = [];
const geo = [];
let rejectPayer = false;
const realFetch = global.fetch;
global.fetch = async (url, options) => {
  const u = String(url);
  if (u.includes('nominatim')) {
    geo.push(u);
    const uae = u.includes('lat=25.2');
    return new Response(JSON.stringify({ display_name: 'x', address: uae ? { city: 'Dubai', country_code: 'ae' }
      : { road: 'King Fahd Road', suburb: 'Al Olaya', city: 'Riyadh', state: 'Riyadh Region', postcode: '12214', country_code: 'sa' } }), { status: 200 });
  }
  if (!u.includes('paypal.com')) return realFetch(url, options);
  const json = (status, body) => new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
  if (u.endsWith('/v1/oauth2/token')) return json(200, { access_token: 'tok', expires_in: 3600 });
  const body = JSON.parse(options.body);
  // مع البطاقة أولاً تكون بيانات المشتري في payer، وإلا فداخل payment_source.
  const paypal = body.payment_source ? body.payment_source.paypal : { ...body.payer, experience_context: body.application_context };
  sent.push(paypal);
  if (rejectPayer && paypal.address) return json(422, { name: 'UNPROCESSABLE_ENTITY' });
  return json(201, { id: `PREFILL${sent.length}`, links: [{ rel: 'payer-action', href: 'https://www.sandbox.paypal.com/checkoutnow?token=X' }] });
};
const { call, raw, loginUser, store } = require('./helpers').start('prefill', {
  PAYPAL_MODE: 'sandbox', PAYPAL_CLIENT_ID: 'test-client', PAYPAL_CLIENT_SECRET: 'test-secret', PUBLIC_BASE_URL: 'https://example.test',
});
const { payerOf, locatePayer, localeOf } = require('../paypal_payer');

test('بيانات المشتري: الصالح منها فقط', () => {
  assert.deepEqual(payerOf({ name: 'سالم أحمد العلي', phone: '+966500000001', country: 'SA', city: 'جدة' }), {
    name: { given_name: 'سالم', surname: 'أحمد العلي' },
    address: { country_code: 'SA', admin_area_2: 'جدة' },
    phone: { phone_type: 'MOBILE', phone_number: { national_number: '500000001' } },
  });
  assert.deepEqual(payerOf({ name: 'سالم', phone: '+249900000001', country: 'SA' }), { address: { country_code: 'SA' } });
  assert.deepEqual(payerOf({ name: '', country: 'ZZ' }), {});
  assert.deepEqual(payerOf(null), {});
});

test('صفحة الدفع تُعبأ لصاحب الجلسة وحده', async () => {
  const a = await loginUser('+966558400061', 'سالم أحمد');
  const b = await loginUser('+966558400062', 'خالد علي');
  const order = async (userId, token) => {
    const r = await call('POST', '/api/paypal/create-order', { coins: 50, userId }, token);
    assert.equal(r.status, 200, JSON.stringify(r.data));
    return sent.at(-1);
  };
  const mine = await order(a.userId, a.token);
  assert.equal(mine.phone.phone_number.national_number, '558400061');
  assert.equal(mine.address.country_code, 'SA');
  assert.equal(mine.name.given_name, 'سالم');
  assert.equal(mine.experience_context.landing_page, 'BILLING');
  store.appConfig.paypalCardFirst = false;
  const usual = await order(a.userId, a.token);
  assert.equal(usual.experience_context.landing_page, 'NO_PREFERENCE');
  assert.equal(usual.name.given_name, 'سالم');
  store.appConfig.paypalCardFirst = true;
  // بلا دخول، أو بمعرّف مستخدم آخر: لا يُرسل شيء من بياناته.
  for (const p of [await order(a.userId), await order(a.userId, b.token)]) assert.deepEqual(Object.keys(p), ['experience_context']);

  // رفض PayPal لبيان لا يوقف الدفع.
  rejectPayer = true;
  const before = sent.length;
  const retried = await order(a.userId, a.token);
  assert.equal(sent.length, before + 2);
  assert.deepEqual(Object.keys(retried), ['experience_context']);
  rejectPayer = false;

  store.appConfig.paypalPrefill = false;
  assert.deepEqual(Object.keys(await order(a.userId, a.token)), ['experience_context']);
  store.appConfig.paypalPrefill = true;
});

test('دولة صفحة الدفع من رقم الجوال لا مصر', async () => {
  assert.equal(localeOf('KW'), 'ar_KW');
  assert.equal(localeOf('SD'), '');
  assert.equal(localeOf(null), '');
  const pageFor = async (phone) => {
    const u = await loginUser(phone, 'سالم أحمد');
    const r = await call('POST', '/api/paypal/create-order', { coins: 50, userId: u.userId }, u.token);
    const page = await raw(`/paypal/card?token=${r.data.orderId}`);
    return { locale: sent.at(-1).experience_context.locale, html: await page.text() };
  };
  const sa = await pageFor('+966558400064');
  assert.equal(sa.locale, 'ar-SA');
  assert.match(sa.html, /locale=ar_SA/);
  store.appConfig.paypalPrefill = false;
  const kw = await pageFor('+96551234567');
  store.appConfig.paypalPrefill = true;
  assert.equal(kw.locale, 'ar-KW');
  assert.match(kw.html, /locale=ar_KW/);
});

test('العنوان والرمز البريدي من موقع المشتري', async () => {
  const a = await loginUser('+966558400063', 'سالم أحمد');
  const order = async (location, token = a.token) => {
    const r = await call('POST', '/api/paypal/create-order', { coins: 50, userId: a.userId, location }, token);
    assert.equal(r.status, 200, JSON.stringify(r.data));
    return sent.at(-1).address;
  };
  const here = { lat: 24.711, lng: 46.674 };
  const full = { country_code: 'SA', address_line_1: 'King Fahd Road, Al Olaya', admin_area_2: 'Riyadh', admin_area_1: 'Riyadh Region', postal_code: '12214' };
  // بلا دخول: لا عنوان ولا حفظ.
  assert.equal(await order(here, null), undefined);
  assert.equal(geo.length, 0);
  assert.deepEqual(await order(here), full);
  assert.match(geo[0], /accept-language=en/);
  // محفوظ: يُعبأ لاحقاً بلا موقع جديد ولا طلب آخر للخرائط.
  assert.deepEqual(await order(undefined), full);
  assert.equal(geo.length, 1);
  // في دولة أخرى: تبقى دولة الحساب بلا مدينة لا تخصها.
  assert.deepEqual(await order({ lat: 25.2, lng: 55.27 }), { country_code: 'SA' });
  // موقع غير صالح لا يوقف الدفع.
  assert.deepEqual(await order({ lat: 999, lng: 'x' }), { country_code: 'SA' });
  // من لا يملك صلاحية المواقع لا يرى العنوان.
  const { adminUserRecord } = require('../admin');
  assert.equal(adminUserRecord({ role: 'custom', permissions: ['users.view'] }, store.users[a.userId]).payAddress, undefined);
  assert.ok(adminUserRecord({ role: 'owner' }, store.users[a.userId]).payAddress);
});

test('آخر موقع محفوظ يكفي، وتعذّر الخرائط لا يفشل الدفع', async () => {
  const u = { location: { lat: 24.7, lng: 46.6 } };
  assert.equal(await locatePayer(u, null, async () => { throw new Error('down'); }), false);
  assert.equal(await locatePayer(u, null, async () => ({ country: 'SA', city: 'Riyadh' })), true);
  assert.equal(u.payAddress.city, 'Riyadh');
  assert.equal(await locatePayer({}, null, async () => assert.fail('بلا موقع')), false);
});
