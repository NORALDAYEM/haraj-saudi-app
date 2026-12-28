'use strict';
// دفتر المتجر: تكلفة الأصناف وربحها (لصاحب المتجر وحده)، والبيع الفوري داخل المتجر، والمبيعات والمخزون، والمديونيات.
// التكلفة في قسم مستقل لا في الإعلان، فلا تصل إلى مشترٍ أو موظف أو صفحة إعلان.
const crypto = require('crypto');
const { own } = require('./safe');

const DAY = 86400000;
const MAX_LINES = 30;
const MAX_QTY = 1000;
const MAX_MONEY = 1e8;
const round2 = (v) => Math.round((v + Number.EPSILON) * 100) / 100;
const clean = (v, n) => String(v === undefined || v === null || typeof v === 'object' ? '' : v).replace(/\s+/g, ' ').trim().slice(0, n);
const money = (v) => (typeof v === 'number' && Number.isFinite(v) && v > 0 && v <= MAX_MONEY ? round2(v) : null);
const idOk = (v) => /^[A-Za-z0-9_-]{3,64}$/.test(String(v || ''));
const vals = (m) => Object.values(m || {});

/** ما على العميل للمتجر. السالب يعني أن له رصيداً عند المتجر. */
const balanceOf = (c) => round2(c.entries.reduce((s, e) => s + (e.type === 'debt' ? e.amount : -e.amount), 0));

