'use strict';
// الجداول المترابطة والمحفظة: الترابط، ومنع الخصم المكرر، والاسترداد، والصلاحيات، والجداول الخاصة.
const test = require('node:test');
const assert = require('node:assert/strict');
const { start } = require('./helpers');

const t = start('database');
const { store, call, owner, makeAdmin, database, adminApi, control } = t;
const wallet = adminApi.wallet;
const loginUser = async (...a) => { const r = await t.loginUser(...a); return { userId: r.userId, token: r.sessionToken || r.token }; };
const ad = (over = {}) => ({ title: 'كنب للبيع', description: 'نظيف', priceSar: 300, categoryId: 'furniture', condition: 'مستعمل', location: { lat: 24.71, lng: 46.67, city: 'الرياض' }, images: [1, 2, 3, 4].map((n) => `https://c.x/${n}.jpg`), videoUrl: 'https://c.x/v.mp4', ...over });
const give = (uid, coins) => wallet.add({ type: 'ADMIN_GRANT', source: 'admin', userId: uid, coins, reason: 'اختبار' });
const D = '/api/admin/database';

test('كل حركة تحفظ الرصيد قبلها وبعدها، والرصيد يطابق مجموع الحركات', async () => {
  const u = await loginUser('+966551110001');
  const id = u.userId;
  const first = wallet.ledgerFor(id).balance;
  give(id, 200);
  const r = await call('POST', '/api/listings', ad(), u.token);
  assert.equal(r.status, 201, JSON.stringify(r.data));
  const last = store.grants[store.grants.length - 1];
  assert.equal(last.type, 'SPEND');
  assert.equal(last.section, 'listings');
  assert.equal(last.ref, r.data.listing.id);
  assert.equal(last.balanceBefore, first + 200);
  assert.equal(last.balanceAfter, r.data.balance);
  assert.deepEqual(wallet.verify().filter((x) => x.userId === id), []);
  assert.equal(wallet.spend(id, 1e6, 'أكثر من الرصيد'), null);
  const w = await call('GET', '/api/wallet', undefined, u.token);
  assert.equal(w.data.balance, r.data.balance);
  const tx = w.data.transactions[w.data.transactions.length - 1];
  assert.equal(tx.balanceAfter, r.data.balance);
  assert.ok(tx.recordedAt && tx.coins > 0);
  assert.ok(!('by' in tx));
});

test('ضغطتان على الزر تخصمان مرة واحدة وتنشران إعلاناً واحداً', async () => {
  const u = await loginUser('+966551110002');
  give(u.userId, 500);
  const before = wallet.ledgerFor(u.userId).balance;
  const [a, b] = await Promise.all([1, 2].map(() => call('POST', '/api/listings', ad({ title: 'طاولة خشب' }), u.token)));
  assert.equal(a.status, 201);
  assert.equal(b.data.listing.id, a.data.listing.id);
  assert.equal(Object.values(store.listings).filter((l) => l.title === 'طاولة خشب').length, 1);
  assert.equal(before - wallet.ledgerFor(u.userId).balance, a.data.charged);
  const other = await loginUser('+966551110003');
  give(other.userId, 500);
  const c = await call('POST', '/api/listings', ad({ title: 'طاولة خشب' }), other.token);
  assert.notEqual(c.data.listing.id, a.data.listing.id);
});

test('الدفعة نفسها لا تُضاف مرتين ولو وصل إشعارها من طريقين', () => {
  const e = { type: 'CREDIT', source: 'webhook', orderId: 'OLD1', userId: 'u-old', coins: 40, recordedAt: '2026-01-01T00:00:00Z' };
  store.grants.push(e);
  assert.equal(wallet.add({ key: 'CREDIT:OLD1', type: 'CREDIT', orderId: 'OLD1', userId: 'u-old', coins: 40 }), e);
  assert.equal(wallet.ledgerFor('u-old').balance, 40);
  store.grants.pop();
});

