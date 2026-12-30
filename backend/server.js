const crypto = require('crypto');
const { own, guardIds } = require('./safe');
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const rateLimit = require('express-rate-limit');
const { parsePhoneNumberFromString } = require('libphonenumber-js/max');
const {
  registerAdminAndRequestRoutes,
  DEFAULT_APP_CONFIG,
  DEFAULT_APPEARANCE,
  DEFAULT_CONTENT,
  publicUserRecord,
  hashPassword,
  checkPassword,
  events,
} = require('./admin');
const { createKeyStore } = require('./keys');
const { registerOpsRoutes } = require('./ops');
const { registerDashboardRoutes } = require('./dashboard');
const { registerBadgeRoutes } = require('./badges');
const { createCloudProvider } = require('./cloud');
const { registerExtraRoutes } = require('./extras');
const { registerPartnerRoutes } = require('./partners');
const { registerMarketplaceRoutes } = require('./marketplace');
const storage = require('./storage');
const { registerSocialRoutes } = require('./social');
const { registerCommentRoutes } = require('./comments');
const { registerIdRoutes } = require('./ids');
const { registerJobRoutes } = require('./jobs');
const { registerMessageRoutes, publicMessages } = require('./messages');
const { registerBlockRoutes } = require('./blocks');
const { registerSharePages } = require('./share_pages');
const { registerAccountRoutes } = require('./accounts');
const { registerPaymentRoutes, methodsFor } = require('./payment_methods');
const { registerSoundRoutes } = require('./sounds');
const { createGithubFiles } = require('./github_files');
const { createReleases } = require('./releases');
const { createAdminRelease } = require('./admin_release');
const { createMonitor } = require('./monitor');
const { createCloudOps, registerCloudRoutes } = require('./cloud_ops');
const { moneyGate } = require('./wallet');
const { createDatabase, registerDatabaseRoutes } = require('./database');
const adminAccess = require('./admin');
const { registerMapRoutes } = require('./maps');
const { ALL_COUNTRIES } = require('./country_rules');
const { payerOf, locatePayer, localeOf } = require('./paypal_payer');
const { cardPage, cardPageHeaders } = require('./paypal_card_page');
const { registerAdminV3Routes, launcherFor } = require('./admin_v3');
const { createControl } = require('./control');
const { settingsOf, pageOf, countryNow } = require('./country_env');
const { registerThemeRoutes } = require('./themes');
const { registerCountryRoutes } = require('./country_rules');
const { registerAdminWeb } = require('./admin_web');
const appearanceSchema = require('./appearance_schema');
const { DEFS, ORDERED, validate } = require('./control_schema');

const PORT = Number(process.env.PORT) || 3000;
// مفاتيح PayPal تُقرأ عند كل طلب: من Render أو من صفحة المفاتيح في تطبيق الإدارة.
let _keyStore = null;
const keys = () => _keyStore || (_keyStore = createKeyStore(store, SESSION_SECRET));
const paypalModeNow = () => ((keys().get('paypal.mode') || 'sandbox').toLowerCase() === 'live' ? 'live' : 'sandbox');
const paypalClientId = () => keys().get('paypal.clientId');
const paypalClientSecret = () => keys().get('paypal.clientSecret');
const paypalWebhookId = () => keys().get('paypal.webhookId');
const paypalBaseUrl = () =>
  paypalModeNow() === 'live' ? 'https://api-m.paypal.com' : 'https://api-m.sandbox.paypal.com';

const APP_API_KEY = process.env.APP_API_KEY || '';
const DATA_FILE_PATH = path.resolve(process.env.DATA_FILE_PATH || './data/store.json');

const ALLOWED_ORIGINS = (process.env.CORS_ORIGIN || '')
  .split(',')
  .map((s) => s.trim())
  .filter(Boolean);

const DEFAULT_PACKAGES = {
  50: { coins: 50, amount: '5.00', currency: 'USD' },
  150: { coins: 150, amount: '13.00', currency: 'USD' },
  400: { coins: 400, amount: '32.00', currency: 'USD' },
  1000: { coins: 1000, amount: '72.00', currency: 'USD' },
};

const DEFAULT_PRICING_RULES = {
  auctionEntryFeeCoins: 10,
  standardAdCostCoins: 15,
  featuredAdCostCoins: 40,
  adDurationDays: 30,
  featuredDurationDays: 7,
  bumpCostCoins: 5,
  // قسم الوظائف: نشر إعلان باحث عن عمل، وتمييز ورفع إعلانات الوظائف.
  seekerPostCostCoins: 5,
  jobFeatureCostCoins: 30,
  jobFeatureDays: 7,
  jobBumpCostCoins: 5,
  nameChangeCostCoins: 0,
  chatMediaCostCoins: 0,
  // شحن عدد يكتبه المستخدم: سعر العملة الواحدة بالهللة (100 هللة = 1 ريال)، والحد الأدنى والأعلى.
  // 0 يوقف الميزة. الدفع عبر PayPal يُحوَّل للدولار بسعر الصرف الثابت 3.75 لأن PayPal لا يدعم الريال.
  coinPriceHalalas: 38,
  customMinCoins: 20,
  customMaxCoins: 100000,
};

// الريال مربوط بالدولار بسعر ثابت.

function createDefaultStore() {
  return {
    orders: {},
    capturedOrders: {},
    packages: DEFAULT_PACKAGES,
    pricingRules: DEFAULT_PRICING_RULES,
    grants: [],
    users: {},
    appConfig: { ...DEFAULT_APP_CONFIG },
    appearance: { ...DEFAULT_APPEARANCE },
    content: JSON.parse(JSON.stringify(DEFAULT_CONTENT)),
    purchaseRequests: {},
    shippingRequests: {},
    auditLog: [],
    notifications: [],
    admins: {},
  };
}

function loadStore() {
  try {
    if (!fs.existsSync(DATA_FILE_PATH)) {
      const initial = createDefaultStore();
      saveStore(initial);
      return initial;
    }
    const raw = fs.readFileSync(DATA_FILE_PATH, 'utf8');
    return normalizeStore(JSON.parse(raw));
  } catch (err) {
    console.error('Failed to load store file, initializing defaults:', err.message);
    return createDefaultStore();
  }
}

/** يكمل أي حقول ناقصة بالقيم الافتراضية ويحافظ على باقي البيانات (الإعلانات، المحادثات، ...). */
function normalizeStore(parsed) {
  const obj = (v) => (v && typeof v === 'object' && !Array.isArray(v) ? v : {});
  return {
      ...obj(parsed),
      listings: obj(parsed && parsed.listings),
      bids: obj(parsed && parsed.bids),
      chats: obj(parsed && parsed.chats),
      kyc: obj(parsed && parsed.kyc),
      follows: obj(parsed && parsed.follows),
      orders: parsed && typeof parsed.orders === 'object' ? parsed.orders : {},
      capturedOrders:
        parsed && typeof parsed.capturedOrders === 'object' ? parsed.capturedOrders : {},
      packages:
        parsed && typeof parsed.packages === 'object' && Object.keys(parsed.packages).length > 0
          ? parsed.packages
          : { ...DEFAULT_PACKAGES },
      pricingRules: {
        ...DEFAULT_PRICING_RULES,
        ...(parsed && typeof parsed.pricingRules === 'object' ? parsed.pricingRules : {}),
      },
      grants: Array.isArray(parsed && parsed.grants) ? parsed.grants : [],
      users: parsed && typeof parsed.users === 'object' && parsed.users ? parsed.users : {},
      appConfig: {
        ...DEFAULT_APP_CONFIG,
        ...(parsed && typeof parsed.appConfig === 'object' ? parsed.appConfig : {}),
      },
      purchaseRequests:
        parsed && typeof parsed.purchaseRequests === 'object' && parsed.purchaseRequests
          ? parsed.purchaseRequests
          : {},
      shippingRequests:
        parsed && typeof parsed.shippingRequests === 'object' && parsed.shippingRequests
          ? parsed.shippingRequests
          : {},
      auditLog: Array.isArray(parsed && parsed.auditLog) ? parsed.auditLog : [],
      appearance: {
        ...DEFAULT_APPEARANCE,
        ...(parsed && typeof parsed.appearance === 'object' ? parsed.appearance : {}),
      },
      content: {
        ...JSON.parse(JSON.stringify(DEFAULT_CONTENT)),
        ...(parsed && typeof parsed.content === 'object' ? parsed.content : {}),
      },
      notifications: Array.isArray(parsed && parsed.notifications) ? parsed.notifications : [],
      admins: parsed && typeof parsed.admins === 'object' && parsed.admins ? parsed.admins : {},
    };
}

function saveStore(data) {
  if (storage.usingDatabase()) {
    storage.scheduleSave(data);
    return;
  }
  const dir = path.dirname(DATA_FILE_PATH);
  fs.mkdirSync(dir, { recursive: true });
  const at = Date.now();
  const tmpPath = `${DATA_FILE_PATH}.${process.pid}.${at}.tmp`;
  const json = JSON.stringify(data, null, 2);
  fs.writeFileSync(tmpPath, json, 'utf8');
  fs.renameSync(tmpPath, DATA_FILE_PATH);
  storage.noteSave({ ms: Date.now() - at, bytes: Buffer.byteLength(json) });
}

const store = loadStore();
const control = createControl({ store, saveStore, events });

const app = express();
app.set('trust proxy', 1);
const monitor = createMonitor({ store, saveStore, control, events, verifyToken: (t) => verifyToken(t) });
app.use(monitor.watch);
app.use(helmet());

app.use(
  cors({
    origin(origin, callback) {
      if (!origin || ALLOWED_ORIGINS.length === 0 || ALLOWED_ORIGINS.includes('*')) {
        return callback(null, true);
      }
      if (ALLOWED_ORIGINS.includes(origin)) {
        return callback(null, true);
      }
      return callback(null, false);
    },
    methods: ['GET', 'POST', 'PUT', 'PATCH', 'OPTIONS'],
    allowedHeaders: ['Content-Type', 'Authorization', 'x-app-key', 'x-admin-key'],
  })
);

// رسائل الخطأ العربية تصل للمستخدم بالنص الذي كتبته الإدارة في «نصوص التطبيق».
app.use((req, res, next) => {
  const json = res.json.bind(res);
  res.json = (body) => {
    if (res.statusCode < 400 || !body || typeof body.error !== 'string') return json(body);
    res.locals.errorCode = body.code;
    return json({ ...body, error: control.translate(body.error) });
  };
  next();
});
app.use(monitor.gate);
app.use(express.json({ limit: '32kb' }));
app.use(guardIds);
// كل طلب مستخدم يعمل ببيئة دولته: أسعارها وحدودها ونصوصها وأقسامها. الزائر بالدولة التي اختارها.
app.use((req, res, next) => {
  if (/^\/api\/admin(\/|$)/i.test(req.path)) return next();
  const user = adminApi.sessionUser(req) || adminApi.screenOwner(req);
  const asked = String(req.query.country || '').toUpperCase();
  const cc = user ? user.country || 'SA' : /^[A-Z]{2}$/.test(asked) ? asked : '';
  return cc ? control.inCountry(cc, next) : next();
});
app.use(moneyGate({ wallet: () => adminApi.wallet, storage, userOf: (req) => adminApi.optionalUser(req), seconds: () => control.get('wallet.duplicateSeconds') }));

// ضغط ردود JSON الكبيرة (gzip) لتسريع التطبيقين على شبكات الجوال. بدون مكتبات إضافية.
app.use((req, res, next) => {
  if (!/\bgzip\b/i.test(String(req.headers['accept-encoding'] || ''))) return next();
  const sendJson = res.json.bind(res);
  res.json = (obj) => {
    if (res.headersSent || res.getHeader('Content-Encoding')) return sendJson(obj);
    let body;
    try {
      body = JSON.stringify(obj);
    } catch (_) {
      return sendJson(obj);
    }
    if (typeof body !== 'string' || body.length < 2048) return sendJson(obj);
    const gz = zlib.gzipSync(body, { level: 4 });
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    res.setHeader('Content-Encoding', 'gzip');
    res.vary('Accept-Encoding');
    res.setHeader('Content-Length', gz.length);
    return res.end(gz);
  };
  next();
});

/// الطلبات الموثّقة تُحسب لكل جلسة لا لكل عنوان IP: شبكات الجوال تشارك عنواناً واحداً بين مستخدمين كثيرين،
/// وتطبيق الإدارة يحدّث صفحاته دورياً، فالحد القديم (120 طلباً لكل IP) كان يوقف التطبيقين معاً.
function sessionKey(req) {
  const m = /^Bearer\s+(\S{20,})$/i.exec(String(req.headers.authorization || ''));
  return m ? 's:' + crypto.createHash('sha256').update(m[1]).digest('hex').slice(0, 32) : '';
}

const apiLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: (req) => {
    if (!sessionKey(req)) return 900;
    return req.path.startsWith('/admin/') ? 3000 : 1500;
  },
  keyGenerator: (req) => sessionKey(req) || `ip:${req.ip}`,
  standardHeaders: true,
  legacyHeaders: false,
  message: { error: 'Too many requests. Please try again later.', code: 'RATE_LIMITED' },
});

app.use('/api/', apiLimiter);

