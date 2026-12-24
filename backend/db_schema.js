'use strict';
// تعريف الجداول المترابطة: كل جدول أعمدته وروابطه وكيف تُقرأ سجلاته من بيانات التطبيق.
// أعمدة الأسرار (كلمات المرور، رموز الاستلام، بصمة الهوية) لا تدخل أي جدول.
const crypto = require('crypto');
const walletLib = require('./wallet');

const GROUPS = {
  accounts: 'الحسابات',
  access: 'المشرفون والصلاحيات',
  money: 'المحفظة والمشتريات',
  market: 'الإعلانات والمزادات',
  jobs: 'الوظائف',
  rides: 'الطلبات والمشاوير',
  social: 'التواصل والمحادثات',
  support: 'الدعم والبلاغات',
  logs: 'السجلات',
  custom: 'جداول خاصة',
};

/**
 * mode: sync يطابق التطبيق تماماً، keep لا يُحذف منه (تُعلَّم السجلات المحذوفة)، append سجل دائم لا يُعدَّل.
 * العمود: [الاسم، النوع، التسمية، خيارات]. الخيارات: fk جدول الربط، soft لا يُحسب نقص المربوط خللاً، mask رقم جوال.
 */
const TABLES = {};
const table = (name, group, label, perm, mode, cols, rows) => {
  TABLES[name] = { name, group, label, perm, mode, rows, cols: [['id', 'text', 'المعرّف'], ...cols].map(([n, type, l, o = {}]) => ({ name: n, type, label: l, ...o })) };
};
const user = (n, label, o = {}) => [n, 'text', label, { fk: 'users', ...o }];
const listing = (n = 'listing_id', o = {}) => [n, 'text', 'الإعلان', { fk: 'listings', ...o }];
const admin = (n, label) => [n, 'text', label, { fk: 'admins', soft: true }];
const vals = (m) => (m && typeof m === 'object' ? Object.values(m).filter((x) => x && typeof x === 'object') : []);
const entries = (m) => (m && typeof m === 'object' ? Object.entries(m) : []);
const arr = (v) => (Array.isArray(v) ? v : []);
const low = (v) => (v ? String(v).toLowerCase() : null);
const hash = (...p) => crypto.createHash('sha1').update(JSON.stringify(p)).digest('hex').slice(0, 24);

// ───── الحسابات ─────
table('users', 'accounts', 'المستخدمون', 'users.view', 'keep', [
  ['name', 'text', 'الاسم'], ['phone', 'text', 'الجوال', { mask: true }], ['country', 'text', 'الدولة'], ['city', 'text', 'المدينة'], ['gender', 'text', 'الجنس'],
  ['public_id', 'text', 'الرقم الظاهر'], ['premium_id', 'text', 'الرقم المميز'], ['verified_at', 'time', 'توثيق الجوال'], ['banned', 'bool', 'محظور'], ['banned_reason', 'text', 'سبب الحظر'],
  ['is_moderator', 'bool', 'مشرف'], ['created_at', 'time', 'التسجيل'], ['last_login_at', 'time', 'آخر دخول'], ['last_seen_at', 'time', 'آخر ظهور'],
], (s) => entries(s.users).map(([id, u]) => ({
  id, name: u.name, phone: u.phone, country: u.country || 'SA', city: u.city, gender: u.gender, public_id: u.publicId, premium_id: (u.premiumId || {}).id, verified_at: u.verifiedAt,
  banned: u.banned === true, banned_reason: u.bannedReason, is_moderator: Boolean(u.moderator && u.moderator.active), created_at: u.createdAt, last_login_at: u.lastLoginAt, last_seen_at: u.lastSeenAt,
})));
table('user_restrictions', 'accounts', 'قيود المستخدمين', 'users.view', 'sync', [user('user_id', 'المستخدم'), ['action', 'text', 'الإجراء الممنوع'], ['reason', 'text', 'السبب'], ['until', 'time', 'حتى']],
  (s) => vals(s.users).flatMap((u) => arr((u.restriction || {}).ids).map((a) => ({ id: `${u.userId}:${a}`, user_id: u.userId, action: a, reason: u.restriction.reason, until: u.restriction.until }))));
table('devices', 'accounts', 'أجهزة المستخدمين', 'stats.view', 'sync', [user('user_id', 'المستخدم'), ['platform', 'text', 'النظام'], ['app_version', 'text', 'نسخة التطبيق'], ['build', 'int', 'رقم البناء'], ['opens', 'int', 'مرات الفتح'], ['first_seen', 'time', 'أول ظهور'], ['last_seen', 'time', 'آخر ظهور']],
  (s) => entries(s.devices).map(([id, d]) => ({ id: hash(id), user_id: d.userId, platform: d.platform, app_version: d.appVersion, build: d.build, opens: d.opens, first_seen: d.firstSeen, last_seen: d.lastSeen })));
