'use strict';
// البلاغات ومتجر تزيين البروفايل.
const crypto = require('crypto');
const { str, phoneFor } = require('./admin');

const REPORT_REASONS = {
  fake: 'إعلان أو حساب مزيف',
  scam: 'احتيال أو نصب',
  offensive: 'محتوى مسيء',
  prohibited: 'سلعة ممنوعة',
  spam: 'إزعاج أو تكرار',
  other: 'سبب آخر',
};
const MEDIA_RE = /^https:\/\/[^/\s]+\/api\/media\/[a-f0-9]{32}$/;
const COSMETIC_TYPES = { frame: 'إطار الصورة', nameStyle: 'لون الاسم', nameBadge: 'علامة بجانب الاسم' };
const EFFECTS = ['none', 'shine', 'glow', 'rainbow', 'pulse'];

// كلما ارتفعت الندرة كان الشكل أفخم والسعر أعلى.
const DEFAULT_COSMETICS = [
  { id: 'frame_bronze', type: 'frame', name: 'إطار برونزي', price: 100, rarity: 1, colors: ['#8C5A2B', '#CD7F32', '#E8B184'], effect: 'none' },
  { id: 'frame_silver', type: 'frame', name: 'إطار فضي', price: 300, rarity: 2, colors: ['#8E99A6', '#E5E9EE', '#B8C1CC'], effect: 'shine' },
  { id: 'frame_gold', type: 'frame', name: 'إطار ذهبي', price: 800, rarity: 3, colors: ['#B8860B', '#FFE08A', '#F5B942'], effect: 'glow' },
  { id: 'frame_diamond', type: 'frame', name: 'إطار ماسي', price: 2000, rarity: 4, colors: ['#38BDF8', '#E0F7FF', '#A78BFA'], effect: 'glow' },
  { id: 'frame_royal', type: 'frame', name: 'إطار ملكي', price: 5000, rarity: 5, colors: ['#7C3AED', '#F5B942', '#EC4899', '#22D3EE'], effect: 'rainbow' },
  { id: 'name_gold', type: 'nameStyle', name: 'اسم ذهبي', price: 200, rarity: 2, colors: ['#B8860B', '#FFE08A', '#D4A017'], effect: 'shine' },
  { id: 'name_neon', type: 'nameStyle', name: 'اسم نيون', price: 400, rarity: 3, colors: ['#22D3EE', '#A78BFA'], effect: 'glow' },
  { id: 'name_rainbow', type: 'nameStyle', name: 'اسم قوس قزح', price: 900, rarity: 4, colors: ['#F87171', '#FBBF24', '#34D399', '#60A5FA', '#A78BFA'], effect: 'rainbow' },
  { id: 'badge_star', type: 'nameBadge', name: 'نجمة', price: 150, rarity: 1, emoji: '⭐', effect: 'none' },
  { id: 'badge_fire', type: 'nameBadge', name: 'شعلة', price: 300, rarity: 2, emoji: '🔥', effect: 'pulse' },
  { id: 'badge_crown', type: 'nameBadge', name: 'تاج', price: 700, rarity: 3, emoji: '👑', effect: 'shine' },
  { id: 'badge_diamond', type: 'nameBadge', name: 'ألماسة', price: 1500, rarity: 4, emoji: '💎', effect: 'glow' },
];

