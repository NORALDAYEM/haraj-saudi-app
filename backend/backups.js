'use strict';
/**
 * النسخ الاحتياطي في السحابة، نوعان:
 *  - دائمة `keep-`: ملف كامل باسم يختاره المشرف، لا يتغير ولا يُحذف تلقائياً.
 *  - دورية `auto-`: فهرس صغير يشير إلى ملف لكل قسم، ويُرفع القسم فقط إن تغيّر محتواه. فلا تتراكم الملفات،
 *    وكل نقطة منها تُسترد كاملة. الزائد عن الحد يُحذف مع الأقسام التي لم تعد أي نقطة تشير إليها.
 */
const crypto = require('crypto');
const zlib = require('zlib');

const PREFIX = 'backups/';
const PARTS = `${PREFIX}parts/`;
const MEDIA = '_media';
const HOUR = 3600 * 1000;
const RIYADH = 3 * HOUR;

const GROUPS = [
  { id: 'accounts', label: 'المستخدمون والمحافظ', hint: 'الحسابات والأرصدة والمشتريات والتوثيق والسائقون',
    sections: ['users', 'phoneIndex', 'devices', 'ids', 'kyc', 'grants', 'orders', 'capturedOrders', 'purchaseRequests', 'cartOrders', 'paymentReviews', 'topups', 'partners', 'storeStaff', 'orderScreens', 'storeCosts', 'storeSales', 'storeDebts', 'invoices', 'driverDues', 'badges', 'cosmetics', 'follows', 'friendships', 'friendRequests', 'blocks'] },
  { id: 'market', label: 'الإعلانات والطلبات', hint: 'الإعلانات والمزادات والتعليقات والوظائف والمشاوير والبلاغات',
    sections: ['listings', 'bids', 'comments', 'reports', 'jobs', 'jobApplications', 'cvs', 'jobInvites', 'shippingRequests'] },
  { id: 'chats', label: 'المحادثات والدعم', hint: 'الرسائل والتذاكر والإشعارات', sections: ['chats', 'support', 'supportSeq', 'notifications'] },
  { id: 'admins', label: 'المشرفون ومفاتيح الربط', hint: 'حسابات الإدارة وأدوارها وسجل العمليات والمفاتيح المشفرة', sections: ['admins', 'roles', 'adminDevices', 'adminUsage', 'auditLog', 'integrations'] },
  { id: 'logs', label: 'المراقبة والإحصاءات', hint: 'سجلات المراقبة وأرقام الأيام', sections: ['monitor', 'dailyStats', 'popupStats'] },
  // كل قسم لم يُذكر أعلاه يدخل هنا، فلا يسقط قسم جديد من النسخ.
  { id: 'settings', label: 'الإعدادات والتصميم', hint: 'مركز التحكم والنصوص والثيمات والأصوات والدول والأسعار والمحتوى', sections: [] },
];
const GROUP_OF = Object.fromEntries(GROUPS.flatMap((g) => g.sections.map((s) => [s, g.id])));
const ALL = GROUPS.map((g) => g.id);
const groupOf = (section) => GROUP_OF[section] || 'settings';
const EXCLUDED = new Set(['backupState', MEDIA]);
const DEFAULT_PLAN = { enabled: true, mode: 'hours', hours: 6, time: '03:00', days: [0, 1, 2, 3, 4, 5, 6], groups: ALL, keep: 30 };

/** الأقسام المختارة من البيانات. */
function pick(data, groups) {
  return Object.fromEntries(Object.entries(data).filter(([k, v]) => !EXCLUDED.has(k) && v !== undefined && groups.includes(groupOf(k))));
}

/** نص ثابت الترتيب: قاعدة JSONB تعيد ترتيب المفاتيح بعد إعادة التشغيل، وذلك ليس تغييراً. */
function stable(v) {
  if (Array.isArray(v)) return `[${v.map((x) => (x === undefined ? 'null' : stable(x))).join(',')}]`;
  if (v && typeof v === 'object') {
    return `{${Object.keys(v).filter((k) => v[k] !== undefined).sort().map((k) => `${JSON.stringify(k)}:${stable(v[k])}`).join(',')}}`;
  }
  return JSON.stringify(v) || 'null';
}

