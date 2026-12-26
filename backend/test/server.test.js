const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

// إعداد بيئة اختبار معزولة قبل تحميل السيرفر
const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-backend-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.PAYPAL_CLIENT_ID = 'test-client';
process.env.PAYPAL_CLIENT_SECRET = 'test-secret';
process.env.PAYPAL_MODE = 'sandbox';
process.env.APP_API_KEY = 'app-key';
process.env.ADMIN_API_KEY = 'admin-key';
process.env.PUBLIC_BASE_URL = 'https://example.test';

const realFetch = global.fetch;
let paypalCaptureResponse = null;
let nextOrderId = 'ORDER123';
let nextOrderLinks = null;
let lastCreateBody = null;

// محاكاة PayPal: أي طلب لـ api-m.sandbox.paypal.com يرجع ردوداً ثابتة
global.fetch = async (url, options) => {
  const u = String(url);
  if (!u.includes('paypal.com')) return realFetch(url, options);
  const json = (status, body) =>
    new Response(JSON.stringify(body), {
      status,
      headers: { 'Content-Type': 'application/json' },
    });
  if (u.endsWith('/v1/oauth2/token')) {
    return json(200, { access_token: 'tok', expires_in: 3600 });
  }
  if (u.endsWith('/v2/checkout/orders')) {
    lastCreateBody = JSON.parse(options.body);
    return json(201, {
      id: nextOrderId,
      links: nextOrderLinks || [{ rel: 'approve', href: `https://www.sandbox.paypal.com/checkoutnow?token=${nextOrderId}` }],
    });
  }
  if (u.includes('/capture')) {
    return paypalCaptureResponse();
  }
  return json(404, {});
};

const { app, sanitizeUserId } = require('../server');
let server;
let base;

before(async () => {
  await new Promise((resolve) => {
    server = app.listen(0, resolve);
  });
  base = `http://127.0.0.1:${server.address().port}`;
});

after(() => {
  server.close();
  fs.rmSync(tmpDir, { recursive: true, force: true });
});

const call = (method, p, body, headers = {}) =>
  realFetch(base + p, {
    method,
    headers: { 'Content-Type': 'application/json', ...headers },
    body: body === undefined ? undefined : typeof body === 'string' ? body : JSON.stringify(body),
  });

const APP = { 'x-app-key': 'app-key' };

test('sanitizeUserId keeps dotted ids used by the app', () => {
  assert.equal(sanitizeUserId('10.24.0.1'), '10.24.0.1');
  assert.equal(sanitizeUserId('a b<c>'), 'abc');
  assert.equal(sanitizeUserId(''), 'anonymous');
});

test('health reports configuration', async () => {
  const res = await call('GET', '/health');
  const data = await res.json();
  assert.equal(res.status, 200);
  assert.equal(data.paypalConfigured, true);
  assert.equal(data.appKeyRequired, true);
});

test('config requires the app key', async () => {
  const res = await call('GET', '/api/config');
  assert.equal(res.status, 401);
  assert.equal((await res.json()).code, 'UNAUTHORIZED');
  const ok = await call('GET', '/api/config', undefined, APP);
  const data = await ok.json();
  assert.equal(ok.status, 200);
  assert.ok(data.packages['50']);
  assert.ok(data.pricingRules.adDurationDays > 0);
});

test('invalid JSON returns 400 with code', async () => {
  const res = await call('POST', '/api/paypal/create-order', '{bad', APP);
  assert.equal(res.status, 400);
  assert.equal((await res.json()).code, 'INVALID_JSON');
});

test('unknown route returns JSON 404', async () => {
  const res = await call('GET', '/nope');
  assert.equal(res.status, 404);
  assert.equal((await res.json()).code, 'NOT_FOUND');
});

test('invalid package is rejected with INVALID_PACKAGE', async () => {
  const res = await call('POST', '/api/paypal/create-order', { coins: 7, userId: 'u1' }, APP);
  assert.equal(res.status, 400);
  assert.equal((await res.json()).code, 'INVALID_PACKAGE');
});

test('custom coin amounts use the admin price and limits', async () => {
  const tooFew = await call('POST', '/api/paypal/create-order', { coins: 5, custom: true, userId: 'u9' }, APP);
  assert.equal(tooFew.status, 400);
  assert.equal((await tooFew.json()).code, 'INVALID_PACKAGE');
  const ok = await call('POST', '/api/paypal/create-order', { coins: 275, custom: true, userId: 'u9' }, APP);
  const o = await ok.json();
  assert.equal(ok.status, 200, JSON.stringify(o));
  assert.equal(o.coins, 275);
  // 275 × 0.38 ر.س = 104.50 ر.س ÷ 3.75 = 27.87 دولار لـ PayPal.
  assert.equal(o.amount, '27.87');
});

