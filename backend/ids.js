'use strict';
// أرقام المعرّف (ID): لكل مستخدم رقم من 8 خانات مرتبط بحسابه (برقم جواله)،
// وأرقام مميزة تُشترى من المتجر وتتفاوت أسعارها حسب درجة التميز،
// ولون الرقم يميز المستخدم عن حساب الأعمال عن المشرف عن الإدارة.
const { settingsOf } = require('./country_env');
const { own } = require('./safe');
const crypto = require('crypto');
const { str, events, liveSection } = require('./admin');
const { strictNum } = require('./control_schema');

const TIERS = ['legend', 'royal', 'diamond', 'gold', 'silver'];
const TIER_LABELS = { legend: 'أسطوري', royal: 'ملكي', diamond: 'ماسي', gold: 'ذهبي', silver: 'فضي' };
const DEFAULT_TIER_SETTINGS = {
  legend: { price: 30000, durationDays: 0, active: true },
  royal: { price: 12000, durationDays: 0, active: true },
  diamond: { price: 5000, durationDays: 0, active: true },
  gold: { price: 2000, durationDays: 0, active: true },
  silver: { price: 800, durationDays: 0, active: true },
};
const ROLES = ['user', 'business', 'moderator', 'admin'];
const ROLE_LABELS = { user: 'مستخدم', business: 'حساب أعمال', moderator: 'مشرف', admin: 'الإدارة' };

const allSame = (s) => /^(\d)\1+$/.test(s);
const isSeq = (s) => {
  if (s.length < 4) return false;
  let up = true;
  let down = true;
  for (let i = 1; i < s.length; i += 1) {
    const d = s.charCodeAt(i) - s.charCodeAt(i - 1);
    if (d !== 1) up = false;
    if (d !== -1) down = false;
  }
  return up || down;
};
const isPal = (s) => s.length >= 4 && s === [...s].reverse().join('');
const repeatsBlock = (s) => {
  for (let n = 1; n <= s.length / 2; n += 1) {
    if (s.length % n === 0 && s.slice(0, n).repeat(s.length / n) === s) return n;
  }
  return 0;
};
const longestRun = (s) => {
  let best = 1;
  let cur = 1;
  for (let i = 1; i < s.length; i += 1) {
    cur = s[i] === s[i - 1] ? cur + 1 : 1;
    best = Math.max(best, cur);
  }
  return best;
};
const pairsPattern = (s) => s.length % 2 === 0 && /^((\d)\2)+$/.test(s); // AABBCC
const roundNumber = (s) => /^[1-9]0+$/.test(s) || /^[1-9]{2}0{4,}$/.test(s);
const halves = (s) => s.length % 2 === 0 && allSame(s.slice(0, s.length / 2)) && allSame(s.slice(s.length / 2)); // AAABBB

/** درجة تميز الرقم، أو null إذا كان رقماً عادياً. الأرقام من خانة أو خانتين محجوزة للإدارة. */
function classify(id) {
  const s = String(id || '');
  if (!/^[1-9]\d{2,7}$/.test(s)) return null;
  const n = s.length;
  const block = repeatsBlock(s);
  if (n === 3) return 'legend';
  if (n === 4) {
    if (allSame(s)) return 'legend';
    if (isSeq(s) || block === 2 || pairsPattern(s) || isPal(s) || roundNumber(s)) return 'royal';
    return 'diamond';
  }
  if (n === 5) {
    if (allSame(s)) return 'legend';
    if (isSeq(s) || roundNumber(s) || longestRun(s) >= 4) return 'royal';
    if (isPal(s)) return 'diamond';
    return 'gold';
  }
  if (n === 6) {
    if (allSame(s)) return 'legend';
    if (isSeq(s) || block === 2 || block === 3 || halves(s) || roundNumber(s)) return 'royal';
    if (pairsPattern(s) || isPal(s) || longestRun(s) >= 4) return 'diamond';
    if (longestRun(s) >= 3) return 'silver';
    return null;
  }
  if (n === 7) {
    if (allSame(s)) return 'royal';
    if (isSeq(s) || roundNumber(s)) return 'diamond';
    if (isPal(s) || longestRun(s) >= 5) return 'gold';
    if (longestRun(s) >= 4) return 'silver';
    return null;
  }
  // 8 خانات: الطول العادي للمعرّف، والمميز منه بالأنماط فقط.
  if (allSame(s)) return 'royal';
  if (isSeq(s) || block === 2 || block === 4 || halves(s) || roundNumber(s)) return 'diamond';
  if (pairsPattern(s) || isPal(s) || longestRun(s) >= 6) return 'gold';
  if (longestRun(s) >= 5) return 'silver';
  return null;
}