/**
 * وضع الصيانة يُفرض هنا لا في التطبيق فقط. يبقى متاحاً ما يحتاجه الخروج منه: الإعدادات والدخول والإدارة
 * والصور، والدفع حتى لا تضيع عملية بدأها المستخدم قبل الصيانة.
 */
const MAINTENANCE_OPEN = /^\/(config$|admin\/|auth\/|paypal\/|media\/|images\/|public\/|telemetry$)/;
app.use('/api/', (req, res, next) => {
  if (store.appConfig.maintenanceMode !== true || MAINTENANCE_OPEN.test(req.path)) return next();
  const user = adminApi.optionalUser(req);
  if (user && adminApi.moderatorPermissions(user).length) return next();
  return res.status(503).json({
    error: store.appConfig.maintenanceMessage || 'التطبيق تحت الصيانة الآن. نعود إليكم قريباً.',
    code: 'MAINTENANCE',
  });
});

// نسخ الإدارة المثبتة تعيد إرسال ما قرأته من ‎/api/config‎ كاملاً: القيم المحسوبة للتحديث ليست تعديلاً من المشرف.
app.put('/api/admin/app-config', (req, res, next) => {
  const b = req.body;
  if (b && typeof b === 'object') {
    const shown = releases.applyTo(store.appConfig, getBaseUrl(req));
    for (const k of ['latestBuild', 'minBuild', 'updateUrl']) if (b[k] !== undefined && b[k] === shown[k]) delete b[k];
  }
  next();
});

// واجهات الإدارة وطلبات المستخدمين (admin.js). الدوال المستخدمة معرّفة لاحقاً في هذا الملف.
const adminApi = registerAdminAndRequestRoutes(app, {
  store,
  saveStore,
  signToken,
  verifyToken,
  requireAppKey,
  isConfigured,
  smsProvider,
  paypalMode: paypalModeNow,
  keys,
  storage,
  control,
  normalizePhone,
  userIdForPhone,
  monitor,
});
control.register(app, adminApi);
registerCountryRoutes(app, { store, saveStore, adminApi, rules: adminApi.countries, control });
registerSoundRoutes(app, { store, saveStore, adminApi, sounds: adminApi.sounds, control });
adminApi.push.register(app, { requireAppKey, requireUser: adminApi.requireUser, requirePerm: adminApi.requirePerm, audit: adminApi.audit, inScope: adminApi.inScope, forbidden: adminApi.forbidden });
const themes = registerThemeRoutes(app, { store, saveStore, adminApi, events, countryNow });
appearanceSchema.setPresets(themes.options);
const marketplace = registerMarketplaceRoutes(app, {
  store,
  saveStore,
  requireAppKey,
  adminApi,
  control,
  events,
  kycSecret: () => SESSION_SECRET,
});
const githubFiles = createGithubFiles({ keys });
const releases = createReleases({ store, saveStore, control, keys, files: githubFiles, baseOf: getBaseUrl, notify: adminApi.notify, events });
releases.register(app);
const ops = registerOpsRoutes(app, { store, saveStore, requireAppKey, adminApi, control, releases });
registerDashboardRoutes(app, { store, adminApi, control });
// الصور والفيديو والصوت الجديدة تُحفظ في التخزين السحابي متى ضُبطت مفاتيحه.
storage.setObjectStore(createCloudProvider({ get: (id) => keys().get(id) }));
const badges = registerBadgeRoutes(app, { store, saveStore, requireAppKey, adminApi, isVerified: marketplace.isVerified });
const extras = registerExtraRoutes(app, { store, saveStore, requireAppKey, adminApi, control });
const partners = registerPartnerRoutes(app, { store, saveStore, requireAppKey, adminApi, control });
adminApi.business.register(app, {
  ...adminApi, requireAppKey, phoneFor: adminAccess.phoneFor, geo: adminAccess.geo, normalizePhone, userIdForPhone, publicListing: marketplace.publicListing, photoUrl: (u) => partners.PRIVATE_MEDIA.test(u),
});
const ids = registerIdRoutes(app, { store, saveStore, requireAppKey, adminApi, control });
registerCommentRoutes(app, { store, saveStore, requireAppKey, adminApi, isVerified: marketplace.isVerified, badges, control });
// روابط السير الذاتية تُفتح في متصفح الجوال بلا ترويسة دخول، فتُوقّع لمدة قصيرة لمن يحق له رؤيتها.
const MEDIA_LINK_MS = 2 * 60 * 60 * 1000;
const mediaSig = (id, ownerId, exp) => crypto.createHmac('sha256', SESSION_SECRET).update(`media|${id}|${ownerId}|${exp}`).digest('base64url');
const mediaLinks = {
  sign(url, ownerId) {
    const m = /^https:\/\/[^/\s]+\/api\/media\/([a-f0-9]{32})$/.exec(String(url || ''));
    if (!m || !ownerId) return url;
    const exp = Date.now() + MEDIA_LINK_MS;
    return `${url}?exp=${exp}&sig=${mediaSig(m[1], ownerId, exp)}`;
  },
  /** ownerId: مالك الملف الفعلي من التخزين. */
  valid(id, ownerId, query) {
    const exp = Number(query && query.exp);
    const sig = query && query.sig;
    return typeof sig === 'string' && sig !== '' && exp > Date.now() && safeEqual(sig, mediaSig(id, ownerId, exp));
  },
};
registerJobRoutes(app, { store, saveStore, requireAppKey, adminApi, isVerified: marketplace.isVerified, control, mediaLinks, storage });
registerMessageRoutes(app, { store, saveStore, adminApi, control });
registerBlockRoutes(app, { store, saveStore, requireAppKey, adminApi, control });
registerSharePages(app, { store, control });
const maps = registerMapRoutes(app, { store, saveStore, requireAppKey, keys, adminApi, control });
const adminV3 = registerAdminV3Routes(app, { store, saveStore, requireAppKey, adminApi, storage, keys, control, files: githubFiles });
const adminWeb = registerAdminWeb(app, { files: githubFiles, open: adminApi.guard.webOpen });
const adminRelease = createAdminRelease({ control, files: githubFiles });
adminRelease.register(app);
adminApi.guard.useRelease(adminRelease);
// تغيير رقم جوال مستخدم من الإدارة (حساس: صلاحية خاصة وتأكيد كلمة المرور). المعرّف لا يتغير.
app.patch('/api/admin/users/:userId/phone', adminApi.requirePerm('users.phoneEdit'), adminApi.requireReauth, (req, res) => {
  const user = own(store.users, String(req.params.userId || '').slice(0, 64));
  if (!user) return res.status(404).json({ error: 'المستخدم غير موجود.', code: 'NOT_FOUND' });
  const deny = adminApi.canManage(req.admin, user);
  if (deny) return adminApi.forbidden(res, deny);
  const normalized = normalizePhone(req.body && req.body.phone, req.body && req.body.country);
  if (!normalized) return res.status(400).json({ error: 'رقم الجوال غير صحيح.', code: 'INVALID_PHONE' });
  const { e164, country } = normalized;
  if (!adminApi.inScope(req.admin, { country })) return adminApi.forbidden(res, 'حسابك مخصص لدول محددة، وهذا الرقم من دولة أخرى.');
  if (user.phone === e164) return res.status(400).json({ error: 'هذا هو رقمه الحالي.', code: 'SAME_PHONE' });
  const other = store.users[userIdForPhone(e164)];
  if (other && other.userId !== user.userId && other.verifiedAt) {
    return res.status(409).json({ error: 'الرقم مستخدم في حساب آخر.', code: 'PHONE_IN_USE' });
  }
  store.phoneIndex = store.phoneIndex && typeof store.phoneIndex === 'object' ? store.phoneIndex : {};
  if (user.phone) delete store.phoneIndex[user.phone];
  store.phoneIndex[e164] = user.userId;
  const old = user.phone;
  user.phone = e164;
  user.country = country;
  user.phoneChangedAt = new Date().toISOString();
  // الرقم قد يكون انتقل لشخص آخر، فتنتهي الجلسات القديمة كلها.
  adminApi.endSessions(user);
  adminApi.audit(req, 'user.phone', { userId: user.userId, from: old ? `…${String(old).slice(-4)}` : '', to: `…${e164.slice(-4)}` });
  saveStore(store);
  res.json({ ok: true, phone: e164, country });
});
const paymentRoutes = registerPaymentRoutes(app, { store, saveStore, control, events, requireAppKey, adminApi, priceOf, support: ops.support });

// التنقل بين حسابات التجربة: لصاحبها الذي فعّلته الإدارة فقط، وبجلسة قائمة.
app.post('/api/test/switch', requireAppKey, adminApi.requireUser, (req, res) => {
  const to = adminApi.tests.target(req.user, String((req.body && req.body.role) || ''));
  if (!to) return res.status(403).json({ error: 'هذا الحساب غير مفعّل للتجربة.', code: 'FORBIDDEN' });
  saveStore(store);
  const payload = verifyToken(String(req.headers.authorization || '').replace(/^Bearer /, ''));
  return res.json({ ok: true, verified: true, phone: to.phone || '', country: to.country || 'SA', userId: to.userId, token: renewedToken(to, payload), name: to.name || '', hasPassword: true, mustChangePassword: false });
});

registerAccountRoutes(app, { store, saveStore, adminApi, control, hashPassword, normalizePhone, userIdForPhone, validNewPassword });
const cloudOps = createCloudOps({ store, storage, applyLoadedStore: (d) => applyLoadedStore(d), saveStore: (s) => saveStore(s), keys: () => keys() });
monitor.register(app, {
  adminApi,
  requireAppKey,
  saves: storage.saveStats,
  database: storage.health,
  caches: [
    { id: 'release', label: 'إصدارات تطبيق المستخدمين', state: () => ({ at: releases.checkedAt() ? new Date(releases.checkedAt()).toISOString() : null, info: releases.latest() ? `النسخة ${releases.latest().build}` : '', error: releases.error() }), refresh: releases.refresh },
    { id: 'adminRelease', label: 'إصدار تطبيق الإدارة', state: () => ({ at: adminRelease.state().checkedAt, info: adminRelease.state().build ? `النسخة ${adminRelease.state().build}` : '', error: adminRelease.state().error }), refresh: adminRelease.refresh },
    { id: 'adminWeb', label: 'صفحة الإدارة في المتصفح', state: adminWeb.state, refresh: adminWeb.refresh },
  ],
  services: () => {
    const b = cloudOps.backups.last();
    const plan = cloudOps.backups.plan();
    const cloud = Boolean(storage.objectStore());
    return [
      { id: 'db', label: 'قاعدة البيانات', ok: storage.usingDatabase(), note: storage.usingDatabase() ? '' : 'البيانات في ملف مؤقت يضيع مع إعادة التشغيل' },
      { id: 'files', label: 'تخزين الملفات السحابي', ok: cloud, note: cloud ? '' : 'مفاتيحه غير مضبوطة' },
      { id: 'backup', label: 'النسخ الاحتياطي', ok: cloud && !b.error && plan.enabled, at: b.at || null, note: !cloud ? 'يحتاج التخزين السحابي' : !plan.enabled ? 'النسخ الدوري متوقف' : b.error ? 'فشلت آخر نسخة' : b.at ? '' : 'لم تُؤخذ نسخة بعد' },
      { id: 'sms', label: 'رسائل رمز التحقق', ok: !['none', 'dev'].includes(smsProvider()), note: smsProvider() === 'dev' ? 'وضع تجريبي' : '' },
      { id: 'paypal', label: 'الدفع عبر PayPal', ok: isConfigured(), note: isConfigured() && paypalModeNow() !== 'live' ? 'وضع تجريبي' : '' },
      { id: 'push', label: 'إشعارات الجوال', ok: adminApi.push.publicConfig().active, note: '' },
    ];
  },
});
const database = createDatabase({ store, saveStore, storage, control, wallet: adminApi.wallet, access: adminAccess, keys: { get: (id) => keys().get(id) }, events });
registerDatabaseRoutes(app, { store, saveStore, storage, adminApi, database, keys: { get: (id) => keys().get(id) }, maskPhone: adminAccess.maskPhone });
registerCloudRoutes(app, { store, saveStore: (d) => saveStore(d), storage, adminApi, ops: cloudOps });
// بعد نجاح اختبار التخزين من صفحة المفاتيح: تبدأ نقل الصور القديمة تلقائياً.
events.on('storage.ready', () => cloudOps.startMigration());
registerSocialRoutes(app, {
  isReceipt: (id) => paymentRoutes.ownsReceipt(id),
  badges,
  extras,
  ids,
  store,
  saveStore,
  requireAppKey,
  adminApi,
  control,
  mediaLinks,
  storage,
  isVerified: marketplace.isVerified,
});

function safeEqual(provided, expected) {
  if (!expected) return true;
  if (typeof provided !== 'string' || provided.length === 0) return false;
  const a = Buffer.from(provided, 'utf8');
  const b = Buffer.from(expected, 'utf8');
  if (a.length !== b.length) return false;
  return crypto.timingSafeEqual(a, b);
}

function requireAppKey(req, res, next) {
  if (!APP_API_KEY) return next();
  const key = req.headers['x-app-key'];
  if (!safeEqual(String(key || ''), APP_API_KEY)) {
    return res.status(401).json({ error: 'Unauthorized app request.', code: 'UNAUTHORIZED' });
  }
  return next();
}

