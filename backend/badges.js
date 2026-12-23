'use strict';
// الشارات والمستويات: تلقائية حسب النشاط، يدوية، وشارات خاصة بالإدارة.
const { own } = require('./safe');
const { str, events, liveSection } = require('./admin');

const LEVEL_NAMES = ['برونزي', 'فضي', 'ذهبي', 'ماسي'];
const LEVEL_COLORS = ['#CD7F32', '#C0C8D2', '#F5B942', '#7DD3FC'];
const METRICS = {
  purchases: 'عمليات الشراء المقبولة',
  sales: 'الإعلانات المباعة',
  shipments: 'طلبات الشحن المكتملة',
  listings: 'الإعلانات النشطة',
  followers: 'المتابعون',
};
const KINDS = ['auto', 'manual', 'staff'];
const MEDIA_RE = /^https:\/\/[^/\s]+\/api\/media\/[a-f0-9]{32}$/;

const lv = (thresholds) =>
  thresholds.map((t, i) => ({ name: LEVEL_NAMES[i], threshold: t, color: LEVEL_COLORS[i] }));

const DEFAULT_BADGES = {
  top_buyer: { name: 'الأكثر شراءً', description: 'مشترٍ نشط وموثوق', kind: 'auto', metric: 'purchases', icon: 'shopping_bag', levels: lv([1, 5, 20, 50]) },
  top_seller: { name: 'الأكثر بيعاً', description: 'بائع ناجح بصفقات مكتملة', kind: 'auto', metric: 'sales', icon: 'storefront', levels: lv([1, 5, 20, 50]) },
  top_shipper: { name: 'الأكثر شحناً', description: 'شحنات مكتملة بنجاح', kind: 'auto', metric: 'shipments', icon: 'local_shipping', levels: lv([1, 5, 20, 50]) },
  fastest: { name: 'الأسرع تجاوباً', description: 'يرد بسرعة ويُنجز بسرعة', kind: 'manual', metric: '', icon: 'bolt', levels: lv([0, 0, 0, 0]) },
  staff_admin: { name: 'الإدارة', description: 'عضو في إدارة حراج', kind: 'staff', metric: '', icon: 'shield', levels: [{ name: 'إدارة', threshold: 0, color: '#A78BFA' }] },
  staff_support: { name: 'مشرف دعم', description: 'من فريق الدعم الفني', kind: 'staff', metric: '', icon: 'support', levels: [{ name: 'مشرف', threshold: 0, color: '#34D399' }] },
};

