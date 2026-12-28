'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const T = require('./helpers').start('store-books');
const { call, loginUser, owner, store } = T;
const { TABLES } = require('../db_schema');

const user = (n) => loginUser(`+96655841${String(n).padStart(4, '0')}`);
const PHOTOS = { images: [1, 2, 3, 4].map((i) => `https://cdn.example.com/${i}.jpg`), videoUrl: 'https://cdn.example.com/v.mp4' };
const at = { lat: 24.7, lng: 46.6, city: 'الرياض' };
const set = async (values) => assert.equal((await call('PUT', '/api/admin/control', { changes: values, rev: undefined }, await owner())).status, 200);
let shop, buyer, clerk, other, id;
const biz = (method, path, body, u = shop) => call(method, `/api/business/${shop.userId}${path}`, body, u && u.token);
const edit = (body, u = shop) => call('PATCH', `/api/listings/${id}`, body, u.token);
const sell = (sid, qty, total, x = {}, u = shop) => biz('POST', '/sales', { id: sid, items: [{ id, qty }], total, ...x }, u);
const books = async (u = shop, q = '') => (await biz('GET', `/books${q}`, undefined, u)).data;
const add = (body, u = shop) => call('POST', '/api/listings', { ...PHOTOS, title: 'أرز بسمتي', description: 'كيس', priceSar: 1, categoryId: 'food_pizza', condition: 'جديد', location: at, storeId: shop.userId, stock: 10, ...body }, u.token);

test('the sale price comes from cost and margin, and only the store owner ever sees the cost', async () => {
  [shop, buyer, clerk, other] = [await user(1), await user(2), await user(3), await user(4)];
  store.partners[shop.userId] = { userId: shop.userId, type: 'restaurant', status: 'approved', businessName: 'بقالة', createdAt: new Date().toISOString() };
  store.storeStaff.m1 = { id: 'm1', ownerId: shop.userId, userId: clerk.userId, phone: clerk.phone, perms: ['items', 'prices'], status: 'active', createdAt: new Date().toISOString() };
  assert.equal((await add({ cost: 20, margin: 25 }, clerk)).status, 403);
  assert.equal((await add({ margin: 25 })).status, 400);
  assert.equal((await add({ cost: -1 })).status, 400);
  const made = await add({ cost: 20, margin: 25 });
  assert.equal(made.status, 201, JSON.stringify(made.data));
  id = made.data.listing.id;
  assert.equal(made.data.listing.priceSar, 25);
  assert.deepEqual((await biz('GET', '')).data.costs[id], { cost: 20, margin: 25, auto: true });
  assert.equal((await edit({ cost: 10 }, clerk)).status, 403);
  assert.equal((await edit({ cost: 10 }, buyer)).status, 403);
  assert.equal((await biz('GET', '', undefined, clerk)).data.costs, undefined);
  const admin = await owner();
  for (const r of [await call('GET', `/api/listings/${id}`), await biz('GET', '', undefined, clerk), await call('GET', '/api/listings'), await call('GET', `/api/admin/partners/${shop.userId}/store`, undefined, admin), await call('GET', `/api/admin/listings/${id}`, undefined, admin)]) {
    assert.ok(!/"(cost|margin|costs)":/.test(JSON.stringify(r.data).replace(/"itemCost":/g, '')), 'cost leaked');
  }
  // سعر يدوي يلغي النسبة المحفوظة ويُحسب الربح منه.
  assert.equal((await edit({ priceSar: 30 })).status, 200);
  assert.deepEqual((await biz('GET', '')).data.costs[id], { cost: 20, margin: 50, auto: false });
  assert.equal((await edit({ cost: 20, margin: 50 })).data.listing.priceSar, 30);
});