function isConfigured() {
  return Boolean(paypalClientId() && paypalClientSecret());
}

function getBaseUrl(req) {
  const publicBase = keys().get('server.publicBaseUrl');
  if (publicBase) {
    return publicBase.replace(/\/+$/, '');
  }
  const proto = req.headers['x-forwarded-proto'] || req.protocol || 'http';
  return `${proto}://${req.get('host')}`;
}

function sanitizeAmount(value) {
  const num = Number(value);
  if (!Number.isFinite(num) || num <= 0 || num > 100000) return null;
  return num.toFixed(2);
}

function sanitizePositiveInt(value, min = 0, max = 1000000) {
  const num = Number(value);
  if (!Number.isInteger(num) || num < min || num > max) return null;
  return num;
}

function sanitizeUserId(value) {
  const raw = String(value || '').trim();
  if (!raw) return 'anonymous';
  // النقاط مسموحة لأن التطبيق يرسل معرفات بصيغة 10.24.x.y
  return raw.replace(/[^a-zA-Z0-9_.-]/g, '').slice(0, 64) || 'anonymous';
}

const PAYPAL_TIMEOUT_MS = Number(process.env.PAYPAL_TIMEOUT_MS) || 15000;

class HttpError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

async function timedFetch(url, options, service = 'PAYPAL') {
  try {
    return await fetch(url, { ...options, signal: AbortSignal.timeout(PAYPAL_TIMEOUT_MS) });
  } catch (err) {
    if (err && (err.name === 'TimeoutError' || err.name === 'AbortError')) {
      throw new HttpError(504, `${service}_TIMEOUT`, `${service} did not respond in time.`);
    }
    throw new HttpError(502, `${service}_UNREACHABLE`, `Unable to reach ${service}.`);
  }
}

const paypalFetch = (url, options) => timedFetch(url, options, 'PAYPAL');

async function readJsonSafe(res) {
  try {
    return await res.json();
  } catch (_) {
    return {};
  }
}

function sendError(res, err, fallbackMessage) {
  if (err instanceof HttpError) {
    return res.status(err.status).json({ error: err.message, code: err.code });
  }
  console.error(fallbackMessage, err && err.message);
  return res.status(500).json({ error: fallbackMessage, code: 'INTERNAL_ERROR' });
}

function parseCustomId(customId) {
  if (typeof customId !== 'string') return { coins: 0, userId: 'anonymous' };
  const parts = customId.split('|');
  let coins = 0;
  let userId = 'anonymous';
  for (const part of parts) {
    if (part.startsWith('coins_')) {
      const parsed = Number(part.slice(6));
      if (Number.isInteger(parsed) && parsed > 0) coins = parsed;
    } else if (part.startsWith('user_')) {
      userId = sanitizeUserId(part.slice(5));
    }
  }
  return { coins, userId };
}

let cachedToken = null;
let cachedTokenExpiresAt = 0;

let cachedTokenFor = '';
async function getAccessToken() {
  // المفاتيح قد تتغير من صفحة المفاتيح: التوكن المخزن صالح لنفس المفاتيح والوضع فقط.
  const credKey = crypto
    .createHash('sha256')
    .update(`${paypalModeNow()}|${paypalClientId()}|${paypalClientSecret()}`)
    .digest('hex');
  if (cachedToken && cachedTokenFor === credKey && Date.now() < cachedTokenExpiresAt) {
    return cachedToken;
  }
  const auth = Buffer.from(`${paypalClientId()}:${paypalClientSecret()}`).toString('base64');
  const res = await paypalFetch(`${paypalBaseUrl()}/v1/oauth2/token`, {
    method: 'POST',
    headers: {
      Authorization: `Basic ${auth}`,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: 'grant_type=client_credentials',
  });
  if (!res.ok) {
    throw new HttpError(502, 'PAYPAL_AUTH_FAILED', 'PayPal authentication failed.');
  }
  const data = await readJsonSafe(res);
  if (!data.access_token) {
    throw new HttpError(502, 'PAYPAL_AUTH_FAILED', 'PayPal authentication failed.');
  }
  cachedToken = data.access_token;
  cachedTokenFor = credKey;
  // نجدد التوكن قبل انتهائه بدقيقة
  const ttl = Number(data.expires_in) > 120 ? Number(data.expires_in) - 60 : 60;
  cachedTokenExpiresAt = Date.now() + ttl * 1000;
  return cachedToken;
}

async function verifyWebhookSignature(headers, body) {
  if (!paypalWebhookId() || !isConfigured()) {
    return false;
  }
  const transmissionId = headers['paypal-transmission-id'];
  const transmissionTime = headers['paypal-transmission-time'];
  const transmissionSig = headers['paypal-transmission-sig'];
  const certUrl = headers['paypal-cert-url'];
  const authAlgo = headers['paypal-auth-algo'];

  if (!transmissionId || !transmissionTime || !transmissionSig || !certUrl || !authAlgo) {
    return false;
  }

  const token = await getAccessToken();
  const verifyRes = await paypalFetch(`${paypalBaseUrl()}/v1/notifications/verify-webhook-signature`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      auth_algo: authAlgo,
      cert_url: certUrl,
      transmission_id: transmissionId,
      transmission_sig: transmissionSig,
      transmission_time: transmissionTime,
      webhook_id: paypalWebhookId(),
      webhook_event: body,
    }),
  });

  if (!verifyRes.ok) {
    return false;
  }
  const verifyData = await readJsonSafe(verifyRes);
  return verifyData.verification_status === 'SUCCESS';
}

function recordGrant(entry) {
  // لكل دفعة إضافة واحدة وسحب واحد، مهما تكرر الإشعار من PayPal.
  adminApi.wallet.add({ key: `${entry.type}:${entry.orderId}`, ...entry });
}

app.get('/health', (req, res) => {
  res.json({
    ok: true,
    mode: paypalModeNow(),
    paypalConfigured: isConfigured(),
    webhookConfigured: Boolean(paypalWebhookId()),
    appKeyRequired: Boolean(APP_API_KEY),
    smsProvider: smsProvider(),
    storage: storage.usingDatabase() ? 'postgres' : 'file',
    mediaStorage: storage.objectStore() ? 'cloud' : 'database',
    releaseFiles: githubFiles.source(),
    time: new Date().toISOString(),
  });
});

const publicConfig = () => ({
    ok: true,
    packages: store.packages,
    pricingRules: settingsOf(store, 'pricingRules'),
    appConfig: settingsOf(store, 'appConfig'),
    appearance: store.appearance,
    themes: themes.publicConfig(),
    push: adminApi.push.publicConfig(),
    sounds: adminApi.sounds.publicConfig(),
    content: { ...pageOf(store, 'content'), ui: pageOf(store, 'ui') },
    messages: publicMessages(store),
    ...adminV3.publicConfig(),
    control: control.publicControl(),
});
app.get('/api/config', requireAppKey, (req, res) => {
  // الدولة من رقم جوال صاحب الجلسة، وللزائر ما اختاره في التطبيق.
  const user = adminApi.sessionUser(req);
  const cc = user ? user.country || 'SA' : /^[A-Za-z]{2}$/.test(String(req.query.country || '')) ? req.query.country : 'SA';
  const { countries } = adminApi;
  const mod = Boolean(user && adminApi.moderatorOf(user));
  const own = control.inCountry(cc, () => (mod ? publicConfig() : countries.applyTo(publicConfig(), cc, user)));
  const choices = countries.choicesOf(user);
  const asked = countries.viewOf(req, user, choices);
  const view = asked === ALL_COUNTRIES || asked === cc ? '' : asked;
  // دولة يتصفحها من يرى أكثر من دولة: شكلها وأقسامها ونصوصها. الأسعار والنغمة تبقى لدولته لأن عملياته تُحسب بها.
  const there = view ? control.inCountry(view, () => countries.applyTo(publicConfig(), view, { ...user, country: view })) : null;
  const c = there ? { ...there, packages: own.packages, pricingRules: own.pricingRules, push: own.push, themes: countries.wearTheme(there.themes, view) } : own;
  // المشرف يبدأ بدولته، وغيره بكل ما يراه.
  const viewing = { choices, view: asked || (mod ? cc : ALL_COUNTRIES) };
  res.json({ ...c, ...(own.country ? { country: own.country } : {}), viewing, appConfig: releases.applyTo(c.appConfig, getBaseUrl(req)), launcher: launcherFor(store.branding || {}, user) });
});

// المعاينة الحقيقية في الإدارة: الإعدادات نفسها التي تصل للتطبيق، وإعلانات منشورة كما يراها الزائر.
app.get(
  '/api/admin/preview',
  adminApi.requirePerm(...appearanceSchema.STUDIO_PERMS, 'countries.design', 'content.edit', 'categories.edit', 'themes.manage', 'layout.edit', 'texts.edit', 'options.edit', 'tiles.edit', 'ads.boards', 'fields.edit'),
  (req, res) => {
    const { env } = req.admin;
    res.json({ ...(env ? adminApi.countries.applyTo(publicConfig(), env) : publicConfig()), listings: marketplace.guestListings(12, env) });
  },
);

// نسخ الإدارة المثبتة ترسل الأسعار والباقات مع كل حفظ للإعدادات، فتُفحص صلاحيتها عند تغيّرها فقط.
app.put('/api/admin/config', adminApi.requirePerm('pricing.edit', 'packages.edit', 'settings.edit'), (req, res) => {
  try {
    const body = req.body || {};
    // يُفحص كل شيء قبل أي كتابة: إما يُحفظ الطلب كاملاً أو لا يُحفظ منه شيء.
    let nextPackages = store.packages;
    let nextRules = store.pricingRules;

    if (body.packages !== undefined) {
      if (typeof body.packages !== 'object' || body.packages === null || Array.isArray(body.packages)) {
        return res.status(400).json({ error: 'packages must be an object keyed by coin amount.', code: 'INVALID_CONFIG' });
      }
      nextPackages = {};
      for (const [key, pkg] of Object.entries(body.packages)) {
        const coins = sanitizePositiveInt(pkg && pkg.coins !== undefined ? pkg.coins : key, 1, 1000000);
        const amount = sanitizeAmount(pkg && pkg.amount);
        const currency = String((pkg && pkg.currency) || 'USD').toUpperCase();
        if (!coins || !amount || currency !== 'USD') {
          return res.status(400).json({
            error: `Invalid package definition for key "${key}". Currency must be USD.`,
            code: 'INVALID_CONFIG',
          });
        }
        nextPackages[coins] = { coins, amount, currency: 'USD' };
      }
      if (Object.keys(nextPackages).length === 0) {
        return res.status(400).json({ error: 'At least one coin package is required.', code: 'INVALID_CONFIG' });
      }
    }

    if (body.pricingRules !== undefined) {
      if (typeof body.pricingRules !== 'object' || body.pricingRules === null || Array.isArray(body.pricingRules)) {
        return res.status(400).json({ error: 'pricingRules must be an object.', code: 'INVALID_CONFIG' });
      }
      nextRules = { ...store.pricingRules };
      for (const def of DEFS) {
        if (!def.key.startsWith('pricingRules.')) continue;
        const field = def.key.slice('pricingRules.'.length);
        const raw = body.pricingRules[field];
        if (raw === undefined || raw === store.pricingRules[field]) continue;
        // الإدارة القديمة قد ترسل الرقم نصاً؛ الفارغ وnull يُرفضان ولا يصيران صفراً.
        const v = validate(def, typeof raw === 'string' && /^\d+$/.test(raw.trim()) ? Number(raw) : raw);
        if (v.error) return res.status(400).json({ error: v.error, code: 'INVALID_CONFIG', key: field });
        nextRules[field] = v.value;
      }
      for (const [low, high, error] of ORDERED) {
        if (!low.startsWith('pricingRules.')) continue;
        if (nextRules[low.slice(13)] > nextRules[high.slice(13)]) return res.status(400).json({ error, code: 'INVALID_CONFIG' });
      }
    }

    // بالقيمة لا بالشكل: 5 و5.00 سعر واحد، والحقل غير المخزن يساوي افتراضيه.
    const priceList = (all) => JSON.stringify(Object.values(all).map((p) => [Number(p.coins), Number(p.amount)]).sort((a, b) => a[0] - b[0]));
    const packagesChanged = priceList(nextPackages) !== priceList(store.packages);
    const current = { ...DEFAULT_PRICING_RULES, ...store.pricingRules };
    const rules = Object.keys(nextRules).filter((k) => nextRules[k] !== current[k]);
    if (packagesChanged || rules.length) {
      if (rules.length && !adminApi.hasPerm(req.admin, 'pricing.edit')) return adminApi.forbidden(res, 'لا تملك صلاحية تعديل الأسعار والرسوم.');
      if (packagesChanged && !adminApi.hasPerm(req.admin, 'packages.edit')) return adminApi.forbidden(res, 'لا تملك صلاحية تعديل باقات الشحن.');
      if (!adminApi.reauthOk(req)) return adminApi.requireReauth(req, res);
      const before = control.snapshot();
      store.packages = nextPackages;
      store.pricingRules = nextRules;
      control.recordDiff(req, before);
      adminApi.audit(req, 'pricing.update', {
        ...Object.fromEntries(rules.map((k) => [k, nextRules[k]])),
        ...(packagesChanged ? { packages: Object.values(nextPackages).map((p) => `${p.coins}=${p.amount}`) } : {}),
      });
      saveStore(store);
    }

    return res.json({
      ok: true,
      packages: store.packages,
      pricingRules: store.pricingRules,
    });
  } catch (err) {
    console.error('Error updating config:', err.message);
    return res.status(500).json({ error: 'Failed to update configuration.' });
  }
});