function registerBadgeRoutes(app, deps) {
  const { store, saveStore, requireAppKey, adminApi, isVerified } = deps;
  const { requirePerm, requireUser, audit, notify, forbidden } = adminApi;

  // تهيئة قسم الشارات (تُعاد بعد تحميل البيانات من قاعدة البيانات).
  function ensureBadges() {
    const s = (store.badges = store.badges && typeof store.badges === 'object' ? store.badges : {});
    s.defs = s.defs && typeof s.defs === 'object' ? s.defs : {};
    s.grants = s.grants && typeof s.grants === 'object' ? s.grants : {};
    s.hidden = s.hidden && typeof s.hidden === 'object' ? s.hidden : {};
    Object.entries(DEFAULT_BADGES).forEach(([id, d], i) => {
      if (!s.defs[id]) s.defs[id] = { id, ...d, iconUrl: '', active: true, order: i + 1 };
    });
  }
  ensureBadges();
  events.on('store.loaded', ensureBadges);
  const b = liveSection(store, 'badges');

  function metricValue(uid, metric) {
    switch (metric) {
      case 'purchases':
        return Object.values(store.purchaseRequests || {}).filter((r) => r.userId === uid && r.status === 'accepted').length;
      case 'sales':
        return Object.values(store.listings || {}).filter((l) => l.userId === uid && l.status === 'sold').length;
      case 'shipments':
        return Object.values(store.shippingRequests || {}).filter((r) => r.userId === uid && r.status === 'delivered').length;
      case 'listings':
        return Object.values(store.listings || {}).filter((l) => l.userId === uid && l.status === 'active').length;
      case 'followers':
        return Object.values(store.follows || {}).filter((list) => Array.isArray(list) && list.includes(uid)).length;
      default:
        return 0;
    }
  }

  /// شارات المستخدم: [{id, name, level(0..3), levelName, color, iconUrl, icon, kind, progress}]
  function badgesOf(uid, { includeHidden = false } = {}) {
    const out = [];
    const userHidden = new Set(own(b.hidden, uid) || []);
    const grants = own(b.grants, uid) || {};
    for (const d of Object.values(b.defs)) {
      if (!d.active) continue;
      const g = grants[d.id];
      let level = -1;
      let value = null;
      if (d.kind === 'auto' && d.metric) {
        value = metricValue(uid, d.metric);
        d.levels.forEach((l, i) => {
          if (value >= l.threshold && l.threshold > 0) level = i;
        });
      }
      if (g && Number.isInteger(g.level)) level = Math.max(level, Math.min(g.level, d.levels.length - 1));
      if (level < 0) continue;
      const hidden = Boolean((g && g.hidden) || userHidden.has(d.id));
      if (hidden && !includeHidden) continue;
      const l = d.levels[level] || d.levels[0];
      const next = d.kind === 'auto' && d.levels[level + 1] ? d.levels[level + 1].threshold : null;
      out.push({
        id: d.id,
        name: d.name,
        description: d.description || '',
        kind: d.kind,
        level,
        maxLevel: d.levels.length - 1,
        levelName: l.name,
        color: l.color,
        icon: d.icon || 'award',
        iconUrl: d.iconUrl || '',
        value,
        next,
        hidden,
        order: d.order || 0,
      });
    }
    return out.sort((a, c) => (a.kind === 'staff' ? -1 : 0) - (c.kind === 'staff' ? -1 : 0) || c.level - a.level || a.order - c.order);
  }

  /// مستوى البروفايل: 0 عادي، 1 برونزي، 2 فضي، 3 ذهبي، 4 ماسي. staff = إطار الإدارة.
  function profileTier(uid) {
    const list = badgesOf(uid);
    const top = list.filter((x) => x.kind !== 'staff').reduce((m, x) => Math.max(m, x.level + 1), 0);
    // شارة «مشرف» لمن رقّته الإدارة، ما لم يُخفِها هو أو الإدارة.
    const u = (store.users || {})[uid];
    const m = u && u.moderator && u.moderator.active !== false ? u.moderator : null;
    const modShown = Boolean(m && m.showBadge !== false);
    return {
      tier: top,
      staff: list.some((x) => x.kind === 'staff') || modShown,
      staffTitle: modShown ? m.title || 'مشرف' : '',
      verified: isVerified(uid),
    };
  }

  // ── المستخدم ──
  app.get('/api/badges/me', requireAppKey, requireUser, (req, res) => {
    res.json({ ok: true, badges: badgesOf(req.user.userId, { includeHidden: true }), ...profileTier(req.user.userId) });
  });

  // المستخدم يخفي أو يُظهر شاراته في ملفه.
  app.patch('/api/badges/me', requireAppKey, requireUser, (req, res) => {
    const list = Array.isArray(req.body && req.body.hidden) ? req.body.hidden : [];
    b.hidden[req.user.userId] = [...new Set(list.map((x) => str(x, 40)).filter((x) => own(b.defs, x)))];
    saveStore(store);
    res.json({ ok: true, badges: badgesOf(req.user.userId, { includeHidden: true }), ...profileTier(req.user.userId) });
  });

  // ── الإدارة ──
  const defView = (d) => ({
    ...d,
    holders: Object.keys(store.users).filter((uid) => badgesOf(uid, { includeHidden: true }).some((x) => x.id === d.id)).length,
  });

  app.get('/api/admin/badges', requirePerm('badges.manage', 'badges.grant', 'badges.delete'), (req, res) => {
    res.json({
      ok: true,
      badges: Object.values(b.defs).sort((a, c) => (a.order || 0) - (c.order || 0)).map(defView),
      metrics: METRICS,
      kinds: KINDS,
      levelNames: LEVEL_NAMES,
    });
  });

  app.put('/api/admin/badges/:id', requirePerm('badges.manage'), (req, res) => {
    const id = str(req.params.id, 40).toLowerCase();
    if (!/^[a-z][a-z0-9_]{2,39}$/.test(id)) return res.status(400).json({ error: 'Invalid badge id.', code: 'INVALID_INPUT' });
    const body = req.body || {};
    const cur = own(b.defs, id) || { id, kind: 'manual', metric: '', icon: 'award', iconUrl: '', active: true, order: Object.keys(b.defs).length + 1, levels: lv([0, 0, 0, 0]) };
    if ((cur.kind === 'staff' || body.kind === 'staff') && req.admin.role !== 'owner') return forbidden(res, 'شارات فريق العمل يديرها المالك فقط.');
    const next = { ...cur };
    if (body.name !== undefined) {
      const name = str(body.name, 30).trim();
      if (name.length < 2) return res.status(400).json({ error: 'Name is required.', code: 'INVALID_INPUT' });
      next.name = name;
    }
    if (!next.name) return res.status(400).json({ error: 'Name is required.', code: 'INVALID_INPUT' });
    if (body.description !== undefined) next.description = str(body.description, 120);
    if (body.kind !== undefined) {
      if (!KINDS.includes(body.kind)) return res.status(400).json({ error: 'Invalid kind.', code: 'INVALID_INPUT' });
      next.kind = body.kind;
    }
    if (body.metric !== undefined) {
      if (body.metric && !own(METRICS, body.metric)) return res.status(400).json({ error: 'Invalid metric.', code: 'INVALID_INPUT' });
      next.metric = body.metric || '';
    }
    if (next.kind === 'auto' && !next.metric) return res.status(400).json({ error: 'Auto badges need a metric.', code: 'INVALID_INPUT' });
    if (body.icon !== undefined) next.icon = str(body.icon, 30) || 'award';
    if (body.iconUrl !== undefined) {
      const url = String(body.iconUrl || '').trim();
      // صورة فعلية مرفوعة على السيرفر فقط، لا روابط خارجية.
      if (url && !MEDIA_RE.test(url)) {
        return res.status(400).json({ error: 'Upload the badge image to the server first.', code: 'MEDIA_REQUIRED' });
      }
      next.iconUrl = url;
    }
    if (body.active !== undefined) next.active = body.active === true;
    if (body.order !== undefined) next.order = Math.max(0, Math.min(999, parseInt(body.order, 10) || 0));
    if (body.levels !== undefined) {
      if (!Array.isArray(body.levels) || body.levels.length < 1 || body.levels.length > 6) {
        return res.status(400).json({ error: 'Between 1 and 6 levels.', code: 'INVALID_INPUT' });
      }
      const levels = [];
      for (const [i, l] of body.levels.entries()) {
        const name = str(l && l.name, 20).trim() || LEVEL_NAMES[i] || `المستوى ${i + 1}`;
        const threshold = Math.max(0, Math.min(1e6, parseInt(l && l.threshold, 10) || 0));
        const color = String((l && l.color) || LEVEL_COLORS[i] || '#F5B942');
        if (!/^#[0-9a-fA-F]{6}$/.test(color)) return res.status(400).json({ error: 'Colors must be #RRGGBB.', code: 'INVALID_INPUT' });
        if (next.kind === 'auto' && i > 0 && threshold <= levels[i - 1].threshold) {
          return res.status(400).json({ error: 'Each level must need more than the one before.', code: 'INVALID_INPUT' });
        }
        levels.push({ name, threshold, color: color.toUpperCase() });
      }
      if (next.kind === 'auto' && levels[0].threshold < 1) {
        return res.status(400).json({ error: 'The first level needs at least 1.', code: 'INVALID_INPUT' });
      }
      next.levels = levels;
    }
    b.defs[id] = next;
    audit(req, 'badge.save', { id, name: next.name, kind: next.kind });
    saveStore(store);
    res.json({ ok: true, badge: defView(next) });
  });

  app.delete('/api/admin/badges/:id', requirePerm('badges.delete'), (req, res) => {
    const id = str(req.params.id, 40);
    if (!own(b.defs, id)) return res.status(404).json({ error: 'Badge not found.', code: 'NOT_FOUND' });
    if (b.defs[id].kind === 'staff' && req.admin.role !== 'owner') return forbidden(res, 'شارات فريق العمل يديرها المالك فقط.');
    delete b.defs[id];
    for (const g of Object.values(b.grants)) delete g[id];
    audit(req, 'badge.delete', { id });
    saveStore(store);
    res.json({ ok: true });
  });

  app.post('/api/admin/badges/:id/grant', requirePerm('badges.grant'), (req, res) => {
    const d = own(b.defs, str(req.params.id, 40));
    const uid = str(req.body && req.body.userId, 64);
    if (!d) return res.status(404).json({ error: 'Badge not found.', code: 'NOT_FOUND' });
    if (!own(store.users, uid)) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    if (d.kind === 'staff' && req.admin.role !== 'owner') return forbidden(res, 'شارات فريق العمل يمنحها المالك فقط.');
    const level = Math.max(0, Math.min(d.levels.length - 1, parseInt(req.body.level, 10) || 0));
    b.grants[uid] = b.grants[uid] || {};
    const isNew = !b.grants[uid][d.id];
    b.grants[uid][d.id] = { level, hidden: req.body.hidden === true, by: req.admin.username, at: new Date().toISOString() };
    if (isNew && req.body.hidden !== true) {
      notify({ title: 'وسام جديد 🏅', body: `حصلت على وسام «${d.name}» (${d.levels[level].name})`, audience: uid, kind: 'badge', ref: d.id });
    }
    audit(req, 'badge.grant', { id: d.id, userId: uid, level, hidden: req.body.hidden === true });
    saveStore(store);
    res.json({ ok: true, badges: badgesOf(uid, { includeHidden: true }), ...profileTier(uid) });
  });

  app.delete('/api/admin/badges/:id/grant/:userId', requirePerm('badges.grant'), (req, res) => {
    const id = str(req.params.id, 40);
    const uid = str(req.params.userId, 64);
    if (!own(b.defs, id) || !own(store.users, uid)) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    if (own(b.defs, id).kind === 'staff' && req.admin.role !== 'owner') return forbidden(res, 'شارات فريق العمل يسحبها المالك فقط.');
    if (own(b.grants, uid)) delete b.grants[uid][id];
    audit(req, 'badge.revoke', { id, userId: uid });
    saveStore(store);
    res.json({ ok: true, badges: badgesOf(uid, { includeHidden: true }), ...profileTier(uid) });
  });

  app.get('/api/admin/users/:userId/badges', requirePerm('users.view', 'badges.grant'), (req, res) => {
    const uid = str(req.params.userId, 64);
    if (!own(store.users, uid)) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    res.json({ ok: true, badges: badgesOf(uid, { includeHidden: true }), grants: own(b.grants, uid) || {}, ...profileTier(uid) });
  });

  return { badgesOf, profileTier };
}

module.exports = { registerBadgeRoutes, DEFAULT_BADGES, LEVEL_NAMES };