/** قائمة كبيرة من الأرقام المميزة المعروضة في المتجر (تُبنى مرة واحدة). */
let CATALOG = null;
function catalog() {
  if (CATALOG) return CATALOG;
  const set = new Set();
  const add = (s) => {
    if (classify(s)) set.add(s);
  };
  for (let i = 100; i <= 9999; i += 1) add(String(i));
  for (let len = 5; len <= 8; len += 1) {
    for (let d = 1; d <= 9; d += 1) add(String(d).repeat(len));
    for (let a = 1; a <= 9; a += 1) {
      for (let b = 0; b <= 9; b += 1) {
        if (a === b) continue;
        const A = String(a);
        const B = String(b);
        add((A + B).repeat(len).slice(0, len)); // ABAB...
        add(A.repeat(Math.ceil(len / 2)) + B.repeat(Math.floor(len / 2))); // AAABBB
        add(A + B.repeat(len - 1)); // ABBBB
        add(A.repeat(len - 1) + B); // AAAAB
        add(A + '0'.repeat(len - 1)); // A0000
        add(A + B + '0'.repeat(len - 2));
      }
    }
    for (let start = 0; start <= 9; start += 1) {
      let up = '';
      let down = '';
      for (let i = 0; i < len; i += 1) {
        up += String((start + i) % 10);
        down += String((start - i + 10) % 10);
      }
      add(up);
      add(down);
    }
  }
  // أنماط متماثلة (palindromes) لخمس وست وسبع خانات.
  for (let i = 10; i <= 999; i += 1) {
    const s = String(i);
    const r = [...s].reverse().join('');
    add(s + r);
    add(s + r.slice(1));
  }
  // أنماط مكررة لـ 6 و8 خانات (123123، 52005200).
  for (let i = 100; i <= 999; i += 1) add(String(i).repeat(2));
  for (let i = 1000; i <= 9999; i += 37) add(String(i).repeat(2));
  const rank = { legend: 0, royal: 1, diamond: 2, gold: 3, silver: 4 };
  CATALOG = [...set]
    .map((id) => ({ id, tier: classify(id) }))
    .sort((a, b) => rank[a.tier] - rank[b.tier] || a.id.length - b.id.length || a.id.localeCompare(b.id));
  return CATALOG;
}