test('instant sale: server price, stock, credit, returns and permissions', async () => {
  assert.equal((await biz('GET', '/books', undefined, null)).status, 401);
  assert.equal((await biz('GET', '/books', undefined, buyer)).status, 403);
  assert.equal((await sell('ins1', 1, 30, {}, clerk)).status, 403);
  store.storeStaff.m1.perms = ['sales'];
  assert.equal((await sell('ins1', 1, 5)).data.code, 'CART_CHANGED');
  assert.equal((await sell('ins1', 11, 330)).data.code, 'OUT_OF_STOCK');
  assert.equal((await sell('ins1', 2, 60, {}, clerk)).status, 201);
  assert.equal((await sell('ins1', 2, 60, {}, clerk)).data.duplicate, true);
  assert.equal(store.listings[id].stock, 8);
  assert.equal((await sell('ins2', 1, 25, { discount: 5 }, clerk)).status, 403);
  assert.equal((await sell('ins2', 1, 30, { credit: true, customer: { name: 'سالم' } }, clerk)).status, 403);
  assert.equal((await sell('ins2', 2, 50, { discount: 10 })).status, 201);
  const credit = await sell('ins3', 1, 30, { credit: true, paid: 10, customer: { name: 'سالم', phone: '0558419999' } });
  assert.equal(credit.status, 201, JSON.stringify(credit.data));
  const b = await books();
  const row = b.items.find((x) => x.id === id);
  assert.deepEqual([row.sold, row.stock, row.soldTotal, row.profit], [5, 5, 140, 40]);
  assert.deepEqual([b.summary.revenue, b.summary.profit, b.summary.debts, b.summary.stockCost], [140, 40, 20, 100]);
  const seen = await books(clerk);
  assert.ok(!/"(cost|margin|profit|stockCost|debts)":/.test(JSON.stringify(seen)), 'owner numbers leaked to staff');
  // تغيير التكلفة لاحقاً لا يغير ربح ما بيع.
  await new Promise((ok) => setTimeout(ok, 5));
  assert.equal((await edit({ cost: 28 })).status, 200);
  assert.equal((await books()).summary.profit, 40);
  assert.equal((await biz('POST', '/sales/ins3/return', {}, buyer)).status, 403);
  assert.equal((await biz('POST', '/sales/ins3/return', {})).status, 200);
  assert.equal((await biz('POST', '/sales/ins3/return', {})).status, 409);
  assert.equal(store.listings[id].stock, 6);
  assert.equal((await books()).summary.debts, 0);
  await set({ 'store.instantOn': false });
  assert.equal((await sell('ins4', 1, 30)).data.code, 'FEATURE_DISABLED');
  await set({ 'store.instantOn': true });
});

test('debts ledger: entries, payments, limits and ownership', async () => {
  const debt = (body, u) => biz('POST', '/debts', body, u);
  assert.equal((await biz('GET', '/debts', undefined, clerk)).status, 403);
  assert.equal((await debt({ type: 'debt', amount: 0, entryId: 'e100', customer: { name: 'هند' } })).status, 400);
  assert.equal((await debt({ type: 'debt', amount: 50, entryId: 'e100', customer: { name: 'هند', phone: '12' } })).status, 400);
  const made = await debt({ type: 'debt', amount: 50, entryId: 'e100', customer: { name: 'هند' }, note: 'بضاعة سابقة' });
  assert.equal(made.status, 201);
  const cid = made.data.customer.id;
  assert.equal((await debt({ type: 'debt', amount: 50, entryId: 'e100', customer: { id: cid } })).data.customer.balance, 50);
  assert.equal((await debt({ type: 'payment', amount: 60, entryId: 'e101', customer: { id: cid } })).status, 400);
  assert.equal((await biz('DELETE', `/debts/${cid}`)).status, 409);
  assert.equal((await debt({ type: 'payment', amount: 50, entryId: 'e101', customer: { id: cid } })).data.customer.balance, 0);
  // عميل متجر آخر لا يُستخدم هنا.
  store.partners[other.userId] = { userId: other.userId, type: 'store', status: 'approved', businessName: 'آخر', createdAt: new Date().toISOString() };
  assert.equal((await call('POST', `/api/business/${other.userId}/debts`, { type: 'debt', amount: 5, entryId: 'e102', customer: { id: cid } }, other.token)).status, 404);
  for (const t of ['store_costs', 'store_debtors', 'store_debt_entries', 'store_instant_sales', 'store_instant_items']) assert.ok(TABLES[t].rows(store).length, t);
  assert.equal((await biz('DELETE', `/debts/${cid}`)).status, 200);
  await set({ 'store.debtsOn': false });
  assert.equal((await biz('GET', '/debts')).data.code, 'FEATURE_DISABLED');
  await set({ 'store.debtsOn': true });
});