table('kyc_requests', 'accounts', 'طلبات التوثيق', 'kyc.view', 'sync', [user('user_id', 'المستخدم'), ['doc_type', 'text', 'نوع الوثيقة'], ['status', 'text', 'الحالة'], ['submitted_at', 'time', 'الإرسال'], ['reviewed_at', 'time', 'المراجعة'], admin('reviewed_by', 'راجعه'), ['note', 'text', 'ملاحظة']],
  (s) => entries(s.kyc).map(([id, k]) => ({ id, user_id: id, doc_type: k.docType, status: k.status, submitted_at: k.submittedAt, reviewed_at: k.reviewedAt, reviewed_by: low(k.reviewedBy), note: k.note })));
table('partners', 'accounts', 'حسابات الأعمال والسائقون', 'partners.view', 'sync', [
  user('user_id', 'المستخدم'), ['type', 'text', 'النوع'], ['business_name', 'text', 'الاسم التجاري'], ['city', 'text', 'المدينة'], ['status', 'text', 'الحالة'], ['vehicle', 'text', 'المركبة'], ['plate', 'text', 'اللوحة'],
  ['fee_paid', 'int', 'الرسوم المدفوعة'], ['completed_jobs', 'int', 'الطلبات المكتملة'], ['rating_sum', 'int', 'مجموع التقييم'], ['rating_count', 'int', 'عدد التقييمات'], ['created_at', 'time', 'الإنشاء'], ['reviewed_at', 'time', 'المراجعة'], admin('reviewed_by', 'راجعه'),
], (s) => entries(s.partners).map(([id, p]) => ({
  id, user_id: id, type: p.type, business_name: p.businessName, city: p.city, status: p.status, vehicle: (p.vehicle || {}).kind, plate: (p.vehicle || {}).plate, fee_paid: p.feePaid, completed_jobs: p.completedJobs,
  rating_sum: p.ratingSum, rating_count: p.ratingCount, created_at: p.createdAt, reviewed_at: p.reviewedAt, reviewed_by: low(p.reviewedBy),
})));
table('badges', 'accounts', 'الشارات', 'badges.manage', 'sync', [['name', 'text', 'الاسم'], ['kind', 'text', 'النوع'], ['metric', 'text', 'المقياس'], ['active', 'bool', 'مفعّلة']],
  (s) => entries((s.badges || {}).defs).map(([id, b]) => ({ id, name: b.name, kind: b.kind, metric: b.metric, active: b.active !== false })));
table('badge_levels', 'accounts', 'مستويات الشارات', 'badges.manage', 'sync', [['badge_id', 'text', 'الشارة', { fk: 'badges' }], ['level', 'int', 'المستوى'], ['name', 'text', 'الاسم'], ['threshold', 'int', 'يبدأ من'], ['color', 'text', 'اللون']],
  (s) => entries((s.badges || {}).defs).flatMap(([id, b]) => arr(b.levels).map((l, i) => ({ id: `${id}:${i}`, badge_id: id, level: i, name: l.name, threshold: l.threshold, color: l.color }))));
table('user_badges', 'accounts', 'شارات المستخدمين', 'badges.manage', 'sync', [user('user_id', 'المستخدم'), ['badge_id', 'text', 'الشارة', { fk: 'badges' }], ['level_id', 'text', 'المستوى', { fk: 'badge_levels', soft: true }], admin('granted_by', 'منحها'), ['granted_at', 'time', 'المنح']],
  (s) => entries((s.badges || {}).grants).flatMap(([uid, g]) => entries(g).map(([b, x]) => ({ id: `${uid}:${b}`, user_id: uid, badge_id: b, level_id: Number.isInteger(x.level) ? `${b}:${x.level}` : null, granted_by: low(x.by), granted_at: x.at }))));

// ───── المشرفون والصلاحيات ─────
table('admins', 'access', 'حسابات الإدارة', 'admins.manage', 'keep', [['username', 'text', 'اسم الدخول'], ['role', 'text', 'نوع الدور'], ['role_id', 'text', 'الدور المخصص', { fk: 'roles' }], ['active', 'bool', 'مفعّل'], ['created_by', 'text', 'أنشأه'], ['created_at', 'time', 'الإنشاء'], ['last_login_at', 'time', 'آخر دخول'], ['expires_at', 'time', 'ينتهي']],
  (s) => entries(s.admins).map(([id, a]) => ({ id: low(id), username: a.username, role: a.role, role_id: a.roleId, active: a.active !== false, created_by: a.createdBy, created_at: a.createdAt, last_login_at: a.lastLoginAt, expires_at: a.accessExpiresAt })));
