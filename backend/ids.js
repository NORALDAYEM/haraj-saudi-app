'use strict';
// أرقام المعرّف (ID): لكل مستخدم رقم من 8 خانات مرتبط بحسابه (برقم جواله)،
// وأرقام مميزة تُشترى من المتجر وتتفاوت أسعارها حسب درجة التميز،
// ولون الرقم يميز المستخدم عن حساب الأعمال عن المشرف عن الإدارة.
const { settingsOf } = require('./country_env');
const { own } = require('./safe');
const crypto = require('crypto');
const { str, events, liveSection } = require('./admin');
const { strictNum } = require('./control_schema');

// custom: رقم يختاره المستخدم بنفسه بلا نمط مميز.
const TIERS = ['legend', 'royal', 'diamond', 'gold', 'silver', 'custom'];
const TIER_LABELS = { legend: 'أسطوري', royal: 'ملكي', diamond: 'ماسي', gold: 'ذهبي', silver: 'فضي', custom: 'خاص' };
const DEFAULT_TIER_SETTINGS = {
  legend: { price: 30000, durationDays: 0, active: true },
  royal: { price: 12000, durationDays: 0, active: true },
  diamond: { price: 5000, durationDays: 0, active: true },
  gold: { price: 2000, durationDays: 0, active: true },
  silver: { price: 800, durationDays: 0, active: true },
  custom: { price: 300, durationDays: 0, active: true },
};
// شعارات التميز: لا تُباع، وتُمنح تلقائياً حسب مجموع مشتريات المنتجات المميزة بالعملات. من الأدنى للأعلى.
const EMBLEMS = ['silver', 'gold', 'diamond', 'royal', 'legend'];
const DEFAULT_EMBLEMS = { silver: 500, gold: 2500, diamond: 8000, royal: 20000, legend: 50000 };
const emblemLevels = (settings) => ({ ...DEFAULT_EMBLEMS, ...((settings || {}).emblems || {}) });
const emblemFor = (spent, levels) => EMBLEMS.filter((t) => spent >= levels[t]).pop() || '';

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

/** قوة النمط من 0 إلى 1: كلما تكرر الرقم نفسه أكثر كانت أعلى. */
function patternOf(s) {
  const n = s.length;
  const run = longestRun(s);
  const block = repeatsBlock(s);
  let q = 0;
  if (allSame(s)) q = 1;
  else if (run === n - 1) q = 0.85; // 90000 أو 77778
  else if (isSeq(s)) q = 0.8;
  else {
    if (block || halves(s) || roundNumber(s)) q = 0.7;
    else if (pairsPattern(s)) q = 0.6;
    else if (isPal(s)) q = 0.55;
    const byRun = run >= 4 ? 0.5 + 0.1 * (run - 4) : run === 3 ? 0.35 : 0;
    q = Math.max(q, byRun);
  }
  return q;
}

/** فخامة الرقم من 100: قلة الخانات (حتى 40) مع تكرار الأرقام (حتى 60). */
function scoreOf(id) {
  const s = String(id || '');
  if (!/^[1-9]\d{0,7}$/.test(s)) return 0;
  return Math.min(100, Math.round((40 * (8 - s.length)) / 3 + 60 * patternOf(s)));
}

const FLOORS = [['legend', 85], ['royal', 68], ['diamond', 52], ['gold', 38], ['silver', 24]];

/** درجة تميز الرقم حسب فخامته، أو null إذا كان رقماً عادياً. */
function classify(id) {
  const s = String(id || '');
  if (!/^[1-9]\d{2,7}$/.test(s)) return null;
  const score = scoreOf(s);
  const hit = FLOORS.find(([, min]) => score >= min);
  return hit ? hit[0] : null;
}