test('delivery can be stopped by the store or by the administration', async () => {
  const order = (oid, mode) => call('POST', '/api/requests/cart', { id: oid, items: [{ id, qty: 1 }], total: 30, mode, location: at }, buyer.token);
  assert.equal((await biz('PATCH', '', { delivery: false }, clerk)).status, 403);
  assert.equal((await biz('PATCH', '', { delivery: false })).data.delivery, false);
  assert.equal((await call('GET', `/api/listings/${id}`)).data.listing.pickupOnly, true);
  assert.equal((await order('dl1', 'delivery')).data.code, 'DELIVERY_OFF');
  assert.equal((await order('dl1', 'pickup')).status, 200);
  assert.equal((await call('PATCH', `/api/admin/partners/${shop.userId}/store`, { delivery: true }, await owner())).status, 200);
  assert.equal((await order('dl2', 'delivery')).status, 200);
  await set({ 'cart.delivery': false });
  assert.equal((await order('dl3', 'delivery')).data.code, 'DELIVERY_OFF');
  await set({ 'cart.delivery': true });
});

test('debts link two accounts: consent, claimed payments, disputes, and nobody else sees them', async () => {
  const [ali, omar, far] = [await user(21), await user(22), await user(23)];
  store.users[ali.userId].name = 'علي';
  const me = async (u) => (await call('GET', '/api/me/debts', undefined, u.token)).data;
  const post = (path, body, u) => call('POST', path, body, u && u.token);
  const debt = (entryId, x = {}, u = ali) => post('/api/me/debts', { type: 'debt', amount: 100, entryId, customer: { name: 'عمر الجار', phone: store.users[omar.userId].phone }, ...x }, u);
  const notes = (u, t) => store.notifications.filter((n) => n.audience === u.userId && n.title === t).length;
  assert.equal((await post('/api/me/debts', {}, null)).status, 401);
  assert.equal((await debt('dd1', { customer: { name: 'أنا', phone: store.users[ali.userId].phone } })).status, 400);
  const made = await debt('dd1');
  assert.equal(made.status, 201, JSON.stringify(made.data));
  const c = made.data.customer;
  assert.deepEqual([c.link, c.userId, c.balance, c.phone], ['pending', '', 100, '+966558410022']);
  assert.equal((await debt('dd1')).data.duplicate, true);
  await debt('dd2', { amount: 50, customer: { id: c.id } });
  assert.equal(notes(omar, 'طلب ربط حساب دين'), 1);

  // لا يفتحه إلا طرفاه، ولا يتصرف كل طرف إلا فيما يخصه.
  let mine = await me(omar);
  assert.deepEqual([mine.owing.length, mine.owing[0].name, mine.owing[0].link, mine.owingTotal], [1, 'علي', 'pending', 0]);
  assert.ok(!JSON.stringify(mine).includes('عمر الجار'), 'the private label leaked');
  assert.deepEqual((await me(far)).owing, []);
  const at = (x) => `/api/debts/${c.id}${x}`;
  for (const u of [far, ali]) assert.equal((await post(at('/link'), { accept: true }, u)).status, 404);
  assert.equal((await post(at('/pay'), { amount: 10, entryId: 'pp0' }, omar)).status, 409);
  assert.equal((await post(at('/link'), { accept: true }, omar)).status, 200);
  assert.deepEqual([(await me(ali)).customers[0].userId, (await me(omar)).owingTotal], [omar.userId, 150]);

  // الدفعة لا تُخصم حتى يؤكدها الدائن.
  assert.equal((await post(at('/pay'), { amount: 151, entryId: 'pp1' }, omar)).status, 400);
  assert.equal((await post(at('/pay'), { amount: 40, entryId: 'pp1' }, omar)).status, 201);
  assert.equal((await post(at('/pay'), { amount: 120, entryId: 'pp2' }, omar)).status, 400);
  assert.equal((await me(omar)).owingTotal, 150);
  assert.equal((await post(at('/entries/pp1/accept'), {}, omar)).status, 404);
  assert.equal((await post(at('/entries/pp1/accept'), {}, ali)).data.customer.balance, 110);
  assert.equal((await post(at('/entries/pp1/accept'), {}, ali)).status, 409);

  // الاعتراض لا يغيّر الرصيد، والدائن يلغي الحركة أو يثبتها مرة واحدة.
  assert.equal((await post(at('/entries/dd2/dispute'), { note: 'لم آخذ هذا المبلغ' }, ali)).status, 404);
  assert.equal((await post(at('/entries/dd2/dispute'), { note: 'لم آخذ هذا المبلغ' }, omar)).data.debt.balance, 110);
  assert.equal((await post(at('/entries/dd2/cancel'), {}, ali)).data.customer.balance, 60);
  assert.equal((await post(at('/entries/dd1/dispute'), { note: 'أقل من ذلك' }, omar)).status, 200);
  assert.equal((await post(at('/entries/dd1/accept'), {}, ali)).data.customer.balance, 60);
  assert.equal((await post(at('/entries/dd1/dispute'), { note: 'أقل من ذلك' }, omar)).status, 409);
  assert.equal((await post(at('/link'), { accept: false }, omar)).status, 409);

  assert.equal((await post(at('/remind'), {}, omar)).status, 404);
  assert.equal((await post(at('/remind'), {}, ali)).status, 200);
  assert.equal((await post(at('/remind'), {}, ali)).status, 429);

  // المرفوض يختفي من صاحبه ولا يصله منه شيء، والجداول تحمل الطرفين.
  const other2 = (await debt('ff1', { customer: { name: 'فهد', phone: store.users[far.userId].phone } })).data.customer;
  assert.equal((await post(`/api/debts/${other2.id}/link`, { accept: false }, far)).status, 200);
  const before = store.notifications.filter((n) => n.audience === far.userId).length;
  await debt('ff2', { customer: { id: other2.id } });
  assert.equal(store.notifications.filter((n) => n.audience === far.userId).length, before);
  assert.deepEqual((await me(far)).owing, []);
  const row = TABLES.store_debtors.rows(store).find((r) => r.id === c.id);
  assert.deepEqual([row.owner_id, row.partner_id, row.debtor_id, row.link], [ali.userId, null, omar.userId, 'accepted']);
  await set({ 'act.useDebts': 'off' });
  assert.equal((await debt('gg1')).status, 403);
  await set({ 'act.useDebts': 'everyone', 'store.debtsOn': false });
  assert.equal((await call('GET', '/api/me/debts', undefined, omar.token)).status, 403);
  await set({ 'store.debtsOn': true });
});