/** سعر باقة، أو عدد يكتبه المستخدم بالسعر الموحد: { coins, amount, currency, sar } أو { error, code }. */
function priceOf(coins, custom) {
  const p = own(store.packages, coins);
  if (p) return { ...p, sar: Number(p.sar || Number(p.amount) * control.get('payments.sarPerUsd')) };
  if (!custom) return { error: 'Invalid coin package.', code: 'INVALID_PACKAGE', allowedPackages: Object.keys(store.packages).map(Number) };
  const r = store.pricingRules || {};
  const halalas = Number(r.coinPriceHalalas) || 0;
  const min = Number(r.customMinCoins) || 1;
  const max = Number(r.customMaxCoins) || 100000;
  if (!halalas) return { error: 'Custom amounts are disabled.', code: 'FEATURE_DISABLED' };
  if (!Number.isInteger(coins) || coins < min || coins > max) return { error: `Coins must be ${min}–${max}.`, code: 'INVALID_PACKAGE', min, max };
  const sar = (coins * halalas) / 100;
  return { coins, amount: Math.max(0.01, sar / control.get('payments.sarPerUsd')).toFixed(2), currency: 'USD', sar: Number(sar.toFixed(2)) };
}

app.post('/api/paypal/create-order', requireAppKey, async (req, res) => {
  try {
    if (!isConfigured()) {
      return res.status(503).json({
        error: 'PayPal credentials are not configured on the server.',
        code: 'PAYPAL_NOT_CONFIGURED',
      });
    }

    // الإيقاف يمنع بدء دفع جديد فقط؛ التأكيد وإشعارات PayPal تبقى حتى لا تضيع عملية بدأت.
    if (store.appConfig.enablePayPal === false) {
      return res.status(403).json({ error: 'الشحن متوقف مؤقتاً.', code: 'FEATURE_DISABLED' });
    }

    const pkg = priceOf(Number(req.body && req.body.coins), Boolean(req.body && req.body.custom === true));
    if (pkg.error) return res.status(400).json(pkg);
    const session = adminApi.optionalUser(req);
    if (!control.inCountry((session && session.country) || 'SA', () => methodsFor(control, 'coins').some((m) => m.kind === 'paypal'))) {
      return res.status(403).json({ error: 'الدفع بالبطاقة غير متاح في دولتك الآن.', code: 'FEATURE_DISABLED' });
    }

    const userId = sanitizeUserId(req.body && req.body.userId);
    if (own(store.users, userId) && own(store.users, userId).banned) {
      return res.status(403).json({ error: 'This account is suspended.', code: 'USER_BANNED' });
    }
    const customId = `coins_${pkg.coins}|user_${userId}`;
    // PayPal لا يدعم الريال كعملة دفع، فالمبلغ يُحصّل بالدولار ويظهر سعره بالريال في اسم المنتج.
    const sarPrice = pkg.sar.toFixed(2);

    const token = await getAccessToken();
    const baseUrl = getBaseUrl(req);
    const cardFirst = store.appConfig.paypalCardFirst !== false;
    // دولة صفحة الدفع من رقم جوال صاحب الجلسة، والزائر على السعودية.
    const signed = session && session.userId === userId ? session : null;
    const country = (signed && signed.country) || 'SA';
    const context = {
      brand_name: 'حراج السعودية',
      locale: (localeOf(country) || 'ar_SA').replace('_', '-'),
      user_action: 'PAY_NOW',
      shipping_preference: 'NO_SHIPPING',
      return_url: `${baseUrl}/paypal/return`,
      cancel_url: `${baseUrl}/paypal/cancel`,
    };
    const createOrder = (payer) => paypalFetch(`${paypalBaseUrl()}/v2/checkout/orders`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        intent: 'CAPTURE',
        purchase_units: [
          {
            custom_id: customId,
            description: `شحن ${pkg.coins} عملة في تطبيق حراج السعودية (${sarPrice} ر.س)`,
            amount: {
              currency_code: 'USD',
              value: pkg.amount,
              breakdown: { item_total: { currency_code: 'USD', value: pkg.amount } },
            },
            items: [
              {
                name: `${pkg.coins} عملة ذهبية — ${sarPrice} ر.س`,
                quantity: '1',
                category: 'DIGITAL_GOODS',
                unit_amount: { currency_code: 'USD', value: pkg.amount },
              },
            ],
          },
        ],
        // البطاقة أولاً: الطلب لصفحة البطاقة في الخادم (paypal_card_page.js)، وإلا فلصفحة PayPal المعتادة.
        ...(cardFirst
          ? { payer: Object.keys(payer).length ? payer : undefined, application_context: { ...context, landing_page: 'BILLING' } }
          : { payment_source: { paypal: { ...payer, experience_context: { ...context, landing_page: 'NO_PREFERENCE' } } } }),
      }),
    });
    // تعبئة بيانات المشتري من حسابه: لصاحب الجلسة نفسه فقط، لأن userId في الطلب يكتبه المرسل.
    const buyer = store.appConfig.paypalPrefill === false ? null : signed;
    const mine = Boolean(buyer);
    if (mine && (await locatePayer(buyer, req.body && req.body.location, maps.reverse))) saveStore(store);
    const payer = mine ? payerOf(buyer) : {};
    let orderRes = await createOrder(payer);
    // بيان لا يقبله PayPal لا يوقف الدفع: يُعاد الطلب بلا تعبئة.
    if ((orderRes.status === 400 || orderRes.status === 422) && Object.keys(payer).length) orderRes = await createOrder({});

    const data = await readJsonSafe(orderRes);
    if (!orderRes.ok) {
      console.error('PayPal create-order rejected with status:', orderRes.status);
      return res.status(502).json({
        error: 'Failed to create PayPal order.',
        code: 'PAYPAL_CREATE_FAILED',
      });
    }

    const approveLink = Array.isArray(data.links)
      ? data.links.find((l) => l.rel === 'payer-action') || data.links.find((l) => l.rel === 'approve')
      : null;

    if (!approveLink || !approveLink.href) {
      return res.status(502).json({
        error: 'PayPal did not return an approval URL.',
        code: 'PAYPAL_CREATE_FAILED',
      });
    }

    store.orders[data.id] = {
      orderId: data.id,
      userId,
      coins: pkg.coins,
      amount: pkg.amount,
      currency: 'USD',
      customId,
      status: 'CREATED',
      country,
      approveUrl: approveLink.href,
      createdAt: new Date().toISOString(),
    };
    saveStore(store);

    return res.json({
      orderId: data.id,
      approveUrl: cardFirst ? `${baseUrl}/paypal/card?token=${encodeURIComponent(data.id)}` : approveLink.href,
      coins: pkg.coins,
      amount: pkg.amount,
      currency: 'USD',
      sar: Number(sarPrice),
      userId,
    });
  } catch (err) {
    return sendError(res, err, 'Unable to create payment order.');
  }
});

/**
 * يؤكد طلب PayPal (Capture) ويضيف العملات مرة واحدة فقط. يُستدعى من التطبيق، ومن صفحة العودة
 * بعد الدفع مباشرة، ومن إشعار PayPal (Webhook)، فتظهر العملات تلقائياً دون ضغط أي زر.
 */
// أسباب رفض الدفع بالعربي (من رد PayPal أو رمز رد البنك على البطاقة).
const DECLINE_ISSUES = {
  INSTRUMENT_DECLINED: 'رفض البنك البطاقة. تأكد من صحة بياناتها ورصيدها أو استخدم بطاقة أخرى.',
  CARD_EXPIRED: 'البطاقة منتهية الصلاحية. استخدم بطاقة أخرى.',
  TRANSACTION_REFUSED: 'رُفضت العملية من PayPal. جرّب بطاقة أخرى.',
  PAYER_CANNOT_PAY: 'تعذّر الدفع بهذه البطاقة أو الحساب. جرّب وسيلة أخرى.',
  PAYER_ACCOUNT_RESTRICTED: 'حساب PayPal المستخدم مقيد. جرّب بطاقة أخرى.',
  MAX_NUMBER_OF_PAYMENT_ATTEMPTS_EXCEEDED: 'تجاوزت عدد محاولات الدفع المسموحة. حاول لاحقاً.',
  DUPLICATE_INVOICE_ID: 'هذه العملية مكررة.',
};
const DECLINE_CODES = {
  5120: 'رصيد البطاقة غير كافٍ لإتمام العملية.',
  5400: 'البطاقة منتهية الصلاحية.',
  5110: 'رمز التحقق (CVV) غير صحيح.',
  '00N7': 'رمز التحقق (CVV) غير صحيح.',
  1330: 'رقم البطاقة غير صحيح.',
  5180: 'البطاقة غير صالحة أو غير مفعّلة للشراء عبر الإنترنت.',
  5650: 'البنك يطلب تحققاً إضافياً للبطاقة. أعد المحاولة وأكمل التحقق.',
  9500: 'رفض البنك العملية للاشتباه بها. تواصل مع البنك.',
  9520: 'البطاقة مُبلّغ عن فقدانها أو سرقتها.',
  '0500': 'رفض البنك العملية. تواصل مع البنك أو جرّب بطاقة أخرى.',
  5100: 'رفض البنك العملية. تواصل مع البنك أو جرّب بطاقة أخرى.',
};
function declineReasonOf(captureObj) {
  const pr = (captureObj && captureObj.processor_response) || {};
  if (pr.cvv_code === 'N') return DECLINE_CODES['00N7'];
  return DECLINE_CODES[String(pr.response_code || '')] || 'رفض البنك عملية الدفع. تأكد من بيانات البطاقة ورصيدها أو جرّب بطاقة أخرى.';
}
function markOrderFailed(orderId, status, reason) {
  if (own(store.orders, orderId)) {
    store.orders[orderId].status = status;
    store.orders[orderId].failReason = reason;
    store.orders[orderId].updatedAt = new Date().toISOString();
    saveStore(store);
  }
}

const capturesInFlight = new Map();
function captureAndCredit(orderId) {
  // طلبان متزامنان لنفس الطلب (صفحة العودة والتطبيق معاً) يشتركان في نفس العملية.
  if (capturesInFlight.has(orderId)) return capturesInFlight.get(orderId);
  const p = captureAndCreditOnce(orderId).finally(() => capturesInFlight.delete(orderId));
  capturesInFlight.set(orderId, p);
  return p;
}