function createStoreBooks({ store, saveStore, control, notify, rules, can, pickOptions }) {
  const section = (k) => {
    if (!store[k] || typeof store[k] !== 'object') store[k] = {};
    return store[k];
  };
  const costs = () => section('storeCosts');
  const sales = () => section('storeSales');
  const debts = () => section('storeDebts');
  [costs, sales, debts].forEach((f) => f());

  // ───── التكلفة ونسبة الربح ─────
  /** التكلفة ونسبة الربح من طلب إضافة صنف أو تعديله: { value, priceSar } أو { error }. السعر يُحسب هنا إن حُددت النسبة. */
  function readCost(body, isOwner) {
    if (body.cost === undefined && body.margin === undefined) return {};
    if (!isOwner) return { error: 'تكلفة الصنف لصاحب المتجر فقط.', code: 'FORBIDDEN', status: 403 };
    if (!control.get('store.costsOn')) return { error: 'تكلفة الأصناف متوقفة حالياً.', code: 'FEATURE_DISABLED', status: 403 };
    const cost = body.cost === null ? null : money(body.cost);
    if (body.cost !== null && cost === null) return { error: 'اكتب تكلفة صحيحة أكبر من صفر، أو اتركها فارغة.' };
    const margin = body.margin === undefined ? null : body.margin;
    if (margin !== null && !(typeof margin === 'number' && margin >= 0 && margin <= 10000)) return { error: 'نسبة الربح من صفر إلى 10000.' };
    if (margin !== null && cost === null) return { error: 'اكتب التكلفة أولاً ليُحسب سعر البيع.' };
    return { value: { cost, margin: margin === null ? null : round2(margin) }, ...(margin === null ? {} : { priceSar: round2(cost * (1 + margin / 100)) }) };
  }
  function saveCost(l, value) {
    const c = own(costs(), l.id) || (costs()[l.id] = { ownerId: l.userId, cost: null, margin: null, log: [] });
    // كل تكلفة سابقة تبقى بتاريخها، فلا يتغير ربح ما بيع قبلها.
    if (c.cost !== value.cost) c.log = [...c.log, { cost: value.cost, at: new Date().toISOString() }].slice(-200);
    Object.assign(c, value);
  }
  /** تغيّر السعر يدوياً: لم تعد النسبة المحفوظة هي التي تحدده. */
  const priceChanged = (l) => {
    const c = own(costs(), l.id);
    if (c) c.margin = null;
  };
  function costAt(id, at) {
    const c = own(costs(), id);
    if (!c || !c.log.length) return null;
    const before = c.log.filter((x) => x.at <= at);
    return (before.length ? before[before.length - 1] : c.log[0]).cost;
  }
  const costView = (l) => {
    const c = own(costs(), l.id);
    return c && c.cost !== null ? { cost: c.cost, margin: c.margin === null ? round2((l.priceSar / c.cost - 1) * 100) : c.margin, auto: c.margin !== null } : null;
  };
  /** تكاليف أصناف المتجر، لصاحبه فقط. */
  const costsFor = (items) => Object.fromEntries(items.map((l) => [l.id, costView(l)]).filter(([, v]) => v));

  // ───── المبيعات والمخزون ─────
  /** كل سطر بيع منذ [from]: طلبات السلة المكتملة والبيع الفوري غير المرتجع. */
  function soldLines(ownerId, from = '') {
    const out = [];
    const put = (items, at, factor = 1) => {
      for (const i of items) out.push({ id: i.listingId, qty: i.qty, total: i.price * i.qty * factor, at });
    };
    for (const o of vals(store.cartOrders)) if (o.sellerId === ownerId && o.status === 'delivered' && o.updatedAt >= from) put(o.items, o.updatedAt);
    // خصم الفاتورة يوزَّع على أصنافها بنسبة أسعارها.
    for (const s of vals(sales())) if (s.ownerId === ownerId && s.status === 'done' && s.at >= from) put(s.items, s.at, s.subtotal ? s.total / s.subtotal : 1);
    return out;
  }
  const itemsOf = (ownerId) => vals(store.listings).filter((l) => l.userId === ownerId && !l.isAuction && !l.isRental && ['active', 'paused', 'sold'].includes(l.status));

  function report(ownerId, { days, owner }) {
    const from = days ? new Date(Date.now() - days * DAY).toISOString() : '';
    const lines = soldLines(ownerId, from);
    const by = new Map();
    let revenue = 0;
    let qty = 0;
    let profit = 0;
    let uncosted = 0;
    for (const x of lines) {
      const row = by.get(x.id) || { qty: 0, total: 0, profit: 0, costed: true };
      const cost = owner ? costAt(x.id, x.at) : null;
      row.qty += x.qty;
      row.total += x.total;
      if (cost === null) {
        row.costed = false;
        uncosted += x.qty;
      } else {
        row.profit += x.total - cost * x.qty;
        profit += x.total - cost * x.qty;
      }
      revenue += x.total;
      qty += x.qty;
      by.set(x.id, row);
    }
    const items = itemsOf(ownerId);
    let stockCost = 0;
    const rows = items.map((l) => {
      const s = by.get(l.id) || { qty: 0, total: 0, profit: 0, costed: true };
      const left = rules.stockOf(l);
      const c = owner ? costView(l) : null;
      if (c && left) stockCost += c.cost * left;
      return {
        id: l.id, title: l.title, imageUrl: l.imageUrl || '', section: l.section || '', status: l.status, price: rules.priceOf(l), stock: left, sold: s.qty, soldTotal: round2(s.total),
        ...(c ? { cost: c.cost, margin: c.margin } : {}), ...(owner && s.qty && s.costed ? { profit: round2(s.profit) } : {}),
      };
    }).sort((a, b) => b.sold - a.sold || a.title.localeCompare(b.title, 'ar'));
    const low = control.get('store.lowStock');
    return {
      items: rows,
      summary: {
        revenue: round2(revenue), sold: qty, left: rows.reduce((n, r) => n + (r.stock || 0), 0), out: rows.filter((r) => r.stock === 0).length, low: rows.filter((r) => r.stock !== null && r.stock > 0 && r.stock <= low).length,
        debts: round2(debtorsOf(ownerId).reduce((s, c) => s + Math.max(0, balanceOf(c)), 0)),
        ...(owner ? { profit: round2(profit), uncosted, stockCost: round2(stockCost) } : {}),
      },
    };
  }

  /** كم بيع من كل صنف، للإدارة: بلا تكلفة ولا ربح. */
  const soldBy = (ownerId) => {
    const out = {};
    for (const x of soldLines(ownerId)) out[x.id] = (own(out, x.id) || 0) + x.qty;
    return out;
  };

  function takeStock(l, qty, ownerId) {
    if (!Number.isInteger(l.stock)) return;
    const before = l.stock;
    l.stock = Math.max(0, l.stock - qty);
    const low = control.get('store.lowStock');
    if (qty > 0 && low > 0 && before > low && l.stock <= low) notify({ title: 'كمية صنف قاربت على النفاد', body: `المتبقي من «${l.title}»: ${l.stock}`, audience: ownerId, kind: 'staff', ref: l.id });
  }

  // ───── المديونيات ─────
  const debtorsOf = (ownerId) => vals(debts()).filter((c) => c.ownerId === ownerId);
  const debtorView = (c) => ({ id: c.id, name: c.name, phone: c.phone || '', balance: balanceOf(c), updatedAt: c.updatedAt, entries: [...c.entries].reverse().slice(0, 100) });
  /** يجد العميل أو يقرأ عميلاً جديداً دون حفظه: { value } أو { error }. */
  function readDebtor(ownerId, raw, normalizePhone, country) {
    const b = raw && typeof raw === 'object' ? raw : {};
    if (b.id) {
      const c = own(debts(), clean(b.id, 64));
      return c && c.ownerId === ownerId ? { value: c } : { error: 'العميل غير موجود في دفتر المديونيات.', code: 'NOT_FOUND', status: 404 };
    }
    const name = clean(b.name, 60);
    if (name.length < 2) return { error: 'اكتب اسم العميل.' };
    const phone = clean(b.phone, 20) ? normalizePhone(b.phone, country) : '';
    if (phone === null) return { error: 'رقم جوال العميل غير صحيح.' };
    const same = phone && debtorsOf(ownerId).find((c) => c.phone === phone);
    if (same) return { value: same };
    if (debtorsOf(ownerId).length >= control.get('store.maxDebtors')) return { error: 'وصلت لأكبر عدد من العملاء في دفتر المديونيات.', code: 'LIMIT', status: 429 };
    const at = new Date().toISOString();
    return { value: { id: `db${crypto.randomBytes(8).toString('hex')}`, ownerId, name, phone, entries: [], createdAt: at, updatedAt: at } };
  }
  function addEntry(c, entry) {
    debts()[c.id] = c;
    c.updatedAt = new Date().toISOString();
    c.entries.push({ id: `de${crypto.randomBytes(6).toString('hex')}`, at: c.updatedAt, note: '', ...entry });
  }

  function register(app, { requireAppKey, requireUser, enter, bad, normalizePhone, pickMethod }) {
    const fail = (res, r) => bad(res, r.error, r.code, r.status);
    const by = (req) => ({ userId: req.user.userId, name: req.user.name || '' });
    const countryOf = (ownerId) => (own(store.users, ownerId) || {}).country || 'SA';
    const debtsOn = (res) => control.get('store.debtsOn') || (bad(res, 'دفتر المديونيات متوقف حالياً.', 'FEATURE_DISABLED', 403), false);

    app.get('/api/business/:ownerId/books', requireAppKey, requireUser, (req, res) => {
      const p = enter(req, res, 'sales');
      if (!p) return undefined;
      const days = [1, 7, 30, 90, 365].includes(Number(req.query.days)) ? Number(req.query.days) : 0;
      const owner = p.userId === req.user.userId;
      const recent = vals(sales()).filter((s) => s.ownerId === p.userId).sort((a, b) => b.at.localeCompare(a.at)).slice(0, 50);
      const see = owner || can(p.userId, req.user.userId, 'debts');
      const r = report(p.userId, { days, owner: owner && control.get('store.costsOn') });
      if (!see || !control.get('store.debtsOn')) delete r.summary.debts;
      return res.json({ ok: true, days, ...r, sales: recent });
    });

    // بيع فوري لعميل داخل المتجر: ينقص المخزون ويُسجَّل فوراً، نقداً أو على الحساب.
    app.post('/api/business/:ownerId/sales', requireAppKey, requireUser, (req, res) => {
      const p = enter(req, res, 'sales');
      if (!p) return undefined;
      if (!control.get('store.instantOn')) return bad(res, 'البيع الفوري متوقف حالياً.', 'FEATURE_DISABLED', 403);
      const b = req.body && typeof req.body === 'object' ? req.body : {};
      const uid = req.user.userId;
      if (!idOk(b.id)) return bad(res, 'معرّف العملية غير صحيح.');
      const old = own(sales(), b.id);
      if (old) return old.ownerId === p.userId ? res.json({ ok: true, sale: old, duplicate: true }) : bad(res, 'معرّف العملية مستخدم.', 'CONFLICT', 409);
      const lines = Array.isArray(b.items) ? b.items : [];
      if (!lines.length || lines.length > MAX_LINES) return bad(res, 'اختر من صنف واحد إلى 30 صنفاً.');
      const items = [];
      const wanted = new Map();
      for (const x of lines) {
        const l = own(store.listings, clean(x && x.id, 64));
        const qty = x && x.qty;
        if (!l || l.userId !== p.userId || l.isAuction || l.isRental || !['active', 'paused'].includes(l.status)) return bad(res, 'صنف لم يعد متاحاً. حدّث القائمة.', 'CART_CHANGED', 409);
        if (!Number.isInteger(qty) || qty < 1 || qty > MAX_QTY) return bad(res, 'الكمية غير صحيحة.');
        wanted.set(l.id, (wanted.get(l.id) || 0) + qty);
        const left = rules.stockOf(l);
        if (left !== null && wanted.get(l.id) > left) return bad(res, left ? `المتبقي من «${l.title}» هو ${left} فقط.` : `نفدت كمية «${l.title}».`, 'OUT_OF_STOCK', 409);
        const picked = pickOptions(l, x.options);
        if (picked.error) return bad(res, picked.error, picked.code, 409);
        items.push({ listingId: l.id, title: l.title, price: round2(rules.priceOf(l) + picked.extra), qty, ...(picked.options.length ? { options: picked.options.map(({ id, name, price }) => ({ id, name, price })) } : {}) });
      }
      const subtotal = round2(items.reduce((s, i) => s + i.price * i.qty, 0));
      const discount = b.discount === undefined || b.discount === 0 ? 0 : money(b.discount);
      if (discount === null || discount >= subtotal) return bad(res, 'الخصم يجب أن يكون أقل من المجموع.');
      if (discount && !can(p.userId, uid, 'prices')) return bad(res, 'لا تملك صلاحية الخصم.', 'FORBIDDEN', 403);
      const total = round2(subtotal - discount);
      if (typeof b.total !== 'number' || Math.abs(b.total - total) > 0.01) return bad(res, 'تغيّر سعر صنف. حدّث القائمة ثم أعد البيع.', 'CART_CHANGED', 409);
      const credit = b.credit === true;
      let customer = null;
      let paid = total;
      if (credit) {
        if (!debtsOn(res)) return undefined;
        if (!can(p.userId, uid, 'debts')) return bad(res, 'لا تملك صلاحية البيع على الحساب.', 'FORBIDDEN', 403);
        paid = b.paid === undefined || b.paid === 0 ? 0 : money(b.paid);
        if (paid === null || paid >= total) return bad(res, 'المدفوع الآن يجب أن يكون أقل من المجموع.');
        const c = readDebtor(p.userId, b.customer, normalizePhone, countryOf(p.userId));
        if (c.error) return fail(res, c);
        customer = c.value;
      }
      const pay = credit && !paid ? { value: { paymentMethod: '', paymentLabel: '' } } : pickMethod(control, 'orders', clean(b.paymentMethod, 40));
      if (pay.error) return bad(res, pay.error, 'CART_CHANGED', 409);
      const at = new Date().toISOString();
      const sale = {
        id: b.id, ownerId: p.userId, at, by: by(req), items, subtotal, discount, total, paid, credit, ...pay.value, customerId: customer ? customer.id : '', customerName: customer ? customer.name : '',
        note: clean(b.note, 200), status: 'done',
      };
      sales()[sale.id] = sale;
      for (const [id, qty] of wanted) takeStock(store.listings[id], qty, p.userId);
      if (customer) addEntry(customer, { type: 'debt', amount: round2(total - paid), saleId: sale.id, by: by(req) });
      saveStore(store);
      return res.status(201).json({ ok: true, sale });
    });

    // إرجاع بيع فوري كاملاً: يعود المخزون ويُخصم من دين العميل.
    app.post('/api/business/:ownerId/sales/:id/return', requireAppKey, requireUser, (req, res) => {
      const p = enter(req, res, 'sales');
      if (!p) return undefined;
      const s = own(sales(), clean(req.params.id, 64));
      if (!s || s.ownerId !== p.userId) return bad(res, 'عملية البيع غير موجودة.', 'NOT_FOUND', 404);
      if (s.status !== 'done') return bad(res, 'أُرجعت هذه العملية من قبل.', 'CONFLICT', 409);
      Object.assign(s, { status: 'returned', returnedAt: new Date().toISOString(), returnedBy: by(req) });
      for (const i of s.items) {
        const l = own(store.listings, i.listingId);
        if (l) takeStock(l, -i.qty, p.userId);
      }
      const c = s.customerId && own(debts(), s.customerId);
      if (c) addEntry(c, { type: 'return', amount: round2(s.total - s.paid), saleId: s.id, by: by(req) });
      saveStore(store);
      return res.json({ ok: true, sale: s });
    });

    app.get('/api/business/:ownerId/debts', requireAppKey, requireUser, (req, res) => {
      const p = enter(req, res, 'debts');
      if (!p || !debtsOn(res)) return undefined;
      const list = debtorsOf(p.userId).map(debtorView).sort((a, b) => b.balance - a.balance || a.name.localeCompare(b.name, 'ar'));
      return res.json({ ok: true, customers: list, total: round2(list.reduce((s, c) => s + Math.max(0, c.balance), 0)) });
    });

    // دين جديد أو دفعة من العميل. entryId يمنع تكرار التسجيل بعد انقطاع.
    app.post('/api/business/:ownerId/debts', requireAppKey, requireUser, (req, res) => {
      const p = enter(req, res, 'debts');
      if (!p || !debtsOn(res)) return undefined;
      const b = req.body && typeof req.body === 'object' ? req.body : {};
      const amount = money(b.amount);
      if (!['debt', 'payment'].includes(b.type)) return bad(res, 'اختر ديناً أو دفعة.');
      if (amount === null) return bad(res, 'اكتب مبلغاً صحيحاً.');
      if (!idOk(b.entryId)) return bad(res, 'معرّف العملية غير صحيح.');
      const done = debtorsOf(p.userId).find((c) => c.entries.some((e) => e.id === b.entryId));
      if (done) return res.json({ ok: true, customer: debtorView(done), duplicate: true });
      if (b.type === 'payment' && !(b.customer && b.customer.id)) return bad(res, 'اختر العميل الذي دفع.');
      const c = readDebtor(p.userId, b.customer, normalizePhone, countryOf(p.userId));
      if (c.error) return fail(res, c);
      if (b.type === 'payment' && amount > balanceOf(c.value)) return bad(res, `المبلغ أكبر من الدين المتبقي (${balanceOf(c.value)} ر.س).`);
      addEntry(c.value, { id: b.entryId, type: b.type, amount, note: clean(b.note, 120), by: by(req) });
      saveStore(store);
      return res.status(201).json({ ok: true, customer: debtorView(c.value) });
    });

    app.delete('/api/business/:ownerId/debts/:id', requireAppKey, requireUser, (req, res) => {
      const p = enter(req, res, 'owner');
      if (!p) return undefined;
      const c = own(debts(), clean(req.params.id, 64));
      if (!c || c.ownerId !== p.userId) return bad(res, 'العميل غير موجود في دفتر المديونيات.', 'NOT_FOUND', 404);
      if (balanceOf(c) !== 0) return bad(res, 'سجّل سداد الدين أولاً ثم احذف العميل.', 'CONFLICT', 409);
      delete debts()[c.id];
      saveStore(store);
      return res.json({ ok: true });
    });
  }

  return { readCost, saveCost, priceChanged, costsFor, report, soldBy, register };
}

module.exports = { createStoreBooks, balanceOf };