table('roles', 'access', 'الأدوار المخصصة', 'admins.manage', 'sync', [['name', 'text', 'الاسم'], ['created_at', 'time', 'الإنشاء'], ['updated_at', 'time', 'التعديل']],
  (s) => entries(s.roles).map(([id, r]) => ({ id, name: r.name, created_at: r.createdAt, updated_at: r.updatedAt })));
table('permissions', 'access', 'الصلاحيات', 'admins.manage', 'sync', [['label', 'text', 'الوصف'], ['group_name', 'text', 'المجموعة'], ['sensitive', 'bool', 'حساسة']],
  (s, x) => entries(x.permissions).map(([id, label]) => ({ id, label, group_name: x.permissionGroup(id), sensitive: x.sensitive.includes(id) })));
const permCol = ['permission_id', 'text', 'الصلاحية', { fk: 'permissions', soft: true }];
table('role_permissions', 'access', 'صلاحيات الأدوار', 'admins.manage', 'sync', [['role_id', 'text', 'الدور', { fk: 'roles' }], permCol],
  (s) => entries(s.roles).flatMap(([id, r]) => [...new Set(arr(r.permissions))].map((p) => ({ id: `${id}:${p}`, role_id: id, permission_id: p }))));
table('admin_permissions', 'access', 'صلاحيات حسابات الإدارة', 'admins.manage', 'sync', [['admin_id', 'text', 'الحساب', { fk: 'admins' }], permCol],
  (s, x) => entries(s.admins).flatMap(([id, a]) => [...new Set(x.permissionsOf(a))].map((p) => ({ id: `${low(id)}:${p}`, admin_id: low(id), permission_id: p }))));
table('moderator_permissions', 'access', 'صلاحيات مشرفي التطبيق', 'admins.manage', 'sync', [user('user_id', 'المشرف'), permCol],
  (s) => vals(s.users).filter((u) => u.moderator && u.moderator.active).flatMap((u) => [...new Set(arr(u.moderator.permissions))].map((p) => ({ id: `${u.userId}:${p}`, user_id: u.userId, permission_id: p }))));

// ───── المال ─────
table('wallets', 'money', 'المحافظ', 'payments.view', 'sync', [user('user_id', 'صاحب المحفظة'), ['balance', 'int', 'الرصيد'], ['credited', 'int', 'مجموع الإضافات'], ['debited', 'int', 'مجموع الخصومات'], ['entries', 'int', 'عدد الحركات'], ['last_entry_at', 'time', 'آخر حركة']],
  (s, x) => [...x.wallet.index().users].map(([uid, w]) => ({ id: uid, user_id: uid, balance: w.balance, credited: w.credited, debited: w.debited, entries: w.entries.length, last_entry_at: w.entries[w.entries.length - 1].recordedAt })));
table('coin_packages', 'money', 'باقات الشحن', 'payments.view', 'sync', [['coins', 'int', 'العملات'], ['amount', 'num', 'السعر'], ['currency', 'text', 'العملة']],
  (s) => entries(s.packages).map(([id, p]) => ({ id, coins: p.coins, amount: p.amount, currency: p.currency })));
table('payments', 'money', 'المدفوعات', 'payments.view', 'keep', [user('user_id', 'المستخدم'), ['coins', 'int', 'العملات'], ['amount', 'num', 'المبلغ'], ['currency', 'text', 'العملة'], ['status', 'text', 'الحالة'], ['capture_id', 'text', 'رقم التحصيل'], ['fail_reason', 'text', 'سبب الفشل'], ['created_at', 'time', 'الإنشاء'], ['captured_at', 'time', 'الدفع']],
  (s) => [...new Set([...Object.keys(s.orders || {}), ...Object.keys(s.capturedOrders || {})])].map((id) => {
    const o = { ...(s.orders || {})[id], ...(s.capturedOrders || {})[id] };
    return { id, user_id: o.userId, coins: o.coins, amount: o.amount, currency: o.currency, status: o.status, capture_id: o.captureId, fail_reason: o.failReason, created_at: o.createdAt || o.capturedAt, captured_at: o.capturedAt };
  }));