async function captureAndCreditOnce(orderId) {
  const reply = (status, body) => ({ status, body });
  if (own(store.capturedOrders, orderId)) {
    const existing = own(store.capturedOrders, orderId);
    return reply(409, {
      error: 'Order already captured and credited.',
      code: 'ALREADY_CAPTURED',
      alreadyCaptured: true,
      orderId,
      coins: existing.coins,
      userId: existing.userId,
    });
  }

  const orderMeta = own(store.orders, orderId) || null;

  const token = await getAccessToken();
  const captureRes = await paypalFetch(
    `${paypalBaseUrl()}/v2/checkout/orders/${encodeURIComponent(orderId)}/capture`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
    }
  );

  const data = await readJsonSafe(captureRes);
  if (!captureRes.ok) {
    console.error('PayPal capture-order rejected with status:', captureRes.status);
    const issue =
      Array.isArray(data.details) && data.details[0] && data.details[0].issue
        ? String(data.details[0].issue)
        : '';
    if (issue === 'ORDER_NOT_APPROVED' || issue === 'PAYER_ACTION_REQUIRED') {
      return reply(400, {
        error: 'The buyer has not approved this payment yet.',
        code: 'ORDER_NOT_APPROVED',
      });
    }
    if (issue === 'ORDER_ALREADY_CAPTURED') {
      return reply(409, {
        error: 'Order already captured.',
        code: 'ALREADY_CAPTURED',
        alreadyCaptured: true,
      });
    }
    if (DECLINE_ISSUES[issue]) {
      markOrderFailed(orderId, 'DECLINED', DECLINE_ISSUES[issue]);
      return reply(402, { error: DECLINE_ISSUES[issue], code: 'PAYMENT_DECLINED', reason: DECLINE_ISSUES[issue] });
    }
    if (captureRes.status === 404) {
      return reply(404, { error: 'PayPal order not found.', code: 'ORDER_NOT_FOUND' });
    }
    return reply(502, {
      error: 'Failed to capture PayPal order.',
      code: 'PAYPAL_CAPTURE_FAILED',
    });
  }

  if (data.status !== 'COMPLETED') {
    return reply(400, {
      error: 'Payment order is not completed.',
      code: 'ORDER_NOT_APPROVED',
      status: data.status,
    });
  }

  const captureObj =
    data.purchase_units &&
    data.purchase_units[0] &&
    data.purchase_units[0].payments &&
    data.purchase_units[0].payments.captures &&
    data.purchase_units[0].payments.captures[0];

  if (captureObj && captureObj.status === 'DECLINED') {
    const reason = declineReasonOf(captureObj);
    markOrderFailed(orderId, 'DECLINED', reason);
    return reply(402, { error: reason, code: 'PAYMENT_DECLINED', reason });
  }
  if (captureObj && captureObj.status === 'PENDING' && own(store.orders, orderId)) {
    // قيد مراجعة PayPal: تُضاف العملات تلقائياً عند اعتمادها (إشعار PAYMENT.CAPTURE.COMPLETED).
    store.orders[orderId].status = 'PENDING';
    saveStore(store);
  }
  if (!captureObj || captureObj.status !== 'COMPLETED') {
    return reply(400, {
      error: 'Payment capture is not completed.',
      code: 'CAPTURE_PENDING',
    });
  }

  const capturedAmount = captureObj.amount && sanitizeAmount(captureObj.amount.value);
  const capturedCurrency = String(
    (captureObj.amount && captureObj.amount.currency_code) || ''
  ).toUpperCase();

  if (capturedCurrency !== 'USD' || !capturedAmount) {
    return reply(400, {
      error: 'Invalid captured currency or amount.',
    });
  }

  const parsedCustom = parseCustomId(captureObj.custom_id);
  let coins = orderMeta ? orderMeta.coins : parsedCustom.coins;
  const userId = orderMeta ? orderMeta.userId : parsedCustom.userId;

  if (orderMeta) {
    if (orderMeta.currency !== capturedCurrency || orderMeta.amount !== capturedAmount) {
      return reply(400, {
        error: 'Captured amount or currency does not match the original order.',
      });
    }
  } else {
    const pkg = store.packages[coins];
    if (!pkg || pkg.amount !== capturedAmount || pkg.currency !== capturedCurrency) {
      return reply(400, {
        error: 'Unable to match captured payment to a valid coin package.',
      });
    }
  }

  const capturedRecord = {
    orderId,
    captureId: captureObj.id || null,
    userId,
    coins,
    amount: capturedAmount,
    currency: capturedCurrency,
    status: 'COMPLETED',
    capturedAt: new Date().toISOString(),
  };

  store.capturedOrders[orderId] = capturedRecord;
  if (own(store.orders, orderId)) {
    store.orders[orderId].status = 'COMPLETED';
  }
  adminApi.notify({
    title: `تم شحن ${coins} عملة في رصيدك`,
    body: 'شكراً لك، تمت عملية الدفع عبر PayPal بنجاح.',
    audience: userId,
    kind: 'wallet',
    ref: orderId,
  });
  recordGrant({
    type: 'CREDIT',
    source: 'capture-order',
    orderId,
    captureId: capturedRecord.captureId,
    userId,
    coins,
  });
  saveStore(store);

  return reply(200, {
    ok: true,
    status: 'COMPLETED',
    orderId,
    captureId: capturedRecord.captureId,
    userId,
    coins,
    amount: capturedAmount,
    currency: capturedCurrency,
  });
}

app.post('/api/paypal/capture-order', requireAppKey, async (req, res) => {
  try {
    if (!isConfigured()) {
      return res.status(503).json({
        error: 'PayPal credentials are not configured on the server.',
        code: 'PAYPAL_NOT_CONFIGURED',
      });
    }

    const orderId = String((req.body && req.body.orderId) || '').trim();
    if (!orderId || !/^[A-Za-z0-9-]{5,64}$/.test(orderId)) {
      return res.status(400).json({ error: 'A valid orderId is required.', code: 'INVALID_ORDER_ID' });
    }

    const r = await captureAndCredit(orderId);
    return res.status(r.status).json(r.body);
  } catch (err) {
    return sendError(res, err, 'Unable to capture payment order.');
  }
});

app.post('/api/paypal/webhook', async (req, res) => {
  try {
    if (!paypalWebhookId()) {
      return res.status(503).json({ error: 'PAYPAL_WEBHOOK_ID is not configured.' });
    }

    const isValid = await verifyWebhookSignature(req.headers, req.body);
    if (!isValid) {
      return res.status(400).json({ error: 'Invalid PayPal webhook signature.' });
    }

    const eventType = String((req.body && req.body.event_type) || '');
    const resource = (req.body && req.body.resource) || {};
    const relatedOrderId =
      (resource.supplementary_data &&
        resource.supplementary_data.related_ids &&
        resource.supplementary_data.related_ids.order_id) ||
      resource.id ||
      null;
    const captureId = resource.id || null;
    const parsedCustom = parseCustomId(resource.custom_id);

    if (eventType === 'CHECKOUT.ORDER.APPROVED') {
      // وافق المشتري على الدفع: نؤكده فوراً فتُضاف العملات حتى لو لم يرجع للتطبيق.
      if (resource.id && own(store.orders, resource.id) && !own(store.capturedOrders, resource.id)) {
        await captureAndCredit(String(resource.id)).catch((e) => console.warn('auto capture failed:', e && e.message));
      }
    } else if (eventType === 'PAYMENT.CAPTURE.COMPLETED') {
      if (relatedOrderId && !own(store.capturedOrders, relatedOrderId) && !capturesInFlight.has(relatedOrderId)) {
        const orderMeta = own(store.orders, relatedOrderId) || null;
        const amount = resource.amount && sanitizeAmount(resource.amount.value);
        const currency = String((resource.amount && resource.amount.currency_code) || '').toUpperCase();
        const coins = orderMeta ? orderMeta.coins : parsedCustom.coins;
        const userId = orderMeta ? orderMeta.userId : parsedCustom.userId;

        // المبلغ المدفوع يجب أن يطابق الطلب المسجل، أو الباقة إن لم يعد الطلب محفوظاً.
        const expected = orderMeta && orderMeta.amount ? orderMeta : store.packages[coins];
        const paidInFull = Boolean(expected) && currency === 'USD' && Number(amount) === Number(expected.amount);
        if (amount && !(paidInFull && coins > 0)) {
          // دفع موقّع وصل فعلاً ولا يطابق طلباً أو باقة: يُحفظ للمراجعة بدل أن يضيع أو يُضاف بالتخمين.
          const reason = orderMeta ? 'amount_mismatch' : 'unknown_order';
          if (adminApi.addPaymentReview({ orderId: relatedOrderId, captureId, userId, coins: coins || 0, amount, currency, reason })) saveStore(store);
        }

        if (paidInFull && amount && coins > 0) {
          store.capturedOrders[relatedOrderId] = {
            orderId: relatedOrderId,
            captureId,
            userId,
            coins,
            amount,
            currency,
            status: 'COMPLETED',
            capturedAt: new Date().toISOString(),
          };
          if (own(store.orders, relatedOrderId)) {
            store.orders[relatedOrderId].status = 'COMPLETED';
          }
          recordGrant({
            type: 'CREDIT',
            source: 'webhook',
            orderId: relatedOrderId,
            captureId,
            userId,
            coins,
          });
          saveStore(store);
        }
      }
    } else if (
      eventType === 'PAYMENT.CAPTURE.REFUNDED' ||
      eventType === 'PAYMENT.CAPTURE.REVERSED'
    ) {
      const targetOrder =
        (relatedOrderId && own(store.capturedOrders, relatedOrderId)) ||
        Object.values(store.capturedOrders).find((entry) => entry.captureId === captureId);

      if (targetOrder && targetOrder.status !== 'REVERSED' && targetOrder.status !== 'REFUNDED') {
        targetOrder.status = eventType === 'PAYMENT.CAPTURE.REFUNDED' ? 'REFUNDED' : 'REVERSED';
        targetOrder.updatedAt = new Date().toISOString();
        if (store.orders[targetOrder.orderId]) {
          store.orders[targetOrder.orderId].status = targetOrder.status;
        }
        recordGrant({
          type: 'REVOKE',
          source: 'webhook',
          eventType,
          orderId: targetOrder.orderId,
          captureId,
          userId: targetOrder.userId,
          coins: targetOrder.coins,
        });
        saveStore(store);
      }
    }

    return res.json({ ok: true, received: eventType });
  } catch (err) {
    console.error('Error processing webhook:', err.message);
    return res.status(500).json({ error: 'Webhook processing failed.' });
  }
});

// ───────────────────── التحقق من رقم الجوال (OTP عبر SMS) ─────────────────────
// الإرسال الحقيقي عبر Twilio Verify. الوضع التجريبي (OTP_DEV_MODE=true) يعمل فقط
// إذا لم تُضبط مفاتيح Twilio، ويُرجع الرمز في الرد لأغراض الاختبار فقط.

const NON_SMS_TYPES = new Set([
  'FIXED_LINE',
  'TOLL_FREE',
  'PREMIUM_RATE',
  'SHARED_COST',
  'VOICEMAIL',
  'UAN',
  'PAGER',
]);

const SESSION_SECRET =
  process.env.SESSION_SECRET || crypto.randomBytes(32).toString('hex');
if (!process.env.SESSION_SECRET) {
  console.warn('SESSION_SECRET is not set: verification tokens will be invalid after a restart.');
}

const otpState = new Map();

function twilioConfig() {
  const sid = keys().get('twilio.accountSid');
  const token = keys().get('twilio.authToken');
  const service = keys().get('twilio.verifyServiceSid');
  return sid && token && service ? { sid, token, service } : null;
}

// textbee.dev: يرسل الرسائل من هاتف أندرويد خاص بك (خطة مجانية محدودة)
function textbeeConfig() {
  // متغيرات البيئة أولاً، وإلا المفاتيح المحفوظة من تطبيق الإدارة.
  const apiKey = keys().get('textbee.apiKey');
  const deviceId = keys().get('textbee.deviceId');
  return apiKey ? { apiKey, deviceId } : null;
}

// Infobip: إرسال SMS عبر حسابك في Infobip (التجربة المجانية للأرقام الموثّقة فقط)
function infobipConfig() {
  const apiKey = keys().get('infobip.apiKey');
  const rawBase = (keys().get('infobip.baseUrl') || '').trim().replace(/\/+$/, '');
  if (!apiKey || !rawBase) return null;
  const baseUrl = /^https?:\/\//i.test(rawBase) ? rawBase : `https://${rawBase}`;
  return { apiKey, baseUrl, sender: keys().get('infobip.sender') || 'InfoSMS' };
}

function otpDevMode() {
  return (
    !twilioConfig() &&
    !infobipConfig() &&
    !textbeeConfig() &&
    String(process.env.OTP_DEV_MODE || '').toLowerCase() === 'true'
  );
}

function smsProvider() {
  if (twilioConfig()) return 'twilio';
  if (infobipConfig()) return 'infobip';
  if (textbeeConfig()) return 'textbee';
  if (otpDevMode()) return 'dev';
  return 'none';
}

async function sendInfobipSms(to, message) {
  const cfg = infobipConfig();
  const res = await timedFetch(
    `${cfg.baseUrl}/sms/2/text/advanced`,
    {
      method: 'POST',
      headers: {
        Authorization: `App ${cfg.apiKey}`,
        'Content-Type': 'application/json',
        Accept: 'application/json',
      },
      body: JSON.stringify({
        messages: [{ destinations: [{ to: to.replace(/^\+/, '') }], from: cfg.sender, text: message }],
      }),
    },
    'SMS'
  );
  const data = await readJsonSafe(res);
  const status =
    data && Array.isArray(data.messages) && data.messages[0] && data.messages[0].status
      ? data.messages[0].status
      : null;
  // groupName REJECTED يعني رفض الرسالة (مثلاً رقم غير موثّق في التجربة المجانية)
  if (!res.ok || (status && status.groupName === 'REJECTED')) {
    console.error('Infobip send failed:', res.status, status && status.name);
    if (res.status === 429) {
      throw new HttpError(429, 'OTP_TOO_MANY_SENDS', 'SMS rate limit reached.');
    }
    if (status && /DESTINATION|NOT_ALLOWED|INVALID/i.test(String(status.name))) {
      throw new HttpError(400, 'INVALID_PHONE', 'This number cannot receive SMS from this account.');
    }
    throw new HttpError(502, 'SMS_SEND_FAILED', 'Failed to send verification SMS.');
  }
}

async function sendTextbeeSms(to, message) {
  const cfg = textbeeConfig();
  const url = cfg.deviceId
    ? `https://api.textbee.dev/api/v1/gateway/devices/${encodeURIComponent(cfg.deviceId)}/send-sms`
    : 'https://api.textbee.dev/api/v1/gateway/send-sms';
  const res = await timedFetch(
    url,
    {
      method: 'POST',
      headers: { 'x-api-key': cfg.apiKey, 'Content-Type': 'application/json' },
      body: JSON.stringify({ recipients: [to], message }),
    },
    'SMS'
  );
  if (!res.ok) {
    console.error('textbee send failed:', res.status);
    if (res.status === 429) {
      throw new HttpError(429, 'OTP_TOO_MANY_SENDS', 'SMS daily limit reached.');
    }
    throw new HttpError(502, 'SMS_SEND_FAILED', 'Failed to send verification SMS.');
  }
}

function normalizePhone(rawPhone, rawCountry) {
  const phone = String(rawPhone || '').trim();
  const country = String(rawCountry || '').trim().toUpperCase() || undefined;
  if (!phone || phone.length > 32) return null;
  const parsed = parsePhoneNumberFromString(phone, country);
  if (!parsed || !parsed.isValid()) return null;
  const type = parsed.getType();
  if (type && NON_SMS_TYPES.has(type)) return null;
  return { e164: parsed.number, country: parsed.country || country || null };
}

