'use strict';
// المراقبة: محاولات الاختراق، والألفاظ المسيئة، وسرعة الخادم وذاكرته وحفظه، وأخطاء الخادم والتطبيق.
// القياس في الذاكرة فقط. والأحداث في store.monitor وتُحفظ مرة كل دقيقة، فلا يصير الهجوم نفسه حملاً على القاعدة.
const crypto = require('crypto');
const net = require('net');
const { monitorEventLoopDelay } = require('perf_hooks');
const { own } = require('./safe');
const { routePath, restrictionOf } = require('./user_actions');
const words = require('./word_filter');

const MIN = 60000;
const HOUR = 60 * MIN;
const DAY = 24 * HOUR;
const MERGE_MS = 30 * MIN;
const SLOT_MS = 5 * MIN;
const MAX = { events: 500, abuse: 500, errors: 200, slots: 288, routes: 500, blocks: 500, ips: 5000 };
const SHARED_USERS = 3;

const KINDS = {
  probe: 'فحص ثغرات في الخادم',
  adminLogin: 'دخول خاطئ إلى الإدارة',
  adminPlace: 'دخول إدارة من جهاز أو شبكة أو وقت ممنوع',
  reauth: 'كلمة مرور خاطئة عند تأكيد إجراء حساس',
  forbidden: 'مسؤول حاول ما لا يملك صلاحيته',
  userLogin: 'دخول مستخدم بكلمة مرور خاطئة',
  otp: 'رموز تحقق خاطئة أو كثيرة',
  appKey: 'طلب من خارج التطبيق',
  flood: 'طلبات كثيرة جداً',
};
const PROBE_PATH = /(^|\/)(wp-(admin|login|content|includes)|phpmyadmin|cgi-bin|xmlrpc|vendor\/phpunit|actuator|etc\/passwd)|\/\.(env|git|aws|ssh|ht)|\.(php\d?|aspx?|jsp|sql|bak|cgi)(\/|$)|\.\.(\/|\\)/i;
const PROBE_QUERY = /<script|union(\s|\+|\/\*.*?\*\/)+select|\.\.\/|etc\/passwd|\bor\s+1\s*=\s*1\b|sleep\(\d/i;

const ip4 = (ip) => String(ip || '').replace(/^::ffff:(?=\d+\.)/i, '');
const iso = (t = Date.now()) => new Date(t).toISOString();
const newId = (p) => p + crypto.randomBytes(8).toString('hex');
const clip = (v, n) => String(v ?? '').replace(/[\u0000-\u001f\u007f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, n);
/** رسالة خطأ بلا أسرار ولا بيانات شخصية: الأرقام الطويلة والرموز والبريد والروابط تُخفى. */
const redact = (v) => clip(String(v ?? '').slice(0, 2000)
  .replace(/[a-z][a-z0-9+.-]*:\/\/\S+/gi, '[رابط]')
  .replace(/[\w.+-]+@[\w-]+\.[\w.]+/g, '[بريد]')
  .replace(/[A-Za-z0-9_\-+/=.]{24,}/g, '[رمز]')
  .replace(/\+?\d{5,}/g, '[رقم]'), 300);

function createMonitor({ store, saveStore, control, events, verifyToken, now = () => Date.now() }) {
  const started = now();
  let hooks = null; // { notify, moderatorOf, hasPerm, inScope } بعد تسجيل الإدارة.
  let dirty = false;
  let booted = false;

  function data() {
    const m = store.monitor && typeof store.monitor === 'object' && !Array.isArray(store.monitor) ? store.monitor : (store.monitor = {});
    for (const k of ['events', 'abuse', 'errors', 'boots']) if (!Array.isArray(m[k])) m[k] = [];
    if (!m.blocks || typeof m.blocks !== 'object' || Array.isArray(m.blocks)) m.blocks = {};
    return m;
  }
  data();
  events.on('store.loaded', data);

  // ───────────── تنبيه المشرفين ─────────────
  function alertStaff(perm, title, body, userId) {
    if (!hooks || !control.get('monitor.alerts')) return;
    for (const u of Object.values(store.users)) {
      const mod = u.moderator ? hooks.moderatorOf(u) : null;
      if (!mod || !hooks.hasPerm(mod, perm) || (userId && !hooks.inScope(mod, userId))) continue;
      hooks.notify({ title, body, raw: 'body', audience: u.userId, kind: 'monitor', category: 'support' });
    }
  }

  // ───────────── الأمان ─────────────
  /** المستخدمون الذين ظهروا من كل شبكة خلال ساعة: شبكة الجوال يتشاركها كثيرون، فلا تُحظر تلقائياً. */
  const seen = new Map();
  const strikes = new Map();
  function sawUser(ip, userId) {
    let m = seen.get(ip);
    if (!m) {
      if (seen.size >= MAX.ips) seen.delete(seen.keys().next().value);
      seen.set(ip, (m = new Map()));
    }
    if (m.size < 50 || m.has(userId)) m.set(userId, now());
  }
  const usersOn = (ip) => [...(seen.get(ip) || new Map()).values()].filter((t) => now() - t < HOUR).length;

  const security = () => process.env.ADMIN_SECURITY_OFF !== 'true';
  function blockOf(ip) {
    const b = own(data().blocks, ip);
    if (!b) return null;
    if (b.until && Date.parse(b.until) <= now()) {
      delete data().blocks[ip];
      dirty = true;
      return null;
    }
    return b;
  }
  function block(ip, { minutes, reason, by }) {
    const blocks = data().blocks;
    const all = Object.keys(blocks);
    if (all.length >= MAX.blocks && !own(blocks, ip)) delete blocks[all[0]];
    blocks[ip] = { at: iso(now()), until: minutes ? iso(now() + minutes * MIN) : null, reason: clip(reason, 120), by, hits: 0 };
    dirty = true;
  }

  const isOwner = (req) => {
    const m = /^Bearer\s+(\S+)$/i.exec(String(req.headers.authorization || ''));
    const p = m && verifyToken(m[1]);
    const a = p && p.role === 'admin' ? own(store.admins, String(p.username || '').toLowerCase()) : null;
    return Boolean(a && a.role === 'owner' && a.active !== false && (a.tokenVersion || 1) === p.tv);
  };
  /** يوقف طلبات الشبكة المحظورة. المالك الداخل بجلسته لا يتوقف حتى لا يُقفل على نفسه. */
  function gate(req, res, next) {
    const b = req.path === '/health' || !security() ? null : blockOf(ip4(req.ip));
    if (!b || isOwner(req)) return next();
    b.hits += 1;
    res.locals.blocked = true;
    return res.status(403).json({ error: 'أوقفت الإدارة الوصول من هذه الشبكة مؤقتاً.', code: 'NETWORK_BLOCKED' });
  }

  /** نوع المحاولة من نتيجة الطلب، أو null لطلب عادي. */
  function classify(req, status, code) {
    let url = req.originalUrl || req.url;
    try {
      url = decodeURIComponent(url);
    } catch (_) { /* رابط معطوب يُفحص كما هو */ }
    const [path, query = ''] = url.split(/\?(.*)/s);
    if (PROBE_PATH.test(path) || PROBE_QUERY.test(query)) return 'probe';
    const p = routePath(req.path);
    if (status === 429 && code === 'RATE_LIMITED' && !/^\/api\/(admin\/(login|reauth)|auth\/)/.test(p)) return p.startsWith('/api/') ? 'flood' : null;
    if (p === '/api/admin/login') {
      if (/^ADMIN_(DEVICE|IP|HOURS|WEB)/.test(code)) return 'adminPlace';
      return ['BAD_CREDENTIALS', 'ADMIN_LOCKED', 'RATE_LIMITED', 'ADMIN_DISABLED', 'ADMIN_ACCESS_EXPIRED'].includes(code) ? 'adminLogin' : null;
    }
    if (p === '/api/admin/reauth') return ['WRONG_PASSWORD', 'RATE_LIMITED'].includes(code) ? 'reauth' : null;
    if (p.startsWith('/api/admin/')) return status === 403 && code === 'FORBIDDEN' ? 'forbidden' : null;
    if (p === '/api/auth/login') return ['BAD_CREDENTIALS', 'LOGIN_LOCKED', 'RATE_LIMITED'].includes(code) ? 'userLogin' : null;
    if (p === '/api/auth/otp/verify') return ['OTP_INVALID', 'OTP_TOO_MANY_ATTEMPTS', 'RATE_LIMITED'].includes(code) ? 'otp' : null;
    if (p === '/api/auth/otp/send') return ['OTP_TOO_MANY_SENDS', 'RATE_LIMITED'].includes(code) ? 'otp' : null;
    return p.startsWith('/api/') && status === 401 && code === 'UNAUTHORIZED' ? 'appKey' : null;
  }

  function target(req, kind) {
    const b = req.body && typeof req.body === 'object' ? req.body : {};
    if (kind === 'adminLogin' || kind === 'adminPlace') {
      // الاسم المكتوب لا يُحفظ إلا إن كان حساباً فعلاً: قد تُكتب كلمة المرور في خانته خطأً.
      const a = own(store.admins, clip(b.username, 32).toLowerCase());
      return a ? a.username : 'اسم غير مسجل';
    }
    if (req.admin) return req.admin.username;
    if (kind === 'userLogin' || kind === 'otp') {
      const d = String(b.phone || '').replace(/\D/g, '');
      return d.length > 4 ? `رقم ينتهي بـ ${d.slice(-3)}` : '';
    }
    return req.user ? req.user.name || req.user.userId : '';
  }
  const levelOf = (e) => (e.count >= control.get('monitor.alertCount') ? 'high' : e.count >= 3 || ['probe', 'adminPlace', 'reauth'].includes(e.kind) ? 'medium' : 'low');

  function record(req, kind) {
    const m = data();
    const ip = ip4(req.ip);
    const t = now();
    const who = target(req, kind);
    let e = m.events.find((x) => x.kind === kind && x.ip === ip && x.who === who && t - Date.parse(x.lastAt) < MERGE_MS);
    if (!e) {
      e = { id: newId('se'), kind, ip, who, count: 0, firstAt: iso(t) };
      m.events.push(e);
      if (m.events.length > MAX.events) m.events.splice(0, m.events.length - MAX.events);
    }
    e.count += 1;
    e.lastAt = iso(t);
    // المسار بلا استعلام: قد يحمل الاستعلام رمزاً.
    e.path = `${req.method} ${clip(req.path, 100)}`;
    e.agent = clip(req.headers['user-agent'], 120);
    dirty = true;
    if (!e.alerted && levelOf(e) === 'high') {
      e.alerted = true;
      alertStaff('monitor.security', 'محاولة مشبوهة على التطبيق ⚠️', `${KINDS[kind]}: ${e.count} مرات من ${ip}${who ? ` — ${who}` : ''}`);
    }
    if (control.get('monitor.autoBlock') && !['forbidden', 'otp'].includes(kind) && net.isIP(ip)) {
      let s = strikes.get(ip);
      if (!s || t - s.at > HOUR) {
        if (strikes.size >= MAX.ips) strikes.delete(strikes.keys().next().value);
        strikes.set(ip, (s = { at: t, n: 0 }));
      }
      s.n += 1;
      if (s.n >= control.get('monitor.autoBlockCount') && !blockOf(ip) && usersOn(ip) < SHARED_USERS) {
        strikes.delete(ip);
        block(ip, { minutes: control.get('monitor.autoBlockMinutes'), reason: KINDS[kind], by: 'تلقائي' });
        alertStaff('monitor.security', 'حُظرت شبكة تلقائياً', `${ip}: ${KINDS[kind]}`);
      }
    }
  }

  // ───────────── الألفاظ ─────────────
  /** يُستدعى قبل تنفيذ طلب المستخدم. يعيد خطأ الرفض أو null. */
  function speech(req, user) {
    const hit = words.inspect({ control, method: req.method, path: req.path, body: req.body });
    if (!hit) return null;
    const m = data();
    const t = now();
    m.abuse.push({ id: newId('ab'), at: iso(t), userId: user.userId, place: hit.place, action: hit.action, words: hit.hits, excerpt: hit.excerpt, status: 'open' });
    if (m.abuse.length > MAX.abuse) {
      const done = m.abuse.findIndex((x) => x.status !== 'open');
      m.abuse.splice(done < 0 ? 0 : done, 1);
    }
    dirty = true;
    const recent = m.abuse.filter((x) => x.userId === user.userId && t - Date.parse(x.at) < DAY).length;
    const limit = control.get('words.strikes');
    if (limit && recent >= limit && !restrictionOf(user)) {
      const days = control.get('words.strikeDays');
      user.restriction = { ids: ['chat', 'comment'], reason: 'ألفاظ مخالفة متكررة', until: iso(t + days * DAY), at: iso(t) };
      if (hooks) hooks.notify({ title: 'أُوقفت المراسلة والتعليقات مؤقتاً', body: `بسبب ألفاظ مخالفة متكررة، ولمدة ${days} يوم.`, audience: user.userId, kind: 'account', category: 'account' });
      alertStaff('monitor.abuse', 'قُيّد مستخدم بسبب الإساءة', `${clip(user.name || user.userId, 40)}: ${recent} مخالفات خلال يوم`, user.userId);
      saveStore(store);
    }
    return hit.action === 'block' ? { error: 'يحتوي النص على كلمة غير مسموحة. عدّلها ثم أعد الإرسال.', code: 'WORD_BLOCKED' } : null;
  }

  // ───────────── الأخطاء ─────────────
  function addError(source, message, extra = {}) {
    const msg = redact(message);
    if (!msg) return;
    const m = data();
    const where = clip(extra.where, 100);
    let e = m.errors.find((x) => x.source === source && x.message === msg && x.where === where);
    if (!e) {
      e = { id: newId('er'), source, message: msg, where, count: 0, firstAt: iso(now()) };
      m.errors.push(e);
      if (m.errors.length > MAX.errors) m.errors.splice(0, m.errors.length - MAX.errors);
    }
    e.count += 1;
    e.lastAt = iso(now());
    if (extra.build) e.build = extra.build;
    dirty = true;
  }

  // ───────────── الأداء ─────────────
  const lag = monitorEventLoopDelay({ resolution: 50 });
  const routes = new Map();
  let slots = [];
  let cpu = process.cpuUsage();
  const freshSlot = (t) => ({ t, n: 0, errors: 0, ms: 0, max: 0 });
  let slot = freshSlot(now());
  let active = 0;
  const pct = (list, q) => {
    const s = [...list].sort((a, b) => a - b);
    return s.length ? s[Math.min(s.length - 1, Math.ceil(q * s.length) - 1)] : 0;
  };

  function measure(req, status, ms) {
    slot.n += 1;
    slot.ms += ms;
    slot.max = Math.max(slot.max, ms);
    if (status >= 500) slot.errors += 1;
    const r = req.route && req.route.path;
    const key = `${req.method} ${typeof r === 'string' ? r : req.path.startsWith('/api/') ? 'رُفض قبل الوصول' : 'صفحات الويب'}`;
    let x = routes.get(key);
    if (!x) {
      if (routes.size >= MAX.routes) return;
      routes.set(key, (x = { n: 0, errors: 0, ms: 0, max: 0, last: [], lastSlowAt: null }));
    }
    x.n += 1;
    x.ms += ms;
    x.max = Math.max(x.max, ms);
    if (status >= 500) x.errors += 1;
    x.last.push(Math.round(ms));
    if (x.last.length > 100) x.last.shift();
    if (ms >= control.get('monitor.slowMs')) x.lastSlowAt = iso(now());
  }

  function closeSlot() {
    const t = now();
    const used = process.cpuUsage(cpu);
    cpu = process.cpuUsage();
    const mem = process.memoryUsage();
    slots.push({ ...slot, avg: slot.n ? Math.round(slot.ms / slot.n) : 0, max: Math.round(slot.max), rss: mem.rss, heap: mem.heapUsed, cpu: Math.round(((used.user + used.system) / 1000 / Math.max(1, t - slot.t)) * 100), lag: Math.round(lag.percentile(99) / 1e6) || 0 });
    if (slots.length > MAX.slots) slots = slots.slice(-MAX.slots);
    lag.reset();
    slot = freshSlot(t);
  }

  function tick() {
    const m = data();
    if (!booted) {
      booted = true;
      m.boots.push(iso(started));
      m.boots = m.boots.slice(-30);
      dirty = true;
    }
    const keep = control.get('monitor.keepDays') * DAY;
    for (const [k, at] of [['events', 'lastAt'], ['abuse', 'at'], ['errors', 'lastAt']]) {
      const left = m[k].filter((x) => now() - Date.parse(x[at]) < keep);
      if (left.length !== m[k].length) {
        m[k] = left;
        dirty = true;
      }
    }
    for (const ip of Object.keys(m.blocks)) blockOf(ip);
    if (now() - slot.t >= SLOT_MS) closeSlot();
    if (dirty) {
      dirty = false;
      saveStore(store);
    }
  }

  /** أول وسيط في الخادم: يقيس كل طلب ويصنف نتيجته بعد انتهائه. */
  function watch(req, res, next) {
    const at = process.hrtime.bigint();
    active += 1;
    let ended = false;
    const end = () => {
      if (ended) return;
      ended = true;
      active -= 1;
      if (res.locals.blocked) return;
      try {
        const status = res.statusCode;
        if (req.path !== '/health') measure(req, status, Number(process.hrtime.bigint() - at) / 1e6);
        if (req.user) sawUser(ip4(req.ip), req.user.userId);
        const kind = classify(req, status, String(res.locals.errorCode || ''));
        if (kind) record(req, kind);
        // 503 حالة معلنة (صيانة أو خدمة غير مضبوطة) وليست عطلاً.
        if (status >= 500 && status !== 503) addError('server', `${status} ${res.locals.errorCode || ''}`, { where: `${req.method} ${req.route && typeof req.route.path === 'string' ? req.route.path : req.path}` });
      } catch (e) {
        console.warn('monitor:', e && e.message);
      }
    };
    res.on('finish', end);
    res.on('close', end);
    next();
  }

  /** يبدأ عند تشغيل الخادم فعلاً، لا عند استيراده. */
  function start() {
    lag.enable();
    const original = console.error.bind(console);
    console.error = (...a) => {
      original(...a);
      try {
        addError('server', a.map((x) => (x instanceof Error ? x.message : typeof x === 'string' || typeof x === 'number' ? x : '')).join(' '), { where: 'سجل الخادم' });
      } catch (_) { /* التسجيل لا يوقف الخادم */ }
    };
    setInterval(tick, MIN).unref();
  }

  // ───────────── مسارات الإدارة ─────────────
  function register(app, { adminApi, requireAppKey, services, caches, saves, database }) {
    const { requirePerm, requireReauth, audit, inScope, hasPerm, optionalUser } = adminApi;
    hooks = { notify: adminApi.notify, moderatorOf: adminApi.moderatorOf, hasPerm, inScope };
    const missing = (res) => res.status(404).json({ error: 'العنصر غير موجود.', code: 'NOT_FOUND' });
    const save = () => {
      dirty = false;
      saveStore(store);
    };
    const newest = (list, at) => [...list].sort((a, b) => String(b[at]).localeCompare(String(a[at])));

    app.get('/api/admin/monitor/security', requirePerm('monitor.security', 'monitor.block'), (req, res) => {
      const m = data();
      for (const ip of Object.keys(m.blocks)) blockOf(ip);
      const see = hasPerm(req.admin, 'monitor.security');
      const list = see ? newest(m.events, 'lastAt') : [];
      const day = list.filter((e) => now() - Date.parse(e.lastAt) < DAY);
      res.json({
        ok: true,
        kinds: KINDS,
        events: list.slice(0, 200).map((e) => ({ ...e, level: levelOf(e), blocked: Boolean(own(m.blocks, e.ip)), users: usersOn(e.ip) })),
        day: { attempts: day.reduce((s, e) => s + e.count, 0), networks: new Set(day.map((e) => e.ip)).size, high: day.filter((e) => levelOf(e) === 'high').length },
        blocks: Object.entries(m.blocks).map(([ip, b]) => ({ ip, ...b })).reverse(),
        autoBlock: control.get('monitor.autoBlock'),
        ip: ip4(req.ip),
      });
    });
    app.post('/api/admin/monitor/blocks', requirePerm('monitor.block'), requireReauth, (req, res) => {
      const b = req.body || {};
      const ip = ip4(clip(b.ip, 45));
      if (!net.isIP(ip)) return res.status(400).json({ error: 'عنوان الشبكة غير صحيح.', code: 'INVALID_INPUT' });
      if (!Number.isInteger(b.hours) || b.hours < 0 || b.hours > 8760) return res.status(400).json({ error: 'المدة ساعات صحيحة حتى 8760، والصفر يعني حتى ترفع الحظر.', code: 'INVALID_INPUT' });
      if (ip === ip4(req.ip)) return res.status(409).json({ error: 'هذه شبكتك الحالية، وحظرها يوقفك.', code: 'CONFLICT' });
      const n = usersOn(ip);
      if (n && b.confirm !== true) return res.status(409).json({ error: `دخل من هذه الشبكة ${n} من المستخدمين خلال آخر ساعة، وحظرها يوقفهم أيضاً.`, code: 'SHARED_NETWORK', users: n });
      block(ip, { minutes: b.hours * 60, reason: b.reason, by: req.admin.username });
      audit(req, 'monitor.block', { ip, hours: b.hours });
      save();
      return res.json({ ok: true });
    });
    app.delete('/api/admin/monitor/blocks/:ip', requirePerm('monitor.block'), (req, res) => {
      const ip = String(req.params.ip);
      if (!own(data().blocks, ip)) return missing(res);
      delete data().blocks[ip];
      strikes.delete(ip);
      audit(req, 'monitor.unblock', { ip });
      save();
      return res.json({ ok: true });
    });

    app.get('/api/admin/monitor/abuse', requirePerm('monitor.abuse'), (req, res) => {
      const mine = data().abuse.filter((x) => inScope(req.admin, x.userId));
      const counts = {};
      for (const x of mine) if (now() - Date.parse(x.at) < 30 * DAY) counts[x.userId] = (counts[x.userId] || 0) + 1;
      const all = req.query.status === 'all';
      res.json({
        ok: true,
        open: mine.filter((x) => x.status === 'open').length,
        total: mine.length,
        places: Object.fromEntries(Object.entries(words.PLACES).map(([k, p]) => [k, p.label])),
        items: newest(mine.filter((x) => all || x.status === 'open'), 'at').slice(0, 200).map((x) => {
          const u = own(store.users, x.userId) || {};
          return { ...x, userName: u.name || '', avatarUrl: u.avatarUrl || '', banned: Boolean(u.banned), restriction: restrictionOf(u), month: counts[x.userId] || 1 };
        }),
      });
    });
    app.post('/api/admin/monitor/abuse/:id/close', requirePerm('monitor.abuse'), (req, res) => {
      const x = data().abuse.find((a) => a.id === req.params.id);
      if (!x) return missing(res);
      x.status = 'closed';
      x.by = req.admin.username;
      audit(req, 'monitor.abuse.close', { id: x.id, userId: x.userId });
      save();
      return res.json({ ok: true });
    });
    app.post('/api/admin/monitor/words/test', requirePerm('words.manage'), (req, res) => {
      const b = req.body || {};
      const list = typeof b.list === 'string' ? b.list.slice(0, 8000) : control.get('words.list');
      const wrong = words.listError(list);
      if (wrong) return res.status(400).json({ error: wrong, code: 'INVALID_INPUT' });
      const r = words.scan(list, String(b.text || '').slice(0, 1000));
      return res.json({ ok: true, hits: [...new Set(r.hits)], masked: r.masked, count: words.wordsOf(list).length });
    });

    app.get('/api/admin/monitor/performance', requirePerm('monitor.performance', 'monitor.cache'), async (req, res) => {
      if (!hasPerm(req.admin, 'monitor.performance')) return res.json({ ok: true, caches: caches.map((c) => ({ id: c.id, label: c.label, ...c.state() })) });
      const mem = process.memoryUsage();
      const live = { ...slot, avg: slot.n ? Math.round(slot.ms / slot.n) : 0, max: Math.round(slot.max), rss: mem.rss, heap: mem.heapUsed, cpu: Math.round((((c) => c.user + c.system)(process.cpuUsage(cpu)) / 1000 / Math.max(1, now() - slot.t)) * 100), lag: Math.round(lag.percentile(99) / 1e6) || 0 };
      const all = [...slots, live];
      const n = all.reduce((s, x) => s + x.n, 0);
      const limit = control.get('monitor.memoryMb') * 1048576;
      res.json({
        ok: true,
        upSince: iso(started),
        boots: data().boots.slice(-10).reverse(),
        now: { active, rss: mem.rss, heap: mem.heapUsed, memoryLimit: limit, cpu: live.cpu, lag: live.lag },
        requests: { total: n, avg: n ? Math.round(all.reduce((s, x) => s + x.ms, 0) / n) : 0, errors: all.reduce((s, x) => s + x.errors, 0), slowMs: control.get('monitor.slowMs') },
        series: all.map(({ t, n: count, errors, avg, max, rss, cpu: c, lag: l }) => ({ t: iso(t), n: count, errors, avg, max, rss, cpu: c, lag: l })),
        routes: [...routes].map(([route, x]) => ({ route, n: x.n, errors: x.errors, avg: Math.round(x.ms / x.n), p95: pct(x.last, 0.95), max: Math.round(x.max), lastSlowAt: x.lastSlowAt })).sort((a, b) => b.p95 - a.p95).slice(0, 40),
        saves: saves(),
        database: await database().catch(() => ({ ok: false })),
        records: Object.fromEntries([['users', 'المستخدمون'], ['listings', 'الإعلانات'], ['chats', 'المحادثات'], ['comments', 'التعليقات'], ['jobs', 'الوظائف'], ['shippingRequests', 'المشاوير والطرود'], ['notifications', 'الإشعارات'], ['auditLog', 'سجل العمليات'], ['devices', 'الأجهزة']].map(([k, label]) => [label, Array.isArray(store[k]) ? store[k].length : Object.keys(store[k] || {}).length])),
        caches: hasPerm(req.admin, 'monitor.cache') ? caches.map((c) => ({ id: c.id, label: c.label, ...c.state() })) : [],
        services: services(),
        app: appSpeed(),
      });
    });
    app.post('/api/admin/monitor/cache/:id/refresh', requirePerm('monitor.cache'), async (req, res) => {
      const c = caches.find((x) => x.id === req.params.id);
      if (!c) return missing(res);
      try {
        await c.refresh();
      } catch (_) { /* السبب يظهر في حالته */ }
      const state = c.state();
      audit(req, 'monitor.cache', { id: c.id });
      if (state.error) return res.status(502).json({ error: 'تعذر التحديث الآن. بقيت النسخة السابقة تعمل.', code: 'UPSTREAM' });
      return res.json({ ok: true, ...state });
    });

    app.get('/api/admin/monitor/errors', requirePerm('monitor.errors'), (req, res) => {
      const list = newest(data().errors, 'lastAt');
      res.json({ ok: true, errors: list, server: list.filter((e) => e.source === 'server').length, app: list.filter((e) => e.source === 'app').length });
    });
    app.delete('/api/admin/monitor/errors/:id', requirePerm('monitor.errors'), (req, res) => {
      const m = data();
      const all = req.params.id === 'all';
      const left = all ? [] : m.errors.filter((e) => e.id !== req.params.id);
      if (!all && left.length === m.errors.length) return missing(res);
      m.errors = left;
      audit(req, 'monitor.errors.clear', { id: req.params.id });
      save();
      return res.json({ ok: true });
    });

    // ما يرسله التطبيق عن نفسه: عطل ظهر على الجوال، وسرعة الفتح والاستجابة. بلا بيانات شخصية.
    const quota = new Map();
    app.post('/api/telemetry/health', requireAppKey, (req, res) => {
      const b = req.body && typeof req.body === 'object' ? req.body : {};
      const id = String(b.installId || '');
      if (!/^[A-Za-z0-9_-]{16,64}$/.test(id)) return res.status(400).json({ error: 'Invalid install id.', code: 'INVALID_INPUT' });
      const hour = Math.floor(now() / HOUR);
      const key = `${ip4(req.ip)}|${id}`;
      if (quota.size > MAX.ips) quota.clear();
      const q = quota.get(key);
      const used = q && q.hour === hour ? q.n : 0;
      if (used >= 20) return res.json({ ok: true });
      quota.set(key, { hour, n: used + 1 });
      const build = Number.isInteger(b.build) && b.build > 0 && b.build < 1e7 ? b.build : 0;
      if (Array.isArray(b.errors)) for (const e of b.errors.slice(0, 5)) if (e && typeof e === 'object') addError('app', e.message, { where: redact(e.where), build });
      const num = (v, top) => (Number.isFinite(v) && v > 0 && v < top ? Math.round(v) : 0);
      const sample = { at: now(), build, open: num(b.openMs, 120000), api: num(b.apiMs, 120000) };
      if (sample.open || sample.api) {
        speed.push(sample);
        if (speed.length > 1000) speed.shift();
      }
      if (optionalUser(req)) sawUser(ip4(req.ip), optionalUser(req).userId);
      return res.json({ ok: true });
    });
  }

  const speed = [];
  function appSpeed() {
    const s = speed.filter((x) => now() - x.at < DAY);
    const of = (k) => s.map((x) => x[k]).filter(Boolean);
    return { samples: s.length, open: pct(of('open'), 0.5), openSlow: pct(of('open'), 0.95), api: pct(of('api'), 0.5), apiSlow: pct(of('api'), 0.95) };
  }

  /** ما يظهر في لوحة المعلومات لمن يملك صلاحيته. */
  function alerts(admin, { hasPerm, inScope }) {
    const m = data();
    const out = [];
    const high = hasPerm(admin, 'monitor.security') ? m.events.filter((e) => now() - Date.parse(e.lastAt) < DAY && levelOf(e) === 'high').length : 0;
    if (high) out.push({ id: 'monSecurity', count: high, text: `${high} محاولة مشبوهة خلال آخر يوم.` });
    const open = hasPerm(admin, 'monitor.abuse') ? m.abuse.filter((x) => x.status === 'open' && inScope(admin, x.userId)).length : 0;
    if (open) out.push({ id: 'monAbuse', count: open, text: `${open} مخالفة ألفاظ تنتظر المراجعة.` });
    return out;
  }

  return { watch, gate, speech, start, tick, register, alerts, addError, block, blockOf, usersOn, KINDS };
}

module.exports = { createMonitor, redact };