const entryId = (e) => e.id || hash(e.type, e.orderId, e.captureId, e.userId, e.recordedAt);
table('wallet_entries', 'money', 'حركات العملات', 'payments.view', 'append', [
  user('user_id', 'المستخدم'), ['type', 'text', 'النوع'], ['section', 'text', 'القسم'], ['change', 'int', 'التغير'], ['balance_before', 'int', 'الرصيد قبلها'], ['balance_after', 'int', 'الرصيد بعدها'], ['reason', 'text', 'السبب'],
  ['payment_id', 'text', 'الدفعة', { fk: 'payments', soft: true }], listing('listing_id', { soft: true }), ['shipping_id', 'text', 'الطلب', { fk: 'shipping_requests', soft: true }], ['job_id', 'text', 'الوظيفة', { fk: 'jobs', soft: true }],
  ['refund_of', 'text', 'استرداد للحركة', { fk: 'wallet_entries' }], ['ref', 'text', 'المرجع'], admin('admin_id', 'نفذها'), ['at', 'time', 'الوقت'],
], (s, x) => [...x.wallet.index().users].flatMap(([uid, w]) => {
  let run = 0;
  return w.entries.map((e) => {
    const before = run;
    run += walletLib.signed(e);
    const sec = walletLib.sectionOf(e);
    return {
      id: entryId(e), user_id: uid, type: e.type, section: sec, change: walletLib.signed(e), balance_before: before, balance_after: run, reason: e.reason, payment_id: e.orderId,
      listing_id: ['listings', 'auctions'].includes(sec) ? e.ref : null, shipping_id: sec === 'rides' ? e.ref : null, job_id: sec === 'jobs' ? e.ref : null,
      refund_of: e.refundOf, ref: e.ref || e.orderId, admin_id: low(e.by), at: e.recordedAt,
    };
  });
}));
table('payment_reviews', 'money', 'مدفوعات تحتاج مراجعة', 'payments.view', 'keep', [user('user_id', 'المستخدم', { soft: true }), ['payment_id', 'text', 'الدفعة', { fk: 'payments', soft: true }], ['coins', 'int', 'العملات'], ['amount', 'num', 'المبلغ'], ['status', 'text', 'الحالة'], ['reason', 'text', 'السبب'], admin('resolved_by', 'أغلقها'), ['at', 'time', 'الوقت'], ['resolved_at', 'time', 'الإغلاق']],
  (s) => arr(s.paymentReviews).map((p) => ({ id: p.id, user_id: p.userId, payment_id: p.orderId, coins: p.coins, amount: p.amount, status: p.status, reason: p.reason, resolved_by: low(p.resolvedBy), at: p.at, resolved_at: p.resolvedAt })));
table('store_items', 'money', 'قطع متجر الزينة', 'payments.view', 'sync', [['name', 'text', 'الاسم'], ['type', 'text', 'النوع'], ['price', 'int', 'السعر'], ['duration_days', 'int', 'المدة بالأيام'], ['active', 'bool', 'معروضة']],
  (s) => entries((s.cosmetics || {}).items).map(([id, i]) => ({ id, name: i.name, type: i.type, price: i.price, duration_days: i.durationDays, active: i.active !== false })));
table('store_purchases', 'money', 'مشتريات المتجر', 'payments.view', 'sync', [user('user_id', 'المشتري'), ['item_id', 'text', 'القطعة', { fk: 'store_items', soft: true }], ['price', 'int', 'السعر'], ['at', 'time', 'الشراء'], ['expires_at', 'time', 'تنتهي']],
  (s) => entries((s.cosmetics || {}).purchases).flatMap(([uid, l]) => arr(l).map((p) => ({ id: hash(uid, p.itemId, p.at), user_id: uid, item_id: p.itemId, price: p.price, at: p.at, expires_at: p.expiresAt }))));
table('premium_ids', 'money', 'مبيعات الأرقام المميزة', 'payments.view', 'sync', [['number', 'text', 'الرقم'], user('user_id', 'المشتري'), ['tier', 'text', 'الفئة'], ['price', 'int', 'السعر'], ['at', 'time', 'الشراء']],
  (s) => arr((s.ids || {}).sales).map((x) => ({ id: hash(x.id, x.uid, x.at), number: x.id, user_id: x.uid, tier: x.tier, price: x.price, at: x.at })));
table('driver_dues', 'money', 'مستحقات السائقين', 'payments.view', 'sync', [user('driver_id', 'السائق'), ['due', 'num', 'المستحق'], ['total', 'num', 'الإجمالي'], ['settled', 'num', 'المسدد']],
  (s) => entries(s.driverDues).map(([id, d]) => ({ id, driver_id: id, due: d.due, total: d.total, settled: d.settled })));
table('driver_due_items', 'money', 'حركات مستحقات السائقين', 'payments.view', 'sync', [['due_id', 'text', 'كشف السائق', { fk: 'driver_dues' }], ['shipping_id', 'text', 'الطلب', { fk: 'shipping_requests', soft: true }], ['type', 'text', 'النوع'], ['amount', 'num', 'المبلغ'], ['percent', 'num', 'النسبة'], admin('admin_id', 'سجلها'), ['at', 'time', 'الوقت']],
  (s) => entries(s.driverDues).flatMap(([uid, d]) => arr(d.items).map((i) => ({ id: hash(uid, i.type, i.requestId, i.at, i.amount), due_id: uid, shipping_id: i.requestId, type: i.type, amount: i.amount, percent: i.percent, admin_id: low(i.by), at: i.at }))));

