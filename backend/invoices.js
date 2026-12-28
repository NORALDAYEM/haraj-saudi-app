'use strict';
// الفواتير والتقارير المالية لكل حساب. الفاتورة تصدر مرة واحدة لكل بيع مكتمل (بيع فوري أو طلب سلة) برقم متسلسل
// لا يتكرر، وتحفظ أسماء الطرفين والأصناف كما كانت وقت البيع. لا تُحذف الفاتورة ولا يُعاد استعمال رقمها.
const { own } = require('./safe');

const round2 = (v) => Math.round((v + Number.EPSILON) * 100) / 100;
const vals = (m) => Object.values(m || {});
const sum = (list, f) => round2(list.reduce((s, x) => s + f(x), 0));
const MAX_ROWS = 300;

function createInvoices({ store, saveStore, control, can, creditorName, balanceOf, allocate, linkedTo }) {
  const all = () => {
    if (!store.invoices || typeof store.invoices !== 'object') store.invoices = {};
    return store.invoices;
  };
  all();
  const on = () => control.get('store.invoicesOn');
  const nextSeq = () => vals(all()).reduce((m, x) => Math.max(m, x.seq || 0), 0) + 1;

  function issue(source, x) {
    const seq = nextSeq();
    const prefix = String(control.get('store.invoicePrefix') || '').replace(/[^A-Za-z0-9]/g, '').toUpperCase() || 'INV';
    const no = `${prefix}-${String(x.at).slice(0, 4)}-${String(seq).padStart(6, '0')}`;
    all()[no] = { id: no, seq, issuedAt: new Date().toISOString(), status: 'issued', sellerName: creditorName(x.sellerId), ...x };
    source.invoiceNo = no;
    return all()[no];
  }
  const lines = (items) => items.map((i) => ({ listingId: i.listingId, title: i.title, qty: i.qty, price: i.price, total: round2(i.price * i.qty), ...((i.options || []).length ? { options: i.options.map((o) => o.name) } : {}) }));

  /** فاتورة بيع فوري. */
  function forSale(s) {
    if (s.invoiceNo || !on()) return null;
    return issue(s, {
      kind: 'sale', ref: s.id, at: s.at, sellerId: s.ownerId, buyerId: '', customerId: s.customerId || '', buyerName: s.customerName || '', items: lines(s.items),
      subtotal: s.subtotal, discount: s.discount, delivery: 0, total: s.total, paid: s.paid, paymentLabel: s.paymentLabel || '', dueAt: s.dueAt || '',
    });
  }
  function returned(s) {
    const x = s.invoiceNo && own(all(), s.invoiceNo);
    if (x) Object.assign(x, { status: 'returned', returnedAt: s.returnedAt });
  }
  /** طلبات السلة تكتمل من المتجر أو المندوب أو الإدارة، فتصدر فاتورتها عند أول قراءة بعد اكتمالها. */
  function syncOrders(test) {
    if (!on()) return;
    const due = vals(store.cartOrders).filter((o) => o.status === 'delivered' && !o.invoiceNo && test(o)).sort((a, b) => String(a.updatedAt).localeCompare(String(b.updatedAt)));
    for (const o of due) {
      issue(o, {
        kind: 'order', ref: o.id, at: o.updatedAt, sellerId: o.sellerId, buyerId: o.userId, customerId: '', buyerName: o.userName || '', items: lines(o.items),
        subtotal: o.total, discount: 0, delivery: o.deliveryFee || 0, total: o.total, paid: o.total, paymentLabel: o.paymentLabel || '', dueAt: '',
      });
    }
    if (due.length) saveStore(store);
  }

  const debtOf = (x) => (x.customerId ? own(store.storeDebts || {}, x.customerId) : null);
  const boughtBy = (x, uid) => (x.buyerId ? x.buyerId === uid : linkedTo(debtOf(x), uid));
  /** الفاتورة مع ما بقي منها الآن وتاريخ سدادها. */
  function view(x) {
    const c = debtOf(x);
    const e = c && c.entries.find((y) => y.saleId === x.ref && y.type === 'debt');
    const now = e ? allocate(c).get(e.id) : null;
    const { seq, customerId, ...out } = x;
    // العميل حُذف من الدفتر بعد سداده: الفاتورة مسددة.
    return { ...out, left: x.status === 'returned' ? 0 : now ? now.left : 0, paidAt: x.status === 'returned' ? '' : x.paid >= x.total ? x.at : (now && now.paidAt) || '' };
  }

  function finance(uid, { from, to, shop, debts }) {
    syncOrders((o) => o.sellerId === uid || (!shop && o.userId === uid));
    const within = (at) => (!from || at >= from) && (!to || at < to);
    const recent = (a, b) => b.at.localeCompare(a.at);
    const mine = vals(all()).filter((x) => within(x.at));
    const sold = mine.filter((x) => x.sellerId === uid).sort(recent);
    const bought = shop ? [] : mine.filter((x) => x.sellerId !== uid && boughtBy(x, uid)).sort(recent);
    const live = (list) => list.filter((x) => x.status === 'issued');
    const items = new Map();
    for (const x of live(sold)) {
      for (const i of x.items) {
        const r = items.get(i.listingId) || { id: i.listingId, title: i.title, qty: 0, total: 0 };
        r.qty += i.qty;
        r.total += i.total * (x.subtotal ? x.total / x.subtotal : 1);
        items.set(i.listingId, r);
      }
    }
    const moves = [];
    let owedToMe = 0;
    let iOwe = 0;
    for (const c of debts ? vals(store.storeDebts) : []) {
      const side = c.ownerId === uid ? 'mine' : !shop && linkedTo(c, uid) ? 'owed' : '';
      if (!side) continue;
      const left = Math.max(0, balanceOf(c));
      if (side === 'mine') owedToMe += left;
      else iOwe += left;
      const state = allocate(c);
      for (const e of c.entries) {
        if (!within(e.at) || (e.status && e.status !== 'done')) continue;
        const s = state.get(e.id) || {};
        moves.push({ id: `${c.id}:${e.id}`, side, name: side === 'mine' ? c.name : creditorName(c.ownerId), type: e.type, amount: e.amount, at: e.at, dueAt: e.dueAt || '', left: s.left || 0, paidAt: s.paidAt || '', invoiceNo: ((e.saleId && own(store.storeSales || {}, e.saleId)) || {}).invoiceNo || '' });
      }
    }
    moves.sort(recent);
    const paidIn = (side) => sum(moves.filter((m) => m.side === side && m.type === 'payment'), (m) => m.amount);
    return {
      summary: {
        sales: sum(live(sold), (x) => x.total), salesCount: live(sold).length, units: live(sold).reduce((n, x) => n + x.items.reduce((s, i) => s + i.qty, 0), 0),
        purchases: sum(live(bought), (x) => x.total + x.delivery), purchasesCount: live(bought).length,
        returned: sum(sold.filter((x) => x.status === 'returned'), (x) => x.total),
        received: round2(sum(live(sold), (x) => x.paid) + paidIn('mine')), spent: round2(sum(live(bought), (x) => x.paid + x.delivery) + paidIn('owed')),
        owedToMe: round2(owedToMe), iOwe: round2(iOwe),
      },
      sold: sold.slice(0, MAX_ROWS).map(view), bought: bought.slice(0, MAX_ROWS).map(view),
      items: [...items.values()].map((r) => ({ ...r, total: round2(r.total) })).sort((a, b) => b.qty - a.qty).slice(0, MAX_ROWS), debts: moves.slice(0, MAX_ROWS),
    };
  }

  function register(app, { requireAppKey, requireUser, enter, bad }) {
    const isoOk = (v) => typeof v === 'string' && /^\d{4}-\d{2}-\d{2}T/.test(v) && Number.isFinite(Date.parse(v));
    /** المدة من الطلب، وفارغة تعني كل المدة. */
    function range(req, res) {
      const out = {};
      for (const k of ['from', 'to']) {
        const v = req.query[k];
        if (v === undefined || v === '') continue;
        if (!isoOk(v)) return bad(res, 'المدة غير صحيحة.') && null;
        out[k] = new Date(v).toISOString();
      }
      return out;
    }
    const reply = (req, res, uid, x) => {
      if (!on()) return bad(res, 'الفواتير والتقارير متوقفة حالياً.', 'FEATURE_DISABLED', 403);
      const r = range(req, res);
      return r && res.json({ ok: true, name: creditorName(uid), ...finance(uid, { ...r, ...x }) });
    };
    app.get('/api/me/finance', requireAppKey, requireUser, (req, res) => reply(req, res, req.user.userId, { shop: false, debts: control.get('store.debtsOn') }));
    app.get('/api/business/:ownerId/finance', requireAppKey, requireUser, (req, res) => {
      const p = enter(req, res, 'sales');
      return p ? reply(req, res, p.userId, { shop: true, debts: control.get('store.debtsOn') && can(p.userId, req.user.userId, 'debts') }) : undefined;
    });
    // فاتورة طلب سلة برقم الطلب، أو أي فاتورة برقمها: لطرفيها ومن يملك الصلاحية في المتجر فقط.
    app.get('/api/invoices/:no', requireAppKey, requireUser, (req, res) => {
      const uid = req.user.userId;
      const key = String(req.params.no).slice(0, 64);
      const o = own(store.cartOrders || {}, key);
      if (o) syncOrders((x) => x === o);
      const x = own(all(), (o && o.invoiceNo) || key);
      const seller = x && (x.sellerId === uid || can(x.sellerId, uid, 'sales') || (x.kind === 'order' && can(x.sellerId, uid, 'orders')));
      if (!x || !(seller || boughtBy(x, uid))) return bad(res, 'الفاتورة غير موجودة.', 'NOT_FOUND', 404);
      return res.json({ ok: true, invoice: view(x) });
    });
  }

  return { forSale, returned, register, all };
}

module.exports = { createInvoices };
