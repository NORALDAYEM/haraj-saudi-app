'use strict';
// إدارة المتجر لحسابات الأعمال (مطعم، متجر، معرض...): قائمة الأصناف بمكوناتها ومقبلاتها، وأقسام المتجر
// بصورها، وموظفون لكل منهم حسابه وصلاحياته. الموظف يدخل برقمه هو ولا يعرف كلمة مرور صاحب المتجر.
const { settingsOf } = require('./country_env');
const crypto = require('crypto');
const { own } = require('./safe');
const { restrictionOf } = require('./user_actions');
const { createStoreRules } = require('./store_rules');
const { createStoreBooks } = require('./store_books');
const { pickMethod } = require('./payment_methods');

const PERMS = {
  items: { label: 'الأصناف', help: 'إضافة صنف وتعديل اسمه وصوره ومكوناته وتوفره' },
  prices: { label: 'الأسعار', help: 'أسعار الأصناف والإضافات' },
  sections: { label: 'الأقسام', help: 'إضافة أقسام المتجر وترتيبها وصورها' },
  orders: { label: 'الطلبات', help: 'قبول الطلبات وتحديث حالتها' },
  sales: { label: 'المبيعات والمخزون', help: 'البيع الفوري والإرجاع وقائمة المخزون والمباع، بلا التكلفة والربح' },
  debts: { label: 'المديونيات', help: 'البيع على الحساب وتسجيل الديون والدفعات' },
  remove: { label: 'الحذف', help: 'حذف صنف نهائياً' },
};
const PERM_IDS = Object.keys(PERMS);
const DAY = 86400000;
const clean = (v, n) => String(v === undefined || v === null || typeof v === 'object' ? '' : v).replace(/\s+/g, ' ').trim().slice(0, n);
const round2 = (v) => Math.round(v * 100) / 100;
const arr = (v) => (Array.isArray(v) ? v : []);

/** المكونات ومجموعات الإضافات (مقبلات، حجم...) بعد التحقق: { value } أو { error }. */
function readMenu(raw, control) {
  if (raw === undefined || raw === null) return { value: null };
  if (typeof raw !== 'object' || Array.isArray(raw)) return { error: 'بيانات القائمة غير صحيحة.' };
  const ingredients = [...new Set(arr(raw.ingredients).map((x) => clean(x, 40)).filter(Boolean))].slice(0, 30);
  const maxGroups = control.get('store.maxGroups');
  const maxOptions = control.get('store.maxOptions');
  if (arr(raw.groups).length > maxGroups) return { error: `الحد الأعلى ${maxGroups} مجموعات لكل صنف.` };
  const used = new Set();
  const idOf = (v, prefix) => {
    let id = /^[a-z0-9]{2,16}$/.test(String(v || '')) ? String(v) : '';
    while (!id || used.has(id)) id = prefix + crypto.randomBytes(5).toString('hex');
    used.add(id);
    return id;
  };
  const groups = [];
  for (const g of arr(raw.groups)) {
    const name = clean(g && g.name, 30);
    if (!name) return { error: 'اكتب اسم كل مجموعة، مثل: المقبلات.' };
    const list = arr(g.options);
    if (!list.length) return { error: `أضف خياراً واحداً على الأقل إلى «${name}».` };
    if (list.length > maxOptions) return { error: `الحد الأعلى ${maxOptions} خياراً في «${name}».` };
    const options = [];
    for (const o of list) {
      const label = clean(o && o.name, 40);
      const price = o && (o.price === undefined || o.price === '' ? 0 : o.price);
      if (!label) return { error: `اكتب اسم كل خيار في «${name}».` };
      if (typeof price !== 'number' || !(price >= 0 && price <= 100000)) return { error: `سعر «${label}» غير صحيح.` };
      options.push({ id: idOf(o.id, 'o'), name: label, price: round2(price), active: o.active !== false });
    }
    const min = Number.isInteger(g.min) ? g.min : 0;
    const max = Number.isInteger(g.max) ? g.max : options.length;
    if (min < 0 || max < 1 || min > max || max > options.length) return { error: `عدد الاختيارات في «${name}» غير صحيح.` };
    groups.push({ id: idOf(g.id, 'g'), name, min, max, options });
  }
  return { value: ingredients.length || groups.length ? { ingredients, groups } : null };
}