// ───── الإعلانات والمزادات ─────
table('categories', 'market', 'أقسام السوق', 'listings.view', 'sync', [['name', 'text', 'الاسم'], ['active', 'bool', 'ظاهر'], ['sort', 'int', 'الترتيب']],
  (s) => arr((s.content || {}).categories).map((c) => ({ id: c.id, name: c.name, active: c.active !== false, sort: c.order })));
table('listings', 'market', 'الإعلانات', 'listings.view', 'sync', [
  user('user_id', 'صاحب الإعلان'), ['category_id', 'text', 'القسم', { fk: 'categories', soft: true }], ['title', 'text', 'العنوان'], ['price', 'num', 'السعر بالريال'], ['condition', 'text', 'الحالة'], ['status', 'text', 'حالة النشر'],
  ['country', 'text', 'الدولة'], ['region', 'text', 'المنطقة'], ['city', 'text', 'المدينة'], ['district', 'text', 'الحي'], ['is_auction', 'bool', 'مزاد'], ['is_rental', 'bool', 'إيجار'], ['views', 'int', 'المشاهدات'],
  ['featured_until', 'time', 'مميز حتى'], ['created_at', 'time', 'النشر'], ['expires_at', 'time', 'الانتهاء'],
], (s) => entries(s.listings).map(([id, l]) => ({
  id, user_id: l.userId, category_id: l.categoryId, title: l.title, price: l.priceSar ?? l.price, condition: l.condition, status: l.status, country: l.country, region: l.region, city: l.gov, district: l.district,
  is_auction: l.isAuction === true, is_rental: l.isRental === true, views: l.views, featured_until: l.featuredUntil, created_at: l.createdAt, expires_at: l.expiresAt,
})));
table('listing_images', 'market', 'صور الإعلانات', 'listings.view', 'sync', [listing(), ['position', 'int', 'الترتيب'], ['url', 'text', 'الرابط']],
  (s) => vals(s.listings).flatMap((l) => arr(l.images).map((url, i) => ({ id: `${l.id}:${i}`, listing_id: l.id, position: i, url }))));
table('listing_attributes', 'market', 'خانات الإعلانات', 'listings.view', 'sync', [listing(), ['field', 'text', 'الخانة'], ['value', 'text', 'القيمة']],
  (s) => vals(s.listings).flatMap((l) => entries(l.attributes).map(([k, v]) => ({ id: `${l.id}:${k}`, listing_id: l.id, field: k, value: typeof v === 'object' ? JSON.stringify(v) : v }))));
table('listing_reactions', 'market', 'التفاعل مع الإعلانات', 'listings.view', 'sync', [listing(), user('user_id', 'المستخدم'), ['kind', 'text', 'التفاعل']],
  (s) => vals(s.listings).flatMap((l) => entries(l.reactions).map(([uid, k]) => ({ id: `${l.id}:${uid}`, listing_id: l.id, user_id: uid, kind: typeof k === 'string' ? k : 'like' }))));
table('auctions', 'market', 'المزادات', 'auctions.bidders', 'sync', [listing(), ['start_price', 'num', 'سعر البداية'], ['buy_now', 'num', 'الشراء الفوري'], ['min_increment', 'num', 'أقل زيادة'], ['current_bid', 'num', 'السعر الحالي'], user('leader_id', 'المتصدر'), ['bid_count', 'int', 'عدد المزايدات'], ['closed', 'bool', 'منتهٍ'], ['ends_at', 'time', 'الانتهاء']],
  (s) => vals(s.listings).filter((l) => l.auction).map((l) => ({ id: l.id, listing_id: l.id, start_price: l.auction.startPrice, buy_now: l.auction.buyNowPrice, min_increment: l.auction.minIncrement, current_bid: l.auction.currentBid, leader_id: l.auction.leaderId, bid_count: l.auction.bidCount, closed: l.auction.closed === true, ends_at: l.auction.endsAt })));
table('auction_entrants', 'market', 'الداخلون في المزادات', 'auctions.bidders', 'sync', [['auction_id', 'text', 'المزاد', { fk: 'auctions' }], user('user_id', 'المستخدم')],
  (s) => vals(s.listings).filter((l) => l.auction).flatMap((l) => [...new Set(arr(l.auction.entrants))].map((u) => ({ id: `${l.id}:${u}`, auction_id: l.id, user_id: u }))));
