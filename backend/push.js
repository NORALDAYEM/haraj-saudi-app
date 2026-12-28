'use strict';
// إشعارات الجوال (Firebase Cloud Messaging HTTP v1): تصل حتى والتطبيق مغلق.
// كل إشعار يُحفظ في صندوق المستخدم أولاً (adminApi.notify)، وهذا الملف يوصله لشاشة الجوال.
const crypto = require('crypto');
const { own } = require('./safe');

const ANDROID_PACKAGE = 'sa.haraj.haraj_saudi_app';
const FALLBACK_CHANNEL = 'haraj_alerts_v1';
const HEX = /^#[0-9a-fA-F]{6}$/;
const TONES = { haraj: 'haraj_notify', chime: 'chime', bell: 'bell', pop: 'pop', ring: 'ring', default: '', none: '' };
const TONE_LABELS = { haraj: 'نغمة حراج', chime: 'رنين هادئ', bell: 'جرس', pop: 'فقاعة', ring: 'رنين الطلبات', default: 'نغمة الجهاز', none: 'صامت' };
const DAY = 86400;

// أنواع التنبيهات. ttl: كم تنتظر Firebase الجوال غير المتصل قبل إسقاط الإشعار (المشوار القديم لا يفيد).
const CATEGORIES = [
  { id: 'chat', label: 'الرسائل', tone: 'pop', color: '#2563EB', ttl: 7 * DAY },
  { id: 'rides', label: 'المشاوير والتوصيل', tone: 'bell', color: '#F97316', ttl: 1800 },
  { id: 'driverjobs', label: 'طلب جديد للسائق والمندوب', tone: 'ring', color: '#EA580C', ttl: 600 },
  { id: 'storeorders', label: 'طلب جديد للمتجر والمطعم', tone: 'ring', color: '#DC2626', ttl: 3600 },
  { id: 'orders', label: 'طلبات الشراء', tone: 'haraj', color: '#0EA5E9', ttl: 3 * DAY },
  { id: 'auction', label: 'المزادات', tone: 'chime', color: '#D97706', ttl: 6 * 3600 },
  { id: 'friends', label: 'الصداقة والمتابعة', tone: 'pop', color: '#8B5CF6', ttl: 7 * DAY },
  { id: 'support', label: 'الدعم الفني', tone: 'haraj', color: '#06B6D4', ttl: 7 * DAY },
  { id: 'jobs', label: 'الوظائف', tone: 'haraj', color: '#4F46E5', ttl: 7 * DAY },
  { id: 'listings', label: 'إعلاناتي والتعليقات', tone: 'pop', color: '#059669', ttl: 3 * DAY },
  { id: 'account', label: 'الحساب والمحفظة', tone: 'haraj', color: '#16A34A', ttl: 7 * DAY },
  { id: 'general', label: 'إعلانات حراج والعروض', tone: 'haraj', color: '#065F46', ttl: DAY },
];
const CAT = new Map(CATEGORIES.map((c) => [c.id, c]));
const KIND_CATEGORY = {
  chat: 'chat', auction: 'auction', friend: 'friends', follow: 'friends', poke: 'friends', support: 'support',
  jobs: 'jobs', jobInvite: 'jobs', listing: 'listings', comment: 'listings', reaction: 'listings',
  debt: 'account', request: 'rides', handover: 'rides', shipping: 'rides', purchase: 'orders', cart: 'orders', popup: 'general', update: 'general',
};

const parseJson = (raw) => {
  try {
    const v = JSON.parse(raw);
    return v && typeof v === 'object' ? v : null;
  } catch (_) {
    return null;
  }
};

