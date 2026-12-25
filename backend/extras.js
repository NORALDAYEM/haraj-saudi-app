'use strict';
// البلاغات ومتجر تزيين البروفايل.
const { settingsOf } = require('./country_env');
const { own } = require('./safe');
const { reportCountry } = require('./admin_scope');
const crypto = require('crypto');
const { str, phoneFor, events, liveSection } = require('./admin');
const { strictNum } = require('./control_schema');

const MEDIA_RE = /^https:\/\/[^/\s]+\/api\/media\/[a-f0-9]{32}$/;
const COSMETIC_TYPES = {
  frame: 'إطار الصورة',
  nameStyle: 'لون الاسم',
  nameBadge: 'علامة بجانب الاسم',
  coverEffect: 'تأثير الغلاف',
};
// الحركات المتاحة لكل نوع (مرسومة في التطبيق بالكود، بلا رموز تعبيرية).
const EFFECTS_BY_TYPE = {
  frame: {
    none: 'بدون', shine: 'لمعان', glow: 'توهج', rainbow: 'ألوان متحركة', pulse: 'نبض',
    crown: 'تاج ملكي متحرك', wings: 'أجنحة ترفرف', flames: 'حلقة نار', orbit: 'جواهر تدور',
    hearts: 'قلوب طائرة', galaxy: 'مجرة متلألئة', lightning: 'برق كهربائي', halo: 'هالة ذهبية',
  },
  nameStyle: {
    none: 'بدون', shine: 'لمعان', glow: 'توهج', rainbow: 'ألوان متحركة',
    sparkle: 'ذهب متلألئ', fire: 'لهب', neon: 'نيون', aurora: 'شفق قطبي',
  },
  nameBadge: {
    none: 'بدون', pulse: 'نبض', shine: 'لمعان', glow: 'توهج',
    vip: 'لوحة VIP', crown: 'تاج', diamond: 'ماسة', flame: 'شعلة', star: 'نجمة', wings: 'أجنحة',
  },
  coverEffect: {
    goldRain: 'مطر ذهبي', hearts: 'قلوب', stars: 'سماء نجوم', snow: 'ثلج', petals: 'بتلات ورد', bubbles: 'فقاعات',
  },
};
const EFFECT_LABELS = Object.assign({}, ...Object.values(EFFECTS_BY_TYPE));
const EFFECTS = Object.keys(EFFECT_LABELS);
const effectFor = (type, effect) => {
  const allowed = EFFECTS_BY_TYPE[type] || {};
  if (allowed[effect]) return effect;
  return allowed.none ? 'none' : Object.keys(allowed)[0];
};