/** قائمة كبيرة من الأرقام المميزة المعروضة في المتجر (تُبنى مرة واحدة)، الأفخم أولاً. */
let CATALOG = null;
function catalog() {
  if (CATALOG) return CATALOG;
  const set = new Set();
  const add = (s) => {
    if (s.length >= 3 && s.length <= 8 && s[0] !== '0') set.add(s);
  };
  for (let i = 100; i <= 9999; i += 1) add(String(i));
  // كل أرقام الخمس خانات ذات النمط، ومعها عينة من بقيتها.
  for (let i = 10000; i <= 99999; i += 1) {
    const s = String(i);
    if (i % 41 === 0 || patternOf(s) > 0) add(s);
  }
  for (let len = 6; len <= 8; len += 1) {
    for (let a = 0; a <= 9; a += 1) {
      const A = String(a);
      add(A.repeat(len));
      for (let b = 0; b <= 9; b += 1) {
        const B = String(b);
        add((A + B).repeat(len).slice(0, len)); // ABAB...
        for (let k = 1; k < len; k += 1) add(A.repeat(k) + B.repeat(len - k)); // AABBBB
        add(A + B + '0'.repeat(len - 2));
        for (let c = 0; c <= 9; c += 1) {
          const C = String(c);
          add(A + B.repeat(len - 2) + C); // ABBBBC
          add(A + C + B.repeat(len - 2)); // ACBBBB
          add(B.repeat(len - 2) + A + C); // BBBBAC
          if (len === 6) add(A + A + B + B + C + C); // AABBCC
        }
      }
      let up = '';
      let down = '';
      for (let i = 0; i < len; i += 1) {
        up += String((a + i) % 10);
        down += String((a - i + 10) % 10);
      }
      add(up);
      add(down);
    }
  }
  // أنماط متماثلة ومكررة (123321، 123123، 52005200).
  for (let i = 100; i <= 9999; i += 1) {
    const s = String(i);
    const r = [...s].reverse().join('');
    if (s.length === 3 || i % 7 === 0) {
      add(s + r);
      add(s + r.slice(1));
      add(s + s);
    }
  }
  CATALOG = [];
  for (const id of set) {
    const tier = classify(id);
    if (tier) CATALOG.push({ id, tier, score: scoreOf(id) });
  }
  CATALOG.sort((a, b) => b.score - a.score || a.id.length - b.id.length || (a.id < b.id ? -1 : 1));
  return CATALOG;
}