/** ملف حساب الخدمة من Firebase. يعيد نص الخطأ أو null. */
function checkServiceAccount(raw) {
  const j = parseJson(raw);
  if (!j || j.type !== 'service_account') return 'هذا ليس ملف حساب الخدمة. حمّله من Firebase ← إعدادات المشروع ← حسابات الخدمة.';
  if (!/^[a-z0-9-]{4,40}$/.test(String(j.project_id)) || !/^[^@\s]+@[^@\s]+\.iam\.gserviceaccount\.com$/.test(String(j.client_email))) return 'ملف حساب الخدمة ناقص.';
  try {
    crypto.createPrivateKey(String(j.private_key));
  } catch (_) {
    return 'المفتاح داخل ملف حساب الخدمة غير صالح. حمّل ملفاً جديداً.';
  }
  return null;
}

/** ما يحتاجه تطبيق أندرويد من google-services.json (معرّفات عامة تُدمج في التطبيق، وليست أسراراً). */
function androidConfig(raw) {
  const j = parseJson(raw);
  const info = (j && j.project_info) || {};
  const client = (Array.isArray(j && j.client) ? j.client : []).find(
    (c) => c && c.client_info && c.client_info.android_client_info && c.client_info.android_client_info.package_name === ANDROID_PACKAGE,
  );
  if (!client) return null;
  const out = {
    projectId: String(info.project_id || ''),
    senderId: String(info.project_number || ''),
    appId: String(client.client_info.mobilesdk_app_id || ''),
    apiKey: String(((client.api_key || [])[0] || {}).current_key || ''),
  };
  const ok = /^[a-z0-9-]{4,40}$/.test(out.projectId) && /^\d{6,20}$/.test(out.senderId) && /^1:\d+:android:[a-f0-9]+$/.test(out.appId) && /^[A-Za-z0-9_-]{20,60}$/.test(out.apiKey);
  return ok ? out : null;
}
function checkAndroidConfig(raw) {
  const j = parseJson(raw);
  if (!j || !j.project_info) return 'هذا ليس ملف google-services.json.';
  return androidConfig(raw) ? null : `الملف لا يخص تطبيق المستخدمين. أضف تطبيق أندرويد في Firebase باسم الحزمة ${ANDROID_PACKAGE} ثم حمّل الملف.`;
}

// يُستبدل في الاختبارات.
const transport = { fetch: (...a) => fetch(...a) };
const testDelay = { ms: 10000 };

// قناة كل نغمة في الجوال، لإشعار اختارت الإدارة نغمته بنفسها.
const toneChannel = (tone) => (tone === 'haraj' ? FALLBACK_CHANNEL : tone === 'default' ? 'haraj_default_v1' : `haraj_tone_${tone}_v1`);

