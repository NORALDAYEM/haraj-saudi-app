'use strict';
// حدود ذكية لكل حساب إداري: نطاق الدول، والقراءة فقط، وحد العمليات اليومي، وساعات العمل. تُفرض في requirePerm.
const { own } = require('./safe');

const NAMES = new Set(require('./countries.json').map((c) => c.iso));
// ما يمكن حصره بدولة. بقية الصلاحيات تؤثر في كل الدول، فلا تعمل لمن له نطاق دول.
const SCOPED = new Set([
  'dashboard.view',
  'users.view', 'users.edit', 'users.photos', 'users.bio', 'users.privacy', 'users.phone', 'users.password', 'users.create', 'users.ban', 'users.unban', 'users.restrict', 'users.sessions', 'users.names', 'users.dossier',
  'kyc.view', 'kyc.documents', 'kyc.review', 'kyc.revoke', 'partners.view', 'partners.documents', 'partners.manage', 'partners.suspend',
  'listings.view', 'listings.manage', 'listings.restore', 'listings.notes', 'listings.feature', 'listings.edit', 'listings.price', 'listings.delete', 'auctions.bidders', 'auctions.cancel',
  'comments.moderate', 'comments.restore', 'comments.delete', 'jobs.manage', 'jobs.restore', 'jobs.feature', 'jobs.delete', 'cvs.view', 'cvs.manage',
  'requests.view', 'requests.manage', 'requests.price', 'requests.assign', 'support.view', 'support.chat', 'support.close', 'reports.view', 'reports.manage', 'monitor.abuse',
  'notifications.send', 'notifications.broadcast', 'geo.edit',
  'users.phoneEdit', 'users.location', 'partners.create', 'payments.view', 'payments.resolve', 'support.topup', 'coins.grant', 'coins.deduct', 'coins.refund', 'dues.settle',
  'badges.grant', 'ids.grant', 'chats.monitor', 'push.test', 'popups.manage', 'popups.delete', 'moderators.manage', 'audit.view',
  'countries.visibility', 'countries.block', 'countries.sections', 'countries.messages', 'countries.design',
]);
// ما يُضبط لكل دولة وحدها. يعمل لمن حُصر بدول داخل بيئة دولة من دوله فقط، ولا يمس بقية الدول.
const ENV = new Set([
  'features.toggle', 'actions.listings', 'actions.social', 'actions.account', 'actions.jobs', 'actions.service', 'settings.edit', 'limits.manage', 'pricing.edit', 'ridePricing.edit',
  'auctions.tune', 'privacy.tune', 'texts.edit', 'layout.edit', 'options.edit', 'tiles.edit', 'ads.boards', 'payments.methods', 'fields.edit', 'categories.edit',
  'content.edit', 'ambience.manage', 'appPermissions.manage', 'messages.edit', 'sounds.manage', 'themes.default',
]);
/** كل ما يعمل على دولة وحدها: دور «مدير دولة». */
const COUNTRY_PERMS = [...SCOPED, ...ENV];
/** مسارات تحفظ لدولة واحدة عند إرسال رمزها في x-admin-country. */
const isEnvPath = (path) => /^\/api\/admin\/(preview|overview|library|content|ui|ambience|app-permissions|messages|sounds(\/events)?|ride-pricing|themes(\/[^/]+\/default)?|control(\/reset|\/copy|\/content\/mainSections\/[^/]+\/(versions|restore)|\/(texts|layouts|options|content)(\/[^/]+)?)?)\/?$/i.test(path);
const list = (l) => (l && Array.isArray(l.countries) ? l.countries : []);
/** الدول المسموحة للحساب، أو null لكل الدول. */
const scopeOf = (a) => (a && a.env ? new Set([a.env]) : a && a.role !== 'owner' && list(a.limits).length ? new Set(list(a.limits)) : null);
const scopedPerms = (a, perms) => (scopeOf(a) ? perms.filter((p) => SCOPED.has(p) || ENV.has(p)) : perms);
/** هل تعمل الصلاحية لهذا الحساب في الطلب الحالي؟ */
const usable = (a, perm) => !scopeOf(a) || SCOPED.has(perm) || Boolean(a.envPath && ENV.has(perm));