const cleanGroups = (g) => ALL.filter((id) => Array.isArray(g) && g.includes(id));
function normalizePlan(p) {
  const x = p && typeof p === 'object' ? p : {};
  const groups = cleanGroups(x.groups);
  const days = [0, 1, 2, 3, 4, 5, 6].filter((d) => Array.isArray(x.days) && x.days.includes(d));
  const num = (v, d, lo, hi) => (Number.isInteger(v) ? Math.min(hi, Math.max(lo, v)) : d);
  return {
    enabled: x.enabled !== false,
    mode: x.mode === 'time' ? 'time' : 'hours',
    hours: num(x.hours, DEFAULT_PLAN.hours, 1, 168),
    time: /^([01]\d|2[0-3]):[0-5]\d$/.test(x.time) ? x.time : DEFAULT_PLAN.time,
    days: days.length ? days : DEFAULT_PLAN.days,
    groups: groups.length ? groups : ALL,
    keep: num(x.keep, DEFAULT_PLAN.keep, 2, 200),
  };
}

/** موعد الوقت المحدد بتوقيت السعودية: آخر موعد مضى (dir = -1) أو القادم (dir = 1). */
function slot(plan, now, dir) {
  const local = new Date(now + RIYADH);
  const [h, m] = plan.time.split(':').map(Number);
  for (let i = 0; i <= 7; i += 1) {
    const at = Date.UTC(local.getUTCFullYear(), local.getUTCMonth(), local.getUTCDate() + i * dir, h, m);
    if ((dir < 0 ? at - RIYADH <= now : at - RIYADH > now) && plan.days.includes(new Date(at).getUTCDay())) return at - RIYADH;
  }
  return null;
}
function isDue(plan, last, now) {
  if (!plan.enabled) return false;
  return plan.mode === 'hours' ? now - last >= plan.hours * HOUR : last < (slot(plan, now, -1) || 0);
}
function nextAt(plan, last, now) {
  if (!plan.enabled) return null;
  if (isDue(plan, last, now)) return now;
  return plan.mode === 'hours' ? last + plan.hours * HOUR : slot(plan, now, 1);
}

const stamp = () => new Date().toISOString().replace(/[:.]/g, '-');
const gz = (text) => zlib.gzipSync(Buffer.from(text), { level: 9 });
const partKey = (name, hash) => `${PARTS}${name}-${hash}.json.gz`;
const pause = () => new Promise((r) => setImmediate(r));