const baseUserId = (e164) => 'u' + crypto.createHash('sha256').update(e164).digest('hex').slice(0, 20);

/**
 * معرّف الحساب لرقم جوال. بعد تغيير المستخدم رقمه يبقى معرّفه كما هو عبر فهرس الأرقام،
 * والرقم القديم يصبح حراً لحساب جديد منفصل.
 */
function userIdForPhone(e164) {
  const index = store.phoneIndex || {};
  if (index[e164]) return index[e164];
  const id = baseUserId(e164);
  const u = store.users[id];
  if (u && u.phone && u.phone !== e164) return baseUserId(e164 + '#2');
  return id;
}

function signToken(payload) {
  const body = Buffer.from(JSON.stringify(payload)).toString('base64url');
  const sig = crypto.createHmac('sha256', SESSION_SECRET).update(body).digest('base64url');
  return `${body}.${sig}`;
}

/** رمز دخول المستخدم: يحمل نسخة جلساته ومعرّفاً خاصاً بهذه الجلسة. */
function userToken(user, extra = {}) {
  const now = Date.now();
  return signToken({
    uid: user.userId,
    phone: user.phone,
    sv: Number(user.sessionVersion) || 0,
    sid: crypto.randomBytes(8).toString('hex'),
    authAt: now,
    ...extra,
    iat: now,
    exp: now + control.get('session.userDays') * 24 * 60 * 60 * 1000,
  });
}
// رمز بديل لجلسة قائمة: يحمل وقت دخولها الأصلي، فلا يفتح تأكيد كلمة المرور ولا إعادة تعيينها.
const renewedToken = (user, payload) => userToken(user, { authAt: Number(payload.authAt || payload.iat) || 0 });
const sessionKeyOf = (payload) => `${payload.sid || ''}:${payload.iat || 0}`;

/** هل ما زالت جلسة المستخدم سارية؟ الرموز القديمة بلا نسخة تُعد صفراً فلا يخرج أحد عند التحديث. */
function sessionAlive(payload) {
  const user = store.users[payload.uid];
  // المحظور يمر ليرى رسالة الحظر من كل مسار (USER_BANNED) بدل «انتهت الجلسة».
  if (!user || user.banned) return true;
  if ((Number(payload.sv) || 0) === (Number(user.sessionVersion) || 0)) return true;
  return Array.isArray(user.keptSessions) && user.keptSessions.includes(sessionKeyOf(payload));
}

function verifyToken(token) {
  if (typeof token !== 'string' || !token.includes('.')) return null;
  const [body, sig] = token.split('.');
  const expected = crypto.createHmac('sha256', SESSION_SECRET).update(body).digest('base64url');
  if (!safeEqual(sig, expected)) return null;
  try {
    const payload = JSON.parse(Buffer.from(body, 'base64url').toString('utf8'));
    if (!payload.exp || Date.now() > payload.exp) return null;
    if (payload.uid && !sessionAlive(payload)) return null;
    return payload;
  } catch (_) {
    return null;
  }
}

async function twilioRequest(path, params) {
  const cfg = twilioConfig();
  const auth = Buffer.from(`${cfg.sid}:${cfg.token}`).toString('base64');
  const res = await timedFetch(
    `https://verify.twilio.com/v2/Services/${encodeURIComponent(cfg.service)}/${path}`,
    {
      method: 'POST',
      headers: {
        Authorization: `Basic ${auth}`,
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: new URLSearchParams(params).toString(),
    },
    'SMS'
  );
  const data = await readJsonSafe(res);
  return { res, data };
}

const otpLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 20,
  standardHeaders: true,
  legacyHeaders: false,
  message: { error: 'Too many verification requests.', code: 'RATE_LIMITED' },
});

app.post('/api/auth/otp/send', otpLimiter, requireAppKey, async (req, res) => {
  try {
    const provider = smsProvider();
    if (provider === 'none') {
      return res.status(503).json({
        error: 'SMS verification is not configured on the server.',
        code: 'SMS_NOT_CONFIGURED',
      });
    }
    const normalized = normalizePhone(req.body && req.body.phone, req.body && req.body.country);
    if (!normalized) {
      return res.status(400).json({ error: 'Invalid mobile number.', code: 'INVALID_PHONE' });
    }
    const { e164, country } = normalized;
    // «مستخدم جديد» لرقم مسجل مسبقاً يُرفض، و«نسيت كلمة المرور» لرقم غير مسجل يُرفض.
    const purpose = String((req.body && req.body.purpose) || '');
    const existing = store.users[userIdForPhone(e164)];
    const registered = Boolean(existing && existing.verifiedAt);
    if (purpose === 'register' && registered) {
      return res.status(409).json({
        error: 'This number already has an account. Sign in instead.',
        code: 'ACCOUNT_EXISTS',
      });
    }
    // التقديم على حساب أعمال من شاشة الدخول: للأرقام الجديدة فقط، والمسجل يرقّي حسابه من ملفه.
    if (purpose === 'business' && registered) {
      return res.status(409).json({
        error: 'أنت مسجل لدينا. ادخل لحسابك ثم قم بترقية حسابك إلى حساب أعمال من ملفك الشخصي.',
        code: 'ACCOUNT_EXISTS',
      });
    }
    // رقم جديد من دولة لم تُضِفها الإدارة، متى حُصر التسجيل بالدول المضافة.
    if (!registered && purpose !== 'reset' && control.get('countries.onlyListed') && !control.content('countries').some((c) => c.active && c.id === country)) {
      return res.status(403).json({ error: 'التسجيل غير متاح من هذه الدولة حالياً.', code: 'COUNTRY_CLOSED' });
    }
    if (adminApi.countries.blocked(country) && !(registered && adminApi.moderatorOf(existing))) return res.status(403).json(adminApi.countries.blockError(country));
    if (!registered && purpose !== 'reset' && adminApi.countries.rule(country).blockSignup === true) {
      return res.status(403).json({ error: 'التسجيل غير متاح من هذه الدولة حالياً.', code: 'COUNTRY_CLOSED' });
    }
    if (purpose === 'reset' && !registered) {
      return res.status(404).json({ error: 'No account for this number.', code: 'ACCOUNT_NOT_FOUND' });
    }
    if (purpose === 'change') {
      // تغيير رقم الجوال: للمستخدم المسجل فقط، والرقم الجديد غير مستخدم في حساب آخر.
      const auth = String(req.headers.authorization || '');
      const payload = verifyToken(auth.startsWith('Bearer ') ? auth.slice(7) : '');
      const me = payload && payload.uid ? store.users[payload.uid] : null;
      if (!me) return res.status(401).json({ error: 'Login required.', code: 'SESSION_EXPIRED' });
      if (me.phone === e164) return res.status(400).json({ error: 'This is already your number.', code: 'SAME_PHONE' });
      if (registered) return res.status(409).json({ error: 'This number is used by another account.', code: 'PHONE_IN_USE' });
    }
    const now = Date.now();
    const resendSec = control.get('otp.resendSec');
    const ttlSec = control.get('otp.ttlSec');
    const state = otpState.get(e164) || { sends: [], attempts: 0 };
    state.sends = state.sends.filter((t) => now - t < 60 * 60 * 1000);
    const last = state.sends[state.sends.length - 1];
    if (last && now - last < resendSec * 1000) {
      const retryAfter = Math.ceil((resendSec * 1000 - (now - last)) / 1000);
      return res.status(429).json({
        error: 'Please wait before requesting a new code.',
        code: 'OTP_COOLDOWN',
        retryAfterSec: retryAfter,
      });
    }
    if (state.sends.length >= control.get('otp.sendsPerHour')) {
      return res.status(429).json({
        error: 'Too many codes requested for this number.',
        code: 'OTP_TOO_MANY_SENDS',
      });
    }

    const locale = String((req.body && req.body.locale) || 'ar').slice(0, 5);
    let devCode;
    if (provider === 'twilio') {
      const { res: tRes, data } = await twilioRequest('Verifications', {
        To: e164,
        Channel: 'sms',
        Locale: locale,
      });
      if (!tRes.ok) {
        const tCode = Number(data && data.code);
        console.error('Twilio send failed:', tRes.status, tCode);
        if (tCode === 60203 || tRes.status === 429) {
          return res.status(429).json({ error: 'Too many codes requested.', code: 'OTP_TOO_MANY_SENDS' });
        }
        if ([60200, 60205, 21211, 21408, 21614].includes(tCode)) {
          return res.status(400).json({ error: 'This number cannot receive SMS.', code: 'INVALID_PHONE' });
        }
        return res.status(502).json({ error: 'Failed to send verification SMS.', code: 'SMS_SEND_FAILED' });
      }
    } else {
      // رمز يولّده السيرفر نفسه (textbee أو الوضع التجريبي)
      const code = String(crypto.randomInt(0, 1000000)).padStart(6, '0');
      const smsText = `رمز التحقق في حراج السعودية: ${code}\nلا تشاركه مع أحد. صالح ${minutesText(ttlSec)}.`;
      if (provider === 'infobip') {
        await sendInfobipSms(e164, smsText);
      } else if (provider === 'textbee') {
        await sendTextbeeSms(e164, smsText);
      } else {
        devCode = code;
        console.log(`[OTP_DEV_MODE] code for ${e164}: ${code}`);
      }
      state.devCode = code;
      state.devExpiresAt = now + ttlSec * 1000;
    }
    state.sends.push(now);
    state.attempts = 0;
    otpState.set(e164, state);

    const body = {
      ok: true,
      phone: e164,
      country,
      channel: 'sms',
      resendAfterSec: resendSec,
      expiresInSec: ttlSec,
    };
    if (provider === 'dev') {
      body.devMode = true;
      body.devCode = devCode;
    }
    return res.json(body);
  } catch (err) {
    return sendError(res, err, 'Unable to send verification code.');
  }
});


const minutesText = (sec) => {
  const m = Math.floor(sec / 60);
  return m === 2 ? 'دقيقتين' : `${m} دقائق`;
};

function mkFail(status, body) {
  return { status, body };
}

/** يتحقق من رمز SMS لرقم معين. يعيد null عند النجاح، أو {status, body} عند الفشل. */
async function checkOtpCode(provider, e164, code) {
    const state = otpState.get(e164);
    if (!state || state.sends.length === 0) {
      return mkFail(400, { error: 'No code was requested for this number.', code: 'OTP_EXPIRED' });
    }
    if (state.attempts >= control.get('otp.maxAttempts')) {
      return mkFail(429, { error: 'Too many wrong attempts.', code: 'OTP_TOO_MANY_ATTEMPTS' });
    }
    state.attempts += 1;

    let approved = false;
    if (provider === 'twilio') {
      const { res: tRes, data } = await twilioRequest('VerificationCheck', { To: e164, Code: code });
      if (tRes.status === 404) {
        return mkFail(400, { error: 'Code expired. Request a new one.', code: 'OTP_EXPIRED' });
      }
      if (!tRes.ok) {
        const tCode = Number(data && data.code);
        if (tCode === 60202 || tRes.status === 429) {
          return mkFail(429, { error: 'Too many wrong attempts.', code: 'OTP_TOO_MANY_ATTEMPTS' });
        }
        return mkFail(502, { error: 'Failed to verify the code.', code: 'SMS_VERIFY_FAILED' });
      }
      approved = data.status === 'approved';
    } else {
      if (!state.devCode || Date.now() > state.devExpiresAt) {
        return mkFail(400, { error: 'Code expired. Request a new one.', code: 'OTP_EXPIRED' });
      }
      approved = safeEqual(code, state.devCode);
    }

    if (!approved) {
      return mkFail(400, {
        error: 'Incorrect code.',
        code: 'OTP_INVALID',
        attemptsLeft: Math.max(0, control.get('otp.maxAttempts') - state.attempts),
      });
    }

    otpState.delete(e164);
    return null;
}

