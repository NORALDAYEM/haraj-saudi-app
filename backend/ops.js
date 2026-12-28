'use strict';
// التشغيل: إحصائيات التثبيت والفتح، الدعم الفني، ومراقبة الدردشات للمشرفين.
const { own } = require('./safe');
const { createAccounts } = require('./accounts');
const crypto = require('crypto');
const { str, adminUserRecord, phoneFor } = require('./admin');

const DAY = 86400000;
const dayKey = (t = Date.now()) => new Date(t).toISOString().slice(0, 10);
const iso = () => new Date().toISOString();
const rid = (p) => p + crypto.randomBytes(8).toString('hex');
const sha = (v) => crypto.createHash('sha256').update(String(v)).digest('hex');

function registerOpsRoutes(app, deps) {
  const { store, saveStore, requireAppKey, adminApi, control, releases } = deps;
  const { requirePerm, requireUser, optionalUser, audit, notify, ledgerFor, resolveAdmin, hasPerm, requireReauth, adminRequestView, phoneMatches, digitsOf, scopeOf, inScope } = adminApi;
  const onlineMs = () => control.get('presence.onlineSec') * 1000;
  const categoryLabel = (id) => control.optionLabel('support.categories', id) || '';

  store.devices = store.devices && typeof store.devices === 'object' ? store.devices : {};
  store.dailyStats = store.dailyStats && typeof store.dailyStats === 'object' ? store.dailyStats : {};
  store.support = store.support && typeof store.support === 'object' ? store.support : {};

  // ─────────────────────────── القياس من التطبيق ───────────────────────────
  app.post('/api/telemetry', requireAppKey, (req, res) => {
    const b = req.body || {};
    const installId = str(b.installId, 64);
    if (!/^[A-Za-z0-9_-]{16,64}$/.test(installId)) {
      return res.status(400).json({ error: 'Invalid install id.', code: 'INVALID_INPUT' });
    }
    const event = b.event === 'open' ? 'open' : 'heartbeat';
    const now = Date.now();
    const today = dayKey(now);
    const day = (store.dailyStats[today] = store.dailyStats[today] || { opens: 0, installs: 0 });
    let d = store.devices[installId];
    if (!d) {
      const all = Object.keys(store.devices);
      if (all.length >= 50000) {
        // نحذف الأجهزة المتوقفة منذ أكثر من 90 يوماً لإبقاء قاعدة البيانات خفيفة.
        for (const k of all) {
          const seen = Date.parse(store.devices[k].lastSeen || store.devices[k].firstSeen || 0);
          if (now - seen > 90 * DAY) delete store.devices[k];
        }
        if (Object.keys(store.devices).length >= 50000) return res.json({ ok: true });
      }
      d = store.devices[installId] = { firstSeen: iso(), opens: 0 };
      day.installs += 1;
    }
    d.lastSeen = iso();
    d.platform = str(b.platform, 20) || d.platform || '';
    d.appVersion = str(b.appVersion, 20) || d.appVersion || '';
    // رقم البناء: من الحقل المباشر أو من صيغة 1.0.0+107.
    const build = Number(b.build) || Number((String(d.appVersion).match(/\+(\d+)$/) || [])[1]) || 0;
    if (build > 0 && build < 1e7) d.build = build;
    const user = optionalUser(req);
    if (user) {
      d.userId = user.userId;
      const u = store.users[user.userId];
      if (u) u.lastSeenAt = d.lastSeen;
    }
    if (event === 'open') {
      d.opens += 1;
      day.opens += 1;
      saveStore(store);
    }
    // تنظيف الأيام القديمة (نحتفظ بـ 90 يوماً).
    const keys = Object.keys(store.dailyStats);
    if (keys.length > 95) keys.sort().slice(0, keys.length - 90).forEach((k) => delete store.dailyStats[k]);
    res.json({ ok: true });
  });

  // ── الإصدارات والتحديثات ──
  function versionsReport(req) {
    const now = Date.now();
    const recent = Object.values(store.devices).filter((d) => d.lastSeen && now - Date.parse(d.lastSeen) <= 30 * DAY);
    const byBuild = {};
    for (const d of recent) {
      const key = d.build ? String(d.build) : d.appVersion || 'غير معروف';
      byBuild[key] = (byBuild[key] || 0) + 1;
    }
    const c = store.appConfig || {};
    // ما يصل للتطبيق فعلاً: رقم الإدارة أو ما اعتمده التحديث التلقائي.
    const shown = releases.applyTo(c, '');
    const latest = shown.latestBuild;
    const min = shown.minBuild;
    const auto = releases.auto();
    return {
      activeDevices: recent.length,
      totalDevices: Object.keys(store.devices).length,
      builds: Object.entries(byBuild)
        .map(([build, count]) => ({ build, count, outdated: latest > 0 && Number(build) > 0 && Number(build) < latest, blocked: min > 0 && Number(build) > 0 && Number(build) < min }))
        .sort((a, b) => (Number(b.build) || 0) - (Number(a.build) || 0)),
      upToDate: latest > 0 ? recent.filter((d) => (d.build || 0) >= latest).length : null,
      config: { latestBuild: latest, minBuild: min, updateUrl: c.updateUrl || '', updateMessage: c.updateMessage || '' },
      latestRelease: releases.listFor(req)[0] || null,
      releases: releases.listFor(req),
      auto: { enabled: control.get('update.auto'), mode: control.get('update.mode'), build: auto.latest, minBuild: auto.min },
      latestCheckedAt: releases.checkedAt() ? new Date(releases.checkedAt()).toISOString() : null,
    };
  }

  app.get('/api/admin/versions', requirePerm('stats.view', 'versions.manage'), async (req, res) => {
    if (req.query.refresh === '1') {
      try {
        await releases.refresh();
      } catch (e) {
        return res.json({ ok: true, ...versionsReport(req), releaseError: 'تعذر الوصول إلى صفحة الإصدارات الآن.' });
      }
    }
    res.json({ ok: true, ...versionsReport(req) });
  });

  // اعتماد آخر إصدار منشور كأحدث نسخة (اختياري: وجعله إلزامياً).
  app.post('/api/admin/versions/use-latest', requirePerm('versions.manage'), requireReauth, async (req, res) => {
    let rel = releases.latest();
    try {
      rel = await releases.refresh();
    } catch (e) {
      if (!rel) return res.status(502).json({ error: 'تعذر جلب آخر إصدار من GitHub.', code: 'UPSTREAM' });
    }
    if (!rel) return res.status(404).json({ error: 'لا يوجد إصدار منشور.', code: 'NOT_FOUND' });
    const before = control.snapshot();
    store.appConfig.latestBuild = rel.build;
    // الرابط الثابت يعطي آخر ملف دائماً، ورابط إصدار بعينه يصير قديماً مع الإصدار التالي.
    if (/^https:\/\/github\.com\//.test(store.appConfig.updateUrl || '')) store.appConfig.updateUrl = '';
    if (req.body && req.body.force === true) store.appConfig.minBuild = rel.build;
    control.recordDiff(req, before);
    audit(req, 'versions.useLatest', { build: rel.build, force: req.body && req.body.force === true });
    saveStore(store);
    res.json({ ok: true, ...versionsReport(req) });
  });

  app.get('/api/admin/stats', requirePerm('stats.view'), (req, res) => {
    const now = Date.now();
    const devices = Object.values(store.devices);
    const since = (t, ms) => t && now - Date.parse(t) <= ms;
    const days = [];
    for (let i = 13; i >= 0; i--) {
      const k = dayKey(now - i * DAY);
      const d = store.dailyStats[k] || { opens: 0, installs: 0 };
      days.push({ day: k, opens: d.opens, installs: d.installs });
    }
    const sumDays = (n, f) => days.slice(-n).reduce((a, d) => a + d[f], 0);
    const platforms = {};
    for (const d of devices) platforms[d.platform || 'unknown'] = (platforms[d.platform || 'unknown'] || 0) + 1;
    const users = Object.values(store.users);
    const admins = Object.values(store.admins || {});
    res.json({
      ok: true,
      installs: {
        total: devices.length,
        today: sumDays(1, 'installs'),
        week: sumDays(7, 'installs'),
        // أندرويد لا يبلغ التطبيق عند الحذف: نقدّره بالأجهزة المتوقفة أكثر من 30 يوماً.
        inactive30d: devices.filter((d) => !since(d.lastSeen, 30 * DAY)).length,
      },
      opens: { today: sumDays(1, 'opens'), week: sumDays(7, 'opens'), total: devices.reduce((a, d) => a + (d.opens || 0), 0) },
      active: {
        now: devices.filter((d) => since(d.lastSeen, onlineMs())).length,
        day: devices.filter((d) => since(d.lastSeen, DAY)).length,
        week: devices.filter((d) => since(d.lastSeen, 7 * DAY)).length,
        month: devices.filter((d) => since(d.lastSeen, 30 * DAY)).length,
      },
      users: {
        total: users.length,
        onlineNow: users.filter((u) => since(u.lastSeenAt, onlineMs())).length,
        newToday: users.filter((u) => since(u.createdAt, DAY)).length,
        banned: users.filter((u) => u.banned).length,
      },
      admins: {
        total: admins.length,
        active: admins.filter((a) => a.active !== false).length,
        onlineNow: admins.filter((a) => since(a.lastActiveAt, 5 * 60 * 1000)).length,
        list: admins.map((a) => ({
          username: a.username,
          name: a.name || a.username,
          role: a.role,
          active: a.active !== false,
          online: Boolean(since(a.lastActiveAt, 5 * 60 * 1000)),
          lastActiveAt: a.lastActiveAt || a.lastLoginAt || null,
        })),
      },
      support: {
        waiting: Object.values(store.support).filter((t) => t.status === 'waiting').length,
        open: Object.values(store.support).filter((t) => t.status === 'open').length,
      },
      platforms,
      days,
    });
  });

  // ─────────────────────────── الدعم الفني ───────────────────────────
  const refKey = (ref) => (ref ? `${ref.kind}:${ref.id}` : '');
  const activeTicketOf = (userId, ref = null) =>
    Object.values(store.support).find((t) => t.userId === userId && t.status !== 'closed' && refKey(t.ref) === refKey(ref)) || null;

  /** ما تخصه المحادثة: طلب أو إعلان، لمن هو طرف فيه فقط. { ref, party, category } أو null. */
  const TOPUP_REF = { kind: 'coins', id: 'topup', title: 'شحن العملات' };
  function readRef(raw, uid) {
    const kind = String((raw && raw.kind) || '');
    const id = kind === 'coins' ? TOPUP_REF.id : str(raw && raw.id, 64);
    const found = (item, title, party, category) => {
      if (!item || !party) return null;
      const c = [category, 'shipping'].find((x) => control.activeOption('support.categories', x));
      return { ref: { kind, id, title: str(title, 120) }, party, category: c || '' };
    };
    if (kind === 'coins') return found(true, TOPUP_REF.title, 'buyer', 'payment');
    if (kind === 'listing') {
      const l = own(store.listings, id);
      const mine = l && (l.userId === uid || adminApi.business.can(l.userId, uid, 'items'));
      return found(l && (mine || l.status === 'active') ? l : null, l && l.title, mine ? 'seller' : 'buyer', 'listing');
    }
    if (kind === 'cart') {
      const o = own(store.cartOrders || {}, id);
      const party = o && (o.userId === uid ? 'buyer' : o.sellerId === uid || adminApi.business.can(o.sellerId, uid, 'orders') ? 'seller' : '');
      return found(o, o && o.sellerName, party, 'orders');
    }
    if (kind === 'purchase') {
      const r = own(store.purchaseRequests, id);
      const l = r && own(store.listings, r.listingId);
      return found(r, r && r.listingTitle, r && (r.userId === uid ? 'buyer' : l && l.userId === uid ? 'seller' : ''), 'orders');
    }
    if (kind === 'shipping') {
      const r = own(store.shippingRequests, id);
      const h = r && adminApi.handover.holders(r);
      const party = r && (r.driverId === uid ? 'driver' : r.userId === uid ? 'buyer' : h.pickup === uid || (r.sellerId && adminApi.business.can(r.sellerId, uid, 'orders')) ? 'seller' : h.delivery === uid ? 'recipient' : '');
      return found(r, r && r.itemTitle, party, 'shipping');
    }
    return null;
  }
  const PARTY = { buyer: 'العميل', seller: 'البائع', driver: 'المندوب', recipient: 'المستلم' };
  /** قسم المحادثة مما يعالجه هذا الحساب. */
  const handles = (admin, t) => {
    const cats = adminApi.supportCats(admin);
    return !cats || cats.includes(t.category || 'other');
  };

  // رقم تذكرة قصير ومتسلسل لا يتكرر (سهل المتابعة).
  function nextTicketNumber() {
    store.supportSeq = Math.max(Number(store.supportSeq) || 100000, ...Object.values(store.support).map((x) => Number(x.number) || 0));
    store.supportSeq += 1;
    return store.supportSeq;
  }

  const ticketView = (t, forAdmin) => ({
    id: t.id,
    number: t.number || null,
    status: t.status,
    subject: t.subject,
    agentName: t.agentName || '',
    category: t.category || '',
    categoryLabel: categoryLabel(t.category),
    guest: Boolean(t.guest),
    ref: t.ref || null,
    partyLabel: PARTY[t.party] || '',
    ...(forAdmin
      ? {
          agent: t.agent || null,
          userId: t.userId,
          userName: t.guest ? `${t.guest.name || 'زائر'} (زائر)` : (store.users[t.userId] || {}).name || '',
          // رقم الزائر رقم تواصل أدخله للدعم فيظهر؛ رقم المستخدم المسجل حسب الصلاحية.
          phone: t.guest ? t.guest.phone : phoneFor(forAdmin, (store.users[t.userId] || {}).phone),
        }
      : {}),
    createdAt: t.createdAt,
    updatedAt: t.updatedAt,
    want: t.want || null,
    unread: forAdmin ? t.unreadAgent || 0 : t.unreadUser || 0,
    lastMessage: t.messages.length ? t.messages[t.messages.length - 1] : null,
    messages: t.messages,
  });

  function addMessage(t, from, text, agentName) {
    const m = { id: rid('S'), from, text: str(text, 2000), at: iso() };
    if (agentName) m.agentName = agentName;
    t.messages.push(m);
    if (t.messages.length > 500) t.messages.splice(0, t.messages.length - 500);
    t.updatedAt = m.at;
    if (from === 'user') t.unreadAgent = (t.unreadAgent || 0) + 1;
    if (from === 'agent') t.unreadUser = (t.unreadUser || 0) + 1;
    return m;
  }

  // آخر محادثة مغلقة خلال 24 ساعة تبقى ظاهرة للمستخدم ليقرأ رسالة الإغلاق.
  const recentClosedOf = (userId, ref = null) =>
    Object.values(store.support)
      .filter((t) => t.userId === userId && t.status === 'closed' && refKey(t.ref) === refKey(ref) && Date.now() - Date.parse(t.updatedAt) < DAY)
      .sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)))[0] || null;

  app.get('/api/support/ticket', requireAppKey, requireUser, (req, res) => {
    const uid = req.user.userId;
    // بمعرّف المحادثة (من الإشعار أو القائمة)، أو بما تخصه، أو العامة.
    const byId = req.query.id ? own(store.support, str(req.query.id, 64)) : null;
    const ref = req.query.kind ? { kind: str(req.query.kind, 16), id: str(req.query.ref, 64) } : null;
    const t = req.query.id ? (byId && byId.userId === uid ? byId : null) : activeTicketOf(uid, ref) || recentClosedOf(uid, ref);
    if (t && t.unreadUser) {
      t.unreadUser = 0;
      saveStore(store);
    }
    res.json({ ok: true, ticket: t ? ticketView(t, false) : null });
  });

  // محادثاتي مع الدعم، الأحدث أولاً.
  app.get('/api/support/tickets', requireAppKey, requireUser, (req, res) => {
    const mine = Object.values(store.support).filter((t) => t.userId === req.user.userId).sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)));
    res.json({ ok: true, tickets: mine.slice(0, 50).map((t) => {
      const { messages, ...v } = ticketView(t, false);
      return v;
    }) });
  });

  const tooMany = (userId) => Object.values(store.support).filter((x) => x.userId === userId).length > 200;
  const tooFast = (t) => t.messages.filter((m) => m.from === 'user' && Date.now() - Date.parse(m.at) < 60000).length >= control.get('support.userPerMinute');
  function openTicket(userId, extra) {
    const t = { id: rid('T'), number: nextTicketNumber(), userId, ...extra, status: 'waiting', agent: null, createdAt: iso(), updatedAt: iso(), messages: [] };
    store.support[t.id] = t;
    addMessage(t, 'system', 'تم استلام طلبك، سيتم توصيلك بأحد مشرفي الدعم الفني قريباً.');
    return t;
  }
  /** الشحن عبر الدعم: محادثة واحدة لشحن المستخدم، وما يريد شحنه الآن يظهر للمشرف أعلاها. */
  const support = {
    request(user, want) {
      let t = activeTicketOf(user.userId, TOPUP_REF);
      if (!t && tooMany(user.userId)) return { error: 'Too many tickets.', code: 'LIMIT', status: 429 };
      if (t && tooFast(t)) return { error: 'Slow down.', code: 'LIMIT', status: 429 };
      t = t || openTicket(user.userId, { subject: TOPUP_REF.title, category: control.activeOption('support.categories', 'payment') ? 'payment' : '', ref: TOPUP_REF, party: 'buyer' });
      t.want = { ...want, at: iso() };
      addMessage(t, 'user', `أريد شحن ${want.coins} عملة بمبلغ ${want.sar} ريال.`);
      return { ticket: ticketView(t, false) };
    },
    ticket: (req, res) => supportTicket(req, res),
    done(t, p) {
      delete t.want;
      addMessage(t, 'system', `أُضيفت ${p.coins} عملة إلى رصيدك. رقم العملية: ${p.reference}`);
      t.unreadUser = (t.unreadUser || 0) + 1;
    },
  };

  app.post('/api/support/ticket', requireAppKey, requireUser, (req, res) => {
    const text = str(req.body && req.body.text, 2000).trim();
    if (!text) return res.status(400).json({ error: 'Write your message.', code: 'INVALID_INPUT' });
    if (req.body.ref && !control.get('support.refs')) return res.status(403).json({ error: 'الدعم من داخل الطلب متوقف. افتح محادثة من «الدعم الفني».', code: 'FEATURE_DISABLED' });
    const about = req.body.ref ? readRef(req.body.ref, req.user.userId) : null;
    const known = req.body.ticketId ? own(store.support, str(req.body.ticketId, 64)) : null;
    let t = known && known.userId === req.user.userId && known.status !== 'closed' ? known : null;
    // محادثة عن طلب أُغلقت: يفتح الجديد عن الطلب نفسه.
    const again = !t && known && known.userId === req.user.userId && known.ref ? readRef(known.ref, req.user.userId) : null;
    const topic = about || again;
    if (req.body.ref && !about) return res.status(404).json({ error: 'هذا الطلب أو الإعلان غير موجود أو لست طرفاً فيه.', code: 'NOT_FOUND' });
    t = t || activeTicketOf(req.user.userId, topic && topic.ref);
    if (!t) {
      if (tooMany(req.user.userId)) return res.status(429).json({ error: 'Too many tickets.', code: 'LIMIT' });
      t = openTicket(req.user.userId, {
        subject: str(req.body.subject, 80) || (topic && topic.ref.title) || text.slice(0, 60),
        category: topic ? topic.category : control.activeOption('support.categories', req.body.category) ? req.body.category : '',
        ...(topic ? { ref: topic.ref, party: topic.party } : {}),
      });
    }
    if (tooFast(t)) {
      return res.status(429).json({ error: 'Slow down.', code: 'LIMIT' });
    }
    addMessage(t, 'user', text);
    saveStore(store);
    res.status(201).json({ ok: true, ticket: ticketView(t, false) });
  });

  // ───── تذاكر الزوار: بدون حساب، برقم تواصل ونوع المشكلة، ومتابعة برقم التذكرة ─────
  app.get('/api/support/categories', requireAppKey, (req, res) => {
    res.json({ ok: true, categories: control.optionMap('support.categories') });
  });

  const guestHits = new Map();
  function guestLimited(req) {
    const key = String(req.ip || 'x');
    const now = Date.now();
    const hits = (guestHits.get(key) || []).filter((t) => now - t < 60 * 60 * 1000);
    hits.push(now);
    guestHits.set(key, hits);
    if (guestHits.size > 5000) guestHits.clear();
    return hits.length > control.get('support.guestPerHour');
  }

  function guestTicket(req, res) {
    const t = own(store.support, str(req.params.id, 64));
    const token = String(req.headers['x-ticket-token'] || (req.body && req.body.token) || req.query.token || '');
    const hashes = t && t.guest ? [t.guest.tokenHash, ...(t.guest.extraTokens || [])] : [];
    if (!t || !t.guest || !token || !hashes.includes(sha(token))) {
      res.status(404).json({ error: 'Ticket not found.', code: 'NOT_FOUND' });
      return null;
    }
    return t;
  }

  app.post('/api/support/guest', requireAppKey, (req, res) => {
    if (guestLimited(req)) return res.status(429).json({ error: 'Too many requests.', code: 'RATE_LIMITED' });
    const b = req.body || {};
    const phone = str(b.phone, 24).replace(/[^\d+]/g, '');
    const text = str(b.text, 2000).trim();
    if (!/^\+?\d{7,16}$/.test(phone)) return res.status(400).json({ error: 'Enter a valid contact number.', code: 'INVALID_PHONE' });
    if (!control.activeOption('support.categories', b.category)) return res.status(400).json({ error: 'Choose the problem type.', code: 'INVALID_INPUT' });
    if (text.length < 5) return res.status(400).json({ error: 'Describe the problem.', code: 'INVALID_INPUT' });
    const token = crypto.randomBytes(18).toString('hex');
    const t = {
      id: rid('T'),
      number: nextTicketNumber(),
      userId: null,
      guest: { name: str(b.name, 60), phone, tokenHash: sha(token) },
      category: b.category,
      subject: categoryLabel(b.category),
      status: 'waiting',
      agent: null,
      createdAt: iso(),
      updatedAt: iso(),
      messages: [],
    };
    store.support[t.id] = t;
    addMessage(t, 'system', `تم استلام بلاغك (${categoryLabel(b.category)}). رقم تذكرتك ${t.number}، احتفظ به للمتابعة، وسيرد عليك أحد مشرفي الدعم قريباً.`);
    addMessage(t, 'user', text);
    saveStore(store);
    res.status(201).json({ ok: true, token, ticket: ticketView(t, false) });
  });

  // متابعة تذكرة برقمها ورقم التواصل المسجل فيها (من أي جهاز).
  app.post('/api/support/guest/lookup', requireAppKey, (req, res) => {
    if (guestLimited(req)) return res.status(429).json({ error: 'Too many requests.', code: 'RATE_LIMITED' });
    const number = Number(String((req.body && req.body.number) || '').replace(/\D/g, ''));
    const digits = String((req.body && req.body.phone) || '').replace(/\D/g, '');
    const t = Object.values(store.support).find((x) => x.guest && Number(x.number) === number);
    const tail = (v) => String(v || '').replace(/\D/g, '').slice(-8);
    if (!t || digits.length < 7 || tail(t.guest.phone) !== tail(digits)) {
      return res.status(404).json({ error: 'Ticket not found.', code: 'NOT_FOUND' });
    }
    const token = crypto.randomBytes(18).toString('hex');
    t.guest.extraTokens = [...(t.guest.extraTokens || []), sha(token)].slice(-5);
    saveStore(store);
    res.json({ ok: true, token, ticket: ticketView(t, false) });
  });

  app.get('/api/support/guest/:id', requireAppKey, (req, res) => {
    const t = guestTicket(req, res);
    if (!t) return;
    if (t.unreadUser) {
      t.unreadUser = 0;
      saveStore(store);
    }
    res.json({ ok: true, ticket: ticketView(t, false) });
  });

  app.post('/api/support/guest/:id/messages', requireAppKey, (req, res) => {
    if (guestLimited(req)) return res.status(429).json({ error: 'Too many requests.', code: 'RATE_LIMITED' });
    const t = guestTicket(req, res);
    if (!t) return;
    if (t.status === 'closed') return res.status(409).json({ error: 'Ticket closed.', code: 'CONFLICT' });
    const text = str(req.body && req.body.text, 2000).trim();
    if (!text) return res.status(400).json({ error: 'Write your message.', code: 'INVALID_INPUT' });
    addMessage(t, 'user', text);
    saveStore(store);
    res.status(201).json({ ok: true, ticket: ticketView(t, false) });
  });

  app.post('/api/support/ticket/close', requireAppKey, requireUser, (req, res) => {
    const known = req.body && req.body.ticketId ? own(store.support, str(req.body.ticketId, 64)) : null;
    const t = req.body && req.body.ticketId ? (known && known.userId === req.user.userId && known.status !== 'closed' ? known : null) : activeTicketOf(req.user.userId);
    if (!t) return res.status(404).json({ error: 'No open ticket.', code: 'NOT_FOUND' });
    t.status = 'closed';
    addMessage(t, 'system', 'أغلق المستخدم المحادثة.');
    saveStore(store);
    res.json({ ok: true, ticket: ticketView(t, false) });
  });

  app.get('/api/admin/support', requirePerm('support.chat', 'support.view', 'support.close', 'support.topup'), (req, res) => {
    const status = str(req.query.status, 16) || 'active';
    let list = Object.values(store.support).filter((t) => !scopeOf(req.admin) || inScope(req.admin, t.userId || '')).filter((t) => handles(req.admin, t));
    const category = str(req.query.category, 40);
    if (category) list = list.filter((t) => (t.category || 'other') === category);
    if (status === 'mine') list = list.filter((t) => t.agent === req.admin.username && t.status !== 'closed');
    else if (status === 'active') list = list.filter((t) => t.status !== 'closed');
    else if (['waiting', 'open', 'closed'].includes(status)) list = list.filter((t) => t.status === status);
    // المنتظرة أولاً، ثم الأحدث.
    list.sort(
      (a, b) =>
        Number(b.status === 'waiting') - Number(a.status === 'waiting') ||
        String(b.updatedAt).localeCompare(String(a.updatedAt)),
    );
    const mineCats = adminApi.supportCats(req.admin);
    res.json({
      ok: true,
      categories: Object.fromEntries(Object.entries(control.optionMap('support.categories')).filter(([id]) => !mineCats || mineCats.includes(id))),
      tickets: list.slice(0, 300).map((t) => {
        const v = ticketView(t, req.admin);
        delete v.messages;
        return v;
      }),
    });
  });

  /** ملف المستخدم لمسؤول: كل قسم يظهر لمن يملك صلاحيته، والباقي فارغ بالشكل نفسه. */
  function userDossier(userId, admin) {
    const u = own(store.users, userId);
    if (!u) return null;
    const ledger = ledgerFor(userId);
    const pending = (coll, statuses) =>
      Object.values(coll || {}).filter((r) => r.userId === userId && statuses.includes(r.status));
    const seeRequests = hasPerm(admin, 'requests.view') || hasPerm(admin, 'requests.manage');
    const request = (r) => adminRequestView(admin, r);
    const chats = !hasPerm(admin, 'chats.monitor') ? [] : Object.values(store.chats || {})
      .filter((t) => t.buyerId === userId || t.sellerId === userId)
      .sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)))
      .slice(0, 30)
      .map(chatSummary);
    const listings = Object.values(store.listings || {}).filter((l) => l.userId === userId);
    const k = (store.kyc || {})[userId];
    return {
      user: {
        ...adminUserRecord(admin, u),
        account: createAccounts({ store, control }).of(u),
        balance: ledger.balance,
        coinsCredited: ledger.credited,
      },
      kyc: k ? { status: k.status, ...(hasPerm(admin, 'kyc.review') || hasPerm(admin, 'kyc.view') ? { docType: k.docType, maskedId: k.maskedId } : {}) } : { status: 'unverified' },
      pendingPurchases: seeRequests ? pending(store.purchaseRequests, ['pending', 'accepted']).map(request) : [],
      pendingShipping: seeRequests ? pending(store.shippingRequests, ['pending', 'assigned', 'onTheWay']).map(request) : [],
      listings: { active: listings.filter((l) => l.status === 'active').length, total: listings.length },
      payments: hasPerm(admin, 'payments.view') ? Object.values(store.orders || {}).filter((o) => o.userId === userId).slice(-10) : [],
      chats,
    };
  }

  function supportTicket(req, res) {
    const t = own(store.support, str(req.params.id, 64));
    if (!t || !handles(req.admin, t)) {
      res.status(404).json({ error: 'Ticket not found.', code: 'NOT_FOUND' });
      return null;
    }
    return t;
  }

  app.get('/api/admin/support/:id', requirePerm('support.chat', 'support.view', 'support.close', 'support.topup'), (req, res) => {
    const t = supportTicket(req, res);
    if (!t) return;
    if (t.agent === req.admin.username && t.unreadAgent) {
      t.unreadAgent = 0;
      saveStore(store);
    }
    res.json({ ok: true, categories: control.optionMap('support.categories'), ticket: ticketView(t, req.admin), dossier: t.userId && (hasPerm(req.admin, 'support.chat') || hasPerm(req.admin, 'users.dossier')) ? userDossier(t.userId, req.admin) : null });
  });

  // تحويل لقسم آخر: يعود للانتظار حتى يستلمه من يعالج ذلك القسم.
  app.post('/api/admin/support/:id/transfer', requirePerm('support.chat'), (req, res) => {
    const t = supportTicket(req, res);
    if (!t) return;
    const category = str(req.body && req.body.category, 40);
    if (!control.activeOption('support.categories', category)) return res.status(400).json({ error: 'اختر قسم الدعم.', code: 'INVALID_INPUT' });
    if (t.status === 'closed' || t.category === category) return res.status(409).json({ error: 'لا يمكن تحويل هذه المحادثة إلى القسم المختار.', code: 'CONFLICT' });
    if (t.agent && t.agent !== req.admin.username && req.admin.role !== 'owner') return res.status(409).json({ error: `يتولاها ${t.agentName}.`, code: 'CONFLICT' });
    const from = t.category;
    Object.assign(t, { category, status: 'waiting', agent: null, agentName: '' });
    addMessage(t, 'system', `حُوّلت محادثتك إلى قسم: ${categoryLabel(category)}.`);
    audit(req, 'support.transfer', { ticket: t.id, from, to: category });
    saveStore(store);
    res.json({ ok: true });
  });

  app.post('/api/admin/support/:id/claim', requirePerm('support.chat'), (req, res) => {
    const t = supportTicket(req, res);
    if (!t) return;
    if (t.status === 'closed') return res.status(409).json({ error: 'Ticket closed.', code: 'CONFLICT' });
    if (t.agent && t.agent !== req.admin.username && req.admin.role !== 'owner') {
      return res.status(409).json({ error: `Already handled by ${t.agentName}.`, code: 'CONFLICT' });
    }
    t.agent = req.admin.username;
    t.agentName = req.admin.name || req.admin.username;
    t.status = 'open';
    t.unreadAgent = 0;
    addMessage(t, 'system', `انضم ${t.agentName} من الدعم الفني إلى المحادثة.`);
    if (t.userId) notify({ title: 'الدعم الفني', body: `${t.agentName} انضم إلى محادثتك`, audience: t.userId, kind: 'support', ref: t.id });
    audit(req, 'support.claim', { ticket: t.id, userId: t.userId });
    saveStore(store);
    res.json({ ok: true, ticket: ticketView(t, req.admin) });
  });

  app.post('/api/admin/support/:id/messages', requirePerm('support.chat'), (req, res) => {
    const t = supportTicket(req, res);
    if (!t) return;
    if (t.status === 'closed') return res.status(409).json({ error: 'Ticket closed.', code: 'CONFLICT' });
    if (t.agent !== req.admin.username) {
      if (t.agent && req.admin.role !== 'owner') {
        return res.status(409).json({ error: 'Claim the ticket first.', code: 'CONFLICT' });
      }
      t.agent = req.admin.username;
      t.agentName = req.admin.name || req.admin.username;
      t.status = 'open';
    }
    const text = str(req.body && req.body.text, 2000).trim();
    if (!text) return res.status(400).json({ error: 'Empty message.', code: 'INVALID_INPUT' });
    addMessage(t, 'agent', text, t.agentName);
    if (t.userId) notify({ title: 'رد من الدعم الفني', body: text.slice(0, 120), raw: 'body', audience: t.userId, kind: 'support', ref: t.id });
    saveStore(store);
    res.status(201).json({ ok: true, ticket: ticketView(t, req.admin) });
  });

  app.post('/api/admin/support/:id/close', requirePerm('support.close'), (req, res) => {
    const t = supportTicket(req, res);
    if (!t) return;
    t.status = 'closed';
    addMessage(t, 'system', 'تم إغلاق المحادثة من الدعم الفني. يمكنك فتح محادثة جديدة متى احتجت.');
    audit(req, 'support.close', { ticket: t.id });
    saveStore(store);
    res.json({ ok: true, ticket: ticketView(t, req.admin) });
  });

  app.get('/api/admin/users/:userId/dossier', requirePerm('users.dossier'), (req, res) => {
    const d = userDossier(str(req.params.userId, 64), req.admin);
    if (!d) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    res.json({ ok: true, ...d });
  });

  // ─────────────────────────── مراقبة الدردشات ───────────────────────────
  function chatSummary(t) {
    const last = t.messages[t.messages.length - 1] || null;
    const listing = (store.listings || {})[t.listingId];
    const name = (id) => (store.users[id] && store.users[id].name) || 'مستخدم';
    return {
      id: t.id,
      listingId: t.listingId,
      listingTitle: listing ? listing.title : t.listingTitle || '',
      buyerId: t.buyerId,
      buyerName: name(t.buyerId),
      sellerId: t.sellerId,
      sellerName: name(t.sellerId),
      messageCount: t.messages.length,
      lastMessage: last ? { text: last.text, at: last.at, from: last.from === t.buyerId ? 'buyer' : 'seller' } : null,
      updatedAt: t.updatedAt,
    };
  }

  app.get('/api/admin/chats', requirePerm('chats.monitor'), (req, res) => {
    const q = str(req.query.q, 64).toLowerCase();
    let list = Object.values(store.chats || {}).filter((t) => adminApi.inScope(req.admin, t.buyerId) || adminApi.inScope(req.admin, t.sellerId)).map(chatSummary);
    if (q) {
      const digits = digitsOf(q);
      const phoneOf = (uid) => digitsOf((own(store.users, uid) || {}).phone);
      list = list.filter((c) =>
        [c.buyerName, c.sellerName, c.listingTitle].some((v) => String(v || '').toLowerCase().includes(q)) ||
        (digits && [c.buyerId, c.sellerId].some((uid) => phoneMatches(req.admin, phoneOf(uid), digits))),
      );
    }
    list.sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)));
    res.json({ ok: true, total: list.length, chats: list.slice(0, 300) });
  });

  // قراءة صامتة: لا تغيّر حالة القراءة ولا تُشعر الأطراف، وتُسجل في سجل التدقيق.
  app.get('/api/admin/chats/:id', requirePerm('chats.monitor'), (req, res) => {
    const t = own(store.chats, str(req.params.id, 64));
    if (!t) return res.status(404).json({ error: 'Chat not found.', code: 'NOT_FOUND' });
    audit(req, 'chat.monitor', { chat: t.id });
    const s = chatSummary(t);
    res.json({
      ok: true,
      chat: s,
      messages: t.messages.map((m) => ({
        id: m.id,
        from: m.from === t.buyerId ? 'buyer' : m.from === t.sellerId ? 'seller' : 'system',
        text: m.text,
        at: m.at,
        location: m.location || null,
      })),
    });
  });

  return { resolveAdmin, hasPerm, support };
}

module.exports = { registerOpsRoutes };