test('admin config validates and persists', async () => {
  const bad = await call('PUT', '/api/admin/config', { pricingRules: { adDurationDays: 0 } }, { 'x-admin-key': 'admin-key' });
  assert.equal(bad.status, 400);
  assert.equal((await bad.json()).code, 'INVALID_CONFIG');

  const res = await call(
    'PUT',
    '/api/admin/config',
    {
      packages: { 50: { coins: 50, amount: '5.00', currency: 'USD' }, 150: { coins: 150, amount: '13.00', currency: 'USD' } },
      pricingRules: { featuredAdCostCoins: 25 },
    },
    { 'x-admin-key': 'admin-key' }
  );
  assert.equal(res.status, 200);
  const stored = JSON.parse(fs.readFileSync(process.env.DATA_FILE_PATH, 'utf8'));
  assert.equal(stored.pricingRules.featuredAdCostCoins, 25);
  assert.deepEqual(Object.keys(stored.packages).sort(), ['150', '50']);
});

test('full order flow: create, not approved, capture, duplicate', async () => {
  const created = await call('POST', '/api/paypal/create-order', { coins: 50, userId: '10.24.0.1' }, APP);
  const order = await created.json();
  assert.equal(created.status, 200);
  assert.equal(order.orderId, 'ORDER123');
  assert.equal(order.userId, '10.24.0.1');

  paypalCaptureResponse = () =>
    new Response(JSON.stringify({ name: 'UNPROCESSABLE_ENTITY', details: [{ issue: 'ORDER_NOT_APPROVED' }] }), {
      status: 422,
      headers: { 'Content-Type': 'application/json' },
    });
  const notApproved = await call('POST', '/api/paypal/capture-order', { orderId: 'ORDER123' }, APP);
  assert.equal(notApproved.status, 400);
  assert.equal((await notApproved.json()).code, 'ORDER_NOT_APPROVED');

  paypalCaptureResponse = () =>
    new Response(
      JSON.stringify({
        status: 'COMPLETED',
        purchase_units: [
          {
            payments: {
              captures: [
                {
                  id: 'CAP1',
                  status: 'COMPLETED',
                  custom_id: 'coins_50|user_10.24.0.1',
                  amount: { value: '5.00', currency_code: 'USD' },
                },
              ],
            },
          },
        ],
      }),
      { status: 201, headers: { 'Content-Type': 'application/json' } }
    );
  const captured = await call('POST', '/api/paypal/capture-order', { orderId: 'ORDER123' }, APP);
  const capData = await captured.json();
  assert.equal(captured.status, 200);
  assert.equal(capData.status, 'COMPLETED');
  assert.equal(capData.coins, 50);

  const again = await call('POST', '/api/paypal/capture-order', { orderId: 'ORDER123' }, APP);
  assert.equal(again.status, 409);
  assert.equal((await again.json()).code, 'ALREADY_CAPTURED');
});