app.post('/api/auth/otp/verify', otpLimiter, requireAppKey, async (req, res) => {
  try {
    const provider = smsProvider();
    if (provider === 'none') {
      return res.status(503).json({
        error: 'SMS verification is not configured on the server.',
        code: 'SMS_NOT_CONFIGURED',
      });
    }
    const normalized = normalizePhone(req.body && req.body.phone, req.body && req.body.country);
    if (!normalized) {
      return res.status(400).json({ error: 'Invalid mobile number.', code: 'INVALID_PHONE' });
    }
    const code = String((req.body && req.body.code) || '').trim();
    if (!/^\d{4,8}$/.test(code)) {
      return res.status(400).json({ error: 'Invalid code format.', code: 'OTP_INVALID' });
    }
    const { e164, country } = normalized;
    const fail = await checkOtpCode(provider, e164, code);
    if (fail) return res.status(fail.status).json(fail.body);
    const userId = userIdForPhone(e164);
    if (own(store.users, userId) && own(store.users, userId).banned) {
      return res.status(403).json({ error: 'This account is suspended.', code: 'USER_BANNED' });
    }
    if (adminApi.countries.blocked(country) && !adminApi.moderatorOf(own(store.users, userId))) return res.status(403).json(adminApi.countries.blockError(country));
    if (!(own(store.users, userId) || {}).verifiedAt && adminApi.countries.rule(country).blockSignup === true) {
      return res.status(403).json({ error: 'التسجيل غير متاح من هذه الدولة حالياً.', code: 'COUNTRY_CLOSED' });
    }
    const nowIso = new Date().toISOString();
    const existing = own(store.users, userId) || {};
    store.users[userId] = {
      ...existing,
      userId,
      // الاسم يُحدد مرة واحدة عند التسجيل؛ تغييره لاحقاً يمر بموافقة الإدارة.
      name:
        existing.name ||
        String((req.body && req.body.name) || '')
          .replace(/[\u0000-\u001f]/g, ' ')
          .trim()
          .slice(0, 40),
      phone: e164,
      country,
      createdAt: existing.createdAt || nowIso,
      verifiedAt: nowIso,
    };
    if (!existing.createdAt) adminApi.welcomeBonus(userId);
    saveStore(store);
    const token = userToken(own(store.users, userId), { otp: true });
    const u = own(store.users, userId);
    return res.json({
      ok: true,
      verified: true,
      phone: e164,
      country,
      userId,
      token,
      name: u.name || '',
      hasPassword: Boolean(u.pw && u.pw.hash),
      mustChangePassword: adminApi.mustChangePassword(u),
      passwordLogin: store.appConfig.passwordLogin !== false,
    });
  } catch (err) {
    return sendError(res, err, 'Unable to verify code.');
  }
});

// تغيير رقم الجوال بعد تأكيده برمز SMS يصل للرقم الجديد؛ يبقى الحساب نفسه بكل بياناته.
app.post('/api/me/phone', otpLimiter, requireAppKey, async (req, res) => {
  try {
    const auth = String(req.headers.authorization || '');
    const payload = verifyToken(auth.startsWith('Bearer ') ? auth.slice(7) : '');
    const user = payload && payload.uid ? store.users[payload.uid] : null;
    if (!user) return res.status(401).json({ error: 'Login required.', code: 'SESSION_EXPIRED' });
    if (user.banned) return res.status(403).json({ error: 'This account is suspended.', code: 'USER_BANNED' });
    if (adminApi.mustChangePassword(user)) return res.status(403).json(adminApi.PASSWORD_CHANGE_REQUIRED);
    const provider = smsProvider();
    if (provider === 'none') {
      return res.status(503).json({ error: 'SMS verification is not configured on the server.', code: 'SMS_NOT_CONFIGURED' });
    }
    const normalized = normalizePhone(req.body && req.body.phone, req.body && req.body.country);
    if (!normalized) return res.status(400).json({ error: 'Invalid mobile number.', code: 'INVALID_PHONE' });
    const code = String((req.body && req.body.code) || '').trim();
    if (!/^\d{4,8}$/.test(code)) return res.status(400).json({ error: 'Invalid code format.', code: 'OTP_INVALID' });
    const { e164, country } = normalized;
    if (user.phone === e164) return res.status(400).json({ error: 'This is already your number.', code: 'SAME_PHONE' });
    const other = store.users[userIdForPhone(e164)];
    if (other && other.userId !== user.userId && other.verifiedAt) {
      return res.status(409).json({ error: 'This number is used by another account.', code: 'PHONE_IN_USE' });
    }
    const b = req.body || {};
    const hasPw = Boolean(user.pw && user.pw.hash);
    const staff = Boolean(user.moderator && user.moderator.active !== false);
    // حساب الإشراف: جلسة مسروقة لا تكفي لنقله إلى رقم آخر. والمستخدم العادي يُتحقق منه إن أرسلها
    // (النسخ المثبتة لا ترسلها).
    if (hasPw && (staff || b.currentPassword !== undefined)) {
      if (b.currentPassword === undefined || b.currentPassword === '') {
        return res.status(403).json({ error: 'أدخل كلمة مرورك الحالية لتغيير رقم حساب الإشراف. حدّث التطبيق إن لم تظهر الخانة، أو اطلب التغيير من الإدارة.', code: 'PASSWORD_REQUIRED' });
      }
      const wrong = checkCurrentPassword(user, b.currentPassword);
      if (wrong) return res.status(wrong.status).json(wrong.body);
    } else if (staff) {
      const oldCode = String(b.oldPhoneCode || '').trim();
      if (!/^\d{4,8}$/.test(oldCode)) {
        return res.status(403).json({ error: 'حساب الإشراف بلا كلمة مرور: أكد التغيير برمز يصل إلى رقمك الحالي، أو اطلب التغيير من الإدارة.', code: 'PASSWORD_REQUIRED' });
      }
      const wrong = await checkOtpCode(provider, user.phone, oldCode);
      if (wrong) return res.status(wrong.status).json(wrong.body);
    }
    const fail = await checkOtpCode(provider, e164, code);
    if (fail) return res.status(fail.status).json(fail.body);
    store.phoneIndex = store.phoneIndex && typeof store.phoneIndex === 'object' ? store.phoneIndex : {};
    if (user.phone) delete store.phoneIndex[user.phone];
    store.phoneIndex[e164] = user.userId;
    user.phone = e164;
    user.country = country;
    user.phoneChangedAt = new Date().toISOString();
    // بقية الأجهزة تخرج، والجلسة الحالية تبقى.
    adminApi.endSessions(user);
    user.keptSessions = [sessionKeyOf(payload)];
    saveStore(store);
    const token = renewedToken(user, payload);
    return res.json({ ok: true, phone: e164, country, token, user: publicUserRecord(user) });
  } catch (err) {
    return sendError(res, err, 'Unable to change phone number.');
  }
});

app.get('/api/auth/me', requireAppKey, (req, res) => {
  const header = String(req.headers.authorization || '');
  const payload = verifyToken(header.startsWith('Bearer ') ? header.slice(7) : '');
  if (!payload) {
    return res.status(401).json({ error: 'Invalid or expired session.', code: 'SESSION_EXPIRED' });
  }
  const user = store.users[payload.uid];
  if (!user) {
    return res.status(401).json({ error: 'Unknown user.', code: 'SESSION_EXPIRED' });
  }
  if (user.banned) {
    return res.status(403).json({ error: 'This account is suspended.', code: 'USER_BANNED' });
  }
  // حساب الأعمال (إن وُجد): النوع والحالة ليظهر اسمه في «حسابي» بدل «ترقية الحساب».
  const partner = (store.partners || {})[user.userId];
  return res.json({
    ok: true,
    user: {
      ...publicUserRecord(user),
      mustChangePassword: adminApi.mustChangePassword(user),
      business: adminApi.business.workOf(user),
      test: adminApi.tests.info(user),
      partner: partner ? { type: partner.type, status: partner.status, businessName: partner.businessName || '', online: partner.online === true, activeTrips: Object.values(store.shippingRequests || {}).filter((r) => r.driverId === user.userId && ['assigned', 'onTheWay'].includes(r.status)).length } : null,
      // صلاحيات الإشراف الفعلية: التطبيق يُظهر فقط الخيارات المسموح بها.
      permissions: adminApi.moderatorPermissions(user),
    },
  });
});

// ─────────────── كلمة مرور ثابتة: دخول بدون رسائل SMS متكررة ───────────────
const PASSWORD_RESET_WINDOW_MS = 15 * 60 * 1000;
const passwordFailures = new Map();
const passwordLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 30,
  standardHeaders: true,
  legacyHeaders: false,
  message: { error: 'Too many login attempts.', code: 'RATE_LIMITED' },
});

/** يتحقق من كلمة المرور الحالية مع قفل 15 دقيقة بعد 5 محاولات. يعيد null عند الصحة أو {status, body}. */
const currentPwFails = new Map();
function checkCurrentPassword(user, value) {
  const now = Date.now();
  const f = currentPwFails.get(user.userId);
  const live = f && now - f.last < 15 * 60 * 1000 ? f : { count: 0, last: 0 };
  if (live.count >= 5) {
    return mkFail(429, { error: 'محاولات خاطئة كثيرة. حاول بعد قليل.', code: 'LOGIN_LOCKED', retryAfterSec: Math.ceil((15 * 60 * 1000 - (now - live.last)) / 1000) });
  }
  if (typeof value === 'string' && value && checkPassword(value, user.pw)) {
    currentPwFails.delete(user.userId);
    return null;
  }
  if (typeof value === 'string' && value) {
    if (currentPwFails.size > 10000) for (const [k, v] of currentPwFails) if (now - v.last >= 15 * 60 * 1000) currentPwFails.delete(k);
    currentPwFails.set(user.userId, { count: live.count + 1, last: now });
  }
  return mkFail(403, { error: 'Current password is incorrect.', code: 'WRONG_PASSWORD' });
}

function validNewPassword(pw) {
  return typeof pw === 'string' && pw.length >= 6 && pw.length <= 128 && /\S/.test(pw);
}

/** تعيين كلمة المرور أول مرة، أو تغييرها بالحالية، أو إعادة تعيينها خلال 15 دقيقة من التحقق برمز SMS. */
app.post('/api/auth/password', requireAppKey, (req, res) => {
  const header = String(req.headers.authorization || '');
  const payload = verifyToken(header.startsWith('Bearer ') ? header.slice(7) : '');
  const user = payload && payload.uid ? store.users[payload.uid] : null;
  if (!user) return res.status(401).json({ error: 'Login required.', code: 'SESSION_EXPIRED' });
  if (user.banned) return res.status(403).json({ error: 'This account is suspended.', code: 'USER_BANNED' });
  const next = req.body && req.body.password;
  if (!validNewPassword(next)) {
    return res.status(400).json({ error: 'Password must be at least 6 characters.', code: 'WEAK_PASSWORD' });
  }
  const has = Boolean(user.pw && user.pw.hash);
  const viaFreshOtp = payload.otp === true && Date.now() - Number(payload.authAt || payload.iat || 0) < PASSWORD_RESET_WINDOW_MS;
  const current = req.body && req.body.currentPassword;
  if (has && !viaFreshOtp) {
    const fail = checkCurrentPassword(user, current);
    if (fail) return res.status(fail.status).json(fail.body);
  }
  // المشرف يدخل تطبيق الإدارة بكلمة المرور هذه، فلا تُعيَّن أول مرة من جلسة قديمة قد تكون مسروقة.
  if (!has && !viaFreshOtp && adminApi.moderatorOf(user)) {
    return res.status(403).json({ error: 'لحماية حساب الإشراف: سجّل الدخول برمز SMS ثم عيّن كلمة المرور خلال 15 دقيقة.', code: 'OTP_REQUIRED' });
  }
  if (user.mustChangePassword && checkPassword(next, user.pw)) {
    return res.status(400).json({ error: 'اختر كلمة مرور مختلفة عن المؤقتة.', code: 'SAME_PASSWORD' });
  }
  delete user.mustChangePassword;
  user.pw = hashPassword(next);
  user.pwUpdatedAt = new Date().toISOString();
  // تغيير كلمة المرور يُخرج بقية الأجهزة. الجلسة الحالية تبقى: النسخ المثبتة لا تحفظ الرمز الجديد.
  adminApi.endSessions(user);
  user.keptSessions = [sessionKeyOf(payload)];
  saveStore(store);
  return res.json({ ok: true, hasPassword: true, token: renewedToken(user, payload) });
});

app.post('/api/auth/login', passwordLimiter, requireAppKey, (req, res) => {
  if (store.appConfig.passwordLogin === false) {
    return res.status(403).json({ error: 'Password login is disabled.', code: 'FEATURE_DISABLED' });
  }
  const normalized = normalizePhone(req.body && req.body.phone, req.body && req.body.country);
  if (!normalized) return res.status(400).json({ error: 'Invalid mobile number.', code: 'INVALID_PHONE' });
  const { e164, country } = normalized;
  const lock = passwordFailures.get(e164);
  if (lock && lock.count >= 5 && Date.now() - lock.last < 15 * 60 * 1000) {
    const retryAfterSec = Math.ceil((15 * 60 * 1000 - (Date.now() - lock.last)) / 1000);
    return res.status(429).json({ error: 'Too many wrong attempts.', code: 'LOGIN_LOCKED', retryAfterSec });
  }
  const userId = userIdForPhone(e164);
  const user = own(store.users, userId);
  const password = String((req.body && req.body.password) || '');
  const ok = user && user.pw && user.pw.hash && checkPassword(password, user.pw);
  if (!ok) {
    const entry = lock && Date.now() - lock.last < 15 * 60 * 1000 ? lock : { count: 0, last: 0 };
    entry.count += 1;
    entry.last = Date.now();
    passwordFailures.set(e164, entry);
    if (passwordFailures.size > 10000) passwordFailures.clear();
    // رسالة واحدة لكل الحالات حتى لا يُعرف إن كان الرقم مسجلاً.
    return res.status(401).json({
      error: 'Wrong phone or password.',
      code: 'BAD_CREDENTIALS',
      attemptsLeft: Math.max(0, 5 - entry.count),
    });
  }
  if (user.banned) return res.status(403).json({ error: 'This account is suspended.', code: 'USER_BANNED' });
  if (adminApi.countries.blocked(country) && !adminApi.moderatorOf(user)) return res.status(403).json(adminApi.countries.blockError(country));
  passwordFailures.delete(e164);
  user.lastLoginAt = new Date().toISOString();
  saveStore(store);
  const token = userToken(user);
  return res.json({ ok: true, verified: true, phone: e164, country, userId, token, name: user.name || '', hasPassword: true, mustChangePassword: adminApi.mustChangePassword(user) });
});