function registerExtraRoutes(app, deps) {
  const { store, saveStore, requireAppKey, adminApi } = deps;
  const { requirePerm, requireUser, audit, notify, spend, ledgerFor } = adminApi;

  store.reports = store.reports && typeof store.reports === 'object' ? store.reports : {};
  const c = (store.cosmetics = store.cosmetics && typeof store.cosmetics === 'object' ? store.cosmetics : {});
  c.items = c.items && typeof c.items === 'object' ? c.items : {};
  c.owned = c.owned && typeof c.owned === 'object' ? c.owned : {};
  c.equipped = c.equipped && typeof c.equipped === 'object' ? c.equipped : {};
  DEFAULT_COSMETICS.forEach((d, i) => {
    if (!c.items[d.id]) c.items[d.id] = { ...d, imageUrl: '', active: true, order: i + 1 };
  });

  // ─────────────────────────── البلاغات ───────────────────────────
  app.get('/api/reports/reasons', requireAppKey, (req, res) => res.json({ ok: true, reasons: REPORT_REASONS }));

  app.post('/api/reports', requireAppKey, requireUser, (req, res) => {
    const b = req.body || {};
    const type = b.targetType === 'listing' ? 'listing' : b.targetType === 'user' ? 'user' : null;
    const targetId = str(b.targetId, 64);
    const reason = REPORT_REASONS[b.reason] ? b.reason : null;
    if (!type || !reason) return res.status(400).json({ error: 'Choose what to report and why.', code: 'INVALID_INPUT' });
    const exists = type === 'listing' ? store.listings[targetId] : store.users[targetId];
    if (!exists) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const me = req.user.userId;
    if (type === 'user' && targetId === me) return res.status(400).json({ error: 'Cannot report yourself.', code: 'INVALID_INPUT' });
    const mine = Object.values(store.reports).filter((r) => r.reporterId === me);
    if (mine.some((r) => r.status === 'open' && r.targetType === type && r.targetId === targetId)) {
      return res.status(409).json({ error: 'Already reported.', code: 'ALREADY_REPORTED' });
    }
    if (mine.filter((r) => Date.now() - Date.parse(r.createdAt) < 86400000).length >= 20) {
      return res.status(429).json({ error: 'Too many reports today.', code: 'LIMIT' });
    }
    const id = 'R' + crypto.randomBytes(6).toString('hex');
    store.reports[id] = {
      id,
      reporterId: me,
      targetType: type,
      targetId,
      reason,
      details: str(b.details, 500),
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
      const l = store.listings[r.targetId];
      if (l) {
        const owner = store.users[l.userId] || {};
        target = { title: l.title, imageUrl: l.imageUrl || '', status: l.status, ownerId: l.userId, ownerName: owner.name || '', ownerPhone: phoneFor(admin, owner.phone) };
      }
    } else {
      const u = store.users[r.targetId];
      if (u) target = { name: u.name || '', phone: phoneFor(admin, u.phone), banned: Boolean(u.banned) };
    }
    const sameTarget = Object.values(store.reports).filter((x) => x.targetType === r.targetType && x.targetId === r.targetId).length;
    return { ...r, reasonLabel: REPORT_REASONS[r.reason], reporterName: reporter.name || '', reporterPhone: phoneFor(admin, reporter.phone), target, sameTarget };
  };

  app.get('/api/admin/reports', requirePerm('reports.manage'), (req, res) => {
    const status = str(req.query.status, 16) || 'open';
    let list = Object.values(store.reports);
    if (status !== 'all') list = list.filter((r) => r.status === status || (status === 'closed' && r.status !== 'open'));
    list.sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)));
    res.json({ ok: true, reports: list.slice(0, 300).map((r) => reportView(r, req.admin)), open: Object.values(store.reports).filter((r) => r.status === 'open').length });
  });

  app.patch('/api/admin/reports/:id', requirePerm('reports.manage'), (req, res) => {
    const r = store.reports[str(req.params.id, 32)];
    if (!r) return res.status(404).json({ error: 'Report not found.', code: 'NOT_FOUND' });
    const b = req.body || {};
    const status = ['resolved', 'dismissed'].includes(b.status) ? b.status : null;
    if (!status) return res.status(400).json({ error: 'Invalid status.', code: 'INVALID_INPUT' });
    const action = ['none', 'hide_listing', 'ban_user'].includes(b.action) ? b.action : 'none';
    if (action === 'hide_listing') {
      const l = r.targetType === 'listing' ? store.listings[r.targetId] : null;
      if (!l) return res.status(400).json({ error: 'Not a listing report.', code: 'INVALID_INPUT' });
      l.status = 'hidden';
      l.updatedAt = new Date().toISOString();
      notify({ title: 'تم إخفاء إعلانك', body: `«${l.title}» خالف شروط الاستخدام`, audience: l.userId, kind: 'listing', ref: l.id });
    }
    if (action === 'ban_user') {
      const uid = r.targetType === 'user' ? r.targetId : (store.listings[r.targetId] || {}).userId;
      const u = store.users[uid];
      if (!u) return res.status(400).json({ error: 'User not found.', code: 'NOT_FOUND' });
      u.banned = true;
      u.bannedReason = str(b.note, 200) || 'بلاغات من المستخدمين';
      u.bannedAt = new Date().toISOString();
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
  });

  /// زخارف المستخدم المجهزة (تظهر في ملفه وبجانب اسمه).
  function cosmeticsOf(uid) {
    const eq = c.equipped[uid] || {};
    const out = {};
    for (const type of Object.keys(COSMETIC_TYPES)) {
      const it = c.items[eq[type]];
      if (it && it.active && (c.owned[uid] || []).includes(it.id)) out[type] = itemView(it);
    }
    return out;
  }

  app.get('/api/cosmetics', requireAppKey, requireUser, (req, res) => {
    const uid = req.user.userId;
    res.json({
      ok: true,
      types: COSMETIC_TYPES,
      items: Object.values(c.items)
        .filter((it) => it.active)
        .sort((a, b) => a.type.localeCompare(b.type) || a.rarity - b.rarity || a.price - b.price)
        .map(itemView),
      owned: c.owned[uid] || [],
      equipped: c.equipped[uid] || {},
      balance: ledgerFor(uid).balance,
    });
  });

  app.post('/api/cosmetics/:id/buy', requireAppKey, requireUser, (req, res) => {
    const uid = req.user.userId;
    const it = c.items[str(req.params.id, 40)];
    if (!it || !it.active) return res.status(404).json({ error: 'Item not found.', code: 'NOT_FOUND' });
    const owned = c.owned[uid] || [];
    if (owned.includes(it.id)) return res.status(409).json({ error: 'Already owned.', code: 'ALREADY_OWNED' });
    if (!spend(uid, it.price, `شراء ${it.name} من متجر الزينة`, it.id)) {
      return res.status(402).json({ error: 'Not enough coins.', code: 'INSUFFICIENT_COINS', needed: it.price, balance: ledgerFor(uid).balance });
    }
    c.owned[uid] = [...owned, it.id];
    c.equipped[uid] = { ...(c.equipped[uid] || {}), [it.type]: it.id };
    saveStore(store);
    res.json({ ok: true, owned: c.owned[uid], equipped: c.equipped[uid], balance: ledgerFor(uid).balance });
  });

  app.post('/api/cosmetics/equip', requireAppKey, requireUser, (req, res) => {
    const uid = req.user.userId;
    const type = COSMETIC_TYPES[req.body && req.body.type] ? req.body.type : null;
    if (!type) return res.status(400).json({ error: 'Invalid type.', code: 'INVALID_INPUT' });
    const id = req.body.id ? str(req.body.id, 40) : null;
    if (id && (!(c.owned[uid] || []).includes(id) || !c.items[id] || c.items[id].type !== type)) {
      return res.status(403).json({ error: 'Buy it first.', code: 'NOT_OWNED' });
    }
    const eq = { ...(c.equipped[uid] || {}) };
    if (id) eq[type] = id;
    else delete eq[type];
    c.equipped[uid] = eq;
    saveStore(store);
    res.json({ ok: true, equipped: eq });
  });

  app.get('/api/admin/cosmetics', requirePerm('store.manage'), (req, res) => {
    const sales = {};
    for (const list of Object.values(c.owned)) for (const id of list) sales[id] = (sales[id] || 0) + 1;
    res.json({
      ok: true,
      types: COSMETIC_TYPES,
      effects: EFFECTS,
      items: Object.values(c.items)
        .sort((a, b) => a.type.localeCompare(b.type) || a.rarity - b.rarity)
        .map((it) => ({ ...itemView(it), active: it.active !== false, sold: sales[it.id] || 0 })),
    });
  });

  app.put('/api/admin/cosmetics/:id', requirePerm('store.manage'), (req, res) => {
    const id = str(req.params.id, 40).toLowerCase();
    if (!/^[a-z][a-z0-9_]{2,39}$/.test(id)) return res.status(400).json({ error: 'Invalid id.', code: 'INVALID_INPUT' });
    const b = req.body || {};
    const cur = c.items[id] || { id, type: 'frame', name: '', price: 100, rarity: 1, colors: ['#F5B942'], effect: 'none', emoji: '', imageUrl: '', active: true };
    const next = { ...cur };
    if (b.type !== undefined) {
      if (!COSMETIC_TYPES[b.type]) return res.status(400).json({ error: 'Invalid type.', code: 'INVALID_INPUT' });
      next.type = b.type;
    }
    if (b.name !== undefined) next.name = str(b.name, 30);
    if (!next.name || next.name.length < 2) return res.status(400).json({ error: 'Name is required.', code: 'INVALID_INPUT' });
    if (b.price !== undefined) {
      const p = parseInt(b.price, 10);
      if (!Number.isInteger(p) || p < 0 || p > 1e7) return res.status(400).json({ error: 'Invalid price.', code: 'INVALID_INPUT' });
      next.price = p;
    }
    if (b.rarity !== undefined) next.rarity = Math.max(1, Math.min(5, parseInt(b.rarity, 10) || 1));
    if (b.colors !== undefined) {
      const cols = Array.isArray(b.colors) ? b.colors.map(String).filter((x) => /^#[0-9a-fA-F]{6}$/.test(x)).slice(0, 6) : [];
      if (!cols.length) return res.status(400).json({ error: 'At least one #RRGGBB color.', code: 'INVALID_INPUT' });
      next.colors = cols.map((x) => x.toUpperCase());
    }
    if (b.effect !== undefined) next.effect = EFFECTS.includes(b.effect) ? b.effect : 'none';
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

  app.delete('/api/admin/cosmetics/:id', requirePerm('store.manage'), (req, res) => {
    const id = str(req.params.id, 40);
    if (!c.items[id]) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    // نوقفه بدل حذفه حتى لا يخسر من اشتراه.
    c.items[id].active = false;
    audit(req, 'cosmetic.disable', { id });
    saveStore(store);
    res.json({ ok: true });
  });

  return { cosmeticsOf };
}

module.exports = { registerExtraRoutes, REPORT_REASONS };
