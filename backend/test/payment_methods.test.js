'use strict';
// طرق الدفع لكل دولة، وشحن العملات بالتحويل بعد مراجعة الإدارة.
const test = require('node:test');
const assert = require('node:assert');
const S = require('./helpers').start('payment-methods');
const { call, store } = S;
const path = '/api/admin/control/content/paymentMethods';
const cash = { id: 'cash', label: 'نقداً', kind: 'cash', uses: ['orders', 'rides'] };
const bank = { label: 'بنكك', kind: 'transfer', uses: ['coins', 'rides'], account: '1234567', holder: 'حراج', currency: 'ج.س', rate: 160, note: 'أرسل صورة الإيصال' };
const receipt = `https://x.test/api/media/${'a'.repeat(32)}`;
const spot = { lat: 15.5, lng: 32.5, accuracy: 5, label: 'الخرطوم' };

test('الطرق لكل دولة: بصلاحيتها وتأكيد كلمة المرور، ولا يُنشر رقم الحساب', async () => {
  const base = (await call('GET', '/api/config')).data.control.paymentMethods;
  assert.deepEqual(base.map((m) => m.id), ['paypal', 'support', 'cash']);
  const owner = await S.owner();
  const sd = { 'x-admin-country': 'SD' };
  assert.equal((await call('PUT', path, { items: [cash, bank] }, await S.makeAdmin('pay1', ['payments.view']), sd)).status, 403);
  assert.equal((await call('PUT', path, { items: [cash, bank] }, S.aged(owner), sd)).status, 428);
  for (const bad of [[], [{ ...cash, uses: ['coins'] }], [{ ...bank, account: '' }], [{ ...bank, uses: [] }], [{ ...bank, rate: 0 }], [cash, cash], [{ label: 'PayPal', kind: 'paypal', uses: ['rides'] }], [{ ...bank, color: 'red' }]]) {
    assert.equal((await call('PUT', path, { items: bad }, owner, sd)).status, 400, JSON.stringify(bad));
  }
  const ok = await call('PUT', path, { items: [cash, bank] }, owner, sd);
  assert.equal(ok.status, 200, JSON.stringify(ok.data));
  const shown = (await call('GET', '/api/config?country=SD')).data.control.paymentMethods;
  assert.deepEqual(shown.map((m) => m.label), ['نقداً', 'بنكك']);
  assert.ok(!JSON.stringify(shown).includes('1234567'));
  assert.deepEqual((await call('GET', '/api/config')).data.control.paymentMethods.map((m) => m.id), ['paypal', 'support', 'cash'], 'السعودية كما هي');
});

test('شحن بالتحويل: السعر من الخادم، والعملات بعد القبول ومرة واحدة', async () => {
  const u = await S.loginUser('+249912345678');
  const balance = async () => (await call('GET', '/api/me/wallet', undefined, u.token)).data.balance ?? store.grants.filter((g) => g.userId === u.userId).reduce((n, g) => n + g.coins, 0);
  assert.equal((await call('GET', '/api/topups')).status, 401);
  const list = (await call('GET', '/api/topups', undefined, u.token)).data;
  const m = list.methods[0];
  assert.equal(m.account, '1234567');
  const coins = Number(Object.keys(store.packages)[0]);
  const sar = Number(store.packages[coins].sar || store.packages[coins].amount * 3.75);
  assert.equal(m.prices[coins], Math.ceil(sar * 160 * 100 - 1e-6) / 100);
  const body = { methodId: m.id, coins, reference: 'TRX-9001', receiptUrl: receipt, amount: 1, sar: 1 };
  assert.equal((await call('POST', '/api/topups', body)).status, 401);
  for (const bad of [{ methodId: 'cash' }, { coins: 3 }, { reference: '1' }, { receiptUrl: 'https://evil.test/x.png' }]) assert.equal((await call('POST', '/api/topups', { ...body, ...bad }, u.token)).status, 400, JSON.stringify(bad));
  const sent = await call('POST', '/api/topups', body, u.token);
  assert.equal(sent.status, 201, JSON.stringify(sent.data));
  assert.equal(sent.data.topup.amount, m.prices[coins]);
  const other = await S.loginUser('+249912345679');
  assert.equal((await call('POST', '/api/topups', { ...body, reference: 'trx 9001' }, other.token)).status, 409, 'الإيصال نفسه من حساب آخر');
  const before = await balance();
  const decide = (id, b, token) => call('POST', `/api/admin/topups/${id}/decide`, b, token);
  const { id } = sent.data.topup;
  assert.equal((await decide(id, { approve: true }, await S.makeAdmin('pay2', ['payments.view']))).status, 403);
  assert.equal((await decide(id, { approve: true }, await S.makeAdmin('pay3', ['payments.resolve'], { limits: { countries: ['SA'] } }))).status, 403);
  const boss = await S.makeAdmin('pay4', ['payments.resolve'], { limits: { countries: ['SD'] } });
  assert.equal((await call('GET', '/api/admin/topups', undefined, boss)).data.topups.length, 1);
  assert.equal((await decide(id, { approve: false }, boss)).status, 400, 'الرفض بسبب');
  assert.equal((await decide(id, { approve: true }, boss)).status, 200);
  assert.equal((await decide(id, { approve: true }, boss)).status, 409);
  assert.equal(await balance(), before + coins);
  const row = require('../db_schema').TABLES.topups.rows(store)[0];
  assert.ok(row.wallet_entry_id && row.method_id === `SD:${m.id}`);
  // المرفوض لا يضيف شيئاً ويُصحَّح برقمه.
  const second = (await call('POST', '/api/topups', { ...body, reference: 'TRX-9002' }, u.token)).data.topup;
  assert.equal((await decide(second.id, { approve: false, note: 'المبلغ ناقص' }, boss)).status, 200);
  assert.equal(await balance(), before + coins);
  assert.equal((await call('POST', '/api/topups', { ...body, reference: 'TRX-9002' }, u.token)).status, 201);
});