test('card-first checkout and automatic crediting on return without pressing confirm', async () => {
  nextOrderId = 'ORDER456';
  nextOrderLinks = [{ rel: 'payer-action', href: 'https://www.sandbox.paypal.com/checkoutnow?token=ORDER456' }];
  const created = await call('POST', '/api/paypal/create-order', { coins: 50, userId: 'u77' }, APP);
  const order = await created.json();
  assert.equal(created.status, 200, JSON.stringify(order));
  // صفحة البطاقة في الخادم، ومنها إلى صفحة PayPal المعتادة إن لم تُتح البطاقة.
  assert.equal(order.approveUrl, 'https://example.test/paypal/card?token=ORDER456');
  assert.equal(lastCreateBody.application_context.landing_page, 'BILLING');
  const page = await call('GET', '/paypal/card?token=ORDER456');
  const card = await page.text();
  assert.equal(page.status, 200);
  assert.ok(card.includes('https://www.sandbox.paypal.com/checkoutnow?token=ORDER456') && card.includes('FUNDING.CARD'));
  assert.ok(!card.includes(process.env.PAYPAL_CLIENT_SECRET));
  const nonce = /<script nonce="([^"]+)"/.exec(card)[1];
  assert.ok(page.headers.get('content-security-policy').includes(`'nonce-${nonce}'`));
  // طلب غير معروف لا يعرض صفحة دفع.
  assert.ok(!(await (await call('GET', '/paypal/card?token=NOPE12345')).text()).includes('FUNDING.CARD'));
  assert.equal(lastCreateBody.application_context.return_url, 'https://example.test/paypal/return');

  let st = await (await call('GET', '/api/paypal/order-status/ORDER456', undefined, APP)).json();
  assert.equal(st.status, 'CREATED');

  paypalCaptureResponse = () =>
    new Response(
      JSON.stringify({
        status: 'COMPLETED',
        purchase_units: [
          { payments: { captures: [{ id: 'CAP2', status: 'COMPLETED', custom_id: 'coins_50|user_u77', amount: { value: '5.00', currency_code: 'USD' } }] } },
        ],
      }),
      { status: 201, headers: { 'Content-Type': 'application/json' } },
    );
  // بعد الدفع يعيد PayPal المشتري لصفحة العودة، فيُؤكَّد الطلب وتُضاف العملات فوراً.
  const ret = await call('GET', '/paypal/return?token=ORDER456&PayerID=X');
  const html = await ret.text();
  assert.equal(ret.status, 200);
  assert.ok(html.includes('تم الدفع بنجاح'), html);
  // دُفع: لا تُفتح صفحة البطاقة مرة ثانية.
  assert.ok(!(await (await call('GET', '/paypal/card?token=ORDER456')).text()).includes('FUNDING.CARD'));
  st = await (await call('GET', '/api/paypal/order-status/ORDER456', undefined, APP)).json();
  assert.equal(st.status, 'COMPLETED');
  assert.equal(st.coins, 50);
  // التطبيق إن طلب التأكيد لاحقاً لا تُضاف العملات مرتين.
  const again = await call('POST', '/api/paypal/capture-order', { orderId: 'ORDER456' }, APP);
  assert.equal(again.status, 409);
  assert.equal((await call('GET', '/api/paypal/order-status/NOPE1', undefined, APP)).status, 404);
  // على أندرويد: تحويل مباشر يفتح التطبيق.
  const android = await realFetch(`${base}/paypal/result?token=ORDER456`, { headers: { 'User-Agent': 'Mozilla/5.0 (Linux; Android 14)' } });
  assert.equal(android.status, 200);
  const back = await realFetch(`${base}/paypal/return?token=ORDER456`, { redirect: 'manual', headers: { 'User-Agent': 'Mozilla/5.0 (Linux; Android 14)' } });
  assert.equal(back.status, 302);
  assert.match(back.headers.get('location'), /^intent:\/\/paypal\/return\?status=success&token=ORDER456#Intent;scheme=harajsaudi;package=sa\.haraj\.haraj_saudi_app;/);
  nextOrderId = 'ORDER123';
  nextOrderLinks = null;
});

test('declined card shows the reason in Arabic; cancelled payments are reported', async () => {
  nextOrderId = 'ORDER789';
  await call('POST', '/api/paypal/create-order', { coins: 50, userId: 'u78' }, APP);
  paypalCaptureResponse = () =>
    new Response(
      JSON.stringify({
        status: 'COMPLETED',
        purchase_units: [
          {
            payments: {
              captures: [
                { id: 'CAP3', status: 'DECLINED', processor_response: { response_code: '5120' }, amount: { value: '5.00', currency_code: 'USD' } },
              ],
            },
          },
        ],
      }),
      { status: 201, headers: { 'Content-Type': 'application/json' } },
    );
  const r = await call('POST', '/api/paypal/capture-order', { orderId: 'ORDER789' }, APP);
  const d = await r.json();
  assert.equal(r.status, 402);
  assert.equal(d.code, 'PAYMENT_DECLINED');
  assert.match(d.reason, /رصيد البطاقة غير كافٍ/);
  const st = await (await call('GET', '/api/paypal/order-status/ORDER789', undefined, APP)).json();
  assert.equal(st.status, 'DECLINED');
  assert.match(st.reason, /غير كافٍ/);
  const page = await (await call('GET', '/paypal/result?token=ORDER789&reason=<script>')).text();
  assert.ok(page.includes('رصيد البطاقة غير كافٍ'));
  assert.ok(!page.includes('<script>'));

  nextOrderId = 'ORDER790';
  await call('POST', '/api/paypal/create-order', { coins: 50, userId: 'u79' }, APP);
  const cancel = await call('GET', '/paypal/cancel?token=ORDER790');
  assert.ok((await cancel.text()).includes('أُلغيت عملية الدفع'));
  const cs = await (await call('GET', '/api/paypal/order-status/ORDER790', undefined, APP)).json();
  assert.equal(cs.status, 'CANCELLED');
  nextOrderId = 'ORDER123';
});

test('malformed order id is rejected', async () => {
  const res = await call('POST', '/api/paypal/capture-order', { orderId: '../../x' }, APP);
  assert.equal(res.status, 400);
  assert.equal((await res.json()).code, 'INVALID_ORDER_ID');
});