test('إلغاء العميل يعيد عمولة القبول للسائق مرة واحدة', async () => {
  const customer = await loginUser('+966551110004');
  const driver = await loginUser('+966551110005');
  const did = driver.userId;
  give(did, 100);
  store.partners[did] = { userId: did, type: 'driver', status: 'approved', businessName: 'أبو سعد', vehicle: { kind: 'dyna', plate: '1' } };
  const make = (id) => (store.shippingRequests[id] = { id, kind: 'shipping', userId: customer.userId, driverId: did, status: 'assigned', itemTitle: 'كنب', createdAt: new Date().toISOString() });
  make('S1');
  const start0 = wallet.ledgerFor(did).balance;
  wallet.spend(did, 10, 'عمولة قبول طلب شحن S1', 'S1', 'rides');
  assert.equal((await call('POST', '/api/requests/shipping/S1/cancel', { reason: 'غيرت رأيي' }, customer.token)).status, 200);
  assert.equal(wallet.ledgerFor(did).balance, start0);
  assert.equal((await call('POST', '/api/requests/shipping/S1/cancel', {}, customer.token)).status, 409);
  assert.equal(wallet.ledgerFor(did).balance, start0);
  // نقل الطلب من الإدارة يعيدها أيضاً، والإيقاف من مركز التحكم يمنعها.
  make('S2');
  wallet.spend(did, 10, 'عمولة قبول طلب شحن S2', 'S2', 'rides');
  assert.equal((await call('PATCH', '/api/admin/requests/shipping/S2', { driverId: null }, await owner())).status, 200);
  assert.equal(wallet.ledgerFor(did).balance, start0);
  await call('PUT', '/api/admin/control', { changes: { 'wallet.refundAcceptFee': false } }, await owner());
  if (control.get('wallet.refundAcceptFee') === false) {
    make('S3');
    wallet.spend(did, 10, 'عمولة قبول طلب شحن S3', 'S3', 'rides');
    await call('POST', '/api/requests/shipping/S3/cancel', {}, customer.token);
    assert.equal(wallet.ledgerFor(did).balance, start0 - 10);
  } else assert.fail('لم يُحفظ الإعداد');
});

test('تغيير نوع حساب الأعمال قبل المراجعة لا يُدفع مرتين', async () => {
  const u = await loginUser('+966551110006');
  const id = u.userId;
  give(id, 1000);
  store.appConfig.partnerUpgradeCostCoins = 50;
  const before = wallet.ledgerFor(id).balance;
  const apply = (type) => call('POST', '/api/partner/apply', { type, businessName: 'متجر الاختبار', city: 'جدة', docs: { commercial: 'https://c.x/a.jpg', ownerId: 'https://c.x/b.jpg' } }, u.token);
  store.partners[id] = { userId: id, type: 'merchant', status: 'pending', feePaid: 50, businessName: 'متجر' };
  wallet.spend(id, 50, 'ترقية الحساب: تاجر', id, 'partners');
  await apply('hotel');
  assert.equal(before - wallet.ledgerFor(id).balance, 50);
  const r = await call('PATCH', `/api/admin/partners/${id}`, { status: 'rejected', note: 'ناقص' }, await owner());
  assert.equal(r.status, 200);
  assert.equal(wallet.ledgerFor(id).balance, before);
  store.appConfig.partnerUpgradeCostCoins = 0;
});

test('كشف الحساب والاسترداد: صلاحية، وتأكيد كلمة المرور، ومرة واحدة', async () => {
  const u = await loginUser('+966551110007');
  const id = u.userId;
  give(id, 100);
  const paid = wallet.spend(id, 30, 'تمييز إعلان', 'L-x', 'listings');
  const viewer = await makeAdmin('w_view', ['payments.view']);
  const none = await makeAdmin('w_none', ['listings.view']);
  assert.equal((await call('GET', `/api/admin/wallets/${id}`)).status, 401);
  assert.equal((await call('GET', `/api/admin/wallets/${id}`, undefined, u.token)).status, 401);
  assert.equal((await call('GET', `/api/admin/wallets/${id}`, undefined, none)).status, 403);
  const s = await call('GET', `/api/admin/wallets/${id}?section=listings`, undefined, viewer);
  assert.equal(s.data.items[0].id, paid.id);
  assert.equal(s.data.items[0].refundable, true);
  assert.equal(s.data.spentBySection.listings, 30);
  const body = { entryId: paid.id, reason: 'خصم بالخطأ' };
  assert.equal((await call('POST', `/api/admin/wallets/${id}/refund`, body, viewer)).status, 403);
  const refunder = await makeAdmin('w_refund', ['coins.refund']);
  assert.equal((await call('POST', `/api/admin/wallets/${id}/refund`, body, t.aged(refunder))).status, 428);
  const before = wallet.ledgerFor(id).balance;
  assert.equal((await call('POST', `/api/admin/wallets/${id}/refund`, body, refunder)).data.balance, before + 30);
  assert.equal((await call('POST', `/api/admin/wallets/${id}/refund`, body, refunder)).data.code, 'NOT_REFUNDABLE');
  assert.equal((await call('POST', `/api/admin/wallets/u-other/refund`, body, refunder)).status, 404);
  assert.equal(wallet.ledgerFor(id).balance, before + 30);
});

