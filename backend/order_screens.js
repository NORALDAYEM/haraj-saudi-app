'use strict';
// شاشات استقبال الطلبات: حساب خاص بجهاز في المتجر (تابلت الكاشير أو المطبخ)، يُفتح برمز تفعيل يصدره
// صاحب المتجر مرة واحدة، ويرى طلبات متجره فقط بما مُنح له. لا كلمة مرور ولا رقم جوال على الجهاز.
const crypto = require('crypto');
const rateLimit = require('express-rate-limit');
const { own } = require('./safe');

const PERMS = {
  reply: { label: 'قبول الطلبات', help: 'قبول الطلب الجديد أو الاعتذار عنه' },
  progress: { label: 'تحديث الحالة', help: 'الطلب جاهز، وسُلّم الطلب' },
  pause: { label: 'إيقاف الاستقبال', help: 'إيقاف استقبال الطلبات مؤقتاً وإعادته' },
  stock: { label: 'توفر الأصناف', help: 'تعليم صنف نفدت كميته أو إعادته' },
  history: { label: 'طلبات اليوم', help: 'الطلبات المكتملة خلال آخر 24 ساعة' },
  contact: { label: 'بيانات العميل', help: 'رقم جوال العميل وعنوانه بعد قبول الطلب' },
};
const PERM_IDS = Object.keys(PERMS);
const DAY = 86400000;
const hash = (v) => crypto.createHash('sha256').update(String(v)).digest('hex');
const clean = (v, n) => String(v === undefined || v === null || typeof v === 'object' ? '' : v).replace(/\s+/g, ' ').trim().slice(0, n);