function registerIdRoutes(app, deps) {
  const { store, saveStore, requireAppKey, adminApi, control } = deps;
  const { requirePerm, requireUser, audit, notify, spend, ledgerFor, wallet } = adminApi;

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

  const emblemsOn = () => control.get('ids.emblems');
  const emblemOf = (uid) => (emblemsOn() ? emblemFor(wallet.premiumSpent(uid), emblemLevels(S.settings)) : '');
  const emblemList = () => (emblemsOn() ? EMBLEMS.map((t) => ({ id: t, label: TIER_LABELS[t], from: emblemLevels(S.settings)[t] })) : []);
  /** تقدم صاحب الحساب نحو الشعار التالي. */
  function emblemProgress(uid) {
    if (!emblemsOn()) return null;
    const spent = wallet.premiumSpent(uid);
    const next = emblemList().find((x) => x.from > spent) || null;
    return { id: emblemOf(uid), spent, next: next && { ...next, need: next.from - spent } };
  }
  wallet.onSpend((uid, before, after) => {
    if (!emblemsOn()) return;
    const levels = emblemLevels(S.settings);
    const now = emblemFor(after, levels);
    if (!now || now === emblemFor(before, levels)) return;
    notify({ title: 'شعار تميز جديد', body: `مُنحت الشعار ${TIER_LABELS[now]}، ويظهر الآن بجانب رقمك.`, audience: uid, kind: 'badge' });
  });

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
      emblem: emblemOf(uid),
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

  /** أقصر رقم يُباع. الأقصر منه للإداريين. */
  const minLength = () => control.get('ids.minLength');
  /** سبب حجز الرقم للإدارة: short قصير، top كل خاناته متشابهة، manual حجزه مسؤول، أو '' إن كان للبيع. */
  function reservedWhy(id, manual = new Set(S.reserved)) {
    if (manual.has(id)) return 'manual';
    if (id.length < minLength()) return 'short';
    if (id.length <= control.get('ids.reserveSame') && allSame(id)) return 'top';
    return '';
  }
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

  const saleTier = (id) => classify(id) || (/^[1-9]\d{4,7}$/.test(id) ? 'custom' : null);
  const offerView = (id, tiers) => {
    const tier = saleTier(id);
    const t = tiers[tier];
    return { id, tier, tierLabel: TIER_LABELS[tier], score: scoreOf(id), price: t.price, durationDays: t.durationDays };
  };

  // ── المتجر ──
  app.get('/api/ids/store', requireAppKey, (req, res) => {
    const tiers = tierSettings();
    const tier = TIERS.includes(req.query.tier) ? req.query.tier : '';
    const len = Math.min(8, Math.max(0, parseInt(req.query.len, 10) || 0));
    const q = String(req.query.q || '').replace(/\D/g, '').slice(0, 8);
    const page = Math.max(0, parseInt(req.query.page, 10) || 0);
    const size = 60;
    const manual = new Set(S.reserved);
    const open = (x) => tiers[x.tier].active && !reservedWhy(x.id, manual) && !takenBy(x.id);
    const items = [];
    const sections = [];
    let hasMore = false;
    if (req.query.home === '1' && !q && !tier && !len) {
      // الواجهة: أفخم المتاح من كل درجة.
      const groups = new Map(TIERS.filter((t) => t !== 'custom' && tiers[t].active).map((t) => [t, []]));
      let full = 0;
      for (const x of catalog()) {
        const g = groups.get(x.tier);
        if (!g || g.length >= 8 || !open(x)) continue;
        g.push(offerView(x.id, tiers));
        if (g.length === 8) full += 1;
        if (full === groups.size) break;
      }
      for (const [id, list] of groups) if (list.length) sections.push({ tier: id, label: TIER_LABELS[id], price: tiers[id].price, items: list });
    } else {
      let skip = page * size;
      for (const x of catalog()) {
        if ((tier && x.tier !== tier) || (len && x.id.length !== len) || (q && !x.id.includes(q)) || x.id === q || !open(x)) continue;
        if (skip > 0) {
          skip -= 1;
          continue;
        }
        if (items.length === size) {
          hasMore = true;
          break;
        }
        items.push(offerView(x.id, tiers));
      }
    }
    // رقم كتبه المستخدم كاملاً: حالته وسعره حتى لو لم يكن ضمن القائمة.
    let pick = null;
    if (/^[1-9]\d*$/.test(q) && q.length >= Math.min(5, minLength())) {
      const t = saleTier(q);
      const status = takenBy(q) ? 'taken' : reservedWhy(q, manual) ? 'reserved' : t && tiers[t].active ? 'free' : 'closed';
      pick = { ...(t ? offerView(q, tiers) : { id: q }), status };
      if (status === 'free' && page === 0) items.unshift(offerView(q, tiers));
    }
    res.json({
      ok: true,
      tiers: TIERS.filter((t) => tiers[t].active).map((t) => ({ id: t, label: TIER_LABELS[t], ...tiers[t] })),
      roles: ROLE_LABELS,
      minLength: minLength(),
      emblems: emblemList(),
      sections,
      pick,
      items,
      page,
      hasMore,
      totalPatterns: catalog().length,
    });
  });

  app.get('/api/ids/me', requireAppKey, requireUser, (req, res) => {
    res.json({ ok: true, id: idView(req.user.userId), emblem: emblemProgress(req.user.userId), balance: ledgerFor(req.user.userId).balance });
  });

  app.post('/api/ids/buy', requireAppKey, requireUser, (req, res) => {
    if (settingsOf(store, 'appConfig').enableIdStore === false) return res.status(403).json({ error: 'متجر الأرقام المميزة متوقف حالياً.', code: 'FEATURE_DISABLED' });

    const uid = req.user.userId;
    const id = String((req.body && req.body.id) || '').replace(/\D/g, '');
    const tier = saleTier(id);
    const tiers = tierSettings();
    // المالك يجدد رقمه المؤقت حتى لو حُجز نمطه بعد شرائه.
    const renewing = tier && (own(store.users, uid) || {}).premiumId && store.users[uid].premiumId.id === id && takenBy(id) === uid;
    if (!tier || (reservedWhy(id) && !renewing) || !tiers[tier].active) return res.status(400).json({ error: 'This number is not for sale.', code: 'ID_NOT_FOR_SALE' });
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
    res.json({ ok: true, id: idView(uid), emblem: emblemProgress(uid), balance: ledgerFor(uid).balance });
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
  const EMPTY = new Set();
  /** الأرقام المحجوزة للإداريين الأفخم أولاً، ومن يحملها الآن. */
  function adminNumbers() {
    const list = new Set(S.reserved);
    for (let n = 1; n <= 8; n += 1) {
      for (let d = 1; d <= 9; d += 1) list.add(String(d).repeat(n));
      if (n >= 3) list.add('12345678'.slice(0, n)).add(`1${'0'.repeat(n - 1)}`);
    }
    return [...list]
      .filter((id) => reservedWhy(id))
      .sort((a, b) => a.length - b.length || scoreOf(b) - scoreOf(a) || Number(a) - Number(b))
      .slice(0, 120)
      .map((id) => {
        const uid = takenBy(id);
        return { id, tier: classify(id) || 'legend', why: reservedWhy(id), holder: uid ? (own(store.users, uid) || {}).name || 'مستخدم حراج' : '' };
      });
  }
  app.get('/api/admin/ids', requirePerm('ids.manage', 'ids.grant'), (req, res) => {
    const tiers = tierSettings();
    const counts = {};
    for (const x of catalog()) if (!reservedWhy(x.id, EMPTY)) counts[x.tier] = (counts[x.tier] || 0) + 1;
    const owners = Object.values(store.users || {})
      .filter((u) => premiumActive(u) && adminApi.inScope(req.admin, u))
      .map((u) => ({ userId: u.userId, name: u.name || '', emblem: emblemOf(u.userId), ...u.premiumId }))
      .sort((a, b) => String(b.since).localeCompare(String(a.since)))
      .slice(0, 300);
    const sales = S.sales.filter((x) => adminApi.inScope(req.admin, own(store.users, x.uid) || {}));
    const revenue = sales.reduce((sum, x) => sum + (Number(x.price) || 0), 0);
    res.json({
      ok: true,
      tiers: TIERS.map((t) => ({ id: t, label: TIER_LABELS[t], ...tiers[t], available: counts[t] || 0 })),
      emblems: EMBLEMS.map((t) => ({ id: t, label: TIER_LABELS[t], from: emblemLevels(S.settings)[t] })),
      roles: ROLES.map((r) => ({ id: r, label: ROLE_LABELS[r] })),
      reserved: S.reserved,
      adminNumbers: adminNumbers(),
      minLength: minLength(),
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
    if (b.emblems !== undefined) {
      const next = {};
      let last = 0;
      for (const t of EMBLEMS) {
        const n = strictNum((b.emblems || {})[t], 1, 1e9, { int: true });
        if (n === null || n <= last) return res.status(400).json({ error: 'اكتب لكل شعار مبلغاً أكبر من الشعار الذي قبله.', code: 'INVALID_INPUT' });
        next[t] = last = n;
      }
      S.settings.emblems = next;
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
        tier: id.length <= 2 ? 'legend' : saleTier(id) || 'silver',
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

module.exports = { emblemLevels, emblemFor, registerIdRoutes, classify, scoreOf, TIERS, TIER_LABELS, ROLE_LABELS };