test('الفحص يكشف الرابط المكسور والرصيد المخالف والدفعة الناقصة', async () => {
  const u = await loginUser('+966551110008');
  const id = u.userId;
  const tok = await owner();
  const clean = (await call('POST', `${D}/check`, {}, tok)).data.check;
  assert.equal(clean.total, 0, JSON.stringify(clean.issues.slice(0, 5)));
  store.comments.KBAD = { id: 'KBAD', listingId: 'L-missing', userId: 'u-missing', text: 'x', createdAt: new Date().toISOString() };
  store.capturedOrders.PX = { orderId: 'PX', userId: id, coins: 70, amount: '7.00', currency: 'USD', status: 'COMPLETED', capturedAt: new Date().toISOString() };
  const e = give(id, 5);
  e.balanceAfter += 1;
  const r = (await call('POST', `${D}/check`, {}, tok)).data.check;
  assert.equal(r.kinds.link, 2);
  assert.equal(r.kinds.payment, 1);
  assert.equal(r.kinds.balance, 1);
  delete store.comments.KBAD;
  delete store.capturedOrders.PX;
  e.balanceAfter -= 1;
});

test('التصفح: صلاحية كل قسم، والجوال مخفي، ولا أسرار في الجداول', async () => {
  const u = await loginUser('+966551110009', 'سامي التاجر');
  const id = u.userId;
  assert.equal((await call('GET', D)).status, 401);
  assert.equal((await call('GET', D, undefined, u.token)).status, 401);
  const viewer = await makeAdmin('d_view', ['database.view']);
  assert.equal((await call('GET', D, undefined, viewer)).status, 200);
  assert.equal((await call('GET', `${D}/tables/users`, undefined, viewer)).status, 403);
  const browser = await makeAdmin('d_browse', ['database.browse', 'users.view']);
  const list = await call('GET', `${D}/tables/users?q=${encodeURIComponent('سامي')}`, undefined, browser);
  assert.equal(list.data.total, 1);
  assert.ok(!JSON.stringify(list.data).includes('551110009'));
  assert.equal((await call('GET', `${D}/tables/users?q=551110009`, undefined, browser)).data.total, 0);
  assert.equal((await call('GET', `${D}/tables/users?column=phone&value=%2B966551110009`, undefined, browser)).status, 400);
  assert.equal((await call('GET', `${D}/tables/chat_messages`, undefined, browser)).status, 403);
  assert.equal((await call('GET', `${D}/tables/nope`, undefined, browser)).status, 404);
  const rec = await call('GET', `${D}/tables/users/rows/${id}`, undefined, browser);
  assert.equal(rec.data.row.name, 'سامي التاجر');
  assert.ok(!rec.data.related.some((x) => x.table === 'wallet_entries'));
  const full = await call('GET', `${D}/tables/users/rows/${id}`, undefined, await owner());
  assert.ok(full.data.related.some((x) => x.table === 'wallet_entries'));
  const all = JSON.stringify([...database.snap().tables].map(([n, m]) => [n, [...m.values()]]));
  for (const x of Object.values(store.admins)) assert.ok(!all.includes(x.hash) && !all.includes(x.salt));
});