function createOrderScreens({ store, saveStore, control, business, cart, signToken, verifyToken }) {
  const all = () => {
    store.orderScreens = store.orderScreens && typeof store.orderScreens === 'object' ? store.orderScreens : {};
    return store.orderScreens;
  };
  all();
  const on = () => control.get('store.screensOn');
  const bad = (res, error, code = 'INVALID_INPUT', status = 400) => res.status(status).json({ error, code });
  const permsOf = (v) => PERM_IDS.filter((x) => Array.isArray(v) && v.includes(x));
  const screensOf = (ownerId) => Object.values(all()).filter((s) => s.ownerId === ownerId).sort((a, b) => String(a.createdAt).localeCompare(String(b.createdAt)));
  /** لصاحب المتجر والإدارة: بلا الرمز ولا الجلسة. */
  const card = (s) => ({ id: s.id, name: s.name, perms: s.perms, active: s.active !== false, stopped: Boolean(s.stoppedBy), linked: Boolean(s.session), linkedAt: s.linkedAt || null, lastSeenAt: s.lastSeenAt || null, createdAt: s.createdAt });

  const nameOf = (ownerId) => ({ name: store.partners[ownerId].businessName || '', logoUrl: store.partners[ownerId].logoUrl || '', phone: (own(store.users, ownerId) || {}).phone || '' });
  /** لوحة الطلبات: الجارية أولاً، ومكتملة آخر 24 ساعة لمن يحق له. */
  function board(ownerId, perms) {
    const mine = Object.values(cart.all()).filter((o) => o.sellerId === ownerId);
    const show = (o) => {
      const v = cart.view(o, ownerId);
      if (!perms.includes('contact')) {
        delete v.phone;
        delete v.address;
        delete v.location;
      }
      return v;
    };
    const live = mine.filter((o) => ['pending', 'accepted', 'ready'].includes(o.status)).sort((a, b) => String(a.createdAt).localeCompare(String(b.createdAt)));
    const done = !perms.includes('history') ? [] : mine.filter((o) => !['pending', 'accepted', 'ready'].includes(o.status) && Date.now() - Date.parse(o.updatedAt) < DAY).sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)));
    return { ok: true, store: nameOf(ownerId), perms, ...business.rules.shopView(store.partners[ownerId]), orders: live.slice(0, 100).map(show), done: done.slice(0, 100).map(show) };
  }

  /** شاشة هذا الجهاز، أو يرد بالرفض. إيقافها أو إيقاف المتجر أو تفعيلها في جهاز آخر يقطعها فوراً. */
  function enter(req, res, perm) {
    const h = String(req.headers.authorization || '');
    const t = verifyToken(h.startsWith('Bearer ') ? h.slice(7) : '');
    const s = t && t.role === 'screen' ? own(all(), String(t.screen)) : null;
    if (!s || !s.session || s.session !== t.sid) {
      bad(res, 'انتهى ربط هذه الشاشة. اطلب من صاحب المتجر رمز تفعيل جديداً.', 'SCREEN_EXPIRED', 401);
      return null;
    }
    if (!on() || s.active === false || s.stoppedBy || !business.open(s.ownerId)) {
      bad(res, 'شاشة الطلبات موقوفة. راجع صاحب المتجر.', 'SCREEN_STOPPED', 403);
      return null;
    }
    if (perm && !s.perms.includes(perm)) {
      bad(res, 'هذا الإجراء غير مسموح لهذه الشاشة.', 'FORBIDDEN', 403);
      return null;
    }
    s.lastSeenAt = new Date().toISOString();
    return s;
  }

  function register(app, { requireAppKey, requireUser, requirePerm, audit, inScope, notify }) {
    const limiter = rateLimit({ windowMs: 15 * 60 * 1000, max: 15, standardHeaders: true, legacyHeaders: false, message: { error: 'محاولات كثيرة. حاول بعد ربع ساعة.', code: 'RATE_LIMITED' } });

    // ── الجهاز ──
    app.post('/api/screen/activate', requireAppKey, limiter, (req, res) => {
      const code = String((req.body || {}).code || '').replace(/\D/g, '');
      const s = code.length === 8 && on() ? Object.values(all()).find((x) => x.codeHash === hash(code) && Date.parse(x.codeUntil) > Date.now()) : null;
      if (!s || s.active === false || s.stoppedBy || !business.open(s.ownerId)) return bad(res, 'رمز التفعيل غير صحيح أو انتهت مدته.', 'INVALID_CODE', 401);
      // الرمز لمرة واحدة، والتفعيل الجديد يخرج الجهاز السابق.
      delete s.codeHash;
      delete s.codeUntil;
      s.session = crypto.randomBytes(16).toString('hex');
      s.linkedAt = new Date().toISOString();
      saveStore(store);
      const now = Date.now();
      return res.json({ ok: true, token: signToken({ role: 'screen', screen: s.id, sid: s.session, iat: now, exp: now + control.get('store.screenDays') * DAY }), name: s.name });
    });
    app.get('/api/screen', requireAppKey, (req, res) => {
      const s = enter(req, res);
      if (s) res.json({ ...board(s.ownerId, s.perms), screen: { id: s.id, name: s.name } });
    });
    app.post('/api/screen/orders/:id/status', requireAppKey, (req, res) => {
      const reply = ['accepted', 'rejected'].includes(String((req.body || {}).status));
      const s = enter(req, res, reply ? 'reply' : 'progress');
      if (!s) return undefined;
      const o = own(cart.all(), String(req.params.id));
      if (!o || o.sellerId !== s.ownerId) return bad(res, 'الطلب غير موجود.', 'NOT_FOUND', 404);
      const r = cart.change(o, { uid: s.ownerId, selling: true, by: { userId: '', screen: s.id, name: s.name } }, req.body || {});
      if (r) return bad(res, r.error, r.code, r.status);
      return res.json(board(s.ownerId, s.perms));
    });
    app.patch('/api/screen', requireAppKey, (req, res) => {
      const s = enter(req, res, 'pause');
      if (!s) return undefined;
      const closed = (req.body || {}).closed;
      if (typeof closed !== 'boolean') return bad(res, 'لا يوجد ما يُعدَّل.');
      store.partners[s.ownerId].closed = closed;
      saveStore(store);
      return res.json(board(s.ownerId, s.perms));
    });
    app.post('/api/screen/logout', requireAppKey, (req, res) => {
      const s = enter(req, res);
      if (!s) return;
      delete s.session;
      saveStore(store);
      res.json({ ok: true });
    });
    const itemsOf = (ownerId) => Object.values(store.listings).filter((l) => l.userId === ownerId && ['active', 'paused'].includes(l.status) && !l.auction)
      .slice(0, 500).map((l) => ({ id: l.id, title: l.title, imageUrl: l.imageUrl || (l.images || [])[0] || '', section: l.section || '', active: l.status === 'active', stock: business.rules.stockOf(l) }));
    app.get('/api/screen/items', requireAppKey, (req, res) => {
      const s = enter(req, res, 'stock');
      if (s) res.json({ ok: true, items: itemsOf(s.ownerId) });
    });
    app.patch('/api/screen/items/:id', requireAppKey, (req, res) => {
      const s = enter(req, res, 'stock');
      if (!s) return undefined;
      const l = own(store.listings, String(req.params.id));
      const active = (req.body || {}).active;
      if (!l || l.userId !== s.ownerId || !['active', 'paused'].includes(l.status) || l.auction) return bad(res, 'الصنف غير موجود.', 'NOT_FOUND', 404);
      if (typeof active !== 'boolean') return bad(res, 'لا يوجد ما يُعدَّل.');
      l.status = active ? 'active' : 'paused';
      saveStore(store);
      return res.json({ ok: true, items: itemsOf(s.ownerId) });
    });

    // ── الشاشة نفسها من حساب صاحب المتجر أو موظف الطلبات ──
    app.get('/api/business/:ownerId/board', requireAppKey, requireUser, (req, res) => {
      const ownerId = String(req.params.ownerId).slice(0, 64);
      const uid = req.user.userId;
      if (!business.can(ownerId, uid, 'orders')) return bad(res, 'لا تملك صلاحية الطلبات في هذا المتجر.', 'FORBIDDEN', 403);
      // توفر الأصناف من «إدارة المتجر» لهذا الحساب، فلا يتكرر هنا.
      return res.json(board(ownerId, PERM_IDS.filter((x) => x !== 'stock')));
    });

    // ── صاحب المتجر ──
    const mine = (req, res) => {
      const uid = req.user.userId;
      if (String(req.params.ownerId) === uid && business.open(uid)) {
        if (on()) return uid;
        bad(res, 'شاشات الطلبات متوقفة حالياً.', 'FEATURE_DISABLED', 403);
      } else bad(res, 'هذا الإجراء لصاحب المتجر فقط.', 'FORBIDDEN', 403);
      return null;
    };
    const mineScreen = (req, res) => {
      const uid = mine(req, res);
      const s = uid && own(all(), String(req.params.id));
      if (s && s.ownerId === uid) return s;
      if (uid) bad(res, 'الشاشة غير موجودة.', 'NOT_FOUND', 404);
      return null;
    };
    const labels = Object.fromEntries(PERM_IDS.map((k) => [k, PERMS[k]]));
    app.get('/api/business/:ownerId/screens', requireAppKey, requireUser, (req, res) => {
      const uid = mine(req, res);
      if (uid) res.json({ ok: true, screens: screensOf(uid).map(card), permLabels: labels, max: control.get('store.maxScreens') });
    });
    app.post('/api/business/:ownerId/screens', requireAppKey, requireUser, (req, res) => {
      const uid = mine(req, res);
      if (!uid) return undefined;
      const b = req.body || {};
      const name = clean(b.name, 30);
      const perms = permsOf(b.perms);
      if (name.length < 2) return bad(res, 'اكتب اسم الشاشة، مثل: المطبخ.');
      if (!perms.length) return bad(res, 'اختر صلاحية واحدة على الأقل.');
      const max = control.get('store.maxScreens');
      if (screensOf(uid).length >= max) return bad(res, `الحد الأعلى ${max} شاشات.`, 'LIMIT', 409);
      const id = 'os' + crypto.randomBytes(8).toString('hex');
      all()[id] = { id, ownerId: uid, name, perms, active: true, createdAt: new Date().toISOString() };
      saveStore(store);
      return res.status(201).json({ ok: true, screen: card(all()[id]) });
    });
    // رمز جديد: يُعرض مرة واحدة ولا يُحفظ نصه.
    app.post('/api/business/:ownerId/screens/:id/code', requireAppKey, requireUser, (req, res) => {
      const s = mineScreen(req, res);
      if (!s) return undefined;
      if (s.stoppedBy) return bad(res, 'أوقفت الإدارة هذه الشاشة.', 'FORBIDDEN', 403);
      const code = String(crypto.randomInt(0, 100000000)).padStart(8, '0');
      const minutes = control.get('store.screenCodeMin');
      s.codeHash = hash(code);
      s.codeUntil = new Date(Date.now() + minutes * 60000).toISOString();
      saveStore(store);
      return res.json({ ok: true, code, minutes });
    });
    app.patch('/api/business/:ownerId/screens/:id', requireAppKey, requireUser, (req, res) => {
      const s = mineScreen(req, res);
      if (!s) return undefined;
      const b = req.body || {};
      const next = {};
      if (b.name !== undefined) next.name = clean(b.name, 30);
      if (next.name !== undefined && next.name.length < 2) return bad(res, 'اكتب اسم الشاشة، مثل: المطبخ.');
      if (b.perms !== undefined) next.perms = permsOf(b.perms);
      if (next.perms && !next.perms.length) return bad(res, 'اختر صلاحية واحدة على الأقل.');
      if (typeof b.active === 'boolean') next.active = b.active;
      Object.assign(s, next);
      saveStore(store);
      return res.json({ ok: true, screen: card(s) });
    });
    app.delete('/api/business/:ownerId/screens/:id', requireAppKey, requireUser, (req, res) => {
      const s = mineScreen(req, res);
      if (!s) return undefined;
      if (s.stoppedBy) return bad(res, 'أوقفت الإدارة هذه الشاشة.', 'FORBIDDEN', 403);
      delete all()[s.id];
      saveStore(store);
      return res.json({ ok: true });
    });

    // ── الإدارة ──
    app.get('/api/admin/partners/:userId/screens', requirePerm('partners.manage', 'partners.view', 'partners.suspend'), (req, res) => {
      const id = String(req.params.userId);
      if (!own(store.partners, id) || !inScope(req.admin, id)) return bad(res, 'المتجر غير موجود.', 'NOT_FOUND', 404);
      return res.json({ ok: true, screens: screensOf(id).map(card), permLabels: Object.fromEntries(PERM_IDS.map((k) => [k, PERMS[k].label])) });
    });
    app.patch('/api/admin/partners/:userId/screens/:id', requirePerm('partners.suspend'), (req, res) => {
      const s = own(all(), String(req.params.id));
      const stop = (req.body || {}).stopped;
      if (!s || s.ownerId !== String(req.params.userId) || !inScope(req.admin, s.ownerId)) return bad(res, 'الشاشة غير موجودة.', 'NOT_FOUND', 404);
      if (typeof stop !== 'boolean') return bad(res, 'لا يوجد ما يُعدَّل.');
      s.stoppedBy = stop ? req.admin.username : '';
      saveStore(store);
      audit(req, 'partner.screen', { userId: s.ownerId, screen: s.id, stopped: stop });
      notify({ title: stop ? 'أوقفت الإدارة شاشة طلبات في متجرك' : 'أعادت الإدارة شاشة الطلبات في متجرك', body: s.name, audience: s.ownerId, kind: 'staff', raw: 'body' });
      return res.json({ ok: true });
    });
  }
  return { register };
}

module.exports = { createOrderScreens, PERMS };