/** يقرأ الحدود المرسلة فقط: { value } أو { error }. */
function readLimits(l) {
  const value = {};
  if (l.countries !== undefined) {
    const c = Array.isArray(l.countries) ? [...new Set(l.countries.map((x) => String(x).toUpperCase()))] : null;
    if (!c || !c.every((x) => NAMES.has(x))) return { error: 'قائمة دول الحساب غير صحيحة.' };
    value.countries = c;
  }
  if (l.readOnly !== undefined) {
    if (typeof l.readOnly !== 'boolean') return { error: 'القراءة فقط: تشغيل أو إيقاف.' };
    value.readOnly = l.readOnly;
  }
  if (l.support !== undefined) {
    const s = Array.isArray(l.support) ? [...new Set(l.support.map(String))] : null;
    if (!s || s.length > 60 || !s.every((x) => /^[A-Za-z0-9_-]{1,40}$/.test(x))) return { error: 'أقسام الدعم غير صحيحة.' };
    value.support = s;
  }
  if (l.actionsPerDay !== undefined) {
    if (!Number.isInteger(l.actionsPerDay) || l.actionsPerDay < 0 || l.actionsPerDay > 100000) return { error: 'حد العمليات اليومي رقم صحيح من 0 فأكثر.' };
    value.actionsPerDay = l.actionsPerDay;
  }
  if (l.hours !== undefined) {
    const h = l.hours;
    if (h !== null && !(h && [h.from, h.to].every((x) => Number.isInteger(x) && x >= 0 && x <= 23) && h.from !== h.to)) return { error: 'ساعات العمل من 0 إلى 23، والبداية غير النهاية.' };
    value.hours = h === null ? null : { from: h.from, to: h.to };
  }
  return { value };
}

const top = (l) => Number(l && l.actionsPerDay) || Infinity;
const open = (h, x) => (h.from < h.to ? x >= h.from && x < h.to : x >= h.from || x < h.to);
const hoursOf = (l) => Array.from({ length: 24 }, (_, x) => x).filter((x) => !(l && l.hours) || open(l.hours, x));
/** هل حدود a أوسع من حدود b؟ */
function looser(a, b) {
  const [ca, cb] = [list(a), list(b)];
  if (cb.length && (!ca.length || ca.some((c) => !cb.includes(c)))) return true;
  if (b && b.readOnly && !(a && a.readOnly)) return true;
  if (top(a) > top(b)) return true;
  const [sa, sb] = [(a && a.support) || [], (b && b.support) || []];
  if (sb.length && (!sa.length || sa.some((x) => !sb.includes(x)))) return true;
  const hb = hoursOf(b);
  return hoursOf(a).some((x) => !hb.includes(x));
}
const hasAny = (l) => Boolean(l && (list(l).length || l.readOnly || l.actionsPerDay || l.hours || (l.support && l.support.length)));

/** سبب الرفض قبل تنفيذ الطلب، أو null. */
function check(store, admin, req) {
  const l = admin.limits;
  if (admin.role === 'owner' || !hasAny(l)) return null;
  const riyadh = new Date(Date.now() + 3 * 3600000);
  if (l.hours && !open(l.hours, riyadh.getUTCHours())) return `حسابك يعمل من الساعة ${l.hours.from} إلى ${l.hours.to} بتوقيت الرياض.`;
  if (req.method === 'GET') return null;
  if (l.readOnly) return 'حسابك للقراءة فقط.';
  if (l.actionsPerDay) {
    store.adminUsage = store.adminUsage && typeof store.adminUsage === 'object' ? store.adminUsage : {};
    const day = riyadh.toISOString().slice(0, 10);
    const key = String(admin.username).toLowerCase();
    const u = own(store.adminUsage, key);
    const n = u && u.day === day ? u.n : 0;
    if (n >= l.actionsPerDay) return `وصلت حدك اليومي (${l.actionsPerDay} عملية). يتجدد بعد منتصف الليل بتوقيت الرياض.`;
    store.adminUsage[key] = { day, n: n + 1 };
  }
  return null;
}