test('جدول خاص بخانة مرتبطة، وربط جديد، وحذف محمي', async () => {
  const u = await loginUser('+966551110010');
  const designer = await makeAdmin('d_design', ['database.design']);
  const writer = await makeAdmin('d_write', ['database.records']);
  const def = { label: 'عقود الموردين', columns: [{ label: 'المورد', type: 'link', link: 'users', required: true }, { label: 'القيمة', type: 'int' }, { label: 'رقم الإعلان', type: 'text' }] };
  assert.equal((await call('POST', `${D}/custom`, def, writer)).status, 403);
  assert.equal((await call('POST', `${D}/custom`, { ...def, columns: [{ label: 'س', type: 'link', link: 'nope' }] }, designer)).status, 400);
  const made = await call('POST', `${D}/custom`, def, designer);
  assert.equal(made.status, 201);
  assert.equal((await call('POST', `${D}/custom`, def, designer)).status, 409);
  const { id, columns: [who, amount, ad1] } = made.data.table;
  const rows = `${D}/custom/${id}/rows`;
  assert.equal((await call('POST', rows, { values: { [who.id]: u.userId } }, designer)).status, 403);
  assert.equal((await call('POST', rows, { values: { [who.id]: 'u-none' } }, writer)).status, 400);
  assert.equal((await call('POST', rows, { values: { [amount.id]: 5 } }, writer)).status, 400);
  assert.equal((await call('POST', rows, { values: { [who.id]: u.userId, [amount.id]: 'abc' } }, writer)).status, 400);
  const row = await call('POST', rows, { values: { [who.id]: u.userId, [amount.id]: '1500', [ad1.id]: 'L-none' } }, writer);
  assert.equal(row.data.row[amount.id], 1500);
  assert.equal((await call('GET', `${D}/tables/${id}`, undefined, writer)).data.total, 1);
  const rel = (await call('GET', `${D}/tables/users/rows/${u.userId}`, undefined, await owner())).data.related;
  assert.equal(rel.find((x) => x.table === id).total, 1);

  const link = { label: 'العقد والإعلان', from: id, column: ad1.id, to: 'listings' };
  assert.equal((await call('POST', `${D}/links`, link, writer)).status, 403);
  const l = await call('POST', `${D}/links`, link, designer);
  assert.equal(l.status, 201);
  assert.equal((await call('POST', `${D}/links`, link, designer)).status, 409);
  assert.equal((await call('POST', `${D}/links`, { ...link, column: 'nope' }, designer)).status, 400);
  assert.equal((await call('POST', `${D}/links`, { label: 'أرقام', from: 'users', column: 'phone', to: 'listings' }, designer)).status, 400);
  assert.ok((await call('POST', `${D}/check`, {}, await owner())).data.check.issues.some((x) => x.table === id && x.value === 'L-none'));

  const without = { columns: [{ id: who.id, label: 'المورد' }, { id: amount.id, label: 'المبلغ' }] };
  assert.equal((await call('PATCH', `${D}/custom/${id}`, without, designer)).data.code, 'CONFIRM_REQUIRED');
  assert.equal((await call('PATCH', `${D}/custom/${id}`, { ...without, confirm: true }, designer)).status, 200);
  assert.equal(Object.keys(store.database.links).length, 0);
  assert.equal((await call('PUT', `${rows}/${row.data.row.id}`, { values: { [who.id]: u.userId, [amount.id]: 7 } }, writer)).data.row[amount.id], 7);
  assert.equal((await call('DELETE', `${rows}/${row.data.row.id}`, undefined, writer)).status, 200);
  assert.equal((await call('DELETE', `${D}/custom/${id}`, undefined, t.aged(designer))).status, 428);
  assert.equal((await call('DELETE', `${D}/custom/${id}`, undefined, designer)).status, 200);
});