table('bids', 'market', 'المزايدات', 'auctions.bidders', 'sync', [['auction_id', 'text', 'المزاد', { fk: 'auctions' }], user('user_id', 'المزايد'), ['amount', 'num', 'المبلغ'], ['at', 'time', 'الوقت']],
  (s) => entries(s.bids).flatMap(([l, list]) => arr(list).map((b, i) => ({ id: b.id || `${l}:${i}`, auction_id: l, user_id: b.userId, amount: b.amount, at: b.at }))));
table('comments', 'market', 'التعليقات', 'comments.moderate', 'sync', [listing(), user('user_id', 'الكاتب'), ['parent_id', 'text', 'رد على', { fk: 'comments' }], ['text', 'text', 'النص'], ['hidden', 'bool', 'مخفي'], ['deleted', 'bool', 'محذوف'], ['created_at', 'time', 'الوقت']],
  (s) => entries(s.comments).map(([id, c]) => ({ id, listing_id: c.listingId, user_id: c.userId, parent_id: c.parentId, text: c.deleted ? '' : c.text, hidden: c.hidden === true, deleted: c.deleted === true, created_at: c.createdAt })));

// ───── الوظائف ─────
table('jobs', 'jobs', 'الوظائف', 'jobs.manage', 'sync', [user('user_id', 'الناشر'), ['kind', 'text', 'النوع'], ['title', 'text', 'العنوان'], ['company', 'text', 'الجهة'], ['category', 'text', 'التصنيف'], ['city', 'text', 'المدينة'], ['country', 'text', 'الدولة'], ['status', 'text', 'الحالة'], ['views', 'int', 'المشاهدات'], ['featured_until', 'time', 'مميزة حتى'], ['created_at', 'time', 'النشر'], ['expires_at', 'time', 'الانتهاء']],
  (s) => entries(s.jobs).map(([id, j]) => ({ id, user_id: j.userId, kind: j.kind, title: j.title, company: j.company, category: j.category, city: j.city, country: j.country, status: j.status, views: j.views, featured_until: j.featuredUntil, created_at: j.createdAt, expires_at: j.expiresAt })));
table('cvs', 'jobs', 'السير الذاتية', 'cvs.view', 'sync', [user('user_id', 'صاحبها'), ['title', 'text', 'العنوان'], ['headline', 'text', 'المسمى'], ['category', 'text', 'التصنيف'], ['city', 'text', 'المدينة'], ['public', 'bool', 'ظاهرة'], ['created_at', 'time', 'الإنشاء']],
  (s) => entries(s.cvs).flatMap(([uid, l]) => arr(l).map((c) => ({ id: c.id, user_id: uid, title: c.title, headline: c.headline, category: c.category, city: c.city, public: c.public === true, created_at: c.createdAt }))));
table('job_applications', 'jobs', 'التقديم على الوظائف', 'cvs.view', 'sync', [['job_id', 'text', 'الوظيفة', { fk: 'jobs' }], user('user_id', 'المتقدم'), ['cv_id', 'text', 'السيرة', { fk: 'cvs', soft: true }], ['status', 'text', 'الحالة'], ['created_at', 'time', 'التقديم']],
  (s) => entries(s.jobApplications).map(([id, a]) => ({ id, job_id: a.jobId, user_id: a.userId, cv_id: (a.cv || {}).id, status: a.status, created_at: a.createdAt })));
table('job_invites', 'jobs', 'دعوات التوظيف', 'jobs.manage', 'sync', [user('from_id', 'الداعي'), user('to_id', 'المدعو'), ['job_id', 'text', 'الوظيفة', { fk: 'jobs', soft: true }], ['at', 'time', 'الوقت']],
  (s) => arr(s.jobInvites).map((i) => ({ id: hash(i.from, i.to, i.jobId, i.at), from_id: i.from, to_id: i.to, job_id: i.jobId, at: i.at })));