/** اختيارات المشتري من مجموعات الصنف: { options, extra } أو { error }. السعر من الخادم. */
function pickOptions(listing, ids) {
  const wanted = [...new Set(arr(ids).map((x) => String(x)))];
  const options = [];
  for (const g of arr(listing.menu && listing.menu.groups)) {
    const hit = g.options.filter((o) => o.active && wanted.includes(o.id));
    if (hit.length < g.min) return { error: `اختر من «${g.name}» لصنف «${listing.title}».`, code: 'OPTIONS_REQUIRED' };
    if (hit.length > g.max) return { error: `أكثر عدد في «${g.name}» هو ${g.max}.`, code: 'OPTIONS_REQUIRED' };
    options.push(...hit.map((o) => ({ id: o.id, name: o.name, price: o.price, group: g.name })));
  }
  if (options.length !== wanted.length) return { error: 'خيار في السلة لم يعد متاحاً. حدّث السلة ثم أعد الإرسال.', code: 'CART_CHANGED' };
  return { options, extra: options.reduce((s, o) => s + o.price, 0) };
}

const pricesOf = (menu) => JSON.stringify(arr(menu && menu.groups).flatMap((g) => g.options.map((o) => [o.id, o.price])).sort());

// ما عدا الأسعار من قائمة الصنف: أسماء ومكونات وتوفر وحدود.
const shapeOf = (menu) => JSON.stringify(menu || null, (k, v) => (k === 'price' ? undefined : v));