test('رابط القاعدة الثانية: عنوان عام فقط، ولا يظهر في أي رد', async () => {
  const { checkUrl } = require('../database');
  assert.equal(checkUrl('postgresql://u:p@db.example.com/app'), null);
  for (const bad of ['http://db.example.com/app', 'postgresql://db.example.com/app', 'postgresql://u:p@localhost/app', 'postgresql://u:p@10.0.0.5/app', 'postgresql://u:p@[::1]/app', 'postgresql://u:p@dpg-abc/app', 'postgresql://u:p@x.internal/app', 'x']) assert.ok(checkUrl(bad), bad);
  const tok = await owner();
  const fake = ['postgresql://', 'tester:not-a-real-pass', '@db.example.invalid/app'].join('');
  assert.equal((await call('PUT', '/api/admin/keys', { values: { 'server.mirrorUrl': fake } }, tok)).status, 200);
  assert.equal((await call('GET', `${D}/mirror`, undefined, tok)).data.mirror.configured, true);
  for (const p of [D, '/api/admin/keys', `${D}/mirror`]) assert.ok(!JSON.stringify((await call('GET', p, undefined, tok)).data).includes('not-a-real-pass'), p);
  assert.ok(!JSON.stringify(store.integrations).includes('not-a-real-pass'));
  const viewer = await makeAdmin('m_view', ['database.view']);
  assert.equal((await call('POST', `${D}/mirror/copy`, {}, viewer)).status, 403);
  assert.equal((await call('GET', D, undefined, viewer)).data.mirror, null);
  await call('PUT', '/api/admin/keys', { values: { 'server.mirrorUrl': '' } }, tok);
});

test('مصدر بيانات التطبيق: للمالك وبكلمة المرور، ولا يتغير بلا قاعدة', async () => {
  const tok = await owner();
  const tuner = await makeAdmin('src_tune', ['database.tune', 'database.view']);
  assert.equal((await call('PUT', `${D}/source`, { mode: 'tables' })).status, 401);
  assert.equal((await call('PUT', `${D}/source`, { mode: 'tables' }, tuner)).status, 403);
  assert.equal((await call('PUT', `${D}/source`, { mode: 'tables' }, t.aged(tok))).status, 428);
  assert.equal((await call('PUT', `${D}/source`, { mode: 'x' }, tok)).status, 400);
  assert.equal((await call('PUT', `${D}/source`, { mode: 'tables' }, tok)).status, 502);
  assert.equal((await call('GET', D, undefined, tuner)).data.source.mode, 'main');
});

test('التقارير: صلاحية الجدول نفسه، والجوال لا يدخلها، والحفظ لمن يصمم', async () => {
  const u = await loginUser('+966551110021', 'هند التاجرة');
  const reader = await makeAdmin('d_rep', ['database.browse', 'users.view']);
  const designer = await makeAdmin('d_rep2', ['database.design']);
  const R = `${D}/reports`;
  const run = (b, tok) => call('POST', `${R}/run`, b, tok);
  assert.equal((await run({ table: 'users' })).status, 401);
  assert.equal((await run({ table: 'users' }, u.token)).status, 401);
  assert.equal((await run({ table: 'users' }, designer)).status, 403);
  assert.equal((await run({ table: 'wallet_entries' }, reader)).status, 403);
  assert.equal((await run({ table: 'nope' }, reader)).status, 400);
  for (const b of [{ group: 'phone' }, { filters: [{ column: 'phone', op: 'filled' }] }, { metric: 'sum', column: 'name' }, { metric: 'drop' }, { group: 'x"; DROP' }, { filters: [{ column: 'name', op: '; x', value: 1 }] }, { filters: [{ column: 'created_at', op: 'gte', value: 'abc' }] }]) {
    assert.equal((await run({ table: 'users', ...b }, reader)).status, 400, JSON.stringify(b));
  }
  const r = await run({ table: 'users', group: 'country' }, reader);
  assert.equal(r.data.total, Object.keys(store.users).length, JSON.stringify(r.data));
  assert.ok(r.data.rows.some((x) => x.key === 'SA'));
  // أسماء السجلات المربوطة لمن يملك صلاحية جدولها فقط.
  give(u.userId, 70);
  const byUser = { table: 'wallet_entries', group: 'user_id', metric: 'sum', column: 'change', filters: [{ column: 'user_id', op: 'eq', value: u.userId }] };
  const money = await makeAdmin('d_rep3', ['database.browse', 'payments.view']);
  assert.equal((await run(byUser, money)).data.rows[0].label, '');
  const full = await run(byUser, await owner());
  assert.equal(full.data.rows[0].label, 'هند التاجرة');
  assert.equal(full.data.total, wallet.ledgerFor(u.userId).balance);

  assert.equal((await call('POST', R, { label: 'حسب الدولة', table: 'users', group: 'country' }, reader)).status, 403);
  assert.equal((await call('POST', R, { label: 'حركات', table: 'wallet_entries' }, designer)).status, 403);
  const tok = await owner();
  const saved = await call('POST', R, { label: 'حركات القسم', table: 'wallet_entries', group: 'section' }, tok);
  assert.equal(saved.status, 201);
  assert.equal((await call('POST', R, { label: 'حركات القسم', table: 'users' }, tok)).status, 409);
  const mine = await call('GET', R, undefined, reader);
  assert.equal(mine.data.reports.length, 0);
  assert.ok(!mine.data.tables.some((x) => x.id === 'wallet_entries'));
  assert.ok(!mine.data.tables.find((x) => x.id === 'users').columns.some((c) => c.id === 'phone'));
  assert.equal((await call('GET', R, undefined, tok)).data.reports.length, 1);
  assert.equal((await call('DELETE', `${R}/${saved.data.report.id}`, undefined, reader)).status, 403);
  assert.equal((await call('DELETE', `${R}/${saved.data.report.id}`, undefined, tok)).status, 200);

  assert.equal((await call('GET', `${D}/structure`, undefined, reader)).status, 403);
  assert.equal((await call('GET', `${D}/structure`, undefined, tok)).data.live, false);
  assert.equal((await call('POST', `${D}/optimize`, {}, reader)).status, 403);
  assert.equal((await call('POST', `${D}/optimize`, {}, tok)).status, 409);
});