function createBackups({ store, storage, saveStore, state }) {
  const plan = () => normalizePlan(store.backupPlan);
  const last = () => (store.backupState && typeof store.backupState === 'object' ? store.backupState : {});
  const lastMs = () => Date.parse(last().at || '') || 0;
  const cloud = () => {
    const os = storage.objectStore();
    if (!os) throw new Error('Cloud storage is not configured');
    return os;
  };
  const list = async (kind) => {
    const os = storage.objectStore();
    if (!os || typeof os.list !== 'function') return [];
    return (await os.list(`${PREFIX}${kind}-`, 1000)).sort((a, b) => String(b.key).localeCompare(String(a.key)));
  };
  async function exclusive(fn) {
    if (state.backingUp || state.restoring) throw new Error('A backup is already running');
    state.backingUp = true;
    try {
      return await fn();
    } finally {
      state.backingUp = false;
    }
  }

  /** نسخة دورية: تُرفع الأقسام المتغيرة فقط، وإن لم يتغير شيء فلا يُنشأ أي ملف. */
  const run = () => exclusive(async () => {
    const os = cloud();
    const p = plan();
    const points = await list('auto');
    // المقارنة بما في السحابة نفسها، لا بذاكرة الخادم: قد يكون المخزن تغيّر.
    const prev = points[0] ? (await storage.readBackupFile(points[0].key)) || {} : {};
    const old = prev.sections || {};
    const sections = {};
    const changed = [];
    let bytes = 0;
    const media = await storage.mediaIndex();
    // تُقرأ الأقسام كلها في لحظة واحدة قبل الرفع، فلا تختلف الأرصدة عن المشتريات بينها.
    const texts = Object.entries({ ...pick(store, p.groups), [MEDIA]: media }).map(([name, value]) => [name, stable(value)]);
    for (const [name, text] of texts) {
      const hash = crypto.createHash('sha256').update(text).digest('hex').slice(0, 32);
      sections[name] = hash;
      if (old[name] !== hash) {
        const body = gz(text);
        await os.put(partKey(name, hash), body, 'application/gzip');
        bytes += body.length;
        changed.push(name);
      }
      await pause();
    }
    const same = !changed.length && Object.keys(old).length === Object.keys(sections).length;
    const at = new Date().toISOString();
    let key = points[0] && points[0].key;
    if (!same) {
      key = `${PREFIX}auto-${stamp()}.json.gz`;
      await os.put(key, gz(JSON.stringify({ v: 1, at, groups: p.groups, sections, changed })), 'application/gzip');
      if (storage.hasUsers(store)) await storage.syncLatest(store);
      await prune(os, p.keep);
    }
    store.backupState = { at, key, same, changed: changed.filter((c) => c !== MEDIA), bytes, error: '' };
    saveStore(store);
    return store.backupState;
  }).catch((e) => {
    store.backupState = { ...last(), error: String((e && (e.name || e.message)) || e).slice(0, 160), errorAt: new Date().toISOString() };
    saveStore(store);
    throw e;
  });

  async function prune(os, keep) {
    const points = await list('auto');
    const extra = points.slice(keep);
    if (!extra.length) return;
    const used = new Set();
    for (const x of points.slice(0, keep)) {
      const m = await storage.readBackupFile(x.key);
      // نقطة لا تُقرأ: لا نعرف ما تحتاجه، فلا يُحذف أي شيء.
      if (!m || !m.sections) return;
      for (const [n, h] of Object.entries(m.sections)) used.add(partKey(n, h));
    }
    const drop = new Set();
    for (const x of extra) {
      const m = await storage.readBackupFile(x.key);
      for (const [n, h] of Object.entries((m && m.sections) || {})) if (!used.has(partKey(n, h))) drop.add(partKey(n, h));
    }
    for (const x of extra) await os.del(x.key);
    for (const k of drop) await os.del(k).catch(() => {});
  }

  /** نسخة دائمة مستقلة بكل محتواها، واسمها جزء من اسم الملف فيبقى معها ولو ضاعت القاعدة. */
  const keepForever = (name, groups) => exclusive(async () => {
    const at = new Date().toISOString();
    const body = gz(JSON.stringify({ ...pick(store, groups), [MEDIA]: await storage.mediaIndex() }));
    const key = `${PREFIX}keep-${stamp()}_${Buffer.from(name).toString('base64url')}.json.gz`;
    await cloud().put(key, body, 'application/gzip');
    return { key, name, size: body.length, at };
  });
  const nameOf = (key) => {
    const m = /_([A-Za-z0-9_-]+)\.json\.gz$/.exec(key);
    return m ? Buffer.from(m[1], 'base64url').toString('utf8') : '';
  };

  async function overview() {
    const p = plan();
    const next = nextAt(p, lastMs(), Date.now());
    const out = { configured: Boolean(storage.objectStore()), running: Boolean(state.backingUp || state.restoring), plan: p, groups: GROUPS.map(({ id, label, hint }) => ({ id, label, hint })), last: last(), nextAt: next ? new Date(next).toISOString() : null, permanent: [], points: [], safety: [], error: '' };
    if (!out.configured) return out;
    try {
      const [keep, auto, full] = await Promise.all([list('keep'), list('auto'), list('store')]);
      out.permanent = keep.map((x) => ({ ...x, name: nameOf(x.key) }));
      out.points = auto;
      out.safety = full.slice(0, 60);
    } catch (e) {
      out.error = String((e && (e.name || e.message)) || e).slice(0, 160);
    }
    return out;
  }

  let retryAt = 0;
  async function tick(now = Date.now()) {
    // خادم بلا مستخدمين لا يرفع نسخاً تلقائية، فلا تُزاحم النسخ السليمة.
    if (now < retryAt || state.backingUp || state.restoring || !storage.objectStore() || !storage.hasUsers(store)) return false;
    if (!isDue(plan(), lastMs(), now)) return false;
    try {
      await run();
      return true;
    } catch (e) {
      retryAt = now + 15 * 60 * 1000;
      console.warn('cloud backup failed:', e && (e.name || e.message));
      return false;
    }
  }

  return { plan, run, keepForever, overview, tick, last };
}