function createBusinessStore({ store, saveStore, control, notify }) {
  const rules = createStoreRules({ store, control });
  const { readShop } = rules;
  const all = () => {
    store.storeStaff = store.storeStaff && typeof store.storeStaff === 'object' ? store.storeStaff : {};
    return store.storeStaff;
  };
  all();
  /** حساب أعمال معتمد له متجر (كل الأنواع عدا السائق)، وصاحبه غير محظور. */
  function open(ownerId) {
    const p = own(store.partners || {}, ownerId);
    const u = own(store.users, ownerId);
    return p && u && !u.banned && p.status === 'approved' && p.type !== 'driver' ? p : null;
  }
  const staffOn = () => control.get('store.staffOn');
  const active = (m) => m.status === 'active' && m.userId;
  const memberOf = (ownerId, uid) => Object.values(all()).find((m) => m.ownerId === ownerId && m.userId === uid && active(m));
  /** صاحب المتجر له كل شيء، والموظف ما منحه صاحبه. */
  function can(ownerId, uid, perm) {
    if (!open(ownerId)) return false;
    if (ownerId === uid) return true;
    const m = staffOn() && memberOf(ownerId, uid);
    if (!m || !m.perms.includes(perm)) return false;
    // منع صاحب المتجر من النشر لا يلتف عليه موظفه.
    const r = ['orders', 'sales', 'debts'].includes(perm) ? null : restrictionOf(own(store.users, ownerId));
    return !(r && r.ids.includes('publish'));
  }
  const books = createStoreBooks({ store, saveStore, control, notify, rules, can, pickOptions });
  const ownersFor = (uid, perm) => Object.values(all()).filter((m) => m.userId === uid && can(m.ownerId, uid, perm)).map((m) => m.ownerId);
  const staffFor = (ownerId, perm) => Object.values(all()).filter((m) => m.ownerId === ownerId && active(m) && can(ownerId, m.userId, perm)).map((m) => m.userId);
  const sectionsOf = (p) => arr(p.sections).map((name) => ({ name, imageUrl: own(p.sectionPhotos || {}, name) || '' }));

  const STAFF_FIELDS = ['title', 'description', 'priceSar', 'condition', 'images', 'coverUrl', 'section', 'menu', 'status', 'attributes', 'stock', 'sale'];
  /** سبب رفض تعديل الموظف لصنف، أو null. */
  function staffEditError(l, uid, body, menu) {
    const no = (error) => ({ error, code: 'FORBIDDEN' });
    if (l.isAuction) return no('المزادات يديرها صاحب المتجر فقط.');
    const keys = Object.keys(body).filter((k) => body[k] !== undefined);
    if (keys.some((k) => !STAFF_FIELDS.includes(k))) return no('هذا التعديل لصاحب المتجر فقط.');
    const price = (body.priceSar !== undefined && Number(body.priceSar) !== l.priceSar) || (body.menu !== undefined && pricesOf(menu) !== pricesOf(l.menu)) || body.sale !== undefined;
    if (price && !can(l.userId, uid, 'prices')) return no('لا تملك صلاحية تعديل الأسعار.');
    if (keys.some((k) => (k === 'menu' ? shapeOf(menu) !== shapeOf(l.menu) : !['priceSar', 'sale'].includes(k))) && !can(l.userId, uid, 'items')) return no('لا تملك صلاحية تعديل الأصناف.');
    return null;
  }

  const staffView = (m, phone = (v) => v) => {
    const u = own(store.users, m.userId) || {};
    return { id: m.id, userId: m.userId || '', name: m.name || u.name || '', job: m.job || '', phone: phone(m.phone), avatarUrl: u.avatarUrl || '', perms: m.perms, status: m.status, createdAt: m.createdAt, joinedAt: m.joinedAt || null, lastSeenAt: active(m) ? u.lastSeenAt || null : null };
  };
  const storeView = (ownerId) => {
    const p = own(store.partners, ownerId);
    return { ownerId, name: p.businessName, type: p.type, typeLabel: control.optionLabel('partner.types', p.type) || p.type, logoUrl: p.logoUrl || '' };
  };

  const invitesFor = (user) => (staffOn() ? Object.values(all()).filter((m) => m.status === 'invited' && m.phone === user.phone && open(m.ownerId)) : []);
  /** المتاجر التي يعمل فيها المستخدم والدعوات التي وصلته. */
  function workOf(user) {
    const uid = user.userId;
    const card = (m, perms) => ({ id: m.id, ...storeView(m.ownerId), job: m.job || '', perms });
    return {
      jobs: Object.values(all()).filter((m) => m.userId === uid && PERM_IDS.some((x) => can(m.ownerId, uid, x))).map((m) => card(m, PERM_IDS.filter((x) => can(m.ownerId, uid, x)))),
      invites: invitesFor(user).map((m) => card(m, m.perms)),
    };
  }

  function register(app, { requireAppKey, requireUser, requirePerm, audit, inScope, phoneFor, normalizePhone, publicListing, photoUrl, geo, userIdForPhone }) {
    const bad = (res, error, code = 'INVALID_INPUT', status = 400) => res.status(status).json({ error, code });
    /** يفتح متجراً لصاحبه أو لموظف له [perm] (أو أي صلاحية)، وإلا يرد بالرفض. */
    function enter(req, res, perm) {
      const ownerId = String(req.params.ownerId || '').slice(0, 64);
      const uid = req.user.userId;
      const ok = perm === 'owner' ? ownerId === uid && open(ownerId) : perm ? can(ownerId, uid, perm) : PERM_IDS.some((x) => can(ownerId, uid, x));
      if (ok) return own(store.partners, ownerId);
      bad(res, perm === 'owner' ? 'هذا الإجراء لصاحب المتجر فقط.' : 'لا تملك صلاحية في هذا المتجر.', 'FORBIDDEN', 403);
      return null;
    }

    books.register(app, { requireAppKey, requireUser, enter, bad, normalizePhone, pickMethod, userIdForPhone });

    // المتاجر التي أعمل فيها والدعوات التي وصلتني.
    app.get('/api/business', requireAppKey, requireUser, (req, res) => res.json({ ok: true, ...workOf(req.user) }));

    app.post('/api/business/invites/:id', requireAppKey, requireUser, (req, res) => {
      const m = own(all(), String(req.params.id));
      if (!m || !invitesFor(req.user).includes(m)) return bad(res, 'الدعوة لم تعد متاحة.', 'NOT_FOUND', 404);
      const accept = (req.body || {}).accept;
      if (typeof accept !== 'boolean') return bad(res, 'اقبل الدعوة أو ارفضها.');
      m.status = accept ? 'active' : 'declined';
      if (accept) {
        m.userId = req.user.userId;
        m.joinedAt = new Date().toISOString();
      }
      saveStore(store);
      const who = m.name || req.user.name || 'الموظف';
      if (accept) notify({ title: 'انضم موظف إلى متجرك', body: `قبل ${who} الدعوة ويمكنه العمل الآن.`, audience: m.ownerId, kind: 'staff' });
      else notify({ title: 'اعتذر عن دعوتك', body: `رفض ${who} دعوة العمل في متجرك.`, audience: m.ownerId, kind: 'staff' });
      return res.json({ ok: true });
    });

    app.post('/api/business/:ownerId/leave', requireAppKey, requireUser, (req, res) => {
      const m = memberOf(String(req.params.ownerId), req.user.userId);
      if (!m) return bad(res, 'لست موظفاً في هذا المتجر.', 'NOT_FOUND', 404);
      delete all()[m.id];
      saveStore(store);
      notify({ title: 'غادر موظف متجرك', body: `غادر ${m.name || req.user.name || 'موظف'} فريق العمل.`, audience: m.ownerId, kind: 'staff' });
      return res.json({ ok: true });
    });

    app.get('/api/business/:ownerId', requireAppKey, requireUser, (req, res) => {
      const p = enter(req, res);
      if (!p) return;
      const uid = req.user.userId;
      const mine = p.userId === uid;
      const items = Object.values(store.listings).filter((l) => l.userId === p.userId && ['active', 'paused', 'sold'].includes(l.status))
        .sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt))).slice(0, 500);
      res.json({
        ok: true,
        store: storeView(p.userId),
        owner: mine,
        ...rules.shopView(p),
        perms: PERM_IDS.filter((x) => can(p.userId, uid, x)),
        sections: sectionsOf(p),
        items: items.map((l) => ({ ...publicListing(l, uid), ...(l.sale ? { itemSale: l.sale } : {}), expired: Date.parse(l.expiresAt) <= Date.now() })),
        pending: can(p.userId, uid, 'orders') ? Object.values(store.cartOrders || {}).filter((o) => o.sellerId === p.userId && o.status === 'pending').length : 0,
        location: p.location || null,
        staff: mine && staffOn() ? Object.values(all()).filter((m) => m.ownerId === uid).map((m) => staffView(m)) : [],
        staffOn: staffOn(),
        // سعر نشر الصنف لصاحب المتجر فقط: يُخصم من رصيده.
        ...(mine && control.get('store.costsOn') ? { costs: books.costsFor(items) } : {}),
        ...(mine ? { itemCost: control.get('appConfig.listingsPaid') === false ? 0 : Number(settingsOf(store, 'appConfig').partnerListingCostCoins) || 0 } : {}),
        permLabels: Object.fromEntries(PERM_IDS.map((k) => [k, PERMS[k]])),
        limits: { groups: control.get('store.maxGroups'), options: control.get('store.maxOptions'), sections: control.get('store.maxSections'), staff: control.get('store.maxStaff'), photos: control.get('store.minPhotos') },
      });
    });

    // القائمة كاملة بترتيبها. from: الاسم السابق، فتنتقل أصنافه إلى الاسم الجديد.
    app.put('/api/business/:ownerId/sections', requireAppKey, requireUser, (req, res) => {
      const p = enter(req, res, 'sections');
      if (!p) return;
      const list = arr((req.body || {}).sections);
      const max = control.get('store.maxSections');
      if (list.length > max) return bad(res, `الحد الأعلى ${max} قسماً.`);
      const names = [];
      const photos = {};
      const moved = new Map();
      for (const s of list) {
        const name = clean(s && s.name, 30);
        const from = clean(s && s.from, 30);
        const url = String((s && s.imageUrl) || '');
        if (!name) return bad(res, 'اكتب اسم كل قسم.');
        if (names.includes(name)) return bad(res, `القسم «${name}» مكرر.`);
        if (url && !photoUrl(url)) return bad(res, 'ارفع صورة القسم أولاً.', 'MEDIA_REQUIRED');
        names.push(name);
        if (url) photos[name] = url;
        moved.set(from || name, name);
      }
      const before = arr(p.sections);
      for (const l of Object.values(store.listings)) {
        if (l.userId === p.userId && l.section && before.includes(l.section)) l.section = moved.get(l.section) || '';
      }
      p.sections = names;
      p.sectionPhotos = photos;
      saveStore(store);
      return res.json({ ok: true, sections: sectionsOf(p) });
    });

    // استقبال الطلبات لمن يعالجها، والخصم لمن يملك الأسعار، وساعات العمل لصاحب المتجر.
    app.patch('/api/business/:ownerId', requireAppKey, requireUser, (req, res) => {
      const b = req.body && typeof req.body === 'object' ? req.body : {};
      const need = [['hours', 'owner'], ['sale', 'prices'], ['closed', 'orders'], ['delivery', 'owner']].filter(([k]) => b[k] !== undefined).map(([, x]) => x);
      if (!need.length) return bad(res, 'لا يوجد ما يُعدَّل.');
      let p;
      for (const x of need) {
        p = enter(req, res, x);
        if (!p) return;
      }
      const v = readShop(b);
      if (v.error) return bad(res, v.error, v.code);
      Object.assign(p, v.value);
      saveStore(store);
      return res.json({ ok: true, ...rules.shopView(p) });
    });

    // موقع المتجر: يُستخدم لكل صنف جديد، فلا يُطلب من الموظف في كل مرة.
    app.put('/api/business/:ownerId/location', requireAppKey, requireUser, (req, res) => {
      const p = enter(req, res, 'owner');
      if (!p) return;
      const at = geo((req.body || {}).location);
      if (!at) return bad(res, 'حدد موقع المتجر.', 'LOCATION_REQUIRED');
      p.location = at;
      p.place = null;
      saveStore(store);
      return res.json({ ok: true, location: at });
    });

    // ── الموظفون: لصاحب المتجر فقط ──
    const permsOf = (v) => PERM_IDS.filter((x) => arr(v).includes(x));
    app.post('/api/business/:ownerId/staff', requireAppKey, requireUser, (req, res) => {
      const p = enter(req, res, 'owner');
      if (!p) return;
      if (!staffOn()) return bad(res, 'إضافة الموظفين متوقفة حالياً.', 'FEATURE_DISABLED', 403);
      const b = req.body || {};
      const phone = normalizePhone(b.phone, b.country);
      if (!phone) return bad(res, 'رقم الجوال غير صحيح.', 'INVALID_PHONE');
      const name = clean(b.name, 40);
      if (name.length < 2) return bad(res, 'اكتب اسم الموظف.');
      const perms = permsOf(b.perms);
      if (!perms.length) return bad(res, 'اختر صلاحية واحدة على الأقل.');
      if (phone.e164 === req.user.phone) return bad(res, 'هذا رقمك أنت. أضف رقم الموظف.');
      const team = Object.values(all()).filter((m) => m.ownerId === p.userId);
      const old = team.find((m) => m.phone === phone.e164);
      if (old && old.status !== 'declined') return bad(res, 'هذا الرقم مضاف من قبل.', 'CONFLICT', 409);
      const max = control.get('store.maxStaff');
      if (team.filter((m) => m !== old).length >= max) return bad(res, `الحد الأعلى ${max} موظفاً.`, 'LIMIT', 409);
      // الحذف والإضافة المتكررة لا يغرقان رقماً بالدعوات.
      p.staffInvites = arr(p.staffInvites).filter((x) => Date.now() - Date.parse(x) < DAY);
      if (p.staffInvites.length >= max * 2) return bad(res, 'أرسلت دعوات كثيرة اليوم. حاول غداً.', 'RATE_LIMITED', 429);
      const at = new Date().toISOString();
      p.staffInvites.push(at);
      if (old) delete all()[old.id];
      const id = 'sf' + crypto.randomBytes(8).toString('hex');
      const m = { id, ownerId: p.userId, userId: '', phone: phone.e164, name, job: clean(b.job, 30), perms, status: 'invited', createdAt: at };
      all()[id] = m;
      saveStore(store);
      const u = Object.values(store.users).find((x) => x.phone === m.phone && !x.banned);
      if (u) notify({ title: 'دعوة عمل', body: `يدعوك ${p.businessName} للعمل في متجره. افتح «حسابي» للقبول أو الرفض.`, audience: u.userId, kind: 'staff' });
      // الرد واحد سواء كان الرقم مسجلاً أم لا، فلا يُستخدم لمعرفة المسجلين.
      return res.status(201).json({ ok: true, member: staffView(m) });
    });

    const member = (req, res) => {
      const p = enter(req, res, 'owner');
      if (!p) return null;
      const m = own(all(), String(req.params.id));
      if (m && m.ownerId === p.userId) return m;
      bad(res, 'الموظف غير موجود.', 'NOT_FOUND', 404);
      return null;
    };
    app.patch('/api/business/:ownerId/staff/:id', requireAppKey, requireUser, (req, res) => {
      const m = member(req, res);
      if (!m) return;
      const b = req.body || {};
      const next = {};
      if (b.name !== undefined) {
        next.name = clean(b.name, 40);
        if (next.name.length < 2) return bad(res, 'اكتب اسم الموظف.');
      }
      if (b.job !== undefined) next.job = clean(b.job, 30);
      if (b.perms !== undefined) {
        next.perms = permsOf(b.perms);
        if (!next.perms.length) return bad(res, 'اختر صلاحية واحدة على الأقل.');
      }
      if (b.active !== undefined) {
        if (typeof b.active !== 'boolean' || !['active', 'paused'].includes(m.status)) return bad(res, 'لم يقبل الموظف الدعوة بعد.', 'CONFLICT', 409);
        if (m.stoppedBy && b.active) return bad(res, 'أوقفت الإدارة هذا الموظف.', 'FORBIDDEN', 403);
        next.status = b.active ? 'active' : 'paused';
      }
      Object.assign(m, next);
      saveStore(store);
      return res.json({ ok: true, member: staffView(m) });
    });
    app.delete('/api/business/:ownerId/staff/:id', requireAppKey, requireUser, (req, res) => {
      const m = member(req, res);
      if (!m) return;
      if (m.stoppedBy) return bad(res, 'أوقفت الإدارة هذا الموظف.', 'FORBIDDEN', 403);
      delete all()[m.id];
      saveStore(store);
      if (m.userId) notify({ title: 'انتهى عملك في المتجر', body: `أزالك ${storeView(m.ownerId).name} من فريق العمل.`, audience: m.userId, kind: 'staff' });
      return res.json({ ok: true });
    });

    // ── الإدارة: متجر حساب الأعمال وموظفوه ──
    app.get('/api/admin/partners/:userId/store', requirePerm('partners.manage', 'partners.view', 'partners.suspend'), (req, res) => {
      const p = own(store.partners, String(req.params.userId));
      if (!p || p.type === 'driver' || !inScope(req.admin, p.userId)) return bad(res, 'المتجر غير موجود.', 'NOT_FOUND', 404);
      const items = Object.values(store.listings).filter((l) => l.userId === p.userId && l.status === 'active');
      const sold = books.soldBy(p.userId);
      return res.json({
        ok: true,
        ...rules.shopView(p),
        // بلا تكلفة ولا ربح: هما لصاحب المتجر وحده.
        list: items.slice(0, 300).map((l) => ({ id: l.id, sold: own(sold, l.id) || 0, title: l.title, priceSar: l.priceSar, stock: Number.isInteger(l.stock) ? l.stock : null, sale: l.sale || null, price: rules.priceOf(l) })),
        sections: sectionsOf(p).map((s) => ({ ...s, count: items.filter((l) => l.section === s.name).length })),
        items: items.length,
        withMenu: items.filter((l) => l.menu).length,
        orders: Object.values(store.cartOrders || {}).filter((o) => o.sellerId === p.userId).length,
        staff: Object.values(all()).filter((m) => m.ownerId === p.userId).map((m) => ({ ...staffView(m, (v) => phoneFor(req.admin, v)), stopped: Boolean(m.stoppedBy) })),
        permLabels: Object.fromEntries(PERM_IDS.map((k) => [k, PERMS[k].label])),
      });
    });
    const adminShop = (req, res) => {
      const p = own(store.partners, String(req.params.userId));
      if (p && p.type !== 'driver' && inScope(req.admin, p.userId)) return p;
      bad(res, 'المتجر غير موجود.', 'NOT_FOUND', 404);
      return null;
    };
    // الإدارة تعدّل ساعات المتجر واستقباله وخصمه، ومخزون أي صنف وعرضه.
    app.patch('/api/admin/partners/:userId/store', requirePerm('partners.manage'), (req, res) => {
      const p = adminShop(req, res);
      if (!p) return;
      const v = readShop(req.body || {});
      if (v.error || !Object.keys(v.value).length) return bad(res, v.error || 'لا يوجد ما يُعدَّل.', v.code);
      Object.assign(p, v.value);
      saveStore(store);
      audit(req, 'partner.store', { userId: p.userId, ...v.value });
      notify({ title: 'عدّلت الإدارة إعدادات متجرك', body: 'راجع ساعات العمل والخصم واستقبال الطلبات في «إدارة المتجر».', audience: p.userId, kind: 'staff' });
      return res.json({ ok: true, ...rules.shopView(p) });
    });
    app.patch('/api/admin/partners/:userId/store/items/:itemId', requirePerm('partners.manage'), (req, res) => {
      const p = adminShop(req, res);
      if (!p) return;
      const l = own(store.listings, String(req.params.itemId));
      if (!l || l.userId !== p.userId || l.status === 'deleted') return bad(res, 'الصنف غير موجود.', 'NOT_FOUND', 404);
      const v = rules.readItem(req.body || {}, l.priceSar);
      if (v.error || !Object.keys(v.value).length) return bad(res, v.error || 'لا يوجد ما يُعدَّل.', v.code);
      rules.applyItem(l, v.value);
      saveStore(store);
      audit(req, 'partner.item', { userId: p.userId, listing: l.id, ...v.value });
      return res.json({ ok: true });
    });
    app.patch('/api/admin/partners/:userId/staff/:id', requirePerm('partners.suspend'), (req, res) => {
      const m = own(all(), String(req.params.id));
      const stop = (req.body || {}).stopped;
      if (!m || m.ownerId !== String(req.params.userId) || !inScope(req.admin, m.ownerId)) return bad(res, 'الموظف غير موجود.', 'NOT_FOUND', 404);
      if (typeof stop !== 'boolean' || !['active', 'paused'].includes(m.status)) return bad(res, 'لم يقبل الموظف الدعوة بعد.', 'CONFLICT', 409);
      m.status = stop ? 'paused' : 'active';
      m.stoppedBy = stop ? req.admin.username : '';
      saveStore(store);
      audit(req, 'partner.staff', { userId: m.ownerId, staff: m.userId, stopped: stop });
      notify({ title: stop ? 'أوقفت الإدارة موظفاً في متجرك' : 'أعادت الإدارة موظفاً في متجرك', body: m.name, audience: m.ownerId, kind: 'staff', raw: 'body' });
      return res.json({ ok: true });
    });
  }

  return { rules, books, register, workOf, open, can, ownersFor, staffFor, sectionsOf, staffEditError, readMenu: (raw) => readMenu(raw, control), PERMS };
}

module.exports = { createBusinessStore, readMenu, pickOptions, PERMS };