test('جدول خاص: قائمة اختيار وقيمة لا تتكرر', async () => {
  const tok = await owner();
  const bad = await call('POST', `${D}/custom`, { label: 'ضمانات', columns: [{ label: 'الحالة', type: 'choice', options: ['سارٍ'] }] }, tok);
  assert.equal(bad.status, 400);
  const made = await call('POST', `${D}/custom`, { label: 'ضمانات', columns: [{ label: 'الرقم', type: 'text', unique: true }, { label: 'الحالة', type: 'choice', options: ['سارٍ', 'منتهٍ'] }] }, tok);
  assert.equal(made.status, 201, JSON.stringify(made.data));
  const { id, columns: [no, st] } = made.data.table;
  const rows = `${D}/custom/${id}/rows`;
  const add = (n, s) => call('POST', rows, { values: { [no.id]: n, [st.id]: s } }, tok);
  const a = await add('A1', 'سارٍ');
  assert.equal(a.status, 201);
  assert.equal((await add('A1', 'سارٍ')).data.code, 'DUPLICATE');
  assert.equal((await add('A2', 'غير موجود')).status, 400);
  assert.equal((await add('ب'.repeat(300), 'سارٍ')).status, 400);
  const own = `${rows}/${a.data.row.id}`;
  assert.equal((await call('PUT', own, { values: { [no.id]: 'A1', [st.id]: 'منتهٍ' } }, tok)).status, 200);
  // خيار أُزيل: يبقى في سجله ولا يُختار من جديد.
  assert.equal((await call('PATCH', `${D}/custom/${id}`, { columns: [{ id: no.id, label: 'الرقم' }, { id: st.id, label: 'الحالة', options: ['سارٍ', 'ملغى'] }] }, tok)).status, 200);
  assert.equal((await call('PUT', own, { values: { [no.id]: 'A1', [st.id]: 'منتهٍ' } }, tok)).status, 200);
  assert.equal((await add('A1', 'منتهٍ')).status, 400);
  assert.equal((await add('A1', 'ملغى')).status, 201);
  const again = await call('PATCH', `${D}/custom/${id}`, { columns: [{ id: no.id, label: 'الرقم', unique: true }, { id: st.id, label: 'الحالة', options: ['سارٍ', 'ملغى'] }] }, tok);
  assert.equal(again.data.code, 'DUPLICATE');
  const shown = (await call('GET', D, undefined, tok)).data.tables.find((x) => x.id === id);
  assert.equal(shown.columns.find((c) => c.id === st.id).type, 'choice');
  assert.equal((await call('DELETE', `${D}/custom/${id}`, undefined, tok)).status, 200);
});
