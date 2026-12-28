'use strict';
// طلبات السلة (المطاعم والأقسام التي فعّلت لها الإدارة السلة): وجبات من بائع واحد في طلب واحد.
// الأسعار من الإعلان في الخادم، والدفع عند الاستلام بين الطرفين.
const { settingsOf } = require('./country_env');
const { own } = require('./safe');
const { isBlocked, BLOCKED_ERROR } = require('./blocks');
const { pickMethod } = require('./payment_methods');
const { cartSection } = require('./control_content');
const { pickOptions } = require('./business_store');
const { pricingOf, quote } = require('./ride_pricing');
const { newCodes } = require('./handover');

const CART_STATUSES = ['pending', 'accepted', 'ready', 'delivered', 'rejected', 'cancelled'];
// ما يستطيعه البائع من كل حالة. المشتري يلغي قبل القبول فقط.
const NEXT = { pending: ['accepted', 'rejected'], accepted: ['ready', 'delivered'], ready: ['delivered'] };
const MAX_LINES = 30;
const MAX_QTY = 50;
const round2 = (v) => Math.round(v * 100) / 100;

function createCartOrders({ store, saveStore, control, notify, geo, str, business, handover, newShipping, returnAcceptFee }) {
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

  /** أجرة مندوب التطبيق من المتجر إلى العميل، أو null إن كان التوصيل على البائع. */
  function courierFor(sellerId, items, to) {
    if (!control.get('cart.courier') || !settingsOf(store, 'appConfig').enableShipping || !to) return null;
    const p = own(store.partners || {}, sellerId);
    const listing = own(store.listings, items[0].listingId);
    const pickup = geo(p && p.status === 'approved' && p.location) || geo(listing && listing.location);
    if (!pickup) return null;
    const active = pricingOf(store).vehicles;
    const count = items.reduce((n, i) => n + i.qty, 0);
    const vehicle = (count <= control.get('cart.motorcycleMax') ? ['motorcycle', 'sedan'] : ['sedan', 'pickup']).find((v) => active[v].active);
    if (!vehicle) return null;
    const q = quote(store, { pickup, dropoff: to, vehicle });
    return { fee: q.price, km: q.distanceKm, vehicle, vehicleLabel: q.vehicleLabel, pickup, commissionPercent: q.commissionPercent };
  }
  const shippingOf = (o) => (o.shippingId ? own(store.shippingRequests, o.shippingId) : null);

  /** يرسل الطلب لأقرب مندوب بسيارة تناسبه. */
  function callCourier(o) {
    const c = o.courier;
    const last = shippingOf(o);
    if (!c || (last && last.status !== 'cancelled')) return;
    o.calls = (o.calls || 0) + 1;
    const at = new Date().toISOString();
    const r = {
      id: `dl_${o.id.slice(0, 56)}${o.calls > 1 ? `_${o.calls}` : ''}`, kind: 'shipping', cartOrderId: o.id, sellerId: o.sellerId, sellerName: o.sellerName, goodsTotal: o.total,
      userId: o.userId, userName: o.userName, phone: o.phone, contactPhone: o.phone, createdAt: at, updatedAt: at, listingId: null,
      itemTitle: `${o.sellerName || 'طلب'}: ${summary(o)}`.slice(0, 150), service: 'delivery', parcel: null,
      ...newCodes(control, 'delivery'), pickupPhotos: [], deliveryPhotos: [],
      vehicle: c.vehicle, pickup: c.pickup, pickupLabel: o.sellerName || '', dropoff: o.location, dropoffLabel: o.address,
      // السعر وافق عليه المشتري عند الطلب، فلا يعدّله المندوب.
      distanceKm: c.km, estimatedCost: c.fee, priceMin: c.fee, priceMax: c.fee, commissionPercent: c.commissionPercent, paymentMethod: o.paymentMethod || 'cash', paymentLabel: o.paymentLabel || '',
      ...(o.sectionId ? { sectionId: o.sectionId, sectionVersion: o.sectionVersion } : {}),
      schedule: 'now', helpers: 0, note: o.note, photos: [], status: 'pending', driverName: '', driverPhone: '', finalCost: null, adminNote: '',
    };
    store.shippingRequests[r.id] = r;
    o.shippingId = r.id;
    newShipping(r);
  }

  /** يحجز كمية الطلب من المخزون، ويعيدها مرة واحدة إن أُلغي أو رُفض. */
  function syncStock(o) {
    const hold = !['cancelled', 'rejected'].includes(o.status);
    if (hold === Boolean(o.held)) return;
    o.held = hold;
    for (const i of o.items) {
      const l = own(store.listings, i.listingId);
      if (!l || !Number.isInteger(l.stock)) continue;
      const before = l.stock;
      l.stock = Math.max(0, l.stock + (hold ? -i.qty : i.qty));
      const low = control.get('store.lowStock');
      if (hold && low > 0 && before > low && l.stock <= low) notify({ title: 'كمية صنف قاربت على النفاد', body: `المتبقي من «${l.title}»: ${l.stock}`, audience: o.sellerId, kind: 'staff', ref: l.id });
    }
  }

  /** انتهى طلب السلة من غير المندوب: يُغلق توصيله إن لم يستلمه بعد. */
  function closeCourier(o) {
    syncStock(o);
    const r = shippingOf(o);
    if (!r || !['cancelled', 'rejected', 'delivered'].includes(o.status) || !['pending', 'assigned'].includes(r.status)) return;
    const driverId = r.status === 'assigned' ? r.driverId : null;
    r.status = 'cancelled';
    r.cancelReason = o.status === 'delivered' ? 'سلّمه البائع بنفسه' : 'أُلغي طلب السلة';
    r.cancelledBy = 'store';
    r.updatedAt = new Date().toISOString();
    delete r.late;
    if (driverId) {
      returnAcceptFee(r, driverId, 'إعادة عمولة القبول بعد إلغاء الطلب');
      notify({ title: 'أُلغي التوصيل ❌', body: r.itemTitle, audience: driverId, kind: 'job', ref: r.id, raw: 'body' });
    }
  }

  /** خطوة من المندوب أو الإدارة على التوصيل تنعكس على طلب السلة. */
  function followCourier(r) {
    const o = r.cartOrderId ? own(all(), r.cartOrderId) : null;
    if (!o || !['accepted', 'ready'].includes(o.status)) return;
    if (r.status === 'onTheWay') o.status = 'ready';
    else if (r.status === 'delivered') {
      o.status = 'delivered';
      notify({ title: 'وصل الطلب إلى العميل ✅', body: summary(o), audience: o.sellerId, kind: 'cart', ref: o.id, raw: 'body' });
    } else return;
    o.updatedAt = new Date().toISOString();
  }

  /** يقرأ السلة ويحسبها: { value } أو { error, code, status }. */
  function read(b, user, quoteOnly = false) {
    const id = str(b.id, 64);
    if (!/^[A-Za-z0-9_-]{3,64}$/.test(id)) return { error: 'معرّف الطلب غير صحيح.' };
    const lines = Array.isArray(b.items) ? b.items : [];
    if (!lines.length || lines.length > MAX_LINES) return { error: 'السلة فارغة أو فيها أصناف كثيرة.' };
    const items = [];
    const wanted = new Map();
    let sellerId = '';
    let section = null;
    for (const x of lines) {
      const l = own(store.listings, str(x && x.id, 64));
      const qty = x && x.qty;
      if (!Number.isInteger(qty) || qty < 1 || qty > MAX_QTY) return { error: 'الكمية غير صحيحة.' };
      const live = l && l.status === 'active' && Date.parse(l.expiresAt) > Date.now() && !l.auction && !l.isRental;
      const seller = live && own(store.users, l.userId);
      if (!live || !seller || seller.banned || !cartSection(control.content('mainSections'), l.categoryId)) {
        return { error: 'صنف في السلة لم يعد متاحاً. حدّث السلة ثم أعد الإرسال.', code: 'CART_CHANGED', status: 409, listingId: str(x && x.id, 64) };
      }
      section = section || cartSection(control.content('mainSections'), l.categoryId);
      if (sellerId && sellerId !== l.userId) return { error: 'كل طلب من مطعم أو متجر واحد.' };
      sellerId = l.userId;
      const shut = business.rules.openState(sellerId);
      if (!shut.open && !quoteOnly) return { error: shut.text, code: 'STORE_CLOSED', status: 409 };
      const left = business.rules.stockOf(l);
      wanted.set(l.id, (wanted.get(l.id) || 0) + qty);
      if (left !== null && wanted.get(l.id) > left) return { error: left ? `المتبقي من «${l.title}» هو ${left} فقط.` : `نفدت كمية «${l.title}».`, code: 'OUT_OF_STOCK', status: 409, listingId: l.id };
      const picked = pickOptions(l, x.options);
      if (picked.error) return { ...picked, status: 409, listingId: l.id };
      const line = { listingId: l.id, title: l.title, imageUrl: l.imageUrl || (l.images || [])[0] || '', price: round2(business.rules.priceOf(l) + picked.extra), qty, ...(picked.options.length ? { options: picked.options } : {}) };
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
    if (mode === 'delivery' && !business.rules.deliveryOn(sellerId)) return { error: 'التوصيل متوقف في هذا المتجر الآن. اختر الاستلام من المتجر.', code: 'DELIVERY_OFF', status: 409 };
    const location = mode === 'delivery' ? geo(b.location) : null;
    if (mode === 'delivery' && !location) return { error: 'حدد موقع التوصيل.' };
    // النسخ القديمة لا ترسل أجرة، فيبقى توصيلها على البائع كما كان.
    const courier = mode === 'delivery' && b.deliveryFee !== undefined ? courierFor(sellerId, items, location) : null;
    if (courier && !quoteOnly && b.deliveryFee !== courier.fee) return { error: 'تغيّرت أجرة التوصيل. راجعها ثم أعد الإرسال.', code: 'CART_CHANGED', status: 409 };
    if (!courier && !quoteOnly && b.deliveryFee) return { error: 'التوصيل بمندوب التطبيق غير متاح الآن. راجع الطلب ثم أعد الإرسال.', code: 'CART_CHANGED', status: 409 };
    const pay = quoteOnly ? { value: {} } : pickMethod(control, 'orders', str(b.paymentMethod, 40));
    if (pay.error) return { error: pay.error, code: 'CART_CHANGED', status: 409 };
    const at = new Date().toISOString();
    return {
      value: {
        ...pay.value,
        id, userId: user.userId, userName: user.name || '', phone: user.phone, sellerId, sellerName: nameOf(sellerId), items, total, mode, location, ...(courier ? { courier, deliveryFee: courier.fee } : {}),
        address: str(b.address, 150), note: str(b.note, 300), status: 'pending', adminNote: '', reason: '', createdAt: at, updatedAt: at, ...control.stampSection((m) => m.id === section.id),
      },
    };
  }

  /** البائع نفسه، أو موظف منحه صلاحية الطلبات. */
  const sells = (o, uid) => o.sellerId === uid || business.can(o.sellerId, uid, 'orders');
  /** ما يراه كل طرف: رقم المشتري للبائع بعد قبوله فقط، ومن عالج الطلب من فريقه. */
  function view(o, uid) {
    const { phone, handledBy, courier, calls, held, ...out } = o;
    const r = shippingOf(o);
    if (courier) out.delivery = { vehicle: courier.vehicle, vehicleLabel: courier.vehicleLabel, km: courier.km, status: r ? r.status : 'waiting' };
    if (r && r.receipt) out.delivery.receipt = r.receipt;
    if (r && ['assigned', 'onTheWay'].includes(r.status)) {
      const side = sells(o, uid) ? 'pickup' : 'delivery';
      // رمز الاستلام مع البائع وفريقه حتى يستلم المندوب، ورمز التسليم مع المشتري.
      const code = side === 'delivery' ? handover.codesFor(r, uid).deliveryCode : r.status === 'assigned' ? r.pickupCode : '';
      Object.assign(out.delivery, { code: code || '', driverName: r.driverName || '', driverPhone: side === 'delivery' || r.status === 'assigned' ? r.driverPhone || '' : '' });
    }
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

    // الطلبات التي تنتظر رد المتجر: خفيف لأن التطبيق يسأله كل ثوانٍ وهو مفتوح.
    app.get('/api/requests/cart/waiting', requireAppKey, requireUser, (req, res) => {
      const uid = req.user.userId;
      const shops = new Set([uid, ...business.ownersFor(uid, 'orders')]);
      const list = Object.values(all()).filter((o) => o.status === 'pending' && shops.has(o.sellerId)).sort((a, b) => String(a.createdAt).localeCompare(String(b.createdAt)));
      res.json({ ok: true, orders: list.slice(0, 20).map((o) => view(o, uid)) });
    });

    // أجرة التوصيل قبل الإرسال. courier فارغ يعني أن البائع يوصل بنفسه.
    app.post('/api/requests/cart/quote', requireAppKey, requireUser, (req, res) => {
      const r = read({ ...(req.body || {}), id: 'quote', mode: 'delivery', deliveryFee: 0 }, req.user, true);
      if (r.error) return bad(res, r);
      const c = r.value.courier;
      return res.json({ ok: true, courier: c ? { fee: c.fee, km: c.km, vehicle: c.vehicle, vehicleLabel: c.vehicleLabel } : null, total: r.value.total });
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
      // رقم قصير متسلسل لكل متجر، يُنادى به ويُطبع على ورقة التحضير.
      const last = Object.values(all()).filter((x) => x.sellerId === o.sellerId && x.no).sort((x, y) => String(y.createdAt).localeCompare(String(x.createdAt)))[0];
      o.no = ((last ? last.no : 0) % 999) + 1;
      all()[o.id] = o;
      syncStock(o);
      saveStore(store);
      for (const audience of [o.sellerId, ...business.staffFor(o.sellerId, 'orders')]) {
        notify({ title: 'طلب جديد من السلة 🛒', body: summary(o), audience, kind: 'cart', category: 'storeorders', ref: o.id, raw: 'body' });
      }
      return res.json({ ok: true, order: view(o, uid) });
    });

    app.post('/api/requests/cart/:id/status', requireAppKey, requireUser, (req, res) => {
      const o = own(all(), str(req.params.id, 64));
      const uid = req.user.userId;
      const selling = Boolean(o) && o.userId !== uid && sells(o, uid);
      if (!o || (o.userId !== uid && !selling)) return bad(res, { error: 'الطلب غير موجود.', code: 'NOT_FOUND', status: 404 });
      const r = change(o, { uid, selling, by: selling && o.sellerId !== uid ? { userId: uid, name: req.user.name || '' } : null }, req.body || {});
      return r ? bad(res, r) : res.json({ ok: true, order: view(o, uid) });
    });
  }

  /** ينقل الطلب إلى حالته التالية: { error, code, status } عند الرفض، أو null. [by] من عالجه غير صاحب المتجر. */
  function change(o, { uid, selling, by }, body) {
    const next = String(body.status || '');
    const allowed = selling ? NEXT[o.status] || [] : o.status === 'pending' ? ['cancelled'] : [];
    if (!allowed.includes(next)) return { error: 'لا يمكن تغيير حالة الطلب الآن.', code: 'CONFLICT', status: 409 };
    const r = shippingOf(o);
    if (selling && next === 'delivered' && r && ['assigned', 'onTheWay'].includes(r.status)) return { error: 'المندوب يوصل هذا الطلب، ويكتمل عند إدخال رمز التسليم.', code: 'CONFLICT', status: 409 };
    const reason = str(body.reason, 150);
    if (next === 'rejected' && !reason && control.get('store.rejectReason')) return { error: 'اكتب سبب الاعتذار للعميل.', code: 'REASON_REQUIRED' };
    const prep = body.prepMinutes;
    if (next === 'accepted' && control.get('store.prepTime') !== 'off') {
      if (prep !== undefined && !(Number.isInteger(prep) && prep >= 1 && prep <= 600)) return { error: 'مدة التحضير بالدقائق من 1 إلى 600.' };
      if (prep === undefined && control.get('store.prepTime') === 'required') return { error: 'حدد مدة تحضير الطلب.', code: 'PREP_REQUIRED' };
      if (prep) o.readyAt = new Date(Date.now() + prep * 60000).toISOString();
    }
    o.status = next;
    o.reason = reason;
    o.updatedAt = new Date().toISOString();
    if (by) o.handledBy = by;
    closeCourier(o);
    if (next === 'ready' || (next === 'accepted' && control.get('cart.courierWhen') === 'accepted')) callCourier(o);
    saveStore(store);
    announce(o, selling ? o.sellerId : uid);
    return null;
  }

  /** طلب لم يرد عليه المتجر ضمن المهلة التي تحددها الإدارة: يُعتذر عنه ويعود مخزونه. */
  function expire(now = Date.now()) {
    let any = false;
    for (const o of Object.values(all())) {
      if (o.status !== 'pending') continue;
      const limit = control.inCountry(((store.users || {})[o.sellerId] || {}).country || 'SA', () => control.get('store.autoRejectMin'));
      if (!limit || now - Date.parse(o.createdAt) < limit * 60000) continue;
      Object.assign(o, { status: 'rejected', reason: 'لم يرد المتجر في الوقت المحدد', updatedAt: new Date(now).toISOString() });
      closeCourier(o);
      announce(o, '');
      any = true;
    }
    if (any) saveStore(store);
  }
  setInterval(expire, 60000).unref();

  const TITLES = { accepted: 'قُبل طلبك ✅', ready: 'طلبك جاهز 🍽️', delivered: 'اكتمل طلبك', rejected: 'اعتذر البائع عن طلبك', cancelled: 'أُلغي الطلب' };
  /** يبلغ الطرف الآخر. تغيير الإدارة ([by] ليس طرفاً) يصل للطرفين. */
  function announce(o, by) {
    for (const audience of [o.userId, o.sellerId]) {
      if (audience !== by) notify({ title: TITLES[o.status], body: [summary(o), o.reason, o.adminNote].filter(Boolean).join(' • '), audience, kind: 'cart', ref: o.id, raw: 'body' });
    }
  }

  return { register, view, change, announce, expire, closeCourier, followCourier, all, STATUSES: CART_STATUSES };
}

module.exports = { createCartOrders };
