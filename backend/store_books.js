'use strict';
// دفتر المتجر: تكلفة الأصناف وربحها (لصاحب المتجر وحده)، والبيع الفوري داخل المتجر، والمبيعات والمخزون، والمديونيات.
// التكلفة في قسم مستقل لا في الإعلان، فلا تصل إلى مشترٍ أو موظف أو صفحة إعلان.
const crypto = require('crypto');
const { own } = require('./safe');
const { isBlocked } = require('./blocks');
const { createInvoices } = require('./invoices');

const DAY = 86400000;
const MAX_LINES = 30;
const MAX_QTY = 1000;
const MAX_MONEY = 1e8;
const round2 = (v) => Math.round((v + Number.EPSILON) * 100) / 100;
const clean = (v, n) => String(v === undefined || v === null || typeof v === 'object' ? '' : v).replace(/\s+/g, ' ').trim().slice(0, n);
const money = (v) => (typeof v === 'number' && Number.isFinite(v) && v > 0 && v <= MAX_MONEY ? round2(v) : null);
const idOk = (v) => /^[A-Za-z0-9_-]{3,64}$/.test(String(v || ''));
const vals = (m) => Object.values(m || {});

/** الحركة المحسوبة: دفعة لم يؤكدها الدائن أو حركة ملغاة لا تدخل الرصيد. */
const counted = (e) => !e.status || e.status === 'done';
/** ما على المدين للدائن. السالب يعني أن له رصيداً عنده. */
const balanceOf = (c) => round2(c.entries.filter(counted).reduce((s, e) => s + (e.type === 'debt' ? e.amount : -e.amount), 0));