function registerBackupRoutes(app, { store, storage, adminApi, backups, saveStore, ownerOnly }) {
  const { requirePerm, requireReauth, audit } = adminApi;
  const bad = (res, error) => res.status(400).json({ error, code: 'INVALID_INPUT' });
  const cloudError = (res, e) => {
    if (/not configured/.test(e.message)) return res.status(400).json({ error: 'أدخل مفاتيح iDrive e2 أولاً.', code: 'STORAGE_NOT_CONFIGURED' });
    if (/already running/.test(e.message)) return res.status(409).json({ error: 'توجد نسخة قيد التنفيذ الآن. انتظر قليلاً.', code: 'BACKUP_RUNNING' });
    return res.status(502).json({ error: `تعذرت العملية في التخزين السحابي: ${String(e.name || e.message).slice(0, 120)}`, code: 'BACKUP_FAILED' });
  };
  const wrap = (fn) => (req, res) => Promise.resolve(fn(req, res)).catch((e) => cloudError(res, e));

  app.get('/api/admin/backups', requirePerm('storage.backup'), wrap(async (req, res) => res.json({ ok: true, ...(await backups.overview()) })));

  app.put('/api/admin/backups/plan', requirePerm('storage.backup'), (req, res) => {
    const b = req.body || {};
    if (!cleanGroups(b.groups).length) return bad(res, 'اختر قسماً واحداً على الأقل.');
    if (b.mode === 'time' && !(Array.isArray(b.days) && b.days.length)) return bad(res, 'اختر يوماً واحداً على الأقل.');
    if (b.mode === 'time' && !/^([01]\d|2[0-3]):[0-5]\d$/.test(b.time)) return bad(res, 'الوقت غير صحيح.');
    if (!Number.isInteger(b.hours) || b.hours < 1 || b.hours > 168) return bad(res, 'عدد الساعات من 1 إلى 168.');
    if (!Number.isInteger(b.keep) || b.keep < 2 || b.keep > 200) return bad(res, 'عدد النسخ من 2 إلى 200.');
    store.backupPlan = normalizePlan(b);
    saveStore(store);
    audit(req, 'backup.plan', store.backupPlan);
    return res.json({ ok: true, plan: store.backupPlan });
  });

  app.post('/api/admin/backups/run', requirePerm('storage.backup'), wrap(async (req, res) => {
    const result = await backups.run();
    audit(req, 'backup.run', { changed: result.changed.length });
    return res.json({ ok: true, result });
  }));

  app.post('/api/admin/backups/permanent', requirePerm('storage.backup'), wrap(async (req, res) => {
    const b = req.body || {};
    const name = String(b.name || '').replace(/\s+/g, ' ').trim();
    if (!name || name.length > 40) return bad(res, 'اكتب اسماً للنسخة لا يزيد عن 40 حرفاً.');
    const groups = cleanGroups(b.groups);
    if (!groups.length) return bad(res, 'اختر قسماً واحداً على الأقل.');
    const backup = await backups.keepForever(name, groups);
    audit(req, 'backup.permanent', { name, groups });
    return res.json({ ok: true, backup });
  }));

  // الدائمة لا يحذفها إلا المالك، والدورية تُحذف تلقائياً حسب الحد.
  app.delete('/api/admin/backups/permanent', requirePerm('storage.backup'), ownerOnly, requireReauth, wrap(async (req, res) => {
    const key = String(req.query.key || '');
    if (!/^backups\/keep-/.test(key) || !storage.isBackupKey(key)) return bad(res, 'اختر نسخة من القائمة.');
    const os = storage.objectStore();
    if (!os) throw new Error('not configured');
    await os.del(key);
    audit(req, 'backup.delete', { key });
    return res.json({ ok: true });
  }));
}

module.exports = { createBackups, registerBackupRoutes, normalizePlan, isDue, nextAt, pick, groupOf, stable, cleanGroups, partKey, GROUPS, ALL };