function createPush({ store, saveStore, keys, events, sounds, accountOf = () => ({ kind: 'customer' }), toneFor = () => '' }) {
  const toneOk = (t) => own(TONES, t) !== undefined || sounds.has(t);
  const toneLabels = () => ({ ...TONE_LABELS, ...Object.fromEntries(sounds.tones().map((t) => [t.id, t.label])) });
  /** all، أو معرّف مستخدم، أو مجموعة: ‏group:driver أو country:SA. */
  const inAudience = (audience, u) => {
    if (audience === 'all') return true;
    if (!u) return false;
    const [kind, value] = String(audience).split(':');
    if (kind === 'group' && value) return accountOf(u).kind === value;
    if (kind === 'country' && value) return String(u.country || 'SA').toUpperCase() === value;
    return audience === u.userId;
  };
  const iso = () => new Date().toISOString();
  const map = (v) => (v && typeof v === 'object' && !Array.isArray(v) ? v : {});
  function ensure() {
    const p = (store.push = map(store.push));
    p.devices = map(p.devices);
    p.prefs = map(p.prefs);
    p.config = map(p.config);
    p.config.categories = map(p.config.categories);
    p.stats = map(p.stats);
    return p;
  }
  ensure();
  events.on('store.loaded', ensure);

  function config() {
    const saved = ensure().config;
    return {
      enabled: saved.enabled !== false,
      hideText: saved.hideText === true,
      categories: CATEGORIES.map((c) => {
        const s = map(saved.categories[c.id]);
        return { id: c.id, label: c.label, enabled: s.enabled !== false, tone: s.tone && toneOk(s.tone) ? s.tone : c.tone, color: s.color || c.color, image: s.image !== false, popup: s.popup !== false };
      }),
    };
  }

  /** يتحقق من تعديل الإدارة كاملاً قبل حفظ أي جزء منه. */
  function setConfig(body) {
    const next = JSON.parse(JSON.stringify(ensure().config));
    for (const k of ['enabled', 'hideText']) {
      if (body[k] === undefined) continue;
      if (typeof body[k] !== 'boolean') return 'القيمة تشغيل أو إيقاف فقط.';
      next[k] = body[k];
    }
    for (const [id, v] of Object.entries(map(body.categories))) {
      if (!CAT.has(id)) return 'نوع الإشعار غير معروف.';
      const s = { ...map(next.categories[id]) };
      for (const [k, x] of Object.entries(map(v))) {
        if (['enabled', 'image', 'popup'].includes(k) ? typeof x !== 'boolean' : k === 'tone' ? typeof x !== 'string' || !toneOk(x) : k === 'color' ? !HEX.test(String(x)) : true) {
          return `${CAT.get(id).label}: قيمة غير صالحة.`;
        }
        s[k] = x;
      }
      next.categories[id] = s;
    }
    ensure().config = next;
    return null;
  }

  function categoryOf(n) {
    if (CAT.has(n.category)) return n.category;
    // «job» يستعمل للوظائف (معرّفها يبدأ بـ J) ولطلبات السائق.
    if (n.kind === 'job') return String(n.ref || '').startsWith('J') ? 'jobs' : 'rides';
    if (n.kind === 'request' && n.ref && own(store.purchaseRequests, n.ref)) return 'orders';
    if (n.kind === 'admin') return n.audience === 'all' || /^(group|country):/.test(String(n.audience)) ? 'general' : 'account';
    return KIND_CATEGORY[n.kind] || 'account';
  }

  const account = () => {
    const raw = keys().get('firebase.serviceAccount');
    return raw && !checkServiceAccount(raw) ? JSON.parse(raw) : null;
  };
  const configured = () => Boolean(account());

  let cachedToken = null;
  async function accessToken(sa) {
    const id = `${sa.client_email}|${sa.private_key_id || ''}`;
    if (cachedToken && cachedToken.id === id && cachedToken.exp > Date.now() + 60000) return cachedToken.value;
    const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
    const now = Math.floor(Date.now() / 1000);
    const unsigned = `${b64({ alg: 'RS256', typ: 'JWT' })}.${b64({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 3600,
    })}`;
    const assertion = `${unsigned}.${crypto.createSign('RSA-SHA256').update(unsigned).sign(sa.private_key, 'base64url')}`;
    const res = await transport.fetch('https://oauth2.googleapis.com/token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion }).toString(),
      signal: AbortSignal.timeout(15000),
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok || !data.access_token) throw new Error(`رفضت Google حساب الخدمة (${String(data.error || res.status).slice(0, 60)}).`);
    cachedToken = { id, value: data.access_token, exp: Date.now() + (Number(data.expires_in) || 3600) * 1000 };
    return cachedToken.value;
  }

  function buildMessage(token, device, n, catId, cfg, hideText) {
    const cat = cfg.categories.find((c) => c.id === catId);
    // صورة المحتوى أولاً (الإعلان أو المرفق)، وإلا صورة المرسل.
    const picture = n.imageUrl || n.iconUrl || '';
    const image = cat.image && !hideText && /^https:\/\//.test(picture) ? picture : '';
    // نغمة اختارها المرسل لهذا الإشعار، إن كانت قناتها موجودة على هذا الجوال.
    const own = n.tone && toneOk(n.tone) && (['haraj', 'chime', 'bell', 'pop', 'ring', 'default'].includes(n.tone) || (device.tones || []).includes(n.tone)) ? n.tone : '';
    const tone = own || toneFor((store.users[device.userId] || {}).country || 'SA') || cat.tone;
    const sound = TONES[tone];
    // إشعارات العنصر نفسه (المحادثة أو المزاد) يحل الأحدث منها محل الأقدم بدل التكدس.
    const tag = n.ref ? `${n.kind}:${n.ref}`.slice(0, 60) : n.id;
    return {
      message: {
        token,
        notification: { title: hideText ? cat.label : n.title, body: hideText ? 'لديك تنبيه جديد. افتح التطبيق لعرضه.' : n.body, ...(image ? { image } : {}) },
        data: { id: String(n.id || ''), kind: String(n.kind || ''), ref: String(n.ref || ''), category: catId, ...(own ? { tone: own } : {}), ...(n.color ? { color: n.color } : {}) },
        android: {
          priority: 'HIGH',
          ttl: `${CAT.get(catId).ttl}s`,
          notification: {
            // القناة التي أنشأها هذا الجهاز فعلاً: أندرويد يربط الصوت بالقناة ولا يعرض إشعاراً لقناة غير موجودة كما ضُبطت.
            channel_id: own ? toneChannel(own) : map(device.channels)[catId] || FALLBACK_CHANNEL,
            color: n.color || cat.color,
            tag,
            visibility: 'PRIVATE',
            notification_priority: cat.popup ? 'PRIORITY_HIGH' : 'PRIORITY_DEFAULT',
            ...(tone === 'none' ? {} : sound ? { sound } : { default_sound: true }),
            ...(image ? { image } : {}),
          },
        },
      },
    };
  }

  const pause = (ms) => new Promise((r) => setTimeout(r, ms).unref());
  /** إرسال لجهاز واحد. gone: الجهاز حذف التطبيق فيُزال رمزه. */
  async function sendOne(sa, message, attempt = 0) {
    const res = await transport.fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${await accessToken(sa)}` },
      body: JSON.stringify(message),
      signal: AbortSignal.timeout(15000),
    });
    if (res.ok) return { ok: true };
    const data = await res.json().catch(() => ({}));
    const err = map(data.error);
    const code = String(((Array.isArray(err.details) ? err.details : []).find((d) => d && d.errorCode) || {}).errorCode || err.status || res.status);
    if (code === 'UNREGISTERED' || code === 'SENDER_ID_MISMATCH') return { gone: true, error: code };
    if (res.status === 401) cachedToken = null;
    if (attempt < 1 && (res.status === 401 || res.status === 429 || res.status >= 500)) {
      await pause(res.status === 401 ? 0 : 2000);
      return sendOne(sa, message, attempt + 1);
    }
    return { error: code };
  }

  /** الأجهزة المستحقة: audience معرّف مستخدم أو all أو دالة تختار المستخدمين. */
  function targets(audience, catId, ignoreMuted = false) {
    const { devices, prefs } = ensure();
    return Object.entries(devices).filter(([, d]) => {
      const u = own(store.users, d.userId);
      if (!u || u.banned) return false;
      if (typeof audience === 'function' ? !audience(u) : !inAudience(audience, u)) return false;
      return ignoreMuted || !(map(own(prefs, d.userId)).muted || []).includes(catId);
    });
  }

  async function deliver(n, audience, { force = false, ignoreMuted = false } = {}) {
    const cfg = config();
    const catId = categoryOf(n);
    const out = { devices: 0, blocked: 0, sent: 0, failed: 0, error: '' };
    const sa = account();
    if (!sa) return { ...out, error: 'NOT_CONFIGURED' };
    if (!force && (!cfg.enabled || !cfg.categories.find((c) => c.id === catId).enabled)) return { ...out, error: 'DISABLED' };
    const list = targets(audience, catId, ignoreMuted);
    out.devices = list.length;
    out.blocked = list.filter(([, d]) => d.allowed === false).length;
    let next = 0;
    let removed = false;
    const worker = async () => {
      while (next < list.length) {
        const [token, device] = list[next++];
        const hide = cfg.hideText || map(own(ensure().prefs, device.userId)).hideText === true;
        let r;
        try {
          r = await sendOne(sa, buildMessage(token, device, n, catId, cfg, hide));
        } catch (e) {
          r = { error: String((e && e.message) || e).slice(0, 120) };
        }
        if (r.ok) out.sent += 1;
        else {
          out.failed += 1;
          out.error = r.error || '';
          if (r.gone) {
            delete ensure().devices[token];
            removed = true;
          }
        }
      }
    };
    await Promise.all(Array.from({ length: Math.min(20, list.length) }, worker));
    if (list.length) {
      const day = iso().slice(0, 10);
      const s = ensure();
      if (s.stats.day !== day) s.stats = { day, sent: 0, failed: 0, lastError: '' };
      s.stats.sent += out.sent;
      s.stats.failed += out.failed;
      if (out.error) Object.assign(s.stats, { lastError: out.error, lastErrorAt: iso() });
      if (removed) saveStore(store);
    }
    return out;
  }
  /** بلا انتظار: الطلب الأصلي لا يتأخر ولا يفشل بسبب الإشعار. */
  const send = (n, audience = n.audience) => {
    if (!configured() || !Object.keys(ensure().devices).length) return;
    deliver(n, audience).catch((e) => console.warn('push failed:', e && e.message));
  };

  function dropUser(userId) {
    const { devices } = ensure();
    for (const [t, d] of Object.entries(devices)) if (d.userId === userId) delete devices[t];
  }

  /** cc: نغمة دولته إن خُصّصت، فتُنشأ قناتها على جواله. */
  const publicConfig = (cc = '') => {
    const c = config();
    const tone = cc && toneFor(cc);
    return { active: c.enabled && configured(), categories: tone ? c.categories.map((x) => ({ ...x, tone })) : c.categories };
  };

  function register(app, { requireAppKey, requireUser, requirePerm, audit, inScope, forbidden }) {
    const TOKEN = /^[A-Za-z0-9_:.-]{60,400}$/;
    const prefsOf = (id) => ({ muted: [], hideText: false, ...map(own(ensure().prefs, id)) });
    const mine = (id) => ({ ok: true, ...publicConfig((store.users[id] || {}).country || 'SA'), prefs: prefsOf(id) });

    app.get('/api/me/push', requireAppKey, requireUser, (req, res) => res.json(mine(req.user.userId)));

    // تسجيل هذا الجوال لاستقبال إشعارات صاحب الجلسة. الجوال لحساب واحد: دخول حساب آخر ينقله إليه.
    app.post('/api/me/push/device', requireAppKey, requireUser, (req, res) => {
      const b = req.body || {};
      const token = String(b.token || '');
      if (!TOKEN.test(token)) return res.status(400).json({ error: 'رمز الجهاز غير صالح.', code: 'INVALID_INPUT' });
      const channels = {};
      for (const c of CATEGORIES) {
        const v = String(map(b.channels)[c.id] || '');
        if (/^[a-z0-9_]{3,60}$/.test(v)) channels[c.id] = v;
      }
      const tones = (Array.isArray(b.tones) ? b.tones : []).filter((t) => t === 'none' || sounds.has(String(t))).map(String).slice(0, 40);
      const { devices } = ensure();
      const old = own(devices, token);
      // allowed: هل سمح صاحب الجوال بالإشعارات (النسخ الأقدم لا ترسله).
      const allowed = typeof b.allowed === 'boolean' ? b.allowed : undefined;
      const same = old && old.userId === req.user.userId && old.allowed === allowed && JSON.stringify([old.channels, old.tones || []]) === JSON.stringify([channels, tones]);
      if (!same || Date.now() - Date.parse(old.at) > DAY * 1000) {
        devices[token] = { userId: req.user.userId, channels, at: iso(), ...(tones.length ? { tones } : {}), ...(allowed === undefined ? {} : { allowed }) };
        // أحدث 5 أجهزة لكل حساب.
        const all = Object.entries(devices).filter(([, d]) => d.userId === req.user.userId).sort((x, y) => String(y[1].at).localeCompare(String(x[1].at)));
        for (const [t] of all.slice(5)) delete devices[t];
        saveStore(store);
      }
      res.json(mine(req.user.userId));
    });

    app.post('/api/me/push/device/remove', requireAppKey, requireUser, (req, res) => {
      const { devices } = ensure();
      const token = String((req.body || {}).token || '');
      const d = own(devices, token);
      if (d && d.userId === req.user.userId) {
        delete devices[token];
        saveStore(store);
      }
      res.json({ ok: true });
    });

    // إشعار تجريبي من المستخدم لنفسه، بعد ثوانٍ يغلق فيها التطبيق.
    const lastTest = new Map();
    app.post('/api/me/push/test', requireAppKey, requireUser, (req, res) => {
      const userId = req.user.userId;
      if (!publicConfig().active) return res.status(409).json({ error: 'إشعارات الجوال متوقفة حالياً من الإدارة.', code: 'PUSH_NOT_CONFIGURED' });
      const mineDevices = Object.values(ensure().devices).filter((d) => d.userId === userId);
      if (!mineDevices.length) return res.status(409).json({ error: 'لم يُسجَّل هذا الجوال بعد. أغلق التطبيق وافتحه ثم حاول.', code: 'NO_DEVICE' });
      if (Date.now() - (lastTest.get(userId) || 0) < 30000) return res.status(429).json({ error: 'انتظر نصف دقيقة بين كل تجربة وأخرى.', code: 'PUSH_TEST_WAIT' });
      if (lastTest.size > 1000) lastTest.clear();
      lastTest.set(userId, Date.now());
      const n = { id: `test${Date.now()}`, title: 'إشعار تجريبي من حراج', body: 'وصلك هذا الإشعار، فالتنبيهات تعمل على جوالك.', kind: 'admin', category: 'account' };
      setTimeout(() => deliver(n, userId, { force: true, ignoreMuted: true }).catch((e) => console.warn('push test failed:', e && e.message)), testDelay.ms).unref();
      res.json({ ok: true, seconds: Math.round(testDelay.ms / 1000) });
    });

    app.put('/api/me/push', requireAppKey, requireUser, (req, res) => {
      const b = req.body || {};
      const next = prefsOf(req.user.userId);
      if (b.muted !== undefined) {
        if (!Array.isArray(b.muted) || b.muted.some((x) => !CAT.has(x))) return res.status(400).json({ error: 'نوع الإشعار غير معروف.', code: 'INVALID_INPUT' });
        next.muted = [...new Set(b.muted)];
      }
      if (b.hideText !== undefined) next.hideText = b.hideText === true;
      ensure().prefs[req.user.userId] = next;
      saveStore(store);
      res.json(mine(req.user.userId));
    });

    // ما يدمجه البناء في تطبيق أندرويد ليتصل بـ Firebase. معرّفات عامة بطبيعتها.
    app.get('/api/public/push-config', (req, res) => {
      const c = androidConfig(keys().get('firebase.androidConfig'));
      res.json(c ? { configured: true, ...c } : { configured: false });
    });

    const status = () => {
      const p = ensure();
      const devices = Object.values(p.devices);
      const today = p.stats.day === iso().slice(0, 10) ? p.stats : { sent: 0, failed: 0 };
      const android = androidConfig(keys().get('firebase.androidConfig'));
      const sa = account();
      return {
        server: Boolean(sa),
        android: Boolean(android),
        sameProject: !sa || !android || sa.project_id === android.projectId,
        packageName: ANDROID_PACKAGE,
        devices: devices.length,
        blocked: devices.filter((d) => d.allowed === false).length,
        users: new Set(devices.map((d) => d.userId)).size,
        sentToday: today.sent,
        failedToday: today.failed,
        lastError: p.stats.lastError || '',
        lastErrorAt: p.stats.lastErrorAt || null,
      };
    };
    const adminView = () => ({ ok: true, config: config(), defaults: CATEGORIES.map(({ id, tone, color }) => ({ id, tone, color })), tones: toneLabels(), customTones: sounds.tones().map(({ id, url }) => ({ id, url })), status: status() });

    app.get('/api/admin/push', requirePerm('push.manage', 'push.test'), (req, res) => res.json(adminView()));
    app.put('/api/admin/push', requirePerm('push.manage'), (req, res) => {
      const error = setConfig(req.body || {});
      if (error) return res.status(400).json({ error, code: 'INVALID_INPUT' });
      audit(req, 'push.config', { enabled: req.body.enabled, hideText: req.body.hideText, categories: Object.keys(map(req.body.categories)) });
      saveStore(store);
      res.json(adminView());
    });

    // إشعار تجريبي حقيقي لمستخدم واحد، ونتيجته الفعلية من Firebase.
    app.post('/api/admin/push/test', requirePerm('push.test'), async (req, res) => {
      const userId = String((req.body || {}).userId || '');
      const category = String((req.body || {}).category || 'general');
      if (!own(store.users, userId)) return res.status(404).json({ error: 'المستخدم غير موجود.', code: 'NOT_FOUND' });
      if (!inScope(req.admin, userId)) return forbidden(res, 'هذا المستخدم خارج الدول المحددة لحسابك.');
      if (!CAT.has(category)) return res.status(400).json({ error: 'نوع الإشعار غير معروف.', code: 'INVALID_INPUT' });
      if (!configured()) return res.status(409).json({ error: 'أضف ملف حساب الخدمة من Firebase أولاً.', code: 'PUSH_NOT_CONFIGURED' });
      const r = await deliver({ id: `test${Date.now()}`, title: `تجربة إشعار: ${CAT.get(category).label}`, body: 'هكذا يظهر الإشعار على الجوال حتى والتطبيق مغلق.', kind: 'admin', category }, userId, { force: true });
      audit(req, 'push.test', { userId, category, sent: r.sent });
      saveStore(store);
      if (!r.devices) return res.status(409).json({ error: 'لا يوجد جوال مسجل لهذا المستخدم، أو أنه أوقف هذا النوع. ليفتح النسخة الجديدة من التطبيق ويسجل دخوله ويسمح بالإشعارات.', code: 'NO_DEVICE' });
      if (!r.sent) return res.status(502).json({ error: `لم تقبل Firebase الإشعار: ${r.error}`, code: 'PUSH_FAILED' });
      if (r.blocked === r.devices) return res.status(409).json({ error: 'وصل الإشعار إلى الجوال لكنه لن يظهر، لأن صاحبه لم يسمح بإشعارات التطبيق. ليفتح الجرس في التطبيق ويضغط «تفعيل الإشعارات».', code: 'PUSH_BLOCKED' });
      res.json({ ok: true, ...r });
    });
  }

  const toneUsers = (id) => config().categories.filter((c) => c.tone === id).map((c) => c.label);
  const toneSummary = () => config().categories.map(({ id, label, tone, enabled }) => ({ id, label, tone, enabled }));
  return { register, send, deliver, dropUser, publicConfig, categoryOf, inAudience, toneOk, toneLabels, toneUsers, toneSummary };
}

module.exports = { createPush, checkServiceAccount, checkAndroidConfig, androidConfig, transport, testDelay, CATEGORIES, ANDROID_PACKAGE };