// ───── الطلبات والمشاوير ─────
table('shipping_requests', 'rides', 'الشحن والمشاوير', 'requests.view', 'sync', [
  user('user_id', 'صاحب الطلب'), user('driver_id', 'السائق'), listing('listing_id', { soft: true }), ['title', 'text', 'الطلب'], ['service', 'text', 'الخدمة'], ['vehicle', 'text', 'المركبة'], ['status', 'text', 'الحالة'], ['distance_km', 'num', 'المسافة كم'],
  ['estimated_cost', 'num', 'التقدير'], ['final_cost', 'num', 'التكلفة'], ['commission', 'num', 'عمولة التطبيق'], ['payment_method', 'text', 'الدفع'], ['rating', 'int', 'التقييم'], ['cancel_reason', 'text', 'سبب الإلغاء'],
  ['created_at', 'time', 'الإنشاء'], ['assigned_at', 'time', 'التعيين'], ['picked_up_at', 'time', 'الاستلام'], ['delivered_at', 'time', 'التسليم'],
], (s) => entries(s.shippingRequests).map(([id, r]) => ({
  id, user_id: r.userId, driver_id: r.driverId, listing_id: r.listingId, title: r.itemTitle, service: r.service, vehicle: r.vehicle, status: r.status, distance_km: r.distanceKm, estimated_cost: r.estimatedCost, final_cost: r.finalCost,
  commission: r.commission, payment_method: r.paymentMethod, rating: (r.rating || {}).stars, cancel_reason: r.cancelReason, created_at: r.createdAt, assigned_at: r.assignedAt, picked_up_at: r.pickedUpAt, delivered_at: r.deliveredAt,
})));
table('shipping_offers', 'rides', 'عروض السائقين', 'requests.view', 'sync', [['shipping_id', 'text', 'الطلب', { fk: 'shipping_requests' }], user('driver_id', 'السائق'), ['price', 'num', 'السعر'], ['at', 'time', 'الوقت']],
  (s) => entries(s.shippingRequests).flatMap(([id, r]) => arr(r.offers).map((o) => ({ id: `${id}:${o.driverId}`, shipping_id: id, driver_id: o.driverId, price: o.price, at: o.at }))));
table('purchase_requests', 'rides', 'طلبات الشراء', 'requests.view', 'sync', [user('user_id', 'المشتري'), listing('listing_id', { soft: true }), ['title', 'text', 'السلعة'], ['status', 'text', 'الحالة'], ['created_at', 'time', 'الإنشاء'], ['updated_at', 'time', 'التعديل']],
  (s) => entries(s.purchaseRequests).map(([id, r]) => ({ id, user_id: r.userId, listing_id: r.listingId, title: r.itemTitle || r.listingTitle, status: r.status, created_at: r.createdAt, updated_at: r.updatedAt })));

// ───── التواصل ─────
const pairs = (m, a, b) => entries(m).flatMap(([x, l]) => [...new Set(arr(l))].filter((y) => typeof y === 'string').map((y) => ({ id: `${x}:${y}`, [a]: x, [b]: y })));
table('follows', 'social', 'المتابعات', 'users.view', 'sync', [user('follower_id', 'المتابِع'), user('followed_id', 'المتابَع')], (s) => pairs(s.follows, 'follower_id', 'followed_id'));
table('friendships', 'social', 'الصداقات', 'users.view', 'sync', [user('user_id', 'المستخدم'), user('friend_id', 'الصديق')], (s) => pairs(s.friendships, 'user_id', 'friend_id'));
table('friend_requests', 'social', 'طلبات الصداقة', 'users.view', 'sync', [user('from_id', 'المرسل'), user('to_id', 'المستقبل'), ['at', 'time', 'الوقت']],
  (s) => entries(s.friendRequests).map(([id, r]) => ({ id, from_id: r.from, to_id: r.to, at: r.at })));
table('blocks', 'social', 'الحظر بين المستخدمين', 'users.view', 'sync', [user('user_id', 'الحاظر'), user('blocked_id', 'المحظور')], (s) => pairs(s.blocks, 'user_id', 'blocked_id'));
table('chats', 'social', 'المحادثات', 'chats.monitor', 'sync', [user('buyer_id', 'الطرف الأول'), user('seller_id', 'الطرف الثاني'), listing('listing_id', { soft: true }), ['created_at', 'time', 'البداية'], ['updated_at', 'time', 'آخر رسالة']],
  (s) => entries(s.chats).map(([id, c]) => ({ id, buyer_id: c.buyerId, seller_id: c.sellerId, listing_id: c.listingId, created_at: c.createdAt, updated_at: c.updatedAt })));
table('chat_messages', 'social', 'رسائل المحادثات', 'chats.monitor', 'sync', [['chat_id', 'text', 'المحادثة', { fk: 'chats' }], user('from_id', 'المرسل', { soft: true }), listing('listing_id', { soft: true }), ['text', 'text', 'النص'], ['attachment', 'text', 'المرفق'], ['at', 'time', 'الوقت']],
  (s) => entries(s.chats).flatMap(([id, c]) => arr(c.messages).map((m, i) => ({ id: m.id || `${id}:${i}`, chat_id: id, from_id: m.from === 'system' ? null : m.from, listing_id: (m.listing || {}).id, text: m.text, attachment: (m.attachment || {}).type, at: m.at }))));