/** دولة ما يستهدفه الطلب بمعرّفه في المسار: undefined إن لم يستهدف عنصراً، و'' إن لم تُعرف. */
function targetCountry(store, req) {
  const p = req.params || {};
  const of = (id) => {
    const u = own(store.users, String(id || ''));
    return u ? String(u.country || 'SA').toUpperCase() : '';
  };
  // إعدادات التحكم: من حُصر بدول لا يصلها إلا داخل بيئة إحداها، وما سواها يخص كل الدول.
  if (req.admin && req.admin.envPath) return req.admin.env;
  if (/^\/api\/admin\/(control|preview)\b/i.test(req.path)) return '';
  if (p.userId !== undefined) return of(p.userId);
  if (p.driverId !== undefined) return of(p.driverId);
  if (p.country !== undefined) return String(p.country).toUpperCase();
  if (p.id === undefined) return undefined;
  const kind = (/^\/api\/admin\/([a-z-]+)/.exec(req.path) || [])[1];
  const id = String(p.id);
  const item = (m) => own(store[m], id);
  switch (kind) {
    case 'listings': {
      const l = item('listings');
      return l ? String(l.country || of(l.userId) || 'SA').toUpperCase() : '';
    }
    case 'jobs': {
      const j = item('jobs');
      return j ? String(j.country || 'SA').toUpperCase() : '';
    }
    case 'comments': {
      const l = own(store.listings, (item('comments') || {}).listingId);
      return l ? String(l.country || of(l.userId) || 'SA').toUpperCase() : '';
    }
    case 'cvs': {
      const hit = Object.entries(store.cvs || {}).find(([, v]) => Array.isArray(v) && v.some((c) => c.id === id));
      return hit ? of(hit[0]) : '';
    }
    case 'support':
      return of((item('support') || {}).userId);
    case 'reports':
      return reportCountry(store, item('reports'));
    case 'requests': {
      const r = own(p.kind === 'purchase' ? store.purchaseRequests : p.kind === 'cart' ? store.cartOrders : p.kind === 'shipping' ? store.shippingRequests : null, id);
      return of((r || {}).userId);
    }
    case 'monitor':
      return of((((store.monitor || {}).abuse || []).find((x) => x.id === id) || {}).userId);
    case 'topups':
      return of((own(store.topups || {}, id) || {}).userId);
    case 'payment-reviews':
      return of(((store.paymentReviews || []).find((x) => x.id === id) || {}).userId);
    case 'badges': {
      // المنح لمستخدم، وتعريف الشارة نفسها يخص كل الدول.
      return /\/grant$/.test(req.path) ? of((req.body || {}).userId) : '';
    }
    case 'popups':
      return popupCountry(store, (store.popups || []).find((x) => x.id === id));
    case 'chats': {
      // يراها مدير دولة أيٍّ من طرفيها.
      const t = item('chats') || {};
      const [a, b] = [of(t.buyerId), of(t.sellerId)];
      const mine = scopeOf(req.admin);
      return mine && mine.has(b) ? b : a;
    }
    case 'design-library':
      return undefined;
    default:
      return '';
  }
}
/** الدولة التي يصلها الإشعار المنبثق، و'' إن كان لأكثر من دولة. */
function popupCountry(store, p) {
  const a = (p && p.audience) || {};
  const u = a.who === 'user' ? own(store.users, String(a.userId || '')) : null;
  return a.who === 'country' ? String(a.country).toUpperCase() : u ? String(u.country || 'SA').toUpperCase() : '';
}
/** دولة من بُلّغ عنه. */
function reportCountry(store, r) {
  if (!r) return '';
  const l = own(store.listings, r.targetId);
  const u = own(store.users, r.targetId) || own(store.users, (l || {}).userId) || own(store.users, r.reporterId);
  return l && l.country ? String(l.country).toUpperCase() : u ? String(u.country || 'SA').toUpperCase() : '';
}

module.exports = { scopeOf, scopedPerms, readLimits, looser, hasAny, check, targetCountry, reportCountry, popupCountry, SCOPED, ENV, COUNTRY_PERMS, NAMES, isEnvPath, usable };