/** ما بقي من كل دين وتاريخ سداده: الإرجاع يخص بيعه، والدفعات تسدد الأقدم أولاً. */
function allocate(c) {
  const out = new Map();
  const list = c.entries.filter(counted);
  const owed = list.filter((e) => e.type === 'debt').map((e) => ({ e, left: e.amount, paidAt: '' }));
  const pay = (d, amount, at) => {
    const part = Math.min(d.left, amount);
    d.left = round2(d.left - part);
    if (part > 0 && d.left === 0) d.paidAt = at > d.e.at ? at : d.e.at;
    return round2(amount - part);
  };
  const credits = [];
  for (const x of list.filter((e) => e.type !== 'debt')) {
    const d = x.type === 'return' && owed.find((y) => y.e.saleId === x.saleId);
    const rest = d ? pay(d, x.amount, x.at) : x.amount;
    if (rest > 0) credits.push({ at: x.at, amount: rest });
  }
  for (const x of credits) for (const d of owed) if (x.amount > 0 && d.left > 0) x.amount = pay(d, x.amount, x.at);
  for (const d of owed) out.set(d.e.id, { left: d.left, paidAt: d.paidAt });
  return out;
}
/** تاريخ سداد متفق عليه، أو '' إن لم يُكتب، أو null إن كان غير صحيح. */
function readDue(v) {
  if (v === undefined || v === null || v === '') return '';
  if (typeof v !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(v)) return null;
  const t = Date.parse(`${v}T00:00:00Z`);
  return Number.isFinite(t) && new Date(t).toISOString().startsWith(v) && t > Date.now() - 2 * DAY && t < Date.now() + 3660 * DAY ? v : null;
}
const BAD_DUE = 'تاريخ السداد غير صحيح. اختر اليوم أو يوماً بعده.';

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
  // «بانتظار موافقته» لكل رقم مكتوب، فلا يُعرف من الرد هل صاحبه مسجل في التطبيق.
  const entriesOf = (c) => {
    const state = allocate(c);
    return [...c.entries].reverse().slice(0, 100).map(({ dueTold, ...e }) => ({ ...e, ...state.get(e.id), ...(e.saleId ? { invoiceNo: (own(sales(), e.saleId) || {}).invoiceNo || '' } : {}) }));
  };
  const linkOf = (c) => c.link || (c.phone ? 'pending' : '');
  const waiting = (c) => c.entries.filter((e) => e.status === 'pending' || (e.dispute && counted(e))).length;
  const debtorView = (c) => ({ id: c.id, name: c.name, phone: c.phone || '', link: linkOf(c), userId: c.link === 'accepted' ? c.userId : '', waiting: waiting(c), balance: balanceOf(c), updatedAt: c.updatedAt, entries: entriesOf(c) });

  // ───── الربط بين الدائن والمدين: حسابان في التطبيق يريان السجل نفسه ─────
  const creditorName = (ownerId) => {
    const p = own(store.partners || {}, ownerId);
    return (p && p.status === 'approved' && p.businessName) || (own(store.users, ownerId) || {}).name || 'مستخدم';
  };
  const debtorUser = (c) => (c.link === 'accepted' ? own(store.users, c.userId) : null);
  /** ديون سُجلت على المستخدم: المقبولة، وما ينتظر موافقته برقمه الموثق ممن لا حظر بينهما. */
  const owingOf = (user) => vals(debts()).filter((c) => c.ownerId !== user.userId && (c.link === 'accepted' ? c.userId === user.userId : !c.link && c.phone && c.phone === user.phone && !isBlocked(store, c.ownerId, user.userId)));
  const saleItems = (e) => {
    const s = e.saleId && own(sales(), e.saleId);
    return s ? s.items.map((i) => `${i.title} ×${i.qty}`).join('، ') : '';
  };
  /** سجل الدين كما يراه المدين: بلا الاسم الذي كتبه له الدائن ولا أسماء موظفيه. */
  const owingView = (c) => ({
    id: c.id, name: creditorName(c.ownerId), userId: c.ownerId, link: linkOf(c), waiting: waiting(c), balance: balanceOf(c), updatedAt: c.updatedAt,
    entries: entriesOf(c).map((e) => ({ id: e.id, dueAt: e.dueAt || '', left: e.left || 0, paidAt: e.paidAt || '', invoiceNo: e.invoiceNo || '', type: e.type, amount: e.amount, at: e.at, note: e.note || '', saleId: e.saleId || '', items: saleItems(e), status: e.status || 'done', dispute: e.dispute || null, mine: Boolean(e.fromDebtor) })),
  });
  const invoices = createInvoices({ store, saveStore, control, can, creditorName, balanceOf, allocate, linkedTo: (c, uid) => Boolean(c && c.link === 'accepted' && c.userId === uid) });
  const tell = (audience, title, body, c) => notify({ title, body, audience, kind: 'debt', ref: c.id });
  const tellDebtor = (c, e) => {
    const name = creditorName(c.ownerId);
    const to = debtorUser(c);
    if (to) {
      if (e.type === 'debt') tell(to.userId, 'سُجل عليك دين جديد', `${name}: ${e.amount} ر.س. المتبقي عليك ${balanceOf(c)} ر.س.`, c);
      else tell(to.userId, 'خُصم من دينك', `${name}: ${e.amount} ر.س. المتبقي عليك ${balanceOf(c)} ر.س.`, c);
      return;
    }
    // طلب الربط يصل مرة واحدة، ثم يبقى في صفحة الديون حتى يقبله أو يرفضه.
    if (c.link || c.invited || !c.phone) return;
    const uid = userIdForPhone(c.phone);
    if (!uid || uid === c.ownerId || !own(store.users, uid) || isBlocked(store, c.ownerId, uid)) return;
    c.invited = true;
    tell(uid, 'طلب ربط حساب دين', `سجّل ${name} ديناً برقم جوالك. افتح الديون لتقبل الربط أو ترفضه.`, c);
  };
  /** يجد العميل أو يقرأ عميلاً جديداً دون حفظه: { value } أو { error }. */
  function readDebtor(ownerId, raw, normalizePhone, country) {
    const b = raw && typeof raw === 'object' ? raw : {};
    if (b.id) {
      const c = own(debts(), clean(b.id, 64));
      return c && c.ownerId === ownerId ? { value: c } : { error: 'العميل غير موجود في دفتر المديونيات.', code: 'NOT_FOUND', status: 404 };
    }
    const name = clean(b.name, 60);
    if (name.length < 2) return { error: 'اكتب اسم العميل.' };
    const parsed = clean(b.phone, 20) ? normalizePhone(b.phone, country) : { e164: '' };
    const phone = parsed && parsed.e164;
    if (phone === null) return { error: 'رقم جوال العميل غير صحيح.' };
    if (phone && phone === (own(store.users, ownerId) || {}).phone) return { error: 'هذا رقمك أنت. اكتب رقم الطرف الآخر.' };
    const same = phone && debtorsOf(ownerId).find((c) => c.phone === phone);
    if (same) return { value: same };
    if (debtorsOf(ownerId).length >= control.get('store.maxDebtors')) return { error: 'وصلت لأكبر عدد من العملاء في دفتر المديونيات.', code: 'LIMIT', status: 429 };
    const at = new Date().toISOString();
    return { value: { id: `db${crypto.randomBytes(8).toString('hex')}`, ownerId, name, phone, entries: [], createdAt: at, updatedAt: at } };
  }
  function addEntry(c, entry) {
    debts()[c.id] = c;
    c.updatedAt = new Date().toISOString();
    const e = { id: `de${crypto.randomBytes(6).toString('hex')}`, at: c.updatedAt, note: '', ...entry };
    c.entries.push(e);
    if (counted(e)) tellDebtor(c, e);
  }

  /** يوم السداد: تنبيه واحد للدائن وللمدين المرتبط عن كل دين حان موعده ولم يُسدد. */
  function remindDue(now = Date.now()) {
    if (!control.get('store.debtsOn')) return;
    // توقيت السعودية: اليوم هناك لا يوم الخادم.
    const today = new Date(now + 3 * 3600000).toISOString().slice(0, 10);
    let any = false;
    for (const c of vals(debts())) {
      const due = c.entries.filter((e) => e.dueAt && !e.dueTold && e.dueAt <= today && counted(e));
      if (!due.length) continue;
      const state = allocate(c);
      for (const e of due) {
        e.dueTold = any = true;
        const left = (state.get(e.id) || {}).left || 0;
        if (!left) continue;
        tell(c.ownerId, 'حان موعد سداد دين', `موعد سداد ${c.name}: ${left} ر.س.`, c);
        const to = debtorUser(c);
        if (to) tell(to.userId, 'حان موعد سداد دين عليك', `المتبقي لـ${creditorName(c.ownerId)}: ${left} ر.س.`, c);
      }
    }
    if (any) saveStore(store);
  }
  setInterval(remindDue, 3600000).unref();

  let userIdForPhone = () => '';
  function register(app, { userIdForPhone: findUser, requireAppKey, requireUser, enter, bad, normalizePhone, pickMethod }) {
    userIdForPhone = findUser;
    invoices.register(app, { requireAppKey, requireUser, enter, bad });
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
      const dueAt = credit ? readDue(b.dueAt) : '';
      if (dueAt === null) return bad(res, BAD_DUE);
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
        id: b.id, ownerId: p.userId, at, by: by(req), items, subtotal, discount, total, paid, credit, ...pay.value, customerId: customer ? customer.id : '', customerName: customer ? customer.name : clean(b.buyerName, 60), ...(dueAt ? { dueAt } : {}),
        note: clean(b.note, 200), status: 'done',
      };
      sales()[sale.id] = sale;
      for (const [id, qty] of wanted) takeStock(store.listings[id], qty, p.userId);
      if (customer) addEntry(customer, { type: 'debt', amount: round2(total - paid), saleId: sale.id, by: by(req), ...(dueAt ? { dueAt } : {}) });
      invoices.forSale(sale);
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
      invoices.returned(s);
      for (const i of s.items) {
        const l = own(store.listings, i.listingId);
        if (l) takeStock(l, -i.qty, p.userId);
      }
      const c = s.customerId && own(debts(), s.customerId);
      if (c) addEntry(c, { type: 'return', amount: round2(s.total - s.paid), saleId: s.id, by: by(req) });
      saveStore(store);
      return res.json({ ok: true, sale: s });
    });

    const ledger = (ownerId) => {
      const list = debtorsOf(ownerId).map(debtorView).sort((a, b) => b.balance - a.balance || a.name.localeCompare(b.name, 'ar'));
      return { customers: list, total: round2(list.reduce((s, c) => s + Math.max(0, c.balance), 0)) };
    };
    app.get('/api/business/:ownerId/debts', requireAppKey, requireUser, (req, res) => {
      const p = enter(req, res, 'debts');
      return p && debtsOn(res) ? res.json({ ok: true, ...ledger(p.userId) }) : undefined;
    });
    // ديون المستخدم نفسه: ما له على غيره (ومنه دفتر متجره)، وما عليه لغيره.
    app.get('/api/me/debts', requireAppKey, requireUser, (req, res) => {
      if (!debtsOn(res)) return undefined;
      const owing = owingOf(req.user).map(owingView).sort((a, b) => b.updatedAt.localeCompare(a.updatedAt));
      return res.json({ ok: true, ...ledger(req.user.userId), owing, owingTotal: round2(owing.filter((c) => c.link === 'accepted').reduce((s, c) => s + Math.max(0, c.balance), 0)) });
    });

    // دين جديد أو دفعة من العميل. entryId يمنع تكرار التسجيل بعد انقطاع.
    app.post('/api/business/:ownerId/debts', requireAppKey, requireUser, (req, res) => {
      const p = enter(req, res, 'debts');
      return p && debtsOn(res) ? record(req, res, p.userId) : undefined;
    });
    app.post('/api/me/debts', requireAppKey, requireUser, (req, res) => (debtsOn(res) ? record(req, res, req.user.userId) : undefined));
    function record(req, res, ownerId) {
      const b = req.body && typeof req.body === 'object' ? req.body : {};
      const amount = money(b.amount);
      if (!['debt', 'payment'].includes(b.type)) return bad(res, 'اختر ديناً أو دفعة.');
      if (amount === null) return bad(res, 'اكتب مبلغاً صحيحاً.');
      if (!idOk(b.entryId)) return bad(res, 'معرّف العملية غير صحيح.');
      const dueAt = b.type === 'debt' ? readDue(b.dueAt) : '';
      if (dueAt === null) return bad(res, BAD_DUE);
      const done = debtorsOf(ownerId).find((c) => c.entries.some((e) => e.id === b.entryId));
      if (done) return res.json({ ok: true, customer: debtorView(done), duplicate: true });
      if (b.type === 'payment' && !(b.customer && b.customer.id)) return bad(res, 'اختر العميل الذي دفع.');
      const c = readDebtor(ownerId, b.customer, normalizePhone, countryOf(ownerId));
      if (c.error) return fail(res, c);
      if (b.type === 'payment' && amount > balanceOf(c.value)) return bad(res, `المبلغ أكبر من الدين المتبقي (${balanceOf(c.value)} ر.س).`);
      addEntry(c.value, { id: b.entryId, type: b.type, amount, note: clean(b.note, 120), by: by(req), ...(dueAt ? { dueAt } : {}) });
      saveStore(store);
      return res.status(201).json({ ok: true, customer: debtorView(c.value) });
    }

    /** سجل يخص المستخدم: دائناً (أو موظفاً بصلاحية المديونيات) أو مديناً، وإلا كأنه غير موجود. */
    function openDebt(req, res, side) {
      const c = own(debts(), clean(req.params.id, 64));
      const uid = req.user.userId;
      const ok = c && (side === 'creditor' ? c.ownerId === uid || can(c.ownerId, uid, 'debts') : owingOf(req.user).includes(c));
      if (ok) return debtsOn(res) ? c : null;
      bad(res, 'سجل الدين غير موجود.', 'NOT_FOUND', 404);
      return null;
    }
    // المدين يقبل ربط السجل بحسابه أو يرفضه. الرفض نهائي لهذا السجل ولا يصله منه شيء بعده.
    app.post('/api/debts/:id/link', requireAppKey, requireUser, (req, res) => {
      const c = openDebt(req, res, 'debtor');
      if (!c) return undefined;
      const accept = (req.body || {}).accept;
      if (typeof accept !== 'boolean') return bad(res, 'اقبل الربط أو ارفضه.');
      if (c.link === 'accepted' && accept) return res.json({ ok: true, debt: owingView(c) });
      if (c.link === 'accepted' && balanceOf(c) !== 0) return bad(res, 'لا يُلغى الربط قبل سداد الدين. إن كان المبلغ غير صحيح فاعترض على حركته.', 'CONFLICT', 409);
      Object.assign(c, accept ? { link: 'accepted', userId: req.user.userId } : { link: 'rejected', userId: '' });
      c.linkedAt = new Date().toISOString();
      const name = req.user.name || c.name;
      if (accept) tell(c.ownerId, 'قُبل ربط حساب الدين', `وافق ${name} على ربط حسابه، ويرى الآن الحركات والمتبقي.`, c);
      else tell(c.ownerId, 'رُفض ربط حساب الدين', `رفض ${c.name} ربط السجل بحسابه.`, c);
      saveStore(store);
      return res.json({ ok: true, ...(accept ? { debt: owingView(c) } : {}) });
    });
    // المدين يبلغ عن دفعة، ولا تُخصم حتى يؤكد الدائن استلامها.
    app.post('/api/debts/:id/pay', requireAppKey, requireUser, (req, res) => {
      const c = openDebt(req, res, 'debtor');
      if (!c) return undefined;
      const b = req.body && typeof req.body === 'object' ? req.body : {};
      const amount = money(b.amount);
      if (c.link !== 'accepted') return bad(res, 'اقبل ربط السجل بحسابك أولاً.', 'CONFLICT', 409);
      if (amount === null) return bad(res, 'اكتب مبلغاً صحيحاً.');
      if (!idOk(b.entryId)) return bad(res, 'معرّف العملية غير صحيح.');
      if (c.entries.some((e) => e.id === b.entryId)) return res.json({ ok: true, debt: owingView(c), duplicate: true });
      const claimed = c.entries.filter((e) => e.status === 'pending').reduce((s, e) => s + e.amount, 0);
      const left = round2(balanceOf(c) - claimed);
      if (amount > left) return bad(res, left > 0 ? `المبلغ أكبر من المتبقي بعد الدفعات المنتظرة (${left} ر.س).` : 'لا يوجد مبلغ متبقٍ بعد الدفعات المنتظرة.');
      addEntry(c, { id: b.entryId, type: 'payment', amount, note: clean(b.note, 120), by: by(req), status: 'pending', fromDebtor: true });
      tell(c.ownerId, 'دفعة تنتظر تأكيدك', `يقول ${c.name} إنه دفع ${amount} ر.س. أكّد الاستلام لتُخصم من دينه.`, c);
      saveStore(store);
      return res.status(201).json({ ok: true, debt: owingView(c) });
    });
    // المدين يعترض على حركة، فتبقى محسوبة ومعلَّمة حتى يلغيها الدائن أو يثبتها.
    app.post('/api/debts/:id/entries/:entryId/dispute', requireAppKey, requireUser, (req, res) => {
      const c = openDebt(req, res, 'debtor');
      if (!c) return undefined;
      const e = c.entries.find((x) => x.id === req.params.entryId);
      const note = clean((req.body || {}).note, 120);
      if (c.link !== 'accepted' || !e || !counted(e) || e.fromDebtor) return bad(res, 'لا يمكن الاعتراض على هذه الحركة.', 'CONFLICT', 409);
      if (e.dispute || e.settled) return bad(res, 'سبق الاعتراض على هذه الحركة.', 'CONFLICT', 409);
      if (note.length < 3) return bad(res, 'اكتب سبب الاعتراض.');
      e.dispute = { note, at: new Date().toISOString() };
      tell(c.ownerId, 'اعتراض على حركة دين', `اعترض ${c.name} على مبلغ ${e.amount} ر.س. راجع الحركة وألغها أو ثبّتها.`, c);
      saveStore(store);
      return res.json({ ok: true, debt: owingView(c) });
    });
    // الدائن: accept يؤكد دفعة أو يثبت حركة معترضاً عليها، وcancel يرفض الدفعة أو يلغي الحركة مع بقائها في السجل.
    app.post('/api/debts/:id/entries/:entryId/:act(accept|cancel)', requireAppKey, requireUser, (req, res) => {
      const c = openDebt(req, res, 'creditor');
      if (!c) return undefined;
      const e = c.entries.find((x) => x.id === req.params.entryId);
      const accept = req.params.act === 'accept';
      if (!e || !(counted(e) || e.status === 'pending')) return bad(res, 'هذه الحركة منتهية.', 'CONFLICT', 409);
      const to = debtorUser(c);
      const name = creditorName(c.ownerId);
      if (e.status === 'pending') {
        if (accept && e.amount > balanceOf(c)) return bad(res, `المبلغ أكبر من الدين المتبقي (${balanceOf(c)} ر.س).`);
        e.status = accept ? 'done' : 'rejected';
        if (to && accept) tell(to.userId, 'تأكدت دفعتك', `أكّد ${name} استلام ${e.amount} ر.س. المتبقي عليك ${balanceOf(c)} ر.س.`, c);
        else if (to) tell(to.userId, 'لم تُؤكد دفعتك', `لم يؤكد ${name} استلام ${e.amount} ر.س. تواصل معه للتوضيح.`, c);
      } else if (accept) {
        if (!e.dispute) return bad(res, 'لا اعتراض على هذه الحركة.', 'CONFLICT', 409);
        delete e.dispute;
        e.settled = true;
        if (to) tell(to.userId, 'ثُبتت الحركة بعد المراجعة', `راجع ${name} اعتراضك وأبقى مبلغ ${e.amount} ر.س.`, c);
      } else {
        if (e.saleId) return bad(res, 'هذه الحركة من بيع فوري. أرجع البيع من المبيعات والمخزون.', 'CONFLICT', 409);
        delete e.dispute;
        e.status = 'cancelled';
        if (to) tell(to.userId, 'أُلغيت حركة من حسابك', `ألغى ${name} حركة بمبلغ ${e.amount} ر.س. المتبقي عليك ${balanceOf(c)} ر.س.`, c);
      }
      Object.assign(e, { doneBy: by(req), doneAt: new Date().toISOString() });
      c.updatedAt = e.doneAt;
      saveStore(store);
      return res.json({ ok: true, customer: debtorView(c) });
    });
    // تذكير المدين المرتبط، مرة كل يوم.
    app.post('/api/debts/:id/remind', requireAppKey, requireUser, (req, res) => {
      const c = openDebt(req, res, 'creditor');
      if (!c) return undefined;
      const to = debtorUser(c);
      if (!to || balanceOf(c) <= 0) return bad(res, 'التذكير لمن ربط حسابه وعليه مبلغ متبقٍ.', 'CONFLICT', 409);
      if (c.remindedAt && Date.now() - Date.parse(c.remindedAt) < DAY) return bad(res, 'أُرسل تذكير خلال آخر 24 ساعة.', 'LIMIT', 429);
      c.remindedAt = new Date().toISOString();
      tell(to.userId, 'تذكير بدين', `المتبقي عليك لـ${creditorName(c.ownerId)}: ${balanceOf(c)} ر.س.`, c);
      saveStore(store);
      return res.json({ ok: true });
    });

    const remove = (req, res, ownerId) => {
      const c = own(debts(), clean(req.params.id, 64));
      if (!c || c.ownerId !== ownerId) return bad(res, 'العميل غير موجود في دفتر المديونيات.', 'NOT_FOUND', 404);
      if (balanceOf(c) !== 0) return bad(res, 'سجّل سداد الدين أولاً ثم احذف العميل.', 'CONFLICT', 409);
      delete debts()[c.id];
      saveStore(store);
      return res.json({ ok: true });
    };
    app.delete('/api/business/:ownerId/debts/:id', requireAppKey, requireUser, (req, res) => {
      const p = enter(req, res, 'owner');
      return p ? remove(req, res, p.userId) : undefined;
    });
    app.delete('/api/me/debts/:id', requireAppKey, requireUser, (req, res) => remove(req, res, req.user.userId));
  }

  return { readCost, saveCost, priceChanged, costsFor, report, soldBy, register, remindDue };
}

module.exports = { createStoreBooks, balanceOf };