const GOLD = ['#B8860B', '#FFE08A', '#F5B942'];
// كلما ارتفعت الندرة كان الشكل أفخم والسعر أعلى. الرمز التعبيري احتياطي للنسخ القديمة فقط.
const DEFAULT_COSMETICS = [
  { id: 'frame_bronze', type: 'frame', name: 'إطار برونزي', price: 100, rarity: 1, colors: ['#8C5A2B', '#CD7F32', '#E8B184'], effect: 'none' },
  { id: 'frame_silver', type: 'frame', name: 'إطار فضي', price: 300, rarity: 2, colors: ['#8E99A6', '#E5E9EE', '#B8C1CC'], effect: 'shine' },
  { id: 'frame_gold', type: 'frame', name: 'إطار ذهبي', price: 800, rarity: 3, colors: ['#B8860B', '#FFE08A', '#F5B942'], effect: 'halo' },
  { id: 'frame_diamond', type: 'frame', name: 'إطار ماسي', price: 2000, rarity: 4, colors: ['#38BDF8', '#E0F7FF', '#A78BFA'], effect: 'orbit' },
  { id: 'frame_royal', type: 'frame', name: 'إطار ملكي', price: 5000, rarity: 5, colors: ['#7C3AED', '#F5B942', '#EC4899', '#22D3EE'], effect: 'crown' },
  { id: 'frame_crown', type: 'frame', name: 'التاج الملكي', price: 6000, rarity: 5, colors: ['#B8860B', '#FFE08A', '#F5B942', '#E11D48'], effect: 'crown' },
  { id: 'frame_angel', type: 'frame', name: 'أجنحة الملاك', price: 5500, rarity: 5, colors: ['#E0F2FE', '#FFFFFF', '#FDE68A'], effect: 'wings' },
  { id: 'frame_phoenix', type: 'frame', name: 'أجنحة العنقاء', price: 7000, rarity: 5, colors: ['#DC2626', '#F97316', '#FBBF24'], effect: 'wings' },
  { id: 'frame_fire', type: 'frame', name: 'حلقة النار', price: 3500, rarity: 4, colors: ['#B91C1C', '#F97316', '#FDE047'], effect: 'flames' },
  { id: 'frame_galaxy', type: 'frame', name: 'المجرة', price: 4000, rarity: 4, colors: ['#4C1D95', '#7C3AED', '#EC4899', '#22D3EE'], effect: 'galaxy' },
  { id: 'frame_storm', type: 'frame', name: 'العاصفة الكهربائية', price: 3800, rarity: 4, colors: ['#0EA5E9', '#E0F2FE', '#6366F1'], effect: 'lightning' },
  { id: 'frame_love', type: 'frame', name: 'قلوب العشاق', price: 1800, rarity: 3, colors: ['#EC4899', '#F9A8D4', '#BE185D'], effect: 'hearts' },
  { id: 'name_gold', type: 'nameStyle', name: 'اسم ذهبي', price: 200, rarity: 2, colors: GOLD, effect: 'sparkle' },
  { id: 'name_neon', type: 'nameStyle', name: 'اسم نيون', price: 400, rarity: 3, colors: ['#22D3EE', '#A78BFA'], effect: 'neon' },
  { id: 'name_rainbow', type: 'nameStyle', name: 'اسم قوس قزح', price: 900, rarity: 4, colors: ['#F87171', '#FBBF24', '#34D399', '#60A5FA', '#A78BFA'], effect: 'aurora' },
  { id: 'name_fire', type: 'nameStyle', name: 'اسم ناري', price: 1600, rarity: 4, colors: ['#DC2626', '#F97316', '#FDE047'], effect: 'fire' },
  { id: 'name_pink', type: 'nameStyle', name: 'نيون وردي', price: 1000, rarity: 3, colors: ['#F472B6', '#FBCFE8'], effect: 'neon' },
  { id: 'name_aurora', type: 'nameStyle', name: 'الشفق القطبي', price: 2500, rarity: 5, colors: ['#22D3EE', '#A78BFA', '#34D399', '#F472B6'], effect: 'aurora' },
  { id: 'badge_star', type: 'nameBadge', name: 'نجمة', price: 150, rarity: 1, colors: GOLD, emoji: '⭐', effect: 'star' },
  { id: 'badge_fire', type: 'nameBadge', name: 'شعلة', price: 300, rarity: 2, colors: ['#DC2626', '#F97316', '#FDE047'], emoji: '🔥', effect: 'flame' },
  { id: 'badge_crown', type: 'nameBadge', name: 'تاج', price: 700, rarity: 3, colors: ['#E11D48', '#22D3EE', '#34D399'], emoji: '👑', effect: 'crown' },
  { id: 'badge_diamond', type: 'nameBadge', name: 'ألماسة', price: 1500, rarity: 4, colors: ['#38BDF8', '#A78BFA'], emoji: '💎', effect: 'diamond' },
  { id: 'badge_vip', type: 'nameBadge', name: 'لوحة VIP', price: 2000, rarity: 4, colors: ['#6D28D9', '#1E1B4B'], emoji: '🎖️', effect: 'vip' },
  { id: 'badge_wings', type: 'nameBadge', name: 'جناح ذهبي', price: 3000, rarity: 5, colors: GOLD, emoji: '🪽', effect: 'wings' },
  { id: 'cover_goldrain', type: 'coverEffect', name: 'مطر الذهب', price: 2500, rarity: 4, colors: GOLD, effect: 'goldRain' },
  { id: 'cover_hearts', type: 'coverEffect', name: 'قلوب الحب', price: 1500, rarity: 3, colors: ['#EC4899', '#F9A8D4', '#F43F5E'], effect: 'hearts' },
  { id: 'cover_stars', type: 'coverEffect', name: 'سماء النجوم', price: 1500, rarity: 3, colors: ['#FFFFFF', '#FDE68A', '#93C5FD'], effect: 'stars' },
  { id: 'cover_petals', type: 'coverEffect', name: 'بتلات الورد', price: 2200, rarity: 4, colors: ['#F43F5E', '#FDA4AF', '#BE123C'], effect: 'petals' },
  { id: 'cover_snow', type: 'coverEffect', name: 'ثلج الشتاء', price: 800, rarity: 2, colors: ['#FFFFFF', '#E0F2FE'], effect: 'snow' },
  { id: 'cover_bubbles', type: 'coverEffect', name: 'فقاعات', price: 700, rarity: 2, colors: ['#7DD3FC', '#E0F2FE'], effect: 'bubbles' },
];
/** مدة القطعة بالأيام (0 = دائمة): تأثيرات الغلاف والقطع الفاخرة تنتهي ويُجدَّد شراؤها. */
const defaultDurationDays = (d) => {
  if (d.type === 'coverEffect') return 30;
  if ((d.type === 'frame' || d.type === 'nameStyle') && (Number(d.rarity) || 1) >= 4) return 30;
  return 0;
};
// ترقية القطع الافتراضية القديمة إلى الأشكال المتحركة (ما لم تعدّلها الإدارة).
const LEGACY_EFFECTS = {
  frame_gold: 'glow', frame_diamond: 'glow', frame_royal: 'rainbow',
  name_gold: 'shine', name_neon: 'glow', name_rainbow: 'rainbow',
  badge_star: 'none', badge_fire: 'pulse', badge_crown: 'shine', badge_diamond: 'glow',
};