// ───── الدعم والبلاغات ─────
table('support_tickets', 'support', 'تذاكر الدعم', 'support.view', 'sync', [['number', 'int', 'رقم التذكرة'], user('user_id', 'المستخدم'), ['category', 'text', 'التصنيف'], ['subject', 'text', 'الموضوع'], ['status', 'text', 'الحالة'], ['agent', 'text', 'الموظف'], ['created_at', 'time', 'الفتح'], ['updated_at', 'time', 'آخر تحديث']],
  (s) => entries(s.support).map(([id, t]) => ({ id, number: t.number, user_id: t.userId, category: t.category, subject: t.subject, status: t.status, agent: t.agentName || t.agent, created_at: t.createdAt, updated_at: t.updatedAt })));
table('support_messages', 'support', 'رسائل الدعم', 'support.view', 'sync', [['ticket_id', 'text', 'التذكرة', { fk: 'support_tickets' }], ['from_kind', 'text', 'المرسل'], ['text', 'text', 'النص'], ['at', 'time', 'الوقت']],
  (s) => entries(s.support).flatMap(([id, t]) => arr(t.messages).map((m, i) => ({ id: m.id || `${id}:${i}`, ticket_id: id, from_kind: m.from, text: m.text, at: m.at }))));
table('reports', 'support', 'البلاغات', 'reports.view', 'sync', [user('reporter_id', 'المبلِّغ'), listing('listing_id', { soft: true }), user('user_id', 'المبلَّغ عنه', { soft: true }), ['target_type', 'text', 'نوع البلاغ'], ['reason', 'text', 'السبب'], ['details', 'text', 'التفاصيل'], ['status', 'text', 'الحالة'], ['action', 'text', 'الإجراء'], admin('closed_by', 'أغلقه'), ['created_at', 'time', 'الوقت'], ['closed_at', 'time', 'الإغلاق']],
  (s) => entries(s.reports).map(([id, r]) => ({ id, reporter_id: r.reporterId, listing_id: r.targetType === 'listing' ? r.targetId : null, user_id: r.targetType === 'user' ? r.targetId : null, target_type: r.targetType, reason: r.reason, details: r.details, status: r.status, action: r.action, closed_by: low(r.closedBy), created_at: r.createdAt, closed_at: r.closedAt })));

// ───── السجلات ─────
table('notifications', 'logs', 'الإشعارات', 'notifications.send', 'sync', [user('user_id', 'المستلم', { soft: true }), ['audience', 'text', 'الجمهور'], ['title', 'text', 'العنوان'], ['kind', 'text', 'النوع'], ['ref', 'text', 'المرجع'], ['by', 'text', 'المرسل'], ['created_at', 'time', 'الوقت']],
  (s) => arr(s.notifications).map((n) => ({ id: n.id, user_id: Object.prototype.hasOwnProperty.call(s.users || {}, n.audience) ? n.audience : null, audience: n.audience, title: n.title, kind: n.kind, ref: n.ref, by: n.by, created_at: n.createdAt })));
table('audit_log', 'logs', 'سجل عمليات الإدارة', 'audit.view', 'append', [admin('admin_id', 'المنفذ'), ['by', 'text', 'الاسم'], ['action', 'text', 'العملية'], user('user_id', 'المستخدم المعني', { soft: true }), ['details', 'json', 'التفاصيل'], ['at', 'time', 'الوقت']],
  (s) => arr(s.auditLog).map((a) => ({ id: a.id || hash(a.at, a.action, a.by, a.details), admin_id: low(a.by), by: a.by, action: a.action, user_id: (a.details || {}).userId, details: a.details, at: a.at })));

const TYPE_LABELS = { text: 'نص', int: 'رقم صحيح', num: 'رقم', bool: 'نعم أو لا', time: 'تاريخ ووقت', json: 'بيانات' };
const TYPE_SQL = { text: 'TEXT', int: 'BIGINT', num: 'DOUBLE PRECISION', bool: 'BOOLEAN', time: 'TIMESTAMPTZ', json: 'JSONB' };

/** يوحّد القيمة مع نوع عمودها، وما لا يصلح يصبح فارغاً. */
function cast(type, v) {
  if (v === undefined || v === null || v === '') return null;
  if (type === 'bool') return Boolean(v);
  if (type === 'int' || type === 'num') {
    const n = Number(v);
    return Number.isFinite(n) ? (type === 'int' ? Math.round(n) : n) : null;
  }
  if (type === 'time') {
    const t = new Date(v);
    return Number.isNaN(t.getTime()) ? null : t.toISOString();
  }
  if (type === 'json') return JSON.stringify(v).replace(/\\u0000/g, '');
  // القاعدة ترفض المحرف الصفري داخل النص.
  return String(v).replace(/\u0000/g, '');
}

module.exports = { GROUPS, TABLES, TYPE_LABELS, TYPE_SQL, cast, entryId };
