'use strict';
const test = require('node:test');
const assert = require('node:assert');

const sent = [];
let rejectPayer = false;
const realFetch = global.fetch;
global.fetch = async (url, options) => {
  const u = String(url);
  if (!u.includes('paypal.com')) return realFetch(url, options);
  const json = (status, body) => new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
  if (u.endsWith('/v1/oauth2/token')) return json(200, { access_token: 'tok', expires_in: 3600 });
  const paypal = JSON.parse(options.body).payment_source.paypal;
  sent.push(paypal);
  if (rejectPayer && paypal.address) return json(422, { name: 'UNPROCESSABLE_ENTITY' });
  return json(201, { id: `PRE${sent.length}`, links: [{ rel: 'payer-action', href: 'https://www.sandbox.paypal.com/checkoutnow?token=X' }] });
};
const { call, loginUser, store } = require('./helpers').start('prefill', {
  PAYPAL_MODE: 'sandbox', PAYPAL_CLIENT_ID: 'test-client', PAYPAL_CLIENT_SECRET: 'test-secret', PUBLIC_BASE_URL: 'https://example.test',
});
const { payerOf } = require('../paypal_payer');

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
  assert.equal(mine.experience_context.landing_page, 'GUEST_CHECKOUT');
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
