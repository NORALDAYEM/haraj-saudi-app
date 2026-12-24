'use strict';
// طلبات السلة (المطاعم والأقسام التي فعّلت لها الإدارة السلة): وجبات من بائع واحد في طلب واحد.
// الأسعار من الإعلان في الخادم، والدفع عند الاستلام بين الطرفين.
const { own } = require('./safe');
const { isBlocked, BLOCKED_ERROR } = require('./blocks');
const { cartSection } = require('./control_content');
const { pickOptions } = require('./business_store');

const CART_STATUSES = ['pending', 'accepted', 'ready', 'delivered', 'rejected', 'cancelled'];
// ما يستطيعه البائع من كل حالة. المشتري يلغي قبل القبول فقط.
const NEXT = { pending: ['accepted', 'rejected'], accepted: ['ready', 'delivered'], ready: ['delivered'] };
const MAX_LINES = 30;
const MAX_QTY = 50;
const round2 = (v) => Math.round(v * 100) / 100;

function createCartOrders({ store, saveStore, control, notify, geo, str, business }) {
  const ensure = () => {
    store.cartOrders = store.cartOrders && typeof store.cartOrders === 'object' ? store.cartOrders : {};
  };
  ensure();
  const all = () => (ensure(), store.cartOrders);
  const nameOf = (uid) => {
    const p = own(store.partners || {}, uid);
    return (p && p.status === 'approved' && p.businessName) || (own(store.users, uid) || {}).name || '';
  };
  const lineKey = (i) => [i.listingId, ...(i.options || []).map((x) => x.id).sort()].join('+');
  const summary = (o) => o.items.map((i) => (i.qty > 1 ? `${i.title} ×${i.qty}` : i.title)).join('، ').slice(0, 200);

  /** يقرأ السلة ويحسبها: { value } أو { error, code, status }. */
  function read(b, user) {
    const id = str(b.id, 64);
    if (!/^[A-Za-z0-9_-]{3,64}$/.test(id)) return { error: 'معرّف الطلب غير صحيح.' };
    const lines = Array.isArray(b.items) ? b.items : [];
    if (!lines.length || lines.length > MAX_LINES) return { error: 'السلة فارغة أو فيها أصناف كثيرة.' };
    const items = [];
    let sellerId = '';
    for (const x of lines) {
      const l = own(store.listings, str(x && x.id, 64));
      const qty = x && x.qty;
      if (!Number.isInteger(qty) || qty < 1 || qty > MAX_QTY) return { error: 'الكمية غير صحيحة.' };
      const live = l && l.status === 'active' && Date.parse(l.expiresAt) > Date.now() && !l.auction && !l.isRental;
      const seller = live && own(store.users, l.userId);
      if (!live || !seller || seller.banned || !cartSection(control.content('mainSections'), l.categoryId)) {
        return { error: 'صنف في السلة لم يعد متاحاً. حدّث السلة ثم أعد الإرسال.', code: 'CART_CHANGED', status: 409, listingId: str(x && x.id, 64) };
      }
      if (sellerId && sellerId !== l.userId) return { error: 'كل طلب من مطعم أو متجر واحد.' };
      sellerId = l.userId;
      const picked = pickOptions(l, x.options);
      if (picked.error) return { ...picked, status: 409, listingId: l.id };
      const line = { listingId: l.id, title: l.title, imageUrl: l.imageUrl || (l.images || [])[0] || '', price: round2((Number(l.priceSar) || 0) + picked.extra), qty, ...(picked.options.length ? { options: picked.options } : {}) };
      // الصنف نفسه بإضافات مختلفة سطر آخر.
      if (items.some((i) => lineKey(i) === lineKey(line))) return { error: 'صنف مكرر في السلة.' };
      items.push(line);
    }
    if (sellerId === user.userId) return { error: 'لا يمكنك الطلب من نفسك.' };
    if (isBlocked(store, user.userId, sellerId)) return { ...BLOCKED_ERROR, status: 403 };
    const total = round2(items.reduce((s, i) => s + i.price * i.qty, 0));
    // السعر الذي وافق عليه المشتري هو ما يُسجَّل، فلا يتغير عليه بعد الضغط.
    if (typeof b.total !== 'number' || Math.abs(b.total - total) > 0.01) return { error: 'تغيّر سعر صنف في السلة. حدّث السلة ثم أعد الإرسال.', code: 'CART_CHANGED', status: 409 };
    const mode = b.mode === 'pickup' ? 'pickup' : 'delivery';
    const location = mode === 'delivery' ? geo(b.location) : null;
    if (mode === 'delivery' && !location) return { error: 'حدد موقع التوصيل.' };
    const at = new Date().toISOString();
    return {
      value: {
        id, userId: user.userId, userName: user.name || '', phone: user.phone, sellerId, sellerName: nameOf(sellerId), items, total, mode, location,
        address: str(b.address, 150), note: str(b.note, 300), status: 'pending', adminNote: '', reason: '', createdAt: at, updatedAt: at,
      },
    };
  }

  /** البائع نفسه، أو موظف منحه صلاحية الطلبات. */
  const sells = (o, uid) => o.sellerId === uid || business.can(o.sellerId, uid, 'orders');
  /** ما يراه كل طرف: رقم المشتري للبائع بعد قبوله فقط، ومن عالج الطلب من فريقه. */
  function view(o, uid) {
    const { phone, handledBy, ...out } = o;
    if (!sells(o, uid)) return out;
    if (handledBy) out.handledBy = handledBy;
    if (['accepted', 'ready'].includes(o.status)) out.phone = phone;
    return out;
  }

  function register(app, { requireAppKey, requireUser }) {
    const bad = (res, r) => res.status(r.status || 400).json({ error: r.error, code: r.code || 'INVALID_INPUT', listingId: r.listingId });

    app.get('/api/requests/cart', requireAppKey, requireUser, (req, res) => {
      const uid = req.user.userId;
      const shops = new Set([uid, ...business.ownersFor(uid, 'orders')]);
      const pick = (test) => Object.values(all()).filter(test).sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt))).slice(0, 100).map((o) => view(o, uid));
      res.json({ ok: true, mine: pick((o) => o.userId === uid), incoming: pick((o) => shops.has(o.sellerId)) });
    });

    app.post('/api/requests/cart', requireAppKey, requireUser, (req, res) => {
      const b = req.body && typeof req.body === 'object' ? req.body : {};
      const uid = req.user.userId;
      const old = own(all(), str(b.id, 64));
      // إعادة إرسال الطلب نفسه بعد انقطاع لا تنشئ طلباً ثانياً.
      if (old) return old.userId === uid ? res.json({ ok: true, order: view(old, uid), duplicate: true }) : bad(res, { error: 'معرّف الطلب مستخدم.', code: 'CONFLICT', status: 409 });
      const r = read(b, req.user);
      if (r.error) return bad(res, r);
      if (Object.values(all()).filter((o) => o.userId === uid && o.status === 'pending').length >= control.get('cart.maxOpen')) {
        return bad(res, { error: 'لديك طلبات كثيرة بانتظار القبول.', code: 'RATE_LIMITED', status: 429 });
      }
      const o = r.value;
      all()[o.id] = o;
      saveStore(store);
      for (const audience of [o.sellerId, ...business.staffFor(o.sellerId, 'orders')]) {
        notify({ title: 'طلب جديد من السلة 🛒', body: summary(o), audience, kind: 'cart', ref: o.id, raw: 'body' });
      }
      return res.json({ ok: true, order: view(o, uid) });
    });

    app.post('/api/requests/cart/:id/status', requireAppKey, requireUser, (req, res) => {
      const o = own(all(), str(req.params.id, 64));
      const uid = req.user.userId;
      const selling = Boolean(o) && o.userId !== uid && sells(o, uid);
      if (!o || (o.userId !== uid && !selling)) return bad(res, { error: 'الطلب غير موجود.', code: 'NOT_FOUND', status: 404 });
      const next = String((req.body || {}).status || '');
      const allowed = selling ? NEXT[o.status] || [] : o.status === 'pending' ? ['cancelled'] : [];
      if (!allowed.includes(next)) return bad(res, { error: 'لا يمكن تغيير حالة الطلب الآن.', code: 'CONFLICT', status: 409 });
      o.status = next;
      o.reason = str((req.body || {}).reason, 150);
      o.updatedAt = new Date().toISOString();
      if (selling && o.sellerId !== uid) o.handledBy = { userId: uid, name: req.user.name || '' };
      saveStore(store);
      announce(o, selling ? o.sellerId : uid);
      return res.json({ ok: true, order: view(o, uid) });
    });
  }

  const TITLES = { accepted: 'قُبل طلبك ✅', ready: 'طلبك جاهز 🍽️', delivered: 'اكتمل طلبك', rejected: 'اعتذر البائع عن طلبك', cancelled: 'أُلغي الطلب' };
  /** يبلغ الطرف الآخر. تغيير الإدارة ([by] ليس طرفاً) يصل للطرفين. */
  function announce(o, by) {
    for (const audience of [o.userId, o.sellerId]) {
      if (audience !== by) notify({ title: TITLES[o.status], body: [summary(o), o.reason, o.adminNote].filter(Boolean).join(' • '), audience, kind: 'cart', ref: o.id, raw: 'body' });
    }
  }

  return { register, announce, all, STATUSES: CART_STATUSES };
}

module.exports = { createCartOrders };