test('invoices: one unique number per completed sale, visible to its parties only, with due and paid dates', async () => {
  const [buyerB, far] = [await user(31), await user(32)];
  const inv = (no, u) => call('GET', `/api/invoices/${encodeURIComponent(no)}`, undefined, u && u.token);
  const fin = async (u = shop, q = '') => (await call('GET', `/api/me/finance${q}`, undefined, u.token)).data;
  await edit({ stock: 50, priceSar: 30 });
  const cash = (await sell('iv1', 2, 60, { buyerName: 'سعد' })).data.sale;
  assert.match(cash.invoiceNo, /^INV-\d{4}-\d{6}$/);
  assert.equal((await sell('iv1', 2, 60)).data.sale.invoiceNo, cash.invoiceNo);
  const shown = (await inv(cash.invoiceNo, shop)).data.invoice;
  assert.deepEqual([shown.sellerName, shown.buyerName, shown.total, shown.items[0].qty, shown.left], ['بقالة', 'سعد', 60, 2, 0]);
  assert.equal((await inv(cash.invoiceNo, null)).status, 401);
  assert.equal((await inv(cash.invoiceNo, far)).status, 404);

  // على الحساب: موعد سداد، ثم تاريخ سداد فعلي بعد الدفع. المشتري يراها بعد قبول الربط فقط.
  const due = new Date(Date.now() + 5 * 86400000).toISOString().slice(0, 10);
  const credit = (x) => sell('iv2', 1, 30, { credit: true, paid: 10, customer: { name: 'نورة', phone: store.users[buyerB.userId].phone }, ...x });
  for (const bad of ['2020-01-01', '2026-02-31x', 5]) assert.equal((await credit({ dueAt: bad })).status, 400);
  const sale = (await credit({ dueAt: due })).data.sale;
  assert.equal((await inv(sale.invoiceNo, buyerB)).status, 404);
  assert.equal((await call('POST', `/api/debts/${sale.customerId}/link`, { accept: true }, buyerB.token)).status, 200);
  let x = (await inv(sale.invoiceNo, buyerB)).data.invoice;
  assert.deepEqual([x.left, x.paidAt, x.dueAt], [20, '', due]);
  let mine = await fin(buyerB);
  assert.deepEqual([mine.summary.purchases, mine.summary.spent, mine.summary.iOwe, mine.bought.length], [30, 10, 20, 1]);
  assert.equal((await biz('POST', '/debts', { type: 'payment', amount: 20, entryId: 'ivp', customer: { id: sale.customerId } })).status, 201);
  x = (await inv(sale.invoiceNo, buyerB)).data.invoice;
  assert.ok(x.left === 0 && x.paidAt);

  // طلب سلة مكتمل: فاتورة واحدة ولو قرأها الطرفان.
  store.cartOrders.dl2.status = 'delivered';
  const order = (await inv('dl2', buyer)).data.invoice;
  assert.equal((await inv('dl2', shop)).data.invoice.id, order.id);
  assert.equal((await inv('dl2', far)).status, 404);
  const numbers = Object.values(store.invoices).map((i) => i.seq);
  assert.equal(new Set(numbers).size, numbers.length);

  // المرتجع يبقى برقمه خارج المجموع، والموظف يرى تقرير المتجر دون مشتريات صاحبه وديونه.
  const before = (await fin()).summary.sales;
  assert.equal((await biz('POST', '/sales/iv1/return')).status, 200);
  const after = await fin();
  assert.deepEqual([after.summary.sales, after.sold.find((i) => i.id === cash.invoiceNo).status], [before - 60, 'returned']);
  store.storeStaff.m1.perms = ['sales'];
  const staff = await biz('GET', '/finance', undefined, clerk);
  assert.deepEqual([staff.status, staff.data.bought.length, staff.data.debts.length], [200, 0, 0]);
  assert.equal((await biz('GET', '/finance', undefined, far)).status, 403);
  assert.equal((await fin(shop, `?from=${encodeURIComponent('2099-01-01T00:00:00Z')}`)).sold.length, 0);
  assert.equal((await call('GET', '/api/me/finance?from=x', undefined, shop.token)).status, 400);
  for (const t of ['invoices', 'invoice_items']) assert.ok(TABLES[t].rows(store).length, t);

  // تنبيه الموعد مرة واحدة للطرفين.
  await biz('POST', '/debts', { type: 'debt', amount: 7, entryId: 'ivd', dueAt: due, customer: { id: sale.customerId } });
  const told = () => store.notifications.filter((n) => n.kind === 'debt' && n.title.startsWith('حان موعد')).length;
  const books = T.adminApi.business.books;
  books.remindDue();
  assert.equal(told(), 0);
  for (let i = 0; i < 2; i += 1) books.remindDue(Date.now() + 7 * 86400000);
  assert.equal(told(), 2);
  await set({ 'store.invoicesOn': false });
  assert.equal((await call('GET', '/api/me/finance', undefined, shop.token)).status, 403);
  await set({ 'store.invoicesOn': true });
});