test('طريقة دفع المشوار من طرق دولة صاحبه، والنسخة القديمة نقداً', async () => {
  const u = await S.loginUser('+249912345680');
  const ride = (id, x) => call('POST', '/api/requests/shipping', { id, vehicle: 'sedan', service: 'ride', pickup: spot, dropoff: { ...spot, lat: 15.6 }, ...x }, u.token);
  const m = (await call('GET', '/api/topups', undefined, u.token)).data.methods[0];
  assert.deepEqual([(await ride('pr1', {})).data.request.paymentMethod, (await ride('pr2', { paymentMethod: m.id })).data.request.paymentLabel], ['cash', 'بنكك']);
  assert.equal((await ride('pr3', { paymentMethod: 'paypal' })).status, 400);
});

test('الشحن عبر الدعم الفني: طلب المستخدم في محادثته، والإضافة بصلاحيتها ومرة واحدة لكل إيصال', async () => {
  const u = await S.loginUser('+966501112233');
  const coins = Number(Object.keys(store.packages)[0]);
  assert.equal((await call('POST', '/api/support/topup', { coins })).status, 401);
  assert.equal((await call('POST', '/api/support/topup', { coins: 3 }, u.token)).status, 400);
  const asked = await call('POST', '/api/support/topup', { coins, sar: 1 }, u.token);
  assert.equal(asked.status, 201, JSON.stringify(asked.data));
  const t = asked.data.ticket;
  assert.deepEqual([t.want.coins, t.category, t.ref.kind], [coins, 'payment', 'coins']);
  assert.ok(t.want.sar > 1, 'السعر من الخادم');
  assert.equal((await call('POST', '/api/support/topup', { coins }, u.token)).data.ticket.id, t.id, 'المحادثة نفسها');
  const sd = await S.loginUser('+249912345670');
  const closed = await call('POST', '/api/support/topup', { coins }, sd.token);
  assert.equal(closed.status, 403, 'السودان خصص طرقه بلا شحن الدعم');

  const path2 = `/api/admin/support/${t.id}/topup`;
  const body = { coins, reference: 'RC-778' };
  assert.equal((await call('POST', path2, body, u.token)).status, 401);
  assert.equal((await call('POST', path2, body, await S.makeAdmin('sup1', ['support.chat', 'support.view']))).status, 403);
  assert.equal((await call('POST', path2, body, await S.makeAdmin('sup2', ['support.topup'], { limits: { countries: ['SD'] } }))).status, 403);
  assert.equal((await call('POST', path2, body, await S.makeAdmin('sup3', ['support.topup'], { limits: { support: ['listing'] } }))).status, 404, 'قسم دعم آخر');
  assert.equal((await call('POST', path2, body, await S.makeAdmin('sup4', ['support.topup'], { limits: { coinsPerGrant: 1 } }))).status, 429, 'حد المنح يسري');
  const agent = await S.makeAdmin('sup5', ['support.topup', 'support.view']);
  assert.equal((await call('POST', path2, body, S.aged(agent))).status, 428);
  assert.equal((await call('POST', path2, { ...body, reference: '1' }, agent)).status, 400);
  const sum = () => store.grants.filter((g) => g.userId === u.userId).reduce((n, g) => n + g.coins, 0);
  const before = sum();
  const done = await call('POST', path2, body, agent);
  assert.equal(done.status, 201, JSON.stringify(done.data));
  assert.equal(sum(), before + coins);
  assert.equal((await call('POST', path2, { ...body, reference: 'rc 778' }, agent)).status, 409, 'الإيصال نفسه');
  assert.equal(sum(), before + coins);
  assert.equal(store.support[t.id].want, undefined);
  const row = require('../db_schema').TABLES.topups.rows(store).find((r) => r.id === done.data.topup.id);
  assert.deepEqual([row.ticket_id, row.status, Boolean(row.wallet_entry_id)], [t.id, 'approved', true]);
});