function registerExtraRoutes(app, deps) {
  const { store, saveStore, requireAppKey, adminApi, control } = deps;
  const { requirePerm, requireUser, audit, notify, spend, ledgerFor, hasPerm, setBanned, forbidden, scopeOf } = adminApi;

  store.reports = store.reports && typeof store.reports === 'object' ? store.reports : {};
  // تهيئة متجر الزينة وترقية القطع القديمة (تُعاد بعد تحميل البيانات من قاعدة البيانات).
  function ensureCosmetics() {
    const s = (store.cosmetics = store.cosmetics && typeof store.cosmetics === 'object' ? store.cosmetics : {});
    s.items = s.items && typeof s.items === 'object' ? s.items : {};
    s.owned = s.owned && typeof s.owned === 'object' ? s.owned : {};
    s.equipped = s.equipped && typeof s.equipped === 'object' ? s.equipped : {};
    s.expiry = s.expiry && typeof s.expiry === 'object' ? s.expiry : {};
    s.purchases = s.purchases && typeof s.purchases === 'object' ? s.purchases : {};
    DEFAULT_COSMETICS.forEach((d, i) => {
      if (!s.items[d.id]) s.items[d.id] = { emoji: '', ...d, imageUrl: '', active: true, order: i + 1 };
    });
    if ((Number(s.seedVersion) || 1) < 2) {
      for (const d of DEFAULT_COSMETICS) {
        const it = s.items[d.id];
        if (it && LEGACY_EFFECTS[d.id] !== undefined && it.effect === LEGACY_EFFECTS[d.id] && !it.imageUrl) {
          it.effect = d.effect;
          if (d.type === 'nameBadge') it.colors = d.colors;
        }
      }
      s.seedVersion = 2;
    }
    if ((Number(s.seedVersion) || 1) < 3) {
      for (const it of Object.values(s.items)) {
        if (it.durationDays === undefined) it.durationDays = defaultDurationDays(it);
      }
      s.seedVersion = 3;
    }
  }
  ensureCosmetics();
  events.on('store.loaded', ensureCosmetics);
  const c = liveSection(store, 'cosmetics');

  // ─────────────────────────── البلاغات ───────────────────────────
  app.get('/api/reports/reasons', requireAppKey, (req, res) => res.json({ ok: true, reasons: control.optionMap('report.reasons') }));

  app.post('/api/reports', requireAppKey, requireUser, (req, res) => {
    const b = req.body || {};
    const type = b.targetType === 'listing' ? 'listing' : b.targetType === 'user' ? 'user' : null;
    const targetId = str(b.targetId, 64);
    const reason = control.activeOption('report.reasons', b.reason) ? b.reason : null;
    if (!type || !reason) return res.status(400).json({ error: 'Choose what to report and why.', code: 'INVALID_INPUT' });
    const exists = type === 'listing' ? own(store.listings, targetId) : own(store.users, targetId);
    if (!exists) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const me = req.user.userId;
    if (type === 'user' && targetId === me) return res.status(400).json({ error: 'Cannot report yourself.', code: 'INVALID_INPUT' });
    const mine = Object.values(store.reports).filter((r) => r.reporterId === me);
    if (mine.some((r) => r.status === 'open' && r.targetType === type && r.targetId === targetId)) {
      return res.status(409).json({ error: 'Already reported.', code: 'ALREADY_REPORTED' });
    }
    if (mine.filter((r) => Date.now() - Date.parse(r.createdAt) < 86400000).length >= control.get('reports.perDay')) {
      return res.status(429).json({ error: 'Too many reports today.', code: 'LIMIT' });
    }
    const id = 'R' + crypto.randomBytes(6).toString('hex');
    store.reports[id] = {
      id,
      reporterId: me,
      targetType: type,
      targetId,
      reason,
      details: str(b.details, control.get('reports.detailsMax')),
      status: 'open',
      createdAt: new Date().toISOString(),
    };
    saveStore(store);
    res.status(201).json({ ok: true, id });
  });

  const reportView = (r, admin) => {
    const reporter = store.users[r.reporterId] || {};
    let target = null;
    if (r.targetType === 'listing') {
      const l = own(store.listings, r.targetId);
      if (l) {
        const owner = store.users[l.userId] || {};
        target = { title: l.title, imageUrl: l.imageUrl || '', status: l.status, ownerId: l.userId, ownerName: owner.name || '', ownerPhone: phoneFor(admin, owner.phone) };
      }
    } else {
      const u = own(store.users, r.targetId);
      if (u) target = { name: u.name || '', phone: phoneFor(admin, u.phone), banned: Boolean(u.banned) };
    }
    const sameTarget = Object.values(store.reports).filter((x) => x.targetType === r.targetType && x.targetId === r.targetId).length;
    return { ...r, reasonLabel: control.optionLabel('report.reasons', r.reason) || r.reason, reporterName: reporter.name || '', reporterPhone: phoneFor(admin, reporter.phone), target, sameTarget };
  };

  app.get('/api/admin/reports', requirePerm('reports.manage', 'reports.view'), (req, res) => {
    const status = str(req.query.status, 16) || 'open';
    const mine = scopeOf(req.admin);
    const inMine = Object.values(store.reports).filter((r) => !mine || mine.has(reportCountry(store, r)));
    let list = inMine;
    if (status !== 'all') list = list.filter((r) => r.status === status || (status === 'closed' && r.status !== 'open'));
    list.sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)));
    res.json({ ok: true, reports: list.slice(0, 300).map((r) => reportView(r, req.admin)), open: inMine.filter((r) => r.status === 'open').length });
  });

  app.patch('/api/admin/reports/:id', requirePerm('reports.manage'), (req, res) => {
    const r = own(store.reports, str(req.params.id, 32));
    if (!r) return res.status(404).json({ error: 'Report not found.', code: 'NOT_FOUND' });
    const b = req.body || {};
    const status = ['resolved', 'dismissed'].includes(b.status) ? b.status : null;
    if (!status) return res.status(400).json({ error: 'Invalid status.', code: 'INVALID_INPUT' });
    const action = ['none', 'hide_listing', 'ban_user'].includes(b.action) ? b.action : 'none';
    if (action === 'hide_listing') {
      if (!hasPerm(req.admin, 'listings.manage')) return forbidden(res, 'لا تملك صلاحية إخفاء الإعلانات.');
      const l = r.targetType === 'listing' ? own(store.listings, r.targetId) : null;
      if (!l) return res.status(400).json({ error: 'Not a listing report.', code: 'INVALID_INPUT' });
      l.status = 'hidden';
      l.updatedAt = new Date().toISOString();
      notify({ title: 'تم إخفاء إعلانك', body: `«${l.title}» خالف شروط الاستخدام`, audience: l.userId, kind: 'listing', ref: l.id });
    }
    if (action === 'ban_user') {
      const uid = r.targetType === 'user' ? r.targetId : (own(store.listings, r.targetId) || {}).userId;
      const u = own(store.users, uid);
      if (!u) return res.status(400).json({ error: 'User not found.', code: 'NOT_FOUND' });
      const deny = setBanned(req, u, true, str(b.note, 200) || 'بلاغات من المستخدمين');
      if (deny) return forbidden(res, deny);
    }
    // كل البلاغات المفتوحة على نفس الهدف تُغلق معاً.
    for (const x of Object.values(store.reports)) {
      if (x.status === 'open' && x.targetType === r.targetType && x.targetId === r.targetId) {
        x.status = status;
        x.action = action;
        x.note = str(b.note, 300);
        x.closedBy = req.admin.username;
        x.closedAt = new Date().toISOString();
        notify({
          title: 'تمت مراجعة بلاغك',
          body: status === 'resolved' ? 'شكراً لك، اتخذنا الإجراء المناسب.' : 'راجعنا بلاغك ولم نجد مخالفة.',
          audience: x.reporterId,
          kind: 'admin',
        });
      }
    }
    audit(req, 'report.close', { id: r.id, status, action });
    saveStore(store);
    res.json({ ok: true, report: reportView(r, req.admin) });
  });

  // ─────────────────────────── متجر تزيين البروفايل ───────────────────────────
  const itemView = (it) => ({
    id: it.id,
    type: it.type,
    name: it.name,
    price: it.price,
    rarity: it.rarity,
    colors: it.colors || [],
    effect: it.effect || 'none',
    emoji: it.emoji || '',
    imageUrl: it.imageUrl || '',
    durationDays: Number(it.durationDays) || 0,
  });

  /** يملك القطعة الآن (المؤقتة تنتهي بانتهاء مدتها). */
  const owns = (uid, id) => {
    if (!(c.owned[uid] || []).includes(id)) return false;
    const exp = (c.expiry[uid] || {})[id];
    return !exp || Date.parse(exp) > Date.now();
  };
  const ownedNow = (uid) => (c.owned[uid] || []).filter((id) => owns(uid, id));

  /// زخارف المستخدم المجهزة (تظهر في ملفه وبجانب اسمه).
  function cosmeticsOf(uid) {
    const eq = c.equipped[uid] || {};
    const out = {};
    for (const type of Object.keys(COSMETIC_TYPES)) {
      const it = c.items[eq[type]];
      if (it && it.active && owns(uid, it.id)) out[type] = itemView(it);
    }
    return out;
  }

  app.get('/api/cosmetics', requireAppKey, requireUser, (req, res) => {
    const uid = req.user.userId;
    res.json({
      ok: true,
      types: COSMETIC_TYPES,
      effectLabels: EFFECT_LABELS,
      items: Object.values(c.items)
        .filter((it) => it.active)
        .sort((a, b) => a.type.localeCompare(b.type) || b.rarity - a.rarity || b.price - a.price)
        .map(itemView),
      owned: ownedNow(uid),
      expiry: c.expiry[uid] || {},
      expired: (c.owned[uid] || []).filter((id) => !owns(uid, id)),
      equipped: c.equipped[uid] || {},
      balance: ledgerFor(uid).balance,
    });
  });

  app.post('/api/cosmetics/:id/buy', requireAppKey, requireUser, (req, res) => {
    if (settingsOf(store, 'appConfig').enableCosmeticStore === false) return res.status(403).json({ error: 'متجر الزينة متوقف حالياً.', code: 'FEATURE_DISABLED' });

    const uid = req.user.userId;
    const it = own(c.items, str(req.params.id, 40));
    if (!it || !it.active) return res.status(404).json({ error: 'Item not found.', code: 'NOT_FOUND' });
    const owned = c.owned[uid] || [];
    const days = Number(it.durationDays) || 0;
    // الدائمة تُشترى مرة واحدة، والمؤقتة يُجدَّد شراؤها فتُضاف مدتها.
    if (!days && owns(uid, it.id)) return res.status(409).json({ error: 'Already owned.', code: 'ALREADY_OWNED' });
    if (!spend(uid, it.price, `شراء ${it.name} من متجر الزينة${days ? ` (${days} يوم)` : ''}`, it.id, 'store')) {
      return res.status(402).json({ error: 'Not enough coins.', code: 'INSUFFICIENT_COINS', needed: it.price, balance: ledgerFor(uid).balance });
    }
    const now = Date.now();
    if (!owned.includes(it.id)) c.owned[uid] = [...owned, it.id];
    const exp = { ...(c.expiry[uid] || {}) };
    if (days) {
      const from = owns(uid, it.id) && exp[it.id] ? Math.max(now, Date.parse(exp[it.id])) : now;
      exp[it.id] = new Date(from + days * 86400000).toISOString();
    } else {
      delete exp[it.id];
    }
    c.expiry[uid] = exp;
    c.purchases[uid] = [
      ...(c.purchases[uid] || []),
      { itemId: it.id, name: it.name, type: it.type, price: it.price, at: new Date(now).toISOString(), expiresAt: exp[it.id] || null },
    ].slice(-200);
    c.equipped[uid] = { ...(c.equipped[uid] || {}), [it.type]: it.id };
    saveStore(store);
    res.json({ ok: true, owned: ownedNow(uid), expiry: exp, equipped: c.equipped[uid], balance: ledgerFor(uid).balance });
  });

  app.post('/api/cosmetics/equip', requireAppKey, requireUser, (req, res) => {
    const uid = req.user.userId;
    const type = own(COSMETIC_TYPES, req.body && req.body.type) ? req.body.type : null;
    if (!type) return res.status(400).json({ error: 'Invalid type.', code: 'INVALID_INPUT' });
    const id = req.body.id ? str(req.body.id, 40) : null;
    if (id && (!owns(uid, id) || !own(c.items, id) || own(c.items, id).type !== type)) {
      return res.status(403).json({ error: 'Buy it first.', code: 'NOT_OWNED' });
    }
    const eq = { ...(c.equipped[uid] || {}) };
    if (id) eq[type] = id;
    else delete eq[type];
    c.equipped[uid] = eq;
    saveStore(store);
    res.json({ ok: true, equipped: eq });
  });

  // مسح التأثيرات: يلغي تفعيل كل قطع الزينة ويرجع البروفايل للوضع الافتراضي.
  // المشتريات تبقى في «مشترياتي» لإعادة تفعيلها، ورقم الـ ID لا يتأثر.
  app.post('/api/cosmetics/reset', requireAppKey, requireUser, (req, res) => {
    c.equipped[req.user.userId] = {};
    saveStore(store);
    res.json({ ok: true, equipped: {} });
  });

  app.get('/api/admin/cosmetics', requirePerm('store.manage', 'store.delete'), (req, res) => {
    const sales = {};
    for (const list of Object.values(c.owned)) for (const id of list) sales[id] = (sales[id] || 0) + 1;
    res.json({
      ok: true,
      types: COSMETIC_TYPES,
      effects: EFFECTS,
      effectsByType: EFFECTS_BY_TYPE,
      effectLabels: EFFECT_LABELS,
      items: Object.values(c.items)
        .sort((a, b) => a.type.localeCompare(b.type) || a.rarity - b.rarity)
        .map((it) => ({ ...itemView(it), active: it.active !== false, sold: sales[it.id] || 0 })),
    });
  });

  app.put('/api/admin/cosmetics/:id', requirePerm('store.manage'), (req, res) => {
    const id = str(req.params.id, 40).toLowerCase();
    if (!/^[a-z][a-z0-9_]{2,39}$/.test(id)) return res.status(400).json({ error: 'Invalid id.', code: 'INVALID_INPUT' });
    const b = req.body || {};
    const cur = own(c.items, id) || { id, type: b.type || 'frame', name: '', price: 100, rarity: 1, colors: ['#F5B942'], effect: 'none', emoji: '', imageUrl: '', active: true };
    const next = { ...cur };
    if (b.type !== undefined) {
      if (!own(COSMETIC_TYPES, b.type)) return res.status(400).json({ error: 'Invalid type.', code: 'INVALID_INPUT' });
      next.type = b.type;
    }
    if (b.name !== undefined) next.name = str(b.name, 30);
    if (!next.name || next.name.length < 2) return res.status(400).json({ error: 'Name is required.', code: 'INVALID_INPUT' });
    if (b.price !== undefined) {
      const p = strictNum(b.price, 0, 1e7, { int: true });
      if (p === null) return res.status(400).json({ error: 'Invalid price.', code: 'INVALID_INPUT' });
      next.price = p;
    }
    if (b.rarity !== undefined) next.rarity = Math.max(1, Math.min(5, parseInt(b.rarity, 10) || 1));
    if (b.durationDays !== undefined) {
      const d = strictNum(b.durationDays, 0, 3650, { int: true });
      if (d === null) return res.status(400).json({ error: 'Invalid duration.', code: 'INVALID_INPUT' });
      next.durationDays = d;
    }
    if (b.colors !== undefined) {
      const cols = Array.isArray(b.colors) ? b.colors.map(String).filter((x) => /^#[0-9a-fA-F]{6}$/.test(x)).slice(0, 6) : [];
      if (!cols.length) return res.status(400).json({ error: 'At least one #RRGGBB color.', code: 'INVALID_INPUT' });
      next.colors = cols.map((x) => x.toUpperCase());
    }
    if (b.effect !== undefined) next.effect = b.effect;
    // الحركة يجب أن تناسب النوع (مثلاً «مطر ذهبي» لتأثير الغلاف فقط).
    next.effect = effectFor(next.type, next.effect);
    if (b.emoji !== undefined) next.emoji = str(b.emoji, 8);
    if (b.imageUrl !== undefined) {
      const url = String(b.imageUrl || '').trim();
      if (url && !MEDIA_RE.test(url)) return res.status(400).json({ error: 'Upload the image first.', code: 'MEDIA_REQUIRED' });
      next.imageUrl = url;
    }
    if (b.active !== undefined) next.active = b.active === true;
    c.items[id] = next;
    audit(req, 'cosmetic.save', { id, price: next.price });
    saveStore(store);
    res.json({ ok: true, item: itemView(next) });
  });

  app.delete('/api/admin/cosmetics/:id', requirePerm('store.delete'), (req, res) => {
    const id = str(req.params.id, 40);
    if (!own(c.items, id)) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    // نوقفه بدل حذفه حتى لا يخسر من اشتراه.
    c.items[id].active = false;
    audit(req, 'cosmetic.disable', { id });
    saveStore(store);
    res.json({ ok: true });
  });

  // ─────────────────────────── مشترياتي ───────────────────────────
  app.get('/api/me/purchases', requireAppKey, requireUser, (req, res) => {
    const uid = req.user.userId;
    const now = Date.now();
    const eq = c.equipped[uid] || {};
    const exp = c.expiry[uid] || {};
    const log = c.purchases[uid] || [];
    const items = [];
    // القطع المملوكة (الحالية والمنتهية) مع آخر عملية شراء لكل منها.
    for (const id of c.owned[uid] || []) {
      const it = own(c.items, id);
      if (!it) continue;
      const last = [...log].reverse().find((x) => x.itemId === id) || null;
      const expiresAt = exp[id] || null;
      const active = !expiresAt || Date.parse(expiresAt) > now;
      items.push({
        kind: 'cosmetic',
        id,
        name: it.name,
        type: it.type,
        typeLabel: COSMETIC_TYPES[it.type] || it.type,
        item: itemView(it),
        price: last ? last.price : it.price,
        boughtAt: last ? last.at : null,
        expiresAt,
        daysLeft: expiresAt ? Math.max(0, Math.ceil((Date.parse(expiresAt) - now) / 86400000)) : null,
        active,
        equipped: eq[it.type] === id && active,
        renewable: Number(it.durationDays) > 0 && it.active !== false,
        renewPrice: it.price,
        durationDays: Number(it.durationDays) || 0,
      });
    }
    // الرقم المميز.
    const u = own(store.users, uid) || {};
    const p = u.premiumId;
    if (p && p.id) {
      const active = !p.expiresAt || Date.parse(p.expiresAt) > now;
      items.push({
        kind: 'premiumId',
        id: p.id,
        name: `الرقم المميز ${p.id}`,
        type: 'premiumId',
        typeLabel: 'رقم مميز',
        tier: p.tier,
        price: p.price || 0,
        boughtAt: p.since || null,
        expiresAt: p.expiresAt || null,
        daysLeft: p.expiresAt ? Math.max(0, Math.ceil((Date.parse(p.expiresAt) - now) / 86400000)) : null,
        active,
        equipped: active,
        renewable: Boolean(p.expiresAt),
        renewPrice: p.price || 0,
      });
    }
    items.sort((a, b) => Number(b.active) - Number(a.active) || String(b.boughtAt || '').localeCompare(String(a.boughtAt || '')));
    const history = [
      ...log.map((x) => ({ kind: 'cosmetic', ...x })),
      ...((store.ids && store.ids.sales) || []).filter((x) => x.uid === uid).map((x) => ({ kind: 'premiumId', itemId: x.id, name: `الرقم المميز ${x.id}`, price: x.price, at: x.at })),
    ]
      .sort((a, b) => String(b.at).localeCompare(String(a.at)))
      .slice(0, 100);
    res.json({ ok: true, items, history, balance: ledgerFor(uid).balance });
  });

  return { cosmeticsOf };
}

module.exports = { registerExtraRoutes };