function registerIdRoutes(app, deps) {
  const { store, saveStore, requireAppKey, adminApi } = deps;
  const { requirePerm, requireUser, audit, notify, spend, ledgerFor } = adminApi;

  function ensureIds() {
    const s = (store.ids = store.ids && typeof store.ids === 'object' ? store.ids : {});
    s.index = s.index && typeof s.index === 'object' ? s.index : {};
    s.settings = s.settings && typeof s.settings === 'object' ? s.settings : {};
    s.reserved = Array.isArray(s.reserved) ? s.reserved : [];
    s.sales = Array.isArray(s.sales) ? s.sales : [];
    // أرقام تركها أصحابها بعد شراء رقم جديد: تُعطى لأول المستخدمين الجدد.
    s.recycled = Array.isArray(s.recycled) ? s.recycled : [];
  }
  ensureIds();
  events.on('store.loaded', ensureIds);
  const S = liveSection(store, 'ids');

  const tierSettings = () => {
    const out = {};
    for (const t of TIERS) out[t] = { ...DEFAULT_TIER_SETTINGS[t], ...((S.settings.tiers || {})[t] || {}) };
    return out;
  };

  const premiumActive = (u) => {
    const p = u && u.premiumId;
    if (!p || !p.id) return false;
    return !p.expiresAt || Date.parse(p.expiresAt) > Date.now();
  };

  /** رقم عادي عشوائي من 8 خانات، غير مميز وغير مستخدم. */
  function newBaseId() {
    for (let i = 0; i < 200; i += 1) {
      const id = String(crypto.randomInt(10000000, 100000000));
      if (!classify(id) && !own(S.index, id)) return id;
    }
    throw new Error('Could not allocate an id');
  }

  /** رقم لمستخدم جديد: من الأرقام المتروكة أولاً، وإلا رقم عشوائي جديد. */
  function allocBase() {
    while (S.recycled.length) {
      const id = S.recycled.shift();
      if (id && !own(S.index, id) && !S.reserved.includes(id) && !classify(id)) return id;
    }
    return newBaseId();
  }

  /** يضمن أن للمستخدم رقماً ثابتاً لا يتغير إلا بشراء رقم جديد. */
  function ensureUserId(uid) {
    const u = own(store.users, uid);
    if (!u) return null;
    // الرقم المميز المؤقت المنتهي يعود للمتجر.
    if (u.premiumId && !premiumActive(u)) {
      if (S.index[u.premiumId.id] === uid) delete S.index[u.premiumId.id];
      u.premiumId = null;
      saveStore(store);
    }
    if (!u.publicId && !premiumActive(u)) {
      u.publicId = allocBase();
      S.index[u.publicId] = uid;
      saveStore(store);
    }
    return u.publicId || (u.premiumId && u.premiumId.id) || null;
  }

  function roleOf(uid) {
    const u = own(store.users, uid) || {};
    if (ROLES.includes(u.idRole)) return u.idRole;
    const m = u.moderator;
    if (m && m.active !== false && Array.isArray(m.permissions) && m.permissions.length) {
      return m.permissions.includes('admins.manage') ? 'admin' : 'moderator';
    }
    const p = (store.partners || {})[uid];
    if (p && p.status === 'approved') return 'business';
    return 'user';
  }

  /** ما يظهر بجانب الاسم: الرقم المعروض ودرجته ودور صاحبه. */
  function idView(uid) {
    const base = ensureUserId(uid);
    if (!base) return null;
    const u = own(store.users, uid);
    const premium = premiumActive(u) ? u.premiumId : null;
    const role = roleOf(uid);
    return {
      id: premium ? premium.id : base,
      base: u.publicId || '',
      premium: Boolean(premium),
      tier: premium ? premium.tier : '',
      tierLabel: premium ? TIER_LABELS[premium.tier] || '' : '',
      expiresAt: premium ? premium.expiresAt || null : null,
      role,
      roleLabel: ROLE_LABELS[role],
    };
  }

  const ensureAll = () => {
    let changed = false;
    for (const uid of Object.keys(store.users || {})) {
      const u = own(store.users, uid);
      if (u && !u.publicId && !premiumActive(u)) {
        u.publicId = allocBase();
        S.index[u.publicId] = uid;
        changed = true;
      }
    }
    if (changed) saveStore(store);
  };
  ensureAll();
  events.on('store.loaded', ensureAll);

  const isReserved = (id) => S.reserved.includes(id);
  const takenBy = (id) => {
    const uid = own(S.index, id);
    if (!uid) return null;
    const u = own(store.users, uid);
    if (!u) return null;
    if (u.publicId === id) return uid;
    if (u.premiumId && u.premiumId.id === id && premiumActive(u)) return uid;
    // انتهت مدته: يعود متاحاً.
    delete S.index[id];
    return null;
  };

  const offerView = (id, tiers) => {
    const tier = classify(id);
    const t = tiers[tier];
    return { id, tier, tierLabel: TIER_LABELS[tier], price: t.price, durationDays: t.durationDays };
  };

  // ── المتجر ──
  app.get('/api/ids/store', requireAppKey, (req, res) => {
    const tiers = tierSettings();
    const tier = TIERS.includes(req.query.tier) ? req.query.tier : '';
    const q = String(req.query.q || '').replace(/\D/g, '').slice(0, 8);
    const page = Math.max(0, parseInt(req.query.page, 10) || 0);
    const size = 60;
    let list = catalog().filter((x) => tiers[x.tier].active && (!tier || x.tier === tier));
    if (q) list = list.filter((x) => x.id.includes(q));
    const free = [];
    // رقم مكتوب كاملاً ومميز يظهر أولاً حتى لو لم يكن ضمن القائمة الجاهزة.
    if (q && classify(q) && tiers[classify(q)].active && !list.some((x) => x.id === q)) list = [{ id: q, tier: classify(q) }, ...list];
    let skipped = 0;
    for (const x of list) {
      if (isReserved(x.id) || takenBy(x.id)) continue;
      if (skipped < page * size) {
        skipped += 1;
        continue;
      }
      free.push(offerView(x.id, tiers));
      if (free.length >= size) break;
    }
    res.json({
      ok: true,
      tiers: TIERS.filter((t) => tiers[t].active).map((t) => ({ id: t, label: TIER_LABELS[t], ...tiers[t] })),
      roles: ROLE_LABELS,
      items: free,
      page,
      hasMore: free.length >= size,
      totalPatterns: catalog().length,
    });
  });

  app.get('/api/ids/me', requireAppKey, requireUser, (req, res) => {
    res.json({ ok: true, id: idView(req.user.userId), balance: ledgerFor(req.user.userId).balance });
  });

  app.post('/api/ids/buy', requireAppKey, requireUser, (req, res) => {
    if (settingsOf(store, 'appConfig').enableIdStore === false) return res.status(403).json({ error: 'متجر الأرقام المميزة متوقف حالياً.', code: 'FEATURE_DISABLED' });

    const uid = req.user.userId;
    const id = String((req.body && req.body.id) || '').replace(/\D/g, '');
    const tier = classify(id);
    const tiers = tierSettings();
    if (!tier || isReserved(id) || !tiers[tier].active) return res.status(400).json({ error: 'This number is not for sale.', code: 'ID_NOT_FOR_SALE' });
    ensureUserId(uid);
    const u = own(store.users, uid);
    const owner = takenBy(id);
    if (owner && owner !== uid) return res.status(409).json({ error: 'Taken.', code: 'ID_TAKEN' });
    if (owner === uid && u.premiumId && u.premiumId.id === id && !tiers[tier].durationDays) {
      return res.status(409).json({ error: 'Already yours.', code: 'ALREADY_OWNED' });
    }
    const t = tiers[tier];
    if (!spend(uid, t.price, `شراء الرقم المميز ${id} (${TIER_LABELS[tier]})`, id, 'ids')) {
      return res.status(402).json({ error: 'Not enough coins.', code: 'INSUFFICIENT_COINS', needed: t.price, balance: ledgerFor(uid).balance });
    }
    // الرقم المميز السابق يعود للمتجر، والرقم العادي السابق يُعطى لمستخدم جديد.
    if (u.premiumId && u.premiumId.id !== id && S.index[u.premiumId.id] === uid) delete S.index[u.premiumId.id];
    if (u.publicId && u.publicId !== id) {
      if (S.index[u.publicId] === uid) delete S.index[u.publicId];
      S.recycled = [...S.recycled, u.publicId].slice(-5000);
      u.publicId = null;
    }
    const now = Date.now();
    const renewFrom = u.premiumId && u.premiumId.id === id && u.premiumId.expiresAt ? Math.max(now, Date.parse(u.premiumId.expiresAt)) : now;
    u.premiumId = {
      id,
      tier,
      price: t.price,
      since: new Date(now).toISOString(),
      expiresAt: t.durationDays ? new Date(renewFrom + t.durationDays * 86400000).toISOString() : null,
    };
    S.index[id] = uid;
    S.sales = [...S.sales, { id, uid, tier, price: t.price, at: new Date(now).toISOString() }].slice(-2000);
    saveStore(store);
    res.json({ ok: true, id: idView(uid), balance: ledgerFor(uid).balance });
  });

  /** الرقم لا يتغير إلا بشراء رقم جديد (لا عودة لرقم سابق بعد تركه). */
  app.post('/api/ids/use-base', requireAppKey, requireUser, (req, res) => {
    res.status(409).json({ error: 'رقمك ثابت ولا يتغير إلا بشراء رقم جديد.', code: 'ID_LOCKED' });
  });

  // البحث عن مستخدم برقمه.
  app.get('/api/ids/lookup/:id', requireAppKey, (req, res) => {
    const id = String(req.params.id || '').replace(/\D/g, '').slice(0, 8);
    const uid = id ? takenBy(id) : null;
    const u = uid ? own(store.users, uid) : null;
    if (!u || u.banned) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    res.json({ ok: true, userId: uid, name: u.name || 'مستخدم حراج', avatarUrl: u.avatarUrl || '', pid: idView(uid) });
  });

  // ── الإدارة ──
  app.get('/api/admin/ids', requirePerm('ids.manage', 'ids.grant'), (req, res) => {
    const tiers = tierSettings();
    const owners = Object.values(store.users || {})
      .filter((u) => premiumActive(u) && adminApi.inScope(req.admin, u))
      .map((u) => ({ userId: u.userId, name: u.name || '', ...u.premiumId }))
      .sort((a, b) => String(b.since).localeCompare(String(a.since)))
      .slice(0, 300);
    const sales = S.sales.filter((x) => adminApi.inScope(req.admin, x.userId));
    const revenue = sales.reduce((sum, x) => sum + (Number(x.price) || 0), 0);
    res.json({
      ok: true,
      tiers: TIERS.map((t) => ({ id: t, label: TIER_LABELS[t], ...tiers[t], available: catalog().filter((x) => x.tier === t).length })),
      roles: ROLES.map((r) => ({ id: r, label: ROLE_LABELS[r] })),
      reserved: S.reserved,
      owners,
      sales: sales.slice(-100).reverse(),
      revenue,
      totalPatterns: catalog().length,
    });
  });

  app.put('/api/admin/ids/settings', requirePerm('ids.manage'), (req, res) => {
    const b = req.body || {};
    const cur = { ...(S.settings.tiers || {}) };
    for (const t of TIERS) {
      const x = (b.tiers || {})[t];
      if (!x || typeof x !== 'object') continue;
      const next = { ...DEFAULT_TIER_SETTINGS[t], ...(cur[t] || {}) };
      if (x.price !== undefined) {
        const p = strictNum(x.price, 0, 1e8, { int: true });
        if (p === null) return res.status(400).json({ error: 'Invalid price.', code: 'INVALID_INPUT' });
        next.price = p;
      }
      if (x.durationDays !== undefined) {
        const d = strictNum(x.durationDays, 0, 3650, { int: true });
        if (d === null) return res.status(400).json({ error: 'Invalid duration.', code: 'INVALID_INPUT' });
        next.durationDays = d;
      }
      if (x.active !== undefined) next.active = x.active === true;
      cur[t] = next;
    }
    S.settings.tiers = cur;
    if (Array.isArray(b.reserved)) {
      S.reserved = [...new Set(b.reserved.map((x) => String(x).replace(/\D/g, '')).filter((x) => /^[1-9]\d{0,7}$/.test(x)))].slice(0, 2000);
    }
    audit(req, 'ids.settings', { tiers: Object.keys(b.tiers || {}), reserved: S.reserved.length });
    saveStore(store);
    res.json({ ok: true, tiers: tierSettings(), reserved: S.reserved });
  });

  /** منح رقم (حتى المحجوز أو القصير) لمستخدم، أو سحبه. */
  app.post('/api/admin/ids/assign', requirePerm('ids.grant'), adminApi.requireReauth, (req, res) => {
    const b = req.body || {};
    const uid = str(b.userId, 64);
    const u = own(store.users, uid);
    if (!u) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    if (!adminApi.inScope(req.admin, u)) return adminApi.forbidden(res, 'هذا المستخدم خارج الدول المحددة لحسابك.');
    if (b.role && !ROLES.includes(b.role)) return res.status(400).json({ error: 'Invalid role.', code: 'INVALID_INPUT' });
    ensureUserId(uid);
    if (b.id === null || b.id === '') {
      if (u.premiumId && S.index[u.premiumId.id] === uid) delete S.index[u.premiumId.id];
      u.premiumId = null;
    } else {
      const id = String(b.id || '').replace(/\D/g, '');
      if (!/^[1-9]\d{0,7}$/.test(id)) return res.status(400).json({ error: 'Invalid number.', code: 'INVALID_INPUT' });
      const owner = takenBy(id);
      if (owner && owner !== uid) return res.status(409).json({ error: 'Taken.', code: 'ID_TAKEN' });
      const days = parseInt(b.durationDays, 10) || 0;
      if (u.premiumId && u.premiumId.id !== id && S.index[u.premiumId.id] === uid) delete S.index[u.premiumId.id];
      u.premiumId = {
        id,
        tier: classify(id) || (id.length <= 2 ? 'legend' : 'silver'),
        price: 0,
        since: new Date().toISOString(),
        expiresAt: days > 0 ? new Date(Date.now() + days * 86400000).toISOString() : null,
        grantedBy: req.admin.username,
      };
      S.index[id] = uid;
      notify({ title: 'حصلت على رقم مميز 🎉', body: `رقمك الجديد ${id}`, audience: uid, kind: 'admin' });
    }
    if (b.role !== undefined) {
      u.idRole = b.role || undefined;
    }
    audit(req, 'ids.assign', { userId: uid, id: u.premiumId ? u.premiumId.id : null, role: u.idRole || null });
    saveStore(store);
    res.json({ ok: true, id: idView(uid) });
  });

  return { idView, ensureUserId, classify, roleOf };
}

module.exports = { registerIdRoutes, classify, TIERS, TIER_LABELS, ROLE_LABELS };