// حالة طلب الدفع: التطبيق يتابعها تلقائياً فتظهر العملات فور اكتمال الدفع.
app.get('/api/paypal/order-status/:id', requireAppKey, (req, res) => {
  const orderId = String(req.params.id || '').trim();
  if (!/^[A-Za-z0-9-]{5,64}$/.test(orderId)) return res.status(400).json({ error: 'Invalid order.', code: 'INVALID_ORDER_ID' });
  const done = own(store.capturedOrders, orderId);
  if (done) return res.json({ ok: true, status: 'COMPLETED', coins: done.coins });
  const o = own(store.orders, orderId);
  if (!o) return res.status(404).json({ error: 'Order not found.', code: 'ORDER_NOT_FOUND' });
  return res.json({ ok: true, status: o.status || 'CREATED', coins: o.coins, reason: o.failReason || '' });
});

// ───────── العودة من PayPal: تأكيد الدفع ثم الرجوع للتطبيق تلقائياً ─────────
const APP_PACKAGE = 'sa.haraj.haraj_saudi_app';
const htmlEsc = (v) =>
  String(v == null ? '' : v).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

/** نتيجة طلب الدفع من بيانات السيرفر نفسها (لا يُقبل نص من الرابط حتى لا يُستغل لرسائل مزيفة). */
function payPalResultFor(orderId) {
  const done = own(store.capturedOrders, orderId);
  if (done) return { orderId, status: 'success', coins: done.coins, reason: '' };
  const o = own(store.orders, orderId);
  if (o && o.status === 'DECLINED') return { orderId, status: 'failed', coins: 0, reason: o.failReason || '' };
  if (o && o.status === 'CANCELLED') return { orderId, status: 'cancelled', coins: 0, reason: '' };
  return { orderId, status: 'pending', coins: o ? o.coins : 0, reason: '' };
}

/** رابط يفتح التطبيق على أندرويد (وإن تعذّر يفتح صفحة النتيجة في المتصفح). */
function appReturnLinks(req, result) {
  const qs = new URLSearchParams({ status: result.status, token: result.orderId || '' }).toString();
  const fallback = `${getBaseUrl(req)}/paypal/result?${qs}`;
  return {
    intent: `intent://paypal/return?${qs}#Intent;scheme=harajsaudi;package=${APP_PACKAGE};S.browser_fallback_url=${encodeURIComponent(fallback)};end`,
    scheme: `harajsaudi://paypal/return?${qs}`,
    fallback,
  };
}

function resultPage(result, links) {
  const ok = result.status === 'success';
  const pending = result.status === 'pending';
  const color = ok ? '#15803d' : pending ? '#b45309' : '#b91c1c';
  const icon = ok ? '✅' : pending ? '⏳' : '❌';
  const title = ok ? 'تم الدفع بنجاح' : pending ? 'جاري تأكيد الدفع' : result.status === 'cancelled' ? 'أُلغيت عملية الدفع' : 'لم تتم عملية الدفع';
  const body = ok
    ? `أُضيفت <strong>${Number(result.coins) || 0}</strong> عملة إلى رصيدك.`
    : pending
      ? 'ستُضاف العملات تلقائياً فور تأكيد PayPal للدفع.'
      : result.status === 'cancelled'
        ? 'لم يُخصم أي مبلغ. يمكنك المحاولة مرة أخرى في أي وقت.'
        : `${htmlEsc(result.reason || 'رفض البنك عملية الدفع.')}<br>لم يُخصم أي مبلغ.`;
  return `<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>${title}</title>
  <style>
    body { font-family: Tahoma, Arial, sans-serif; background: #f3f6f8; text-align: center; padding: 48px 20px; color: #1f2937; }
    .card { max-width: 420px; margin: 0 auto; background: #fff; border-radius: 18px; padding: 30px 22px; box-shadow: 0 4px 16px rgba(0,0,0,0.08); }
    .big { font-size: 48px; }
    h1 { color: ${color}; font-size: 22px; margin: 10px 0; }
    p { line-height: 1.8; font-size: 15px; }
    a.btn { display: block; margin-top: 18px; background: #14532d; color: #fff; text-decoration: none; padding: 14px; border-radius: 14px; font-weight: bold; }
  </style>
</head>
<body>
  <div class="card">
    <div class="big">${icon}</div>
    <h1>${title}</h1>
    <p>${body}</p>
    ${links ? `<a class="btn" href="${htmlEsc(links.intent)}">العودة لتطبيق حراج السعودية</a>` : ''}
  </div>
</body>
</html>`;
}

/** يعيد المشتري للتطبيق مباشرة على أندرويد، أو يعرض صفحة النتيجة. */
function sendPayPalResult(req, res, result) {
  res.setHeader('Cache-Control', 'no-store');
  const links = appReturnLinks(req, result);
  if (/Android/i.test(String(req.headers['user-agent'] || ''))) return res.redirect(302, links.intent);
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  return res.send(resultPage(result, links));
}

/** صفحة العودة بعد الدفع: تؤكد الطلب وتضيف العملات فوراً، ثم ترجع المشتري للتطبيق. */
app.get('/paypal/return', async (req, res) => {
  const orderId = String(req.query.token || '').trim();
  const valid = /^[A-Za-z0-9-]{5,64}$/.test(orderId) && own(store.orders, orderId);
  if (valid && isConfigured()) {
    // يؤكد الدفع ويضيف العملات؛ وإن تعذّر الآن يبقى «جاري التأكيد» ويكمل التطبيق المتابعة.
    await captureAndCredit(orderId).catch(() => {});
  }
  return sendPayPalResult(req, res, valid ? payPalResultFor(orderId) : { orderId: '', status: 'pending', coins: 0, reason: '' });
});

/** صفحة الدفع بالبطاقة لطلب قائم. المنتهي أو غير المعروف يذهب إلى صفحة نتيجته. */
app.get('/paypal/card', (req, res) => {
  const orderId = String(req.query.token || '').trim();
  const order = /^[A-Za-z0-9-]{5,64}$/.test(orderId) ? own(store.orders, orderId) : null;
  if (!order || !order.approveUrl || !isConfigured() || own(store.capturedOrders, orderId) || order.status === 'CANCELLED') {
    return res.redirect(302, `/paypal/result?token=${encodeURIComponent(orderId.slice(0, 64))}`);
  }
  const nonce = crypto.randomBytes(16).toString('base64');
  const sar = (Number(order.amount) * control.get('payments.sarPerUsd')).toFixed(2);
  res.set(cardPageHeaders(nonce));
  return res.send(cardPage({ order, clientId: paypalClientId(), nonce, sar, locale: localeOf(order.country) }));
});

/** ألغى المشتري الدفع من صفحة PayPal. */
app.get('/paypal/cancel', (req, res) => {
  const orderId = String(req.query.token || '').trim();
  const valid = /^[A-Za-z0-9-]{5,64}$/.test(orderId) && own(store.orders, orderId);
  if (valid && !own(store.capturedOrders, orderId)) {
    markOrderFailed(orderId, 'CANCELLED', 'أُلغيت عملية الدفع ولم يُخصم أي مبلغ.');
  }
  return sendPayPalResult(req, res, valid ? payPalResultFor(orderId) : { orderId: '', status: 'cancelled', coins: 0, reason: '' });
});

/** صفحة النتيجة (احتياطية إذا لم يفتح التطبيق تلقائياً). */
app.get('/paypal/result', (req, res) => {
  const orderId = String(req.query.token || '').trim();
  const result = /^[A-Za-z0-9-]{5,64}$/.test(orderId) && own(store.orders, orderId)
    ? payPalResultFor(orderId)
    : { orderId: '', status: 'pending', coins: 0, reason: '' };
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  res.setHeader('Cache-Control', 'no-store');
  res.send(resultPage(result, appReturnLinks(req, result)));
});

app.use((req, res) => {
  res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
});

app.use((err, req, res, next) => {
  if (res.headersSent) return next(err);
  if (err && err.type === 'entity.parse.failed') {
    return res.status(400).json({ error: 'Invalid JSON body.', code: 'INVALID_JSON' });
  }
  if (err && err.type === 'entity.too.large') {
    return res.status(413).json({ error: 'Request body too large.', code: 'BODY_TOO_LARGE' });
  }
  console.error('Unhandled server error:', err && err.message);
  return res.status(500).json({ error: 'Internal server error.', code: 'INTERNAL_ERROR' });
});

/**
 * يستبدل محتوى الذاكرة بالبيانات المحمّلة من القاعدة، مع الإبقاء على الأقسام التي
 * أنشأتها الوحدات عند التشغيل (الدعم الفني، الأجهزة والإحصائيات، البلاغات، الجهات...)
 * إذا لم تكن موجودة في القاعدة بعد. بدون ذلك تختفي هذه الأقسام بعد كل إعادة تشغيل
 * فتفشل صفحاتها في تطبيق الإدارة بخطأ في السيرفر.
 */
function applyLoadedStore(loaded) {
  const prev = { ...store };
  const next = normalizeStore(loaded);
  for (const k of Object.keys(store)) delete store[k];
  Object.assign(store, next);
  for (const [k, v] of Object.entries(prev)) {
    if (store[k] === undefined || store[k] === null) store[k] = v;
  }
  // أول مالك من متغيرات البيئة يبقى متاحاً إذا كانت القاعدة بلا مسؤولين.
  if (!store.admins || Object.keys(store.admins).length === 0) store.admins = prev.admins || {};
  // الوحدات تعيد تهيئة أقسامها (القيم الافتراضية والترقيات) على البيانات المحمّلة.
  events.emit('store.loaded');
}

/**
 * منشّط داخلي: خطة Render المجانية تُنيم السيرفر بعد 15 دقيقة بلا طلبات.
 * السيرفر يطلب رابطه العام كل 10 دقائق فيبقى نشطاً طوال اليوم (يمكن إيقافه بـ KEEP_ALIVE=false).
 */
function startKeepAlive() {
  const base = String(process.env.KEEP_ALIVE_URL || process.env.RENDER_EXTERNAL_URL || '').replace(/\/+$/, '');
  if (!base || process.env.KEEP_ALIVE === 'false') return;
  const ping = () =>
    fetch(`${base}/health`, { signal: AbortSignal.timeout(20000) }).catch((e) =>
      console.warn('keep-alive ping failed:', e && e.message),
    );
  setInterval(ping, 10 * 60 * 1000).unref();
  console.log(`keep-alive: pinging ${base}/health every 10 minutes`);
}

/**
 * إذا بدأ السيرفر بلا أي مستخدمين (قاعدة جديدة بعد انتهاء القاعدة المجانية مثلاً) والتخزين السحابي
 * مضبوط من متغيرات Render: تُستعاد آخر نسخة احتياطية تلقائياً.
 */
async function restoreFromCloud() {
  if (Object.keys(store.users || {}).length > 0 || !storage.objectStore()) return false;
  try {
    const backup = await storage.readLatestBackup();
    if (!backup || !backup.users || Object.keys(backup.users).length === 0) return false;
    const media = { ...backup };
    delete backup[storage.MEDIA_INDEX];
    applyLoadedStore(backup);
    storage.relinkMedia(media).catch((e) => console.warn('media links not restored:', e && e.message));
    if (storage.usingDatabase()) storage.scheduleSave(store);
    else saveStore(store);
    console.log(`cloud: restored ${Object.keys(store.users).length} users from the latest cloud backup`);
    return true;
  } catch (e) {
    console.warn('cloud restore skipped:', e && (e.name || e.message));
    return false;
  }
}

/** يحمّل البيانات من القاعدة المجانية (إن وُجدت) ويستبدل محتوى الذاكرة بها. */
async function initStorage() {
  const loaded = await storage.init({ databaseUrl: process.env.DATABASE_URL, dataFilePath: DATA_FILE_PATH });
  if (loaded) applyLoadedStore(loaded);
  else if (!(await restoreFromCloud()) && storage.usingDatabase()) {
    // قاعدة جديدة فارغة: انقل البيانات الحالية إليها.
    storage.scheduleSave(store);
  }
  return storage.usingDatabase();
}

if (require.main === module) {
  initStorage()
    .then((db) => {
      const server = app.listen(PORT, () => {
        console.log(`Haraj backend listening on port ${PORT} (storage: ${db ? 'postgres' : 'file'}, paypal: ${paypalModeNow()})`);
      });
      startKeepAlive();
      setInterval(() => releases.touch(), 10 * 60 * 1000).unref();
      cloudOps.startSchedule();
      database.start().catch((e) => console.error('database tables not started:', e.message));
      monitor.start();
      const shutdown = () => server.close(() => storage.close().finally(() => process.exit(0)));
      process.on('SIGTERM', shutdown);
      process.on('SIGINT', shutdown);
    })
    .catch((err) => {
      console.error('Failed to initialise storage:', err.message);
      process.exit(1);
    });
}

module.exports = {
  database, adminApi, marketplace, adminWeb, adminRelease, githubFiles, monitor, releases, app, control, store, initStorage, applyLoadedStore, storage, normalizeStore, sanitizeUserId, parseCustomId, normalizePhone, verifyToken, signToken };
