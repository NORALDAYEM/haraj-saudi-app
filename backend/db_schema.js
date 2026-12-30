'use strict';
// تعريف الجداول المترابطة: كل جدول أعمدته وروابطه وكيف تُقرأ سجلاته من بيانات التطبيق.
// أعمدة الأسرار (كلمات المرور، رموز الاستلام، بصمة الهوية) لا تدخل أي جدول.
const { SECTION_OPS } = require('./section_ops');
const { DEFAULT_METHODS } = require('./payment_methods');
const { LANDMARKS, imageOf } = require('./ad_boards');
const crypto = require('crypto');
const walletLib = require('./wallet');
const { balanceOf } = require('./store_books');
const COUNTRIES = require('./countries.json');
const { GEO } = require('./geo_data');
const { pricingOf: ridePricing } = require('./ride_pricing');
const { SECTIONS: APP_SECTIONS } = require('./country_rules');
const { ACTIONS } = require('./user_actions');
const { OPTION_LISTS } = require('./control_schema');
const { FIELDS: LOOK_FIELDS } = require('./appearance_schema');

const GROUPS = {
  accounts: 'الحسابات',
  access: 'المشرفون والصلاحيات',
  money: 'المحفظة والمشتريات',
  market: 'الإعلانات والمزادات',
  jobs: 'الوظائف',
  rides: 'الطلبات والمشاوير',
  social: 'التواصل والمحادثات',
  support: 'الدعم والبلاغات',
  geo: 'الدول والمدن',
  content: 'المحتوى',
  settings: 'الإعدادات',
  monitor: 'المراقبة والإحصاءات',
  logs: 'السجلات',
  custom: 'جداول خاصة',
};

/**
 * mode: sync يطابق التطبيق تماماً، keep لا يُحذف منه (تُعلَّم السجلات المحذوفة)، append سجل دائم لا يُعدَّل.
 * unique في العمود: لا تتكرر قيمته، وتفرض القاعدة ذلك. التكرار يُفرَّغ من السجل الثاني ويظهر في الفحص.
 * perm الفارغة: بيانات عامة يراها كل من يتصفح الجداول.
 * العمود: [الاسم، النوع، التسمية، خيارات]. الخيارات: secretOf عمود يحمل مفتاح الإعداد الذي تُفحص صلاحيته قبل عرض القيمة، fk جدول الربط، soft لا يُحسب نقص المربوط خللاً، mask رقم جوال.
 */
const TABLES = {};
const table = (name, group, label, perm, mode, cols, rows) => {
  TABLES[name] = { name, group, label, perm, mode, rows, cols: [['id', 'text', 'المعرّف'], ...cols].map(([n, type, l, o = {}]) => ({ name: n, type, label: l, ...o })) };
};
const user = (n, label, o = {}) => [n, 'text', label, { fk: 'users', ...o }];
const listing = (n = 'listing_id', o = {}) => [n, 'text', 'الإعلان', { fk: 'listings', ...o }];
const admin = (n, label) => [n, 'text', label, { fk: 'admins', soft: true }];
// ربط ملزم: رمز لا يقابله سجل في جدول الدول يُرفض ويظهر خللاً في فحص الترابط.
const country = (n, label = 'الدولة') => [n, 'text', label, { fk: 'countries' }];
const up = (v) => (v ? String(v).toUpperCase() : null);
const city = ['city_id', 'text', 'سجل المدينة', { fk: 'cities', soft: true }];
// خيار من قوائم الإدارة (تصنيف، نوع، سبب): رابطه «القائمة:الخيار».
const option = (n, label) => [n, 'text', label, { fk: 'setting_options', soft: true }];
const oid = (list, v) => (v ? `${list}:${v}` : null);
const vehicle = ['vehicle', 'text', 'المركبة', { fk: 'vehicles', soft: true }];
const vals = (m) => (m && typeof m === 'object' ? Object.values(m).filter((x) => x && typeof x === 'object') : []);
const entries = (m) => (m && typeof m === 'object' ? Object.entries(m) : []);
const arr = (v) => (Array.isArray(v) ? v : []);
const low = (v) => (v ? String(v).toLowerCase() : null);
const hash = (...p) => crypto.createHash('sha1').update(JSON.stringify(p)).digest('hex').slice(0, 24);

// ───── الحسابات ─────
// ما أُخفي عن دولة أو مستخدم: قسم رئيسي أو قسم سوق، أو خدمة سيارات أو نوع وظائف في عمود «الفرعي».
const hideCols = [['main_section_id', 'text', 'القسم الرئيسي', { fk: 'main_sections', soft: true }], ['category_id', 'text', 'قسم السوق', { fk: 'categories', soft: true }], ['item', 'text', 'الفرعي']];
const hideRows = (owner, list) => [...new Set(arr(list))].map((x) => {
  const [kind, id] = [x.slice(0, 1), x.slice(2)];
  return { id: `${owner}:${x}`, main_section_id: kind === 'm' ? id : null, category_id: kind === 'c' ? id : null, item: 'sj'.includes(kind) ? id : null };
});

table('users', 'accounts', 'المستخدمون', 'users.view', 'keep', [
  ['name', 'text', 'الاسم'], ['phone', 'text', 'الجوال', { mask: true, unique: true }], country('country'), ['city', 'text', 'المدينة'], city, ['gender', 'text', 'الجنس'],
  ['public_id', 'text', 'الرقم الظاهر', { unique: true }], ['premium_id', 'text', 'الرقم المميز', { unique: true }], ['verified_at', 'time', 'توثيق الجوال'], ['banned', 'bool', 'محظور'], ['banned_reason', 'text', 'سبب الحظر'],
  ['is_moderator', 'bool', 'مشرف'], ['created_at', 'time', 'التسجيل'], ['last_login_at', 'time', 'آخر دخول'], ['last_seen_at', 'time', 'آخر ظهور'], ['must_change_password', 'bool', 'كلمة مرور مؤقتة'],
  ['is_tester', 'bool', 'مختبِر'], user('test_of', 'حساب تجربة تابع لـ', { soft: true }), ['test_role', 'text', 'دور التجربة'],
], (s) => {
  const cityId = cityFinder(s);
  return entries(s.users).map(([id, u]) => ({
  id, name: u.name, phone: u.phone, country: up(u.country || 'SA'), city: u.city, city_id: cityId(u.country, u.city), gender: u.gender, public_id: u.publicId, premium_id: (u.premiumId || {}).id, verified_at: u.verifiedAt,
  banned: u.banned === true, banned_reason: u.bannedReason, is_moderator: Boolean(u.moderator && u.moderator.active), created_at: u.createdAt, last_login_at: u.lastLoginAt, last_seen_at: u.lastSeenAt, must_change_password: u.mustChangePassword === true,
  is_tester: u.tester === true, test_of: (u.test || {}).owner || null, test_role: (u.test || {}).role || null,
  }));
});
table('user_restrictions', 'accounts', 'قيود المستخدمين', 'users.view', 'sync', [user('user_id', 'المستخدم'), ['action', 'text', 'الإجراء الممنوع', { fk: 'user_actions', soft: true }], ['reason', 'text', 'السبب'], ['until', 'time', 'حتى']],
  (s) => vals(s.users).flatMap((u) => arr((u.restriction || {}).ids).map((a) => ({ id: `${u.userId}:${a}`, user_id: u.userId, action: a, reason: u.restriction.reason, until: u.restriction.until }))));
table('user_hidden_sections', 'accounts', 'أقسام مخفية عن مستخدمين', 'users.view', 'sync', [user('user_id', 'المستخدم'), ['section', 'text', 'قسم التطبيق', { fk: 'app_sections', soft: true }], ...hideCols],
  (s) => vals(s.users).flatMap((u) => [
    ...[...new Set(arr((u.sections || {}).off))].map((x) => ({ id: `${u.userId}:${x}`, user_id: u.userId, section: x })),
    ...hideRows(u.userId, (u.sections || {}).hide).map((r) => ({ ...r, user_id: u.userId })),
  ]));
table('user_seen_countries', 'accounts', 'دول أُذن للمستخدمين برؤيتها', 'users.view', 'sync', [user('user_id', 'المستخدم'), ['see', 'text', 'الإذن'], country('country_id', 'الدولة (فارغة = كل الدول أو دولته)')],
  (s) => vals(s.users).filter((u) => (u.view || {}).see).flatMap((u) => (u.view.see === 'list' ? [...new Set(arr(u.view.seeList))] : ['']).map((c) => ({ id: `${u.userId}:${c || u.view.see}`, user_id: u.userId, see: u.view.see, country_id: c || null }))));
table('devices', 'accounts', 'أجهزة المستخدمين', 'stats.view', 'sync', [user('user_id', 'المستخدم'), ['platform', 'text', 'النظام'], ['app_version', 'text', 'نسخة التطبيق'], ['build', 'int', 'رقم البناء'], ['release_id', 'text', 'الإصدار', { fk: 'releases', soft: true }], ['opens', 'int', 'مرات الفتح'], ['first_seen', 'time', 'أول ظهور'], ['last_seen', 'time', 'آخر ظهور']],
  (s) => entries(s.devices).map(([id, d]) => ({ id: hash(id), user_id: d.userId, platform: d.platform, app_version: d.appVersion, build: d.build, release_id: d.build, opens: d.opens, first_seen: d.firstSeen, last_seen: d.lastSeen })));
table('kyc_requests', 'accounts', 'طلبات التوثيق', 'kyc.view', 'sync', [user('user_id', 'المستخدم'), ['doc_type', 'text', 'نوع الوثيقة'], option('doc_type_id', 'سجل نوع الوثيقة'), ['status', 'text', 'الحالة'], ['submitted_at', 'time', 'الإرسال'], ['reviewed_at', 'time', 'المراجعة'], admin('reviewed_by', 'راجعه'), ['note', 'text', 'ملاحظة']],
  (s) => entries(s.kyc).map(([id, k]) => ({ id, user_id: id, doc_type: k.docType, doc_type_id: oid('kyc.documents', k.docType), status: k.status, submitted_at: k.submittedAt, reviewed_at: k.reviewedAt, reviewed_by: low(k.reviewedBy), note: k.note })));
table('partners', 'accounts', 'حسابات الأعمال والسائقون', 'partners.view', 'sync', [
  user('user_id', 'المستخدم'), ['type', 'text', 'النوع'], option('type_id', 'سجل النوع'), ['business_name', 'text', 'الاسم التجاري'], ['city', 'text', 'المدينة'], city, ['status', 'text', 'الحالة'], vehicle, ['plate', 'text', 'اللوحة'], country('plate_country', 'دولة اللوحة'),
  ['fee_paid', 'int', 'الرسوم المدفوعة'], ['completed_jobs', 'int', 'الطلبات المكتملة'], ['rating_sum', 'int', 'مجموع التقييم'], ['rating_count', 'int', 'عدد التقييمات'], ['created_at', 'time', 'الإنشاء'], ['reviewed_at', 'time', 'المراجعة'], admin('reviewed_by', 'راجعه'),
], (s, x, cityId = cityFinder(s)) => entries(s.partners).map(([id, p]) => ({
  id, city_id: cityId(((s.users || {})[id] || {}).country, p.city), user_id: id, type: p.type, type_id: oid('partner.types', p.type), business_name: p.businessName, city: p.city, status: p.status, vehicle: (p.vehicle || {}).kind, plate: (p.vehicle || {}).plate, plate_country: (p.vehicle || {}).country, fee_paid: p.feePaid, completed_jobs: p.completedJobs,
  rating_sum: p.ratingSum, rating_count: p.ratingCount, created_at: p.createdAt, reviewed_at: p.reviewedAt, reviewed_by: low(p.reviewedBy),
})));
table('store_sections', 'accounts', 'أقسام متاجر الأعمال', 'partners.view', 'sync', [['partner_id', 'text', 'المتجر', { fk: 'partners' }], ['name', 'text', 'القسم'], ['ord', 'int', 'الترتيب'], ['image_url', 'text', 'الصورة']],
  (s) => entries(s.partners).flatMap(([id, p]) => arr(p.sections).map((name, i) => ({ id: `${id}:${name}`, partner_id: id, name, ord: i, image_url: (p.sectionPhotos || {})[name] }))));
table('store_hours', 'accounts', 'ساعات عمل المتاجر', 'partners.view', 'sync', [['partner_id', 'text', 'المتجر', { fk: 'partners' }], ['weekday', 'int', 'اليوم (صفر الأحد)'], ['opens', 'text', 'يفتح'], ['closes', 'text', 'يغلق']],
  (s) => entries(s.partners).flatMap(([id, p]) => arr(p.hours).flatMap((d, i) => (d ? [{ id: `${id}:${i}`, partner_id: id, weekday: i, opens: d.from, closes: d.to }] : []))));
table('store_sales', 'accounts', 'عروض المتاجر وخصوماتها', 'partners.view', 'sync', [['partner_id', 'text', 'المتجر', { fk: 'partners', soft: true }], listing('listing_id', { soft: true }), ['percent', 'int', 'خصم المتجر %'], ['price', 'num', 'سعر العرض'], ['ends_at', 'time', 'ينتهي']],
  (s) => [
    ...entries(s.partners).filter(([, p]) => p.sale).map(([id, p]) => ({ id: `s:${id}`, partner_id: id, listing_id: null, percent: p.sale.percent, price: null, ends_at: p.sale.until })),
    ...entries(s.listings).filter(([, l]) => l.sale).map(([id, l]) => ({ id: `i:${id}`, partner_id: l.userId, listing_id: id, percent: null, price: l.sale.price, ends_at: l.sale.until })),
  ]);
table('driver_services', 'accounts', 'أنواع الطلبات التي يستقبلها السائق', 'partners.view', 'sync', [['partner_id', 'text', 'السائق', { fk: 'partners' }], ['service', 'text', 'الخدمة']],
  (s) => entries(s.partners).flatMap(([id, p]) => arr(p.services).map((x) => ({ id: `${id}:${x}`, partner_id: id, service: x }))));
table('admin_support_sections', 'access', 'أقسام الدعم لكل حساب إداري', 'admins.manage', 'sync', [['admin_id', 'text', 'الحساب', { fk: 'admins' }], option('category_id', 'قسم الدعم')],
  (s) => entries(s.admins).flatMap(([k, a]) => arr((a.limits || {}).support).map((x) => ({ id: `${low(k)}:${x}`, admin_id: low(k), category_id: oid('support.categories', x) }))));
const partner = ['partner_id', 'text', 'المتجر', { fk: 'partners', soft: true }];
table('store_costs', 'money', 'تكلفة أصناف المتاجر', 'users.dossier', 'sync', [partner, listing('listing_id', { soft: true }), ['cost', 'num', 'التكلفة'], ['margin', 'num', 'نسبة الربح %']],
  (s) => entries(s.storeCosts).map(([id, c]) => ({ id, partner_id: c.ownerId, listing_id: id, cost: c.cost, margin: c.margin })));
table('store_debtors', 'money', 'المديونيات بين المستخدمين والمتاجر', 'users.dossier', 'sync', [user('owner_id', 'الدائن'), ['partner_id', 'text', 'متجر الدائن', { fk: 'partners', soft: true }], user('debtor_id', 'حساب المدين', { soft: true }), ['link', 'text', 'ربط المدين'], ['name', 'text', 'العميل'], ['phone', 'text', 'الجوال', { mask: true }], ['balance', 'num', 'المتبقي عليه'], ['created_at', 'time', 'الإضافة'], ['updated_at', 'time', 'آخر حركة']],
  (s) => entries(s.storeDebts).map(([id, c]) => ({ id, owner_id: c.ownerId, partner_id: (s.partners || {})[c.ownerId] ? c.ownerId : null, debtor_id: c.userId || null, link: c.link || (c.phone ? 'pending' : null), name: c.name, phone: c.phone || null, balance: balanceOf(c), created_at: c.createdAt, updated_at: c.updatedAt })));
table('store_instant_sales', 'money', 'البيع الفوري في المتاجر', 'payments.view', 'sync', [partner, user('sold_by', 'البائع', { soft: true }), ['customer_id', 'text', 'العميل', { fk: 'store_debtors', soft: true }], ['subtotal', 'num', 'قبل الخصم'], ['discount', 'num', 'الخصم'], ['total', 'num', 'المجموع'], ['paid', 'num', 'المدفوع'], ['payment', 'text', 'طريقة الدفع'], ['status', 'text', 'الحالة'], ['at', 'time', 'الوقت'], ['returned_at', 'time', 'الإرجاع']],
  (s) => entries(s.storeSales).map(([id, x]) => ({ id, partner_id: x.ownerId, sold_by: (x.by || {}).userId || null, customer_id: x.customerId || null, subtotal: x.subtotal, discount: x.discount, total: x.total, paid: x.paid, payment: x.paymentLabel || null, status: x.status, at: x.at, returned_at: x.returnedAt })));
table('store_instant_items', 'money', 'أصناف البيع الفوري', 'payments.view', 'sync', [['sale_id', 'text', 'البيع', { fk: 'store_instant_sales' }], listing('listing_id', { soft: true }), ['title', 'text', 'الصنف'], ['price', 'num', 'السعر'], ['qty', 'int', 'الكمية']],
  (s) => entries(s.storeSales).flatMap(([id, x]) => arr(x.items).map((i, n) => ({ id: `${id}:${n}`, sale_id: id, listing_id: i.listingId, title: i.title, price: i.price, qty: i.qty }))));
table('store_debt_entries', 'money', 'حركات المديونيات', 'users.dossier', 'sync', [['debtor_id', 'text', 'العميل', { fk: 'store_debtors' }], ['type', 'text', 'النوع'], ['status', 'text', 'الحالة'], ['disputed', 'bool', 'عليها اعتراض'], ['due_at', 'text', 'موعد السداد'], ['amount', 'num', 'المبلغ'], ['sale_id', 'text', 'البيع', { fk: 'store_instant_sales', soft: true }], user('added_by', 'سجّلها', { soft: true }), ['at', 'time', 'الوقت']],
  (s) => entries(s.storeDebts).flatMap(([id, c]) => arr(c.entries).map((e) => ({ id: `${id}:${e.id}`, debtor_id: id, type: e.type, status: e.status || 'done', disputed: Boolean(e.dispute), due_at: e.dueAt || null, amount: e.amount, sale_id: e.saleId || null, added_by: (e.by || {}).userId || null, at: e.at }))));
table('invoices', 'money', 'الفواتير', 'payments.view', 'sync', [['number', 'text', 'رقم الفاتورة', { unique: true }], ['seq', 'int', 'التسلسل', { unique: true }], user('seller_id', 'البائع'), user('buyer_id', 'حساب المشتري', { soft: true }), ['buyer_name', 'text', 'المشتري'], ['debtor_id', 'text', 'سجل الدين', { fk: 'store_debtors', soft: true }], ['order_id', 'text', 'طلب السلة', { fk: 'cart_orders', soft: true }], ['sale_id', 'text', 'البيع الفوري', { fk: 'store_instant_sales', soft: true }], ['subtotal', 'num', 'قبل الخصم'], ['discount', 'num', 'الخصم'], ['delivery', 'num', 'التوصيل'], ['total', 'num', 'الإجمالي'], ['paid', 'num', 'المدفوع وقت البيع'], ['due_at', 'text', 'موعد السداد'], ['status', 'text', 'الحالة'], ['at', 'time', 'وقت البيع'], ['issued_at', 'time', 'الإصدار']],
  (s) => entries(s.invoices).map(([id, x]) => ({ id, number: id, seq: x.seq, seller_id: x.sellerId, buyer_id: x.buyerId || null, buyer_name: x.buyerName || null, debtor_id: x.customerId || null, order_id: x.kind === 'order' ? x.ref : null, sale_id: x.kind === 'sale' ? x.ref : null, subtotal: x.subtotal, discount: x.discount, delivery: x.delivery, total: x.total, paid: x.paid, due_at: x.dueAt || null, status: x.status, at: x.at, issued_at: x.issuedAt })));
table('invoice_items', 'money', 'أصناف الفواتير', 'payments.view', 'sync', [['invoice_id', 'text', 'الفاتورة', { fk: 'invoices' }], listing('listing_id', { soft: true }), ['title', 'text', 'الصنف'], ['qty', 'int', 'الكمية'], ['price', 'num', 'السعر'], ['total', 'num', 'الإجمالي']],
  (s) => entries(s.invoices).flatMap(([id, x]) => arr(x.items).map((i, n) => ({ id: `${id}:${n}`, invoice_id: id, listing_id: i.listingId, title: i.title, qty: i.qty, price: i.price, total: i.total }))));
table('store_staff', 'accounts', 'موظفو حسابات الأعمال', 'partners.view', 'sync', [['partner_id', 'text', 'المتجر', { fk: 'partners' }], user('user_id', 'حساب الموظف', { soft: true }), ['name', 'text', 'الاسم'], ['job', 'text', 'الوظيفة'], ['status', 'text', 'الحالة'], ['created_at', 'time', 'الدعوة'], ['joined_at', 'time', 'الانضمام'], admin('stopped_by', 'أوقفه')],
  (s) => entries(s.storeStaff).map(([id, m]) => ({ id, partner_id: m.ownerId, user_id: m.userId || null, name: m.name, job: m.job, status: m.status, created_at: m.createdAt, joined_at: m.joinedAt, stopped_by: low(m.stoppedBy) || null })));
table('store_staff_perms', 'accounts', 'صلاحيات موظفي المتاجر', 'partners.view', 'sync', [['staff_id', 'text', 'الموظف', { fk: 'store_staff' }], ['perm', 'text', 'الصلاحية']],
  (s) => entries(s.storeStaff).flatMap(([id, m]) => arr(m.perms).map((x) => ({ id: `${id}:${x}`, staff_id: id, perm: x }))));
table('order_screens', 'accounts', 'شاشات طلبات المتاجر', 'partners.view', 'sync', [['partner_id', 'text', 'المتجر', { fk: 'partners' }], ['name', 'text', 'الاسم'], ['active', 'bool', 'مفعّلة'], ['linked_at', 'time', 'آخر ربط بجهاز'], ['created_at', 'time', 'الإنشاء'], ['stopped_by', 'text', 'أوقفها', { fk: 'admins', soft: true }]],
  (s) => entries(s.orderScreens).map(([id, x]) => ({ id, partner_id: x.ownerId, name: x.name, active: x.active !== false, linked_at: x.linkedAt || null, created_at: x.createdAt, stopped_by: low(x.stoppedBy) || null })));
table('order_screen_perms', 'accounts', 'صلاحيات شاشات الطلبات', 'partners.view', 'sync', [['screen_id', 'text', 'الشاشة', { fk: 'order_screens' }], ['perm', 'text', 'الصلاحية']],
  (s) => entries(s.orderScreens).flatMap(([id, x]) => arr(x.perms).map((k) => ({ id: `${id}:${k}`, screen_id: id, perm: k }))));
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
table('payments', 'money', 'المدفوعات', 'payments.view', 'keep', [user('user_id', 'المستخدم'), ['coins', 'int', 'العملات'], ['amount', 'num', 'المبلغ'], ['currency', 'text', 'العملة'], ['status', 'text', 'الحالة'], ['capture_id', 'text', 'رقم التحصيل', { unique: true }], ['fail_reason', 'text', 'سبب الفشل'], ['created_at', 'time', 'الإنشاء'], ['captured_at', 'time', 'الدفع']],
  (s) => [...new Set([...Object.keys(s.orders || {}), ...Object.keys(s.capturedOrders || {})])].map((id) => {
    const o = { ...(s.orders || {})[id], ...(s.capturedOrders || {})[id] };
    return { id, user_id: o.userId, coins: o.coins, amount: o.amount, currency: o.currency, status: o.status, capture_id: o.captureId, fail_reason: o.failReason, created_at: o.createdAt || o.capturedAt, captured_at: o.capturedAt };
  }));
const entryId = (e) => e.id || hash(e.type, e.orderId, e.captureId, e.userId, e.recordedAt);
table('wallet_entries', 'money', 'حركات العملات', 'payments.view', 'append', [
  user('user_id', 'المستخدم'), ['type', 'text', 'النوع'], ['section', 'text', 'القسم', { fk: 'app_sections', soft: true }], ['change', 'int', 'التغير'], ['balance_before', 'int', 'الرصيد قبلها'], ['balance_after', 'int', 'الرصيد بعدها'], ['reason', 'text', 'السبب'],
  ['payment_id', 'text', 'الدفعة', { fk: 'payments', soft: true }], listing('listing_id', { soft: true }), ['shipping_id', 'text', 'الطلب', { fk: 'shipping_requests', soft: true }], ['job_id', 'text', 'الوظيفة', { fk: 'jobs', soft: true }],
  ['refund_of', 'text', 'استرداد للحركة', { fk: 'wallet_entries', unique: true }], ['ref', 'text', 'المرجع'], admin('admin_id', 'نفذها'), ['at', 'time', 'الوقت'],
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
// قائمة كل دولة خصّصتها، والقائمة العامة لمن لم يخصص. الربط يأخذ سجل دولة صاحب الطلب إن وُجد.
const payLayers = (s) => {
  const list = layersOf(s, 'paymentMethods');
  return list.some((m) => !m.cc) ? list : [...DEFAULT_METHODS.map((x, i) => ({ cc: '', x, i, key: x.id })), ...list];
};
function payId(s, uid, id) {
  if (!id) return null;
  const key = `${((s.users || {})[uid] || {}).country || 'SA'}:${id}`;
  return payLayers(s).some((m) => m.key === key) ? key : id;
}
table('payment_methods', 'money', 'طرق الدفع', 'payments.view', 'sync', [['label', 'text', 'الاسم'], country('country_id', 'الدولة (فارغة = كل الدول)'), ['kind', 'text', 'النوع'], ['for_coins', 'bool', 'شحن العملات'], ['for_orders', 'bool', 'طلبات المتاجر'], ['for_rides', 'bool', 'المشاوير'], ['currency', 'text', 'العملة'], ['rate', 'num', 'سعر الصرف مقابل الريال'], ['active', 'bool', 'مفعّلة'], ['position', 'int', 'الترتيب']],
  (s) => payLayers(s).map(({ cc, x, i, key }) => ({ id: key, label: x.label, country_id: cc || null, kind: x.kind, for_coins: x.uses.includes('coins'), for_orders: x.uses.includes('orders'), for_rides: x.uses.includes('rides'), currency: x.currency, rate: x.rate, active: x.active !== false, position: i })));
table('topups', 'money', 'طلبات الشحن بالتحويل', 'payments.view', 'keep', [user('user_id', 'المستخدم'), country('country_id'), ['method_id', 'text', 'طريقة الدفع', { fk: 'payment_methods', soft: true }], ['wallet_entry_id', 'text', 'قيد المحفظة', { fk: 'wallet_entries', soft: true }], ['ticket_id', 'text', 'محادثة الدعم', { fk: 'support_tickets', soft: true }], ['method', 'text', 'الاسم وقت الطلب'], ['coins', 'int', 'العملات'], ['price_sar', 'num', 'السعر بالريال'], ['amount', 'num', 'المبلغ المحوّل'], ['currency', 'text', 'العملة'], ['reference', 'text', 'رقم العملية'], ['status', 'text', 'الحالة'], ['note', 'text', 'الملاحظة'], admin('decided_by', 'راجعه'), ['at', 'time', 'الطلب'], ['decided_at', 'time', 'المراجعة']],
  (s) => entries(s.topups).map(([id, t]) => ({ id, user_id: t.userId, country_id: up(t.country || 'SA'), method_id: payId(s, t.userId, t.methodId), wallet_entry_id: (arr(s.grants).find((g) => g.key === `topup:${id}`) || {}).id || null, ticket_id: t.ticketId || null, method: t.methodLabel, coins: t.coins, price_sar: t.sar, amount: t.amount, currency: t.currency, reference: t.reference, status: t.status, note: t.note, decided_by: low(t.decidedBy), at: t.at, decided_at: t.decidedAt })));
table('payment_reviews', 'money', 'مدفوعات تحتاج مراجعة', 'payments.view', 'keep', [user('user_id', 'المستخدم', { soft: true }), ['payment_id', 'text', 'الدفعة', { fk: 'payments', soft: true }], ['coins', 'int', 'العملات'], ['amount', 'num', 'المبلغ'], ['status', 'text', 'الحالة'], ['reason', 'text', 'السبب'], admin('resolved_by', 'أغلقها'), ['at', 'time', 'الوقت'], ['resolved_at', 'time', 'الإغلاق']],
  (s) => arr(s.paymentReviews).map((p) => ({ id: p.id, user_id: p.userId, payment_id: p.orderId, coins: p.coins, amount: p.amount, status: p.status, reason: p.reason, resolved_by: low(p.resolvedBy), at: p.at, resolved_at: p.resolvedAt })));
table('store_items', 'money', 'قطع متجر الزينة', 'payments.view', 'sync', [['name', 'text', 'الاسم'], ['type', 'text', 'النوع'], ['price', 'int', 'السعر'], ['duration_days', 'int', 'المدة بالأيام'], ['active', 'bool', 'معروضة']],
  (s) => entries((s.cosmetics || {}).items).map(([id, i]) => ({ id, name: i.name, type: i.type, price: i.price, duration_days: i.durationDays, active: i.active !== false })));
table('store_purchases', 'money', 'مشتريات المتجر', 'payments.view', 'sync', [user('user_id', 'المشتري'), ['item_id', 'text', 'القطعة', { fk: 'store_items', soft: true }], ['price', 'int', 'السعر'], ['at', 'time', 'الشراء'], ['expires_at', 'time', 'تنتهي']],
  (s) => entries((s.cosmetics || {}).purchases).flatMap(([uid, l]) => arr(l).map((p) => ({ id: hash(uid, p.itemId, p.at), user_id: uid, item_id: p.itemId, price: p.price, at: p.at, expires_at: p.expiresAt }))));
table('premium_ids', 'money', 'مبيعات الأرقام المميزة', 'payments.view', 'sync', [['number', 'text', 'الرقم'], user('user_id', 'المشتري'), ['tier', 'text', 'الفئة'], ['price', 'int', 'السعر'], ['at', 'time', 'الشراء']],
  (s) => arr((s.ids || {}).sales).map((x) => ({ id: hash(x.id, x.uid, x.at), number: x.id, user_id: x.uid, tier: x.tier, price: x.price, at: x.at })));
// كل رقم له صاحب الآن أو محجوز للإدارة. يتغير وحده بعد كل شراء أو منح أو سحب.
table('id_numbers', 'accounts', 'الأرقام المميزة وأصحابها', 'users.view', 'sync', [['number', 'text', 'الرقم', { unique: true }], user('user_id', 'صاحبه', { soft: true }), ['tier', 'text', 'الدرجة'], ['reserved', 'bool', 'محجوز للإدارة'], ['price', 'int', 'سعر الشراء'], ['since', 'time', 'منذ'], ['expires_at', 'time', 'ينتهي'], admin('granted_by', 'منحه')],
  (s) => {
    const kept = new Set(arr((s.ids || {}).reserved));
    const rows = entries(s.users).filter(([, u]) => u.premiumId && u.premiumId.id).map(([uid, { premiumId: p }]) => ({ id: p.id, number: p.id, user_id: uid, tier: p.tier, reserved: kept.has(p.id), price: p.price, since: p.since, expires_at: p.expiresAt, granted_by: low(p.grantedBy) }));
    const held = new Set(rows.map((r) => r.id));
    return [...rows, ...[...kept].filter((id) => !held.has(id)).map((id) => ({ id, number: id, user_id: null, tier: null, reserved: true, price: null, since: null, expires_at: null, granted_by: null }))];
  });
// تُحسب من دفتر العملات نفسه، فتتغير وحدها بعد كل شراء أو استرداد.
table('id_emblems', 'accounts', 'شعارات تميز المستخدمين', 'users.view', 'sync', [user('user_id', 'المستخدم'), ['emblem', 'text', 'الشعار'], ['spent', 'int', 'مشتريات المنتجات المميزة'], ['next_from', 'int', 'الشعار التالي من']],
  (s) => {
    const { emblemLevels, emblemFor } = require('./ids');
    const levels = emblemLevels((s.ids || {}).settings);
    const wallet = require('./wallet').createWallet({ store: s });
    return entries(s.users).map(([uid]) => [uid, wallet.premiumSpent(uid)]).filter(([, n]) => n > 0)
      .map(([uid, spent]) => ({ id: uid, user_id: uid, emblem: emblemFor(spent, levels) || null, spent, next_from: Object.values(levels).find((x) => x > spent) || null }));
  });
table('driver_dues', 'money', 'مستحقات السائقين', 'payments.view', 'sync', [user('driver_id', 'السائق'), ['due', 'num', 'المستحق'], ['total', 'num', 'الإجمالي'], ['settled', 'num', 'المسدد']],
  (s) => entries(s.driverDues).map(([id, d]) => ({ id, driver_id: id, due: d.due, total: d.total, settled: d.settled })));
table('driver_due_items', 'money', 'حركات مستحقات السائقين', 'payments.view', 'sync', [['due_id', 'text', 'كشف السائق', { fk: 'driver_dues' }], ['shipping_id', 'text', 'الطلب', { fk: 'shipping_requests', soft: true }], ['type', 'text', 'النوع'], ['amount', 'num', 'المبلغ'], ['percent', 'num', 'النسبة'], admin('admin_id', 'سجلها'), ['at', 'time', 'الوقت']],
  (s) => entries(s.driverDues).flatMap(([uid, d]) => arr(d.items).map((i) => ({ id: hash(uid, i.type, i.requestId, i.at, i.amount), due_id: uid, shipping_id: i.requestId, type: i.type, amount: i.amount, percent: i.percent, admin_id: low(i.by), at: i.at }))));

// ───── الإعلانات والمزادات ─────
table('categories', 'market', 'أقسام السوق', 'listings.view', 'sync', [['name', 'text', 'الاسم'], ['active', 'bool', 'ظاهر'], ['rental', 'bool', 'إعلاناته إيجار'], ['sort', 'int', 'الترتيب']],
  (s) => arr((s.content || {}).categories).map((c) => ({ id: c.id, name: c.name, active: c.active !== false, rental: c.rental === true, sort: c.order })));
table('main_sections', 'market', 'الأقسام الرئيسية', 'listings.view', 'sync', [['label', 'text', 'الاسم'], ['kind', 'text', 'النوع'], ['button', 'text', 'زر الشريط السفلي'], ['button_icon', 'text', 'رمز الزر'], ['button_color', 'text', 'لون الزر'], ['button_style', 'text', 'شكل الزر'], ['button_size', 'int', 'حجم الزر'], ['publish_mode', 'text', 'طريقة النشر'], ['auction', 'bool', 'يسمح بالمزاد'], ['with_condition', 'bool', 'يطلب الحالة'], ['min_photos', 'int', 'أقل عدد صور'], ['video', 'text', 'الفيديو'], ['layout', 'text', 'طريقة العرض'], ['columns_count', 'int', 'بطاقات الصف'], ['stores', 'bool', 'يعرض المطاعم والمتاجر'], ['cart', 'bool', 'سلة الطلبات'], ['ads_sort', 'text', 'ترتيب إعلاناته'], ['sub_style', 'text', 'شكل شريط الفرعية'], ['publish_who', 'text', 'من ينشر فيه'], ['description_mode', 'text', 'خانة الوصف'], ['featuring', 'bool', 'يسمح بالتمييز'], ['active', 'bool', 'ظاهر'], ['position', 'int', 'الترتيب']],
  (s) => arr(((s.control || {}).content || {}).mainSections).map((m, i) => ({ id: m.id, label: m.label, kind: m.kind, button: m.button, button_icon: m.buttonIcon, button_color: m.buttonColor, button_style: m.buttonStyle, button_size: m.buttonSize || null, publish_mode: (m.publish || {}).mode, auction: (m.publish || {}).auction, with_condition: (m.publish || {}).condition, min_photos: (m.publish || {}).minPhotos, video: (m.publish || {}).video, layout: m.layout, columns_count: m.columns, stores: m.stores, cart: m.cart, ads_sort: m.sort, sub_style: m.subStyle, publish_who: (m.publish || {}).who, description_mode: (m.publish || {}).description, featuring: (m.publish || {}).feature, active: m.active !== false, position: i })));
table('main_section_items', 'market', 'الأقسام الفرعية لكل قسم رئيسي', 'listings.view', 'sync', [['section_id', 'text', 'القسم الرئيسي', { fk: 'main_sections' }], ['category_id', 'text', 'قسم السوق', { fk: 'categories', soft: true }], ['item', 'text', 'الفرعي'], ['position', 'int', 'الترتيب']],
  (s) => arr(((s.control || {}).content || {}).mainSections).flatMap((m) => arr(m.items).map((x, i) => ({ id: `${m.id}:${x}`, section_id: m.id, category_id: m.kind === 'market' ? x : null, item: x, position: i }))));
table('main_section_access', 'market', 'من يرى كل قسم', 'categories.edit', 'sync', [['section_id', 'text', 'القسم الرئيسي', { fk: 'main_sections' }], ['item_id', 'text', 'القسم الفرعي', { fk: 'main_section_items', soft: true }], ['rule', 'text', 'الشرط'], ['value', 'text', 'القيمة'], country('country'), user('user_id', 'المستخدم', { soft: true })],
  (s) => arr(((s.control || {}).content || {}).mainSections).flatMap((m) => [[null, m.access], ...entries(m.subs)].flatMap(([sub, r]) => (!r ? [] : [
    ...arr(r.countries).map((c) => ({ rule: 'country', value: c, country: c })),
    ...arr(r.accounts).map((a) => ({ rule: 'account', value: a })),
    ...(r.verified ? [{ rule: 'verified', value: 'yes' }] : []),
    ...arr(r.users).map((u) => ({ rule: 'user', value: u, user_id: u })),
  ].map((x) => ({ id: hash(m.id, sub, x.rule, x.value), section_id: m.id, item_id: sub && `${m.id}:${sub}`, ...x }))))));
table('main_section_parts', 'market', 'شاشة كل قسم وخانات نشره', 'listings.view', 'sync', [['section_id', 'text', 'القسم الرئيسي', { fk: 'main_sections' }], ['kind', 'text', 'النوع'], ['part', 'text', 'الجزء أو الخانة'], ['position', 'int', 'الترتيب']],
  (s) => arr(((s.control || {}).content || {}).mainSections).flatMap((m) => [
    ...arr(m.hideParts).map((x) => ({ id: `${m.id}:hidden:${x}`, section_id: m.id, kind: 'hidden', part: x })),
    ...arr((m.publish || {}).fields).map((x, i) => ({ id: `${m.id}:field:${x}`, section_id: m.id, kind: 'field', part: x, position: i })),
  ]));
table('listings', 'market', 'الإعلانات', 'listings.view', 'sync', [
  user('user_id', 'صاحب الإعلان'), ['category_id', 'text', 'القسم', { fk: 'categories', soft: true }], ['title', 'text', 'العنوان'], ['price', 'num', 'السعر بالريال'], ['condition', 'text', 'الحالة'], option('condition_id', 'سجل الحالة'), ['status', 'text', 'حالة النشر'],
  country('country'), ['region', 'text', 'المنطقة'], ['city', 'text', 'المدينة'], ['district', 'text', 'الحي'],
  ['region_id', 'text', 'سجل المنطقة', { fk: 'regions', soft: true }], city, ['district_id', 'text', 'سجل الحي', { fk: 'districts', soft: true }], ['is_auction', 'bool', 'مزاد'], ['is_rental', 'bool', 'إيجار'], ['views', 'int', 'المشاهدات'], ['stock', 'int', 'المخزون'],
  ['featured_until', 'time', 'مميز حتى'], ['created_at', 'time', 'النشر'], ['expires_at', 'time', 'الانتهاء'],
], (s) => entries(s.listings).map(([id, l]) => ({
  id, user_id: l.userId, category_id: l.categoryId, title: l.title, price: l.priceSar ?? l.price, condition: l.condition, condition_id: oid('listing.conditions', l.condition), status: l.status, country: up(l.country || 'SA'), region: l.region, city: l.gov, district: l.district,
  region_id: geoId(up(l.country || 'SA'), l.region), city_id: geoId(up(l.country || 'SA'), l.region, l.gov), district_id: geoId(up(l.country || 'SA'), l.region, l.gov, l.district),
  is_auction: l.isAuction === true, is_rental: l.isRental === true, views: l.views, stock: l.stock, featured_until: l.featuredUntil, created_at: l.createdAt, expires_at: l.expiresAt,
})));
table('listing_images', 'market', 'صور الإعلانات', 'listings.view', 'sync', [listing(), ['position', 'int', 'الترتيب'], ['url', 'text', 'الرابط']],
  (s) => vals(s.listings).flatMap((l) => arr(l.images).map((url, i) => ({ id: `${l.id}:${i}`, listing_id: l.id, position: i, url }))));
table('listing_attributes', 'market', 'خانات الإعلانات', 'listings.view', 'sync', [listing(), ['field', 'text', 'الخانة', { fk: 'listing_fields', soft: true }], ['value', 'text', 'القيمة']],
  (s) => vals(s.listings).flatMap((l) => entries(l.attributes).map(([k, v]) => ({ id: `${l.id}:${k}`, listing_id: l.id, field: k, value: typeof v === 'object' ? JSON.stringify(v) : v }))));
table('menu_ingredients', 'market', 'مكونات الأصناف', 'listings.view', 'sync', [listing(), ['name', 'text', 'المكوّن'], ['ord', 'int', 'الترتيب']],
  (s) => vals(s.listings).flatMap((l) => arr((l.menu || {}).ingredients).map((name, i) => ({ id: `${l.id}:${name}`, listing_id: l.id, name, ord: i }))));
table('menu_groups', 'market', 'مجموعات الإضافات والمقبلات', 'listings.view', 'sync', [listing(), ['name', 'text', 'المجموعة'], ['min', 'int', 'أقل اختيار'], ['max', 'int', 'أكثر اختيار'], ['ord', 'int', 'الترتيب']],
  (s) => vals(s.listings).flatMap((l) => arr((l.menu || {}).groups).map((g, i) => ({ id: `${l.id}:${g.id}`, listing_id: l.id, name: g.name, min: g.min, max: g.max, ord: i }))));
table('menu_options', 'market', 'الإضافات والمقبلات', 'listings.view', 'sync', [['group_id', 'text', 'المجموعة', { fk: 'menu_groups' }], ['name', 'text', 'الاسم'], ['price', 'num', 'السعر'], ['active', 'bool', 'متوفر'], ['ord', 'int', 'الترتيب']],
  (s) => vals(s.listings).flatMap((l) => arr((l.menu || {}).groups).flatMap((g) => arr(g.options).map((o, i) => ({ id: `${l.id}:${o.id}`, group_id: `${l.id}:${g.id}`, name: o.name, price: o.price, active: o.active, ord: i })))));
table('listing_reactions', 'market', 'التفاعل مع الإعلانات', 'listings.view', 'sync', [listing(), user('user_id', 'المستخدم'), ['kind', 'text', 'التفاعل']],
  (s) => vals(s.listings).flatMap((l) => entries(l.reactions).map(([uid, k]) => ({ id: `${l.id}:${uid}`, listing_id: l.id, user_id: uid, kind: typeof k === 'string' ? k : 'like' }))));
table('auctions', 'market', 'المزادات', 'auctions.bidders', 'sync', [listing(), ['start_price', 'num', 'سعر البداية'], ['buy_now', 'num', 'الشراء الفوري'], ['min_increment', 'num', 'أقل زيادة'], ['current_bid', 'num', 'السعر الحالي'], user('leader_id', 'المتصدر'), user('winner_id', 'الفائز'), ['bid_count', 'int', 'عدد المزايدات'], ['closed', 'bool', 'منتهٍ'], ['ends_at', 'time', 'الانتهاء']],
  (s) => vals(s.listings).filter((l) => l.auction).map((l) => ({ id: l.id, listing_id: l.id, start_price: l.auction.startPrice, buy_now: l.auction.buyNowPrice, min_increment: l.auction.minIncrement, current_bid: l.auction.currentBid, leader_id: l.auction.leaderId, winner_id: l.auction.winnerId, bid_count: l.auction.bidCount, closed: l.auction.closed === true, ends_at: l.auction.endsAt })));
table('auction_entrants', 'market', 'الداخلون في المزادات', 'auctions.bidders', 'sync', [['auction_id', 'text', 'المزاد', { fk: 'auctions' }], user('user_id', 'المستخدم')],
  (s) => vals(s.listings).filter((l) => l.auction).flatMap((l) => [...new Set(arr(l.auction.entrants))].map((u) => ({ id: `${l.id}:${u}`, auction_id: l.id, user_id: u }))));
table('bids', 'market', 'المزايدات', 'auctions.bidders', 'sync', [['auction_id', 'text', 'المزاد', { fk: 'auctions' }], user('user_id', 'المزايد'), ['amount', 'num', 'المبلغ'], ['at', 'time', 'الوقت']],
  (s) => entries(s.bids).flatMap(([l, list]) => arr(list).map((b, i) => ({ id: b.id || `${l}:${i}`, auction_id: l, user_id: b.userId, amount: b.amount, at: b.at }))));
table('comments', 'market', 'التعليقات', 'comments.moderate', 'sync', [listing(), user('user_id', 'الكاتب'), ['parent_id', 'text', 'رد على', { fk: 'comments' }], ['text', 'text', 'النص'], ['hidden', 'bool', 'مخفي'], ['deleted', 'bool', 'محذوف'], ['created_at', 'time', 'الوقت']],
  (s) => entries(s.comments).map(([id, c]) => ({ id, listing_id: c.listingId, user_id: c.userId, parent_id: c.parentId, text: c.deleted ? '' : c.text, hidden: c.hidden === true, deleted: c.deleted === true, created_at: c.createdAt })));

// ───── الوظائف ─────
table('jobs', 'jobs', 'الوظائف', 'jobs.manage', 'sync', [user('user_id', 'الناشر'), ['kind', 'text', 'النوع'], ['title', 'text', 'العنوان'], ['company', 'text', 'الجهة'], ['category', 'text', 'التصنيف'], option('category_id', 'سجل التصنيف'), option('type_id', 'سجل الدوام'), option('experience_id', 'سجل الخبرة'), ['city', 'text', 'المدينة'], city, country('country'), ['cv_id', 'text', 'السيرة', { fk: 'cvs', soft: true }], ['type', 'text', 'الدوام'], ['experience', 'text', 'الخبرة'], ['salary_min', 'num', 'أقل راتب'], ['salary_max', 'num', 'أعلى راتب'], ['status', 'text', 'الحالة'], ['views', 'int', 'المشاهدات'], ['featured_until', 'time', 'مميزة حتى'], ['created_at', 'time', 'النشر'], ['expires_at', 'time', 'الانتهاء']],
  (s, x, cityId = cityFinder(s)) => entries(s.jobs).map(([id, j]) => ({ id, city_id: geoId(up(j.country || 'SA'), j.region, j.city) || cityId(j.country, j.city), cv_id: j.cvId, type: j.type, experience: j.experience, salary_min: j.salaryMin, salary_max: j.salaryMax, user_id: j.userId, kind: j.kind, title: j.title, company: j.company, category: j.category, category_id: oid('jobs.categories', j.category), type_id: oid('jobs.types', j.type), experience_id: oid('jobs.experience', j.experience), city: j.city, country: up(j.country || 'SA'), status: j.status, views: j.views, featured_until: j.featuredUntil, created_at: j.createdAt, expires_at: j.expiresAt })));
table('cvs', 'jobs', 'السير الذاتية', 'cvs.view', 'sync', [user('user_id', 'صاحبها'), ['title', 'text', 'العنوان'], ['headline', 'text', 'المسمى'], ['category', 'text', 'التصنيف'], option('category_id', 'سجل التصنيف'), option('experience_id', 'سجل الخبرة'), ['city', 'text', 'المدينة'], city, ['public', 'bool', 'ظاهرة'], ['created_at', 'time', 'الإنشاء']],
  (s, x, cityId = cityFinder(s)) => entries(s.cvs).flatMap(([uid, l]) => arr(l).map((c) => ({ id: c.id, user_id: uid, title: c.title, headline: c.headline, category: c.category, category_id: oid('jobs.categories', c.category), experience_id: oid('jobs.experience', c.experience), city: c.city, city_id: cityId(((s.users || {})[uid] || {}).country, c.city), public: c.public === true, created_at: c.createdAt }))));
table('job_applications', 'jobs', 'التقديم على الوظائف', 'cvs.view', 'sync', [['job_id', 'text', 'الوظيفة', { fk: 'jobs' }], user('user_id', 'المتقدم'), ['cv_id', 'text', 'السيرة', { fk: 'cvs', soft: true }], ['status', 'text', 'الحالة'], ['created_at', 'time', 'التقديم']],
  (s) => entries(s.jobApplications).map(([id, a]) => ({ id, job_id: a.jobId, user_id: a.userId, cv_id: (a.cv || {}).id, status: a.status, created_at: a.createdAt })));
table('job_invites', 'jobs', 'دعوات التوظيف', 'jobs.manage', 'sync', [user('from_id', 'الداعي'), user('to_id', 'المدعو'), ['job_id', 'text', 'الوظيفة', { fk: 'jobs', soft: true }], ['at', 'time', 'الوقت']],
  (s) => arr(s.jobInvites).map((i) => ({ id: hash(i.from, i.to, i.jobId, i.at), from_id: i.from, to_id: i.to, job_id: i.jobId, at: i.at })));

// ───── الطلبات والمشاوير ─────
table('shipping_requests', 'rides', 'الشحن والمشاوير', 'requests.view', 'sync', [
  user('user_id', 'صاحب الطلب'), user('driver_id', 'السائق'), listing('listing_id', { soft: true }), ['title', 'text', 'الطلب'], ['service', 'text', 'الخدمة'], ['section_id', 'text', 'القسم الرئيسي', { fk: 'main_sections', soft: true }], ['section_version_id', 'text', 'نسخة القسم', { fk: 'section_versions', soft: true }], ['cart_order_id', 'text', 'طلب السلة', { fk: 'cart_orders', soft: true }], ['goods_total', 'num', 'قيمة الطلب'], ['paid_amount', 'num', 'مبلغ الفاتورة'], ['receipt_at', 'time', 'وقت الفاتورة'], option('parcel_category_id', 'فئة الطرد'), option('parcel_size_id', 'حجم الطرد'), vehicle, ['pickup', 'text', 'من'], ['dropoff', 'text', 'إلى'], ['status', 'text', 'الحالة'], ['distance_km', 'num', 'المسافة كم'],
  ['estimated_cost', 'num', 'التقدير'], ['final_cost', 'num', 'التكلفة'], ['commission', 'num', 'عمولة التطبيق'], ['payment_method', 'text', 'الدفع'], ['payment_method_id', 'text', 'سجل طريقة الدفع', { fk: 'payment_methods', soft: true }], ['rating', 'int', 'التقييم'], ['cancel_reason', 'text', 'سبب الإلغاء'],
  ['created_at', 'time', 'الإنشاء'], ['assigned_at', 'time', 'التعيين'], ['picked_up_at', 'time', 'الاستلام'], ['delivered_at', 'time', 'التسليم'],
], (s) => entries(s.shippingRequests).map(([id, r]) => ({
  id, user_id: r.userId, driver_id: r.driverId, listing_id: r.listingId, title: r.itemTitle, service: r.service, section_id: r.sectionId || null, section_version_id: r.sectionVersion || null, cart_order_id: r.cartOrderId, goods_total: r.goodsTotal, paid_amount: (r.receipt || {}).amount, receipt_at: (r.receipt || {}).at, parcel_category_id: oid('parcel.categories', (r.parcel || {}).category), parcel_size_id: oid('parcel.sizes', (r.parcel || {}).size), vehicle: r.vehicle, pickup: r.pickupLabel, dropoff: r.dropoffLabel, status: r.status, distance_km: r.distanceKm, estimated_cost: r.estimatedCost, final_cost: r.finalCost,
  commission: r.commission, payment_method: r.paymentLabel || r.paymentMethod, payment_method_id: payId(s, r.userId, r.paymentMethod), rating: (r.rating || {}).stars, cancel_reason: r.cancelReason, created_at: r.createdAt, assigned_at: r.assignedAt, picked_up_at: r.pickedUpAt, delivered_at: r.deliveredAt,
})));
table('shipping_offers', 'rides', 'عروض السائقين', 'requests.view', 'sync', [['shipping_id', 'text', 'الطلب', { fk: 'shipping_requests' }], user('driver_id', 'السائق'), vehicle, ['price', 'num', 'السعر'], ['at', 'time', 'الوقت']],
  (s) => entries(s.shippingRequests).flatMap(([id, r]) => arr(r.offers).map((o) => ({ id: `${id}:${o.driverId}`, shipping_id: id, driver_id: o.driverId, vehicle: o.vehicle, price: o.price, at: o.at }))));
table('purchase_requests', 'rides', 'طلبات الشراء', 'requests.view', 'sync', [user('user_id', 'المشتري'), listing('listing_id', { soft: true }), ['title', 'text', 'السلعة'], ['status', 'text', 'الحالة'], ['created_at', 'time', 'الإنشاء'], ['updated_at', 'time', 'التعديل']],
  (s) => entries(s.purchaseRequests).map(([id, r]) => ({ id, user_id: r.userId, listing_id: r.listingId, title: r.itemTitle || r.listingTitle, status: r.status, created_at: r.createdAt, updated_at: r.updatedAt })));

const orderLine = (id, i) => [`${id}:${i.listingId}`, ...arr(i.options).map((x) => x.id).sort()].join('+');
table('cart_orders', 'rides', 'طلبات السلة', 'requests.view', 'sync', [['section_id', 'text', 'القسم الرئيسي', { fk: 'main_sections', soft: true }], ['section_version_id', 'text', 'نسخة القسم', { fk: 'section_versions', soft: true }], user('user_id', 'المشتري'), user('seller_id', 'المطعم أو المتجر'), ['no', 'int', 'رقم الطلب في المتجر'], ['total', 'num', 'المجموع'], ['ready_at', 'time', 'يجهز'], user('handled_by', 'الموظف الذي عالجه', { soft: true }), ['screen_id', 'text', 'شاشة الطلبات التي عالجته', { fk: 'order_screens', soft: true }], ['reason', 'text', 'سبب الاعتذار'], ['payment_method_id', 'text', 'طريقة الدفع', { fk: 'payment_methods', soft: true }], ['delivery_fee', 'num', 'أجرة التوصيل'], ['mode', 'text', 'الاستلام'], ['status', 'text', 'الحالة'], ['created_at', 'time', 'الإنشاء'], ['updated_at', 'time', 'التعديل']],
  (s) => entries(s.cartOrders).map(([id, o]) => ({ id, section_id: o.sectionId || null, section_version_id: o.sectionVersion || null, user_id: o.userId, seller_id: o.sellerId, no: o.no ?? null, total: o.total, ready_at: o.readyAt, handled_by: (o.handledBy || {}).userId || null, screen_id: (o.handledBy || {}).screen || null, reason: o.reason || null, payment_method_id: payId(s, o.userId, o.paymentMethod), delivery_fee: o.deliveryFee, mode: o.mode, status: o.status, created_at: o.createdAt, updated_at: o.updatedAt })));
table('cart_order_items', 'rides', 'أصناف طلبات السلة', 'requests.view', 'sync', [['order_id', 'text', 'الطلب', { fk: 'cart_orders' }], listing('listing_id', { soft: true }), ['title', 'text', 'الصنف'], ['price', 'num', 'السعر'], ['qty', 'int', 'الكمية']],
  (s) => entries(s.cartOrders).flatMap(([id, o]) => arr(o.items).map((i) => ({ id: orderLine(id, i), order_id: id, listing_id: i.listingId, title: i.title, price: i.price, qty: i.qty }))));
table('cart_item_options', 'rides', 'إضافات أصناف السلة', 'requests.view', 'sync', [['item_id', 'text', 'الصنف في الطلب', { fk: 'cart_order_items' }], ['option_id', 'text', 'الإضافة', { fk: 'menu_options', soft: true }], ['name', 'text', 'الاسم'], ['price', 'num', 'السعر']],
  (s) => entries(s.cartOrders).flatMap(([id, o]) => arr(o.items).flatMap((i) => arr(i.options).map((x) => ({ id: `${orderLine(id, i)}:${x.id}`, item_id: orderLine(id, i), option_id: `${i.listingId}:${x.id}`, name: x.name, price: x.price })))));

// ───── التواصل ─────
const pairs = (m, a, b) => entries(m).flatMap(([x, l]) => [...new Set(arr(l))].filter((y) => typeof y === 'string').map((y) => ({ id: `${x}:${y}`, [a]: x, [b]: y })));
table('follows', 'social', 'المتابعات', 'users.view', 'sync', [user('follower_id', 'المتابِع'), user('followed_id', 'المتابَع')], (s) => pairs(s.follows, 'follower_id', 'followed_id'));
table('friendships', 'social', 'الصداقات', 'users.view', 'sync', [user('user_id', 'المستخدم'), user('friend_id', 'الصديق')], (s) => pairs(s.friendships, 'user_id', 'friend_id'));
table('friend_requests', 'social', 'طلبات الصداقة', 'users.view', 'sync', [user('from_id', 'المرسل'), user('to_id', 'المستقبل'), ['at', 'time', 'الوقت']],
  (s) => entries(s.friendRequests).map(([id, r]) => ({ id, from_id: r.from, to_id: r.to, at: r.at })));
table('blocks', 'social', 'الحظر بين المستخدمين', 'users.view', 'sync', [user('user_id', 'الحاظر'), user('blocked_id', 'المحظور')], (s) => pairs(s.blocks, 'user_id', 'blocked_id'));
table('chats', 'social', 'المحادثات', 'chats.monitor', 'sync', [user('buyer_id', 'الطرف الأول'), user('seller_id', 'الطرف الثاني'), listing('listing_id', { soft: true }), ['created_at', 'time', 'البداية'], ['updated_at', 'time', 'آخر رسالة']],
  (s) => entries(s.chats).map(([id, c]) => ({ id, buyer_id: c.buyerId, seller_id: c.sellerId, listing_id: c.listingId, created_at: c.createdAt, updated_at: c.updatedAt })));
table('chat_messages', 'social', 'رسائل المحادثات', 'chats.monitor', 'sync', [['chat_id', 'text', 'المحادثة', { fk: 'chats' }], user('from_id', 'المرسل', { soft: true }), listing('listing_id', { soft: true }), ['text', 'text', 'النص'], ['attachment', 'text', 'المرفق'], ['read', 'bool', 'مقروءة'], ['at', 'time', 'الوقت']],
  (s) => entries(s.chats).flatMap(([id, c]) => arr(c.messages).map((m, i) => ({ id: m.id || `${id}:${i}`, chat_id: id, from_id: m.from === 'system' ? null : m.from, listing_id: (m.listing || {}).id, text: m.text, attachment: (m.attachment || {}).type, read: arr(m.readBy).some((u) => u !== m.from), at: m.at }))));

// ───── الدعم والبلاغات ─────
const refId = (t, kind) => (t.ref && t.ref.kind === kind ? t.ref.id : null);
table('support_tickets', 'support', 'تذاكر الدعم', 'support.view', 'sync', [['number', 'int', 'رقم التذكرة', { unique: true }], user('user_id', 'المستخدم'), ['category', 'text', 'التصنيف'], option('category_id', 'سجل التصنيف'), ['ref_kind', 'text', 'عن'], ['shipping_id', 'text', 'التوصيل', { fk: 'shipping_requests', soft: true }], ['cart_order_id', 'text', 'طلب السلة', { fk: 'cart_orders', soft: true }], ['purchase_id', 'text', 'طلب الشراء', { fk: 'purchase_requests', soft: true }], listing('listing_id', { soft: true }), ['party', 'text', 'صفة صاحبها'], ['subject', 'text', 'الموضوع'], ['status', 'text', 'الحالة'], ['agent', 'text', 'الموظف'], ['created_at', 'time', 'الفتح'], ['updated_at', 'time', 'آخر تحديث']],
  (s) => entries(s.support).map(([id, t]) => ({ id, number: t.number, user_id: t.userId, category: t.category, category_id: oid('support.categories', t.category), ref_kind: (t.ref || {}).kind, shipping_id: refId(t, 'shipping'), cart_order_id: refId(t, 'cart'), purchase_id: refId(t, 'purchase'), listing_id: refId(t, 'listing'), party: t.party, subject: t.subject, status: t.status, agent: t.agentName || t.agent, created_at: t.createdAt, updated_at: t.updatedAt })));
table('support_messages', 'support', 'رسائل الدعم', 'support.view', 'sync', [['ticket_id', 'text', 'التذكرة', { fk: 'support_tickets' }], ['from_kind', 'text', 'المرسل'], ['text', 'text', 'النص'], ['at', 'time', 'الوقت']],
  (s) => entries(s.support).flatMap(([id, t]) => arr(t.messages).map((m, i) => ({ id: m.id || `${id}:${i}`, ticket_id: id, from_kind: m.from, text: m.text, at: m.at }))));
table('reports', 'support', 'البلاغات', 'reports.view', 'sync', [user('reporter_id', 'المبلِّغ'), listing('listing_id', { soft: true }), user('user_id', 'المبلَّغ عنه', { soft: true }), ['target_type', 'text', 'نوع البلاغ'], ['reason', 'text', 'السبب'], option('reason_id', 'سجل السبب'), ['details', 'text', 'التفاصيل'], ['status', 'text', 'الحالة'], ['action', 'text', 'الإجراء'], admin('closed_by', 'أغلقه'), ['created_at', 'time', 'الوقت'], ['closed_at', 'time', 'الإغلاق']],
  (s) => entries(s.reports).map(([id, r]) => ({ id, reporter_id: r.reporterId, listing_id: r.targetType === 'listing' ? r.targetId : null, user_id: r.targetType === 'user' ? r.targetId : null, target_type: r.targetType, reason: r.reason, reason_id: oid('report.reasons', r.reason), details: r.details, status: r.status, action: r.action, closed_by: low(r.closedBy), created_at: r.createdAt, closed_at: r.closedAt })));

// ───── السجلات ─────
table('notifications', 'logs', 'الإشعارات', 'notifications.send', 'sync', [user('user_id', 'المستلم', { soft: true }), ['audience', 'text', 'الجمهور'], ['title', 'text', 'العنوان'], ['kind', 'text', 'النوع'], ['ref', 'text', 'المرجع'], ['by', 'text', 'المرسل'], ['created_at', 'time', 'الوقت']],
  (s) => arr(s.notifications).map((n) => ({ id: n.id, user_id: Object.prototype.hasOwnProperty.call(s.users || {}, n.audience) ? n.audience : null, audience: n.audience, title: n.title, kind: n.kind, ref: n.ref, by: n.by, created_at: n.createdAt })));
const auditId = (a) => a.id || hash(a.at, a.action, a.by, a.details);
table('audit_log', 'logs', 'سجل عمليات الإدارة', 'audit.view', 'append', [admin('admin_id', 'المنفذ'), ['by', 'text', 'الاسم'], ['action', 'text', 'العملية'], user('user_id', 'المستخدم المعني', { soft: true }), ['details', 'json', 'التفاصيل'], ['at', 'time', 'الوقت'], country('country_id', 'بيئة الدولة')],
  (s) => arr(s.auditLog).map((a) => ({ id: auditId(a), admin_id: low(a.by), by: a.by, action: a.action, user_id: (a.details || {}).userId, details: a.details, at: a.at, country_id: a.country })));

// ───── الدول والمدن: بيانات عامة يراها كل من يتصفح الجداول ─────
const GEO_SEP = '|';
const geoId = (...p) => (p.every(Boolean) ? p.join(GEO_SEP) : null);
/** المناطق كما يستخدمها التطبيق: ما عدّلته الإدارة لدولة يحل محل القائمة الأساسية لها. */
const geoOf = (s) => ({ ...GEO, ...(s.geo && typeof s.geo === 'object' ? s.geo : {}) });
const geoRows = (s) => entries(geoOf(s)).flatMap(([cc, regions]) => entries(regions).flatMap(([r, cities]) => entries(cities).map(([c, districts]) => ({ cc, r, c, districts: arr(districts) }))));
/** معرّف المدينة من اسمها ودولتها. الاسم المكرر في أكثر من منطقة لا يُخمَّن. */
function cityFinder(s) {
  const m = new Map();
  for (const x of geoRows(s)) {
    const k = geoId(x.cc, x.c);
    m.set(k, m.has(k) ? null : geoId(x.cc, x.r, x.c));
  }
  return (cc, city) => m.get(geoId(up(cc || 'SA'), city)) || null;
}
table('countries', 'geo', 'الدول', null, 'sync', [['name', 'text', 'الاسم'], ['dial', 'text', 'مفتاح الاتصال'], ['listed', 'bool', 'معروضة في التطبيق']], (s) => {
  const out = new Map(COUNTRIES.map((c) => [c.iso, { id: c.iso, name: c.name, dial: c.dial, listed: false }]));
  for (const c of arr(((s.control || {}).content || {}).countries)) out.set(c.id, { dial: '', ...out.get(c.id), id: c.id, name: c.label, listed: c.active !== false });
  for (const cc of Object.keys(geoOf(s))) if (!out.has(cc)) out.set(cc, { id: cc, name: cc });
  return [...out.values()];
});
table('regions', 'geo', 'المناطق', null, 'sync', [country('country_id'), ['name', 'text', 'الاسم']],
  (s) => entries(geoOf(s)).flatMap(([cc, m]) => Object.keys(m || {}).map((r) => ({ id: geoId(cc, r), country_id: cc, name: r }))));
table('cities', 'geo', 'المدن', null, 'sync', [country('country_id'), ['region_id', 'text', 'المنطقة', { fk: 'regions' }], ['name', 'text', 'الاسم']],
  (s) => geoRows(s).map((x) => ({ id: geoId(x.cc, x.r, x.c), country_id: x.cc, region_id: geoId(x.cc, x.r), name: x.c })));
table('districts', 'geo', 'الأحياء', null, 'sync', [['city_id', 'text', 'المدينة', { fk: 'cities' }], ['name', 'text', 'الاسم']],
  (s) => geoRows(s).flatMap((x) => x.districts.map((d) => ({ id: geoId(x.cc, x.r, x.c, d), city_id: geoId(x.cc, x.r, x.c), name: d }))));
table('country_rules', 'geo', 'قواعد الدول', 'countries.visibility', 'sync', [country('country_id', 'الدولة (فارغة = كل الدول)'), ['see', 'text', 'رؤية الإعلانات'], ['blocked', 'bool', 'محظورة'], ['block_signup', 'bool', 'التسجيل موقوف'], ['announcement', 'text', 'الإعلان'], ['welcome_title', 'text', 'عنوان الترحيب'], ['theme_id', 'text', 'الثيم', { fk: 'themes', soft: true }], ['tone', 'text', 'النغمة']],
  (s) => entries(s.countryRules).map(([id, r]) => ({ id, country_id: id === '*' ? null : id, see: r.see, blocked: r.blocked === true, block_signup: r.blockSignup === true, announcement: r.announcement, welcome_title: r.welcomeTitle, theme_id: r.themeId, tone: r.tone })));
table('country_rule_countries', 'geo', 'دول مسموح رؤيتها', 'countries.visibility', 'sync', [['rule_id', 'text', 'القاعدة', { fk: 'country_rules' }], country('country_id', 'ترى إعلانات')],
  (s) => entries(s.countryRules).flatMap(([id, r]) => [...new Set(arr(r.seeList))].map((c) => ({ id: `${id}:${c}`, rule_id: id, country_id: c }))));
table('country_rule_sections', 'geo', 'أقسام موقوفة في الدول', 'countries.sections', 'sync', [['rule_id', 'text', 'القاعدة', { fk: 'country_rules' }], ['section', 'text', 'القسم', { fk: 'app_sections', soft: true }]],
  (s) => entries(s.countryRules).flatMap(([id, r]) => [...new Set(arr(r.off))].map((x) => ({ id: `${id}:${x}`, rule_id: id, section: x }))));
table('country_rule_hidden', 'geo', 'أقسام رئيسية وفرعية مخفية في الدول', 'countries.sections', 'sync', [['rule_id', 'text', 'القاعدة', { fk: 'country_rules' }], ...hideCols],
  (s) => entries(s.countryRules).flatMap(([id, r]) => hideRows(id, r.hide).map((x) => ({ ...x, rule_id: id }))));

// ───── تفاصيل المستخدمين ─────
table('user_phones', 'accounts', 'جوالات المستخدمين', 'users.view', 'sync', [user('user_id', 'المستخدم'), ['platform', 'text', 'النظام'], ['brand', 'text', 'الشركة'], ['model', 'text', 'الطراز'], ['os_version', 'text', 'نسخة النظام'], ['app_version', 'text', 'نسخة التطبيق'], ['updated_at', 'time', 'آخر تحديث']],
  (s) => entries(s.users).filter(([, u]) => u.device).map(([id, { device: d }]) => ({ id, user_id: id, platform: d.platform, brand: d.brand, model: d.model, os_version: d.osVersion, app_version: d.appVersion, updated_at: d.updatedAt })));
table('user_privacy', 'accounts', 'خصوصية المستخدمين', 'users.view', 'sync', [user('user_id', 'المستخدم'), ['follow', 'text', 'من يتابعه'], ['message', 'text', 'من يراسله'], ['friend', 'text', 'من يطلب صداقته'], ['details', 'text', 'من يرى بياناته'], ['followers', 'text', 'من يرى متابعيه'], ['following', 'text', 'من يرى من يتابعهم'], ['poke', 'text', 'من ينكزه'], ['read_receipts', 'text', 'علامات القراءة'], ['hide_online', 'bool', 'يخفي ظهوره'], ['phone_visibility', 'text', 'ظهور الجوال'], ['chat_auto_days', 'int', 'حذف الرسائل بعد أيام']],
  (s) => entries(s.users).filter(([, u]) => u.privacy || u.hideOnline !== undefined || u.phoneVisibility !== undefined || u.chatAutoDays).map(([id, u, p = u.privacy || {}]) => ({ id, user_id: id, follow: p.follow, message: p.message, friend: p.friend, details: p.details, followers: p.followers, following: p.following, poke: p.poke, read_receipts: p.readReceipts, hide_online: u.hideOnline === true, phone_visibility: typeof u.phoneVisibility === 'object' ? JSON.stringify(u.phoneVisibility) : u.phoneVisibility, chat_auto_days: u.chatAutoDays })));
table('name_requests', 'accounts', 'طلبات تغيير الاسم', 'users.view', 'sync', [user('user_id', 'المستخدم'), ['name', 'text', 'الاسم المطلوب'], ['fee', 'int', 'الرسوم'], ['status', 'text', 'الحالة'], ['note', 'text', 'ملاحظة'], ['at', 'time', 'الطلب'], ['reviewed_at', 'time', 'المراجعة'], admin('reviewed_by', 'راجعه')],
  (s) => entries(s.users).filter(([, u]) => u.nameRequest).map(([id, { nameRequest: r }]) => ({ id, user_id: id, name: r.name, fee: r.fee, status: r.status, note: r.note, at: r.at, reviewed_at: r.reviewedAt, reviewed_by: low(r.reviewedBy) })));
table('user_locations', 'accounts', 'مواقع المستخدمين', 'users.location', 'sync', [user('user_id', 'المستخدم'), ['kind', 'text', 'النوع'], ['lat', 'num', 'خط العرض'], ['lng', 'num', 'خط الطول'], ['sharing', 'bool', 'يشاركه الآن'], ['at', 'time', 'الوقت'], ['region', 'text', 'المنطقة'], ['city', 'text', 'المدينة'], ['postal_code', 'text', 'الرمز البريدي'], ['street', 'text', 'الشارع']],
  (s) => entries(s.users).flatMap(([id, u]) => [['saved', u.location], ['live', u.liveLocation], ['payment', u.payAddress]].filter(([, l]) => l && typeof l === 'object').map(([kind, l]) => ({ id: `${id}:${kind}`, user_id: id, kind, lat: l.lat, lng: l.lng, sharing: l.sharing === true, at: l.at || l.updatedAt, region: l.region, city: l.city, postal_code: l.postal, street: l.street }))));
table('hidden_badges', 'accounts', 'شارات أخفاها أصحابها', 'badges.manage', 'sync', [user('user_id', 'المستخدم'), ['badge_id', 'text', 'الشارة', { fk: 'badges', soft: true }]],
  (s) => pairs((s.badges || {}).hidden, 'user_id', 'badge_id'));
table('push_devices', 'accounts', 'جوالات تستقبل الإشعارات', 'push.manage', 'sync', [user('user_id', 'المستخدم'), ['allowed', 'bool', 'سمح بالإشعارات'], ['at', 'time', 'آخر تسجيل']],
  (s) => entries((s.push || {}).devices).map(([t, d]) => ({ id: hash(t), user_id: d.userId, allowed: d.allowed !== false, at: d.at })));
table('push_preferences', 'accounts', 'تفضيلات الإشعارات', 'push.manage', 'sync', [user('user_id', 'المستخدم'), ['muted', 'text', 'أنواع أوقفها'], ['hide_text', 'bool', 'يخفي النص']],
  (s) => entries((s.push || {}).prefs).map(([id, p]) => ({ id, user_id: id, muted: arr(p.muted).join('، '), hide_text: p.hideText === true })));

// ───── أجهزة المشرفين وحدودهم ─────
table('admin_devices', 'access', 'أجهزة الإدارة', 'adminApp.devices', 'sync', [admin('admin_id', 'الحساب'), ['name', 'text', 'الجهاز'], ['status', 'text', 'الحالة'], ['web', 'bool', 'متصفح'], ['build', 'int', 'رقم النسخة'], ['ip', 'text', 'الشبكة'], ['first_at', 'time', 'أول دخول'], ['last_at', 'time', 'آخر استخدام']],
  (s) => entries(s.adminDevices).flatMap(([a, l]) => arr(l).map((d) => ({ id: hash(a, d.id), admin_id: low(a), name: d.name, status: d.status, web: d.web === true, build: d.build, ip: d.ip, first_at: d.firstAt, last_at: d.lastAt }))));
table('admin_limits', 'access', 'حدود حسابات الإدارة', 'admins.manage', 'sync', [['admin_id', 'text', 'الحساب', { fk: 'admins' }], ['read_only', 'bool', 'قراءة فقط'], ['actions_per_day', 'int', 'عمليات اليوم'], ['used_today', 'int', 'المنفذ'], ['usage_day', 'text', 'يوم العد'], ['coins_per_day', 'int', 'عملات اليوم'], ['coins_per_grant', 'int', 'عملات المرة'], ['hour_from', 'int', 'من الساعة'], ['hour_to', 'int', 'إلى الساعة']],
  (s) => entries(s.admins).filter(([, a]) => a.limits).map(([k, { limits: l }]) => {
    const u = (s.adminUsage || {})[low(k)] || {};
    return { id: low(k), admin_id: low(k), read_only: l.readOnly === true, actions_per_day: l.actionsPerDay, used_today: u.n, usage_day: u.day, coins_per_day: l.coinsPerDay, coins_per_grant: l.coinsPerGrant, hour_from: (l.hours || {}).from, hour_to: (l.hours || {}).to };
  }));
table('admin_countries', 'access', 'دول حسابات الإدارة', 'admins.manage', 'sync', [['admin_id', 'text', 'الحساب', { fk: 'admins' }], country('country_id')],
  (s) => entries(s.admins).flatMap(([k, a]) => [...new Set(arr((a.limits || {}).countries))].map((c) => ({ id: `${low(k)}:${c}`, admin_id: low(k), country_id: c }))));
table('moderator_countries', 'access', 'دول مشرفي التطبيق', 'admins.manage', 'sync', [user('user_id', 'المشرف'), country('country_id')],
  (s) => entries(s.users).filter(([, u]) => u.moderator && u.moderator.active).flatMap(([id, u]) => [...new Set(arr((u.moderator.limits || {}).countries))].map((c) => ({ id: `${id}:${c}`, user_id: id, country_id: c }))));

// ───── تفاصيل الأقسام ─────
table('user_store_items', 'money', 'ممتلكات متجر الزينة', 'payments.view', 'sync', [user('user_id', 'المستخدم'), ['item_id', 'text', 'القطعة', { fk: 'store_items', soft: true }], ['equipped', 'bool', 'يستخدمها'], ['expires_at', 'time', 'تنتهي']],
  (s) => entries((s.cosmetics || {}).owned).flatMap(([uid, l]) => [...new Set(arr(l))].map((i) => ({ id: `${uid}:${i}`, user_id: uid, item_id: i, equipped: Object.values(((s.cosmetics.equipped || {})[uid]) || {}).includes(i), expires_at: ((s.cosmetics.expiry || {})[uid] || {})[i] }))));
table('listing_fields', 'market', 'خانات الإعلان المضافة', 'listings.view', 'sync', [['label', 'text', 'الاسم'], ['type', 'text', 'النوع'], ['unit', 'text', 'الوحدة'], ['required', 'bool', 'إلزامية'], ['active', 'bool', 'مفعّلة']],
  (s) => arr(((s.control || {}).content || {}).listingFields).map((f) => ({ id: f.id, label: f.label, type: f.type, unit: f.unit, required: f.required === true, active: f.active !== false })));
table('listing_field_categories', 'market', 'أقسام خانات الإعلان', 'listings.view', 'sync', [['field_id', 'text', 'الخانة', { fk: 'listing_fields' }], ['category_id', 'text', 'القسم', { fk: 'categories', soft: true }]],
  (s) => arr(((s.control || {}).content || {}).listingFields).flatMap((f) => [...new Set(arr(f.categories))].map((c) => ({ id: `${f.id}:${c}`, field_id: f.id, category_id: c }))));
table('comment_reactions', 'market', 'التفاعل مع التعليقات', 'comments.moderate', 'sync', [['comment_id', 'text', 'التعليق', { fk: 'comments' }], user('user_id', 'المستخدم'), ['kind', 'text', 'التفاعل']],
  (s) => entries(s.comments).flatMap(([id, c]) => entries(c.reactions).map(([uid, k]) => ({ id: `${id}:${uid}`, comment_id: id, user_id: uid, kind: typeof k === 'string' ? k : 'like' }))));
table('vehicles', 'rides', 'المركبات وأسعارها', 'requests.view', 'sync', [['name', 'text', 'الاسم'], ['base', 'num', 'فتح العداد'], ['per_km', 'num', 'سعر الكيلو'], ['min_fare', 'num', 'أقل أجرة'], ['active', 'bool', 'مفعّلة']],
  (s) => entries(ridePricing(s).vehicles).map(([id, v]) => ({ id, name: v.label, base: v.base, per_km: v.perKm, min_fare: v.minFare, active: v.active !== false })));
table('shipping_photos', 'rides', 'صور الاستلام والتسليم والفواتير', 'requests.view', 'sync', [['shipping_id', 'text', 'الطلب', { fk: 'shipping_requests' }], ['kind', 'text', 'المرحلة'], ['position', 'int', 'الترتيب'], ['url', 'text', 'الرابط']],
  (s) => entries(s.shippingRequests).flatMap(([id, r]) => [['request', r.photos], ['parcel', (r.parcel || {}).photos], ['pickup', r.pickupPhotos], ['delivery', r.deliveryPhotos], ['receipt', (r.receipt || {}).photos]].flatMap(([kind, l]) => arr(l).filter((x) => typeof x === 'string').map((url, i) => ({ id: `${id}:${kind}:${i}`, shipping_id: id, kind, position: i, url })))));
table('shipping_track', 'rides', 'مسار التوصيل', 'requests.view', 'sync', [['shipping_id', 'text', 'الطلب', { fk: 'shipping_requests' }], ['lat', 'num', 'خط العرض'], ['lng', 'num', 'خط الطول'], ['at', 'time', 'الوقت']],
  (s) => entries(s.shippingRequests).flatMap(([id, r]) => arr(r.track).map((p) => ({ id: `${id}:${p.at}`, shipping_id: id, lat: p.lat, lng: p.lng, at: p.at }))));
table('late_deliveries', 'rides', 'الطلبات المتأخرة', 'requests.view', 'sync', [['shipping_id', 'text', 'الطلب', { fk: 'shipping_requests' }], ['stage', 'text', 'المرحلة'], ['alerts', 'int', 'عدد التنبيهات'], ['since', 'time', 'منذ'], ['last_at', 'time', 'آخر تنبيه'], ['ack_by', 'text', 'يتابعه']],
  (s) => entries(s.shippingRequests).filter(([, r]) => r.late).map(([id, { late: l }]) => ({ id, shipping_id: id, stage: l.stage, alerts: l.count, since: l.since, last_at: l.lastAt, ack_by: l.ackBy && typeof l.ackBy === 'object' ? l.ackBy.name || l.ackBy.username : l.ackBy })));
table('hidden_chats', 'social', 'محادثات حذفها أصحابها', 'chats.monitor', 'sync', [['chat_id', 'text', 'المحادثة', { fk: 'chats' }], user('user_id', 'المستخدم')],
  (s) => entries(s.chats).flatMap(([id, c]) => [...new Set(arr(c.hidden))].filter((u) => typeof u === 'string').map((u) => ({ id: `${id}:${u}`, chat_id: id, user_id: u }))));

// ───── المحتوى ─────
table('banners', 'content', 'البنرات', 'content.edit', 'sync', [['title', 'text', 'العنوان'], ['subtitle', 'text', 'الوصف'], ['image', 'text', 'الصورة'], ['link_type', 'text', 'نوع الوجهة'], ['link', 'text', 'الوجهة'], ['active', 'bool', 'مفعّل'], ['position', 'int', 'الترتيب']],
  (s) => arr((s.content || {}).banners).map((b, i) => ({ id: b.id || `b${i}`, title: b.title, subtitle: b.subtitle, image: b.imageUrl, link_type: b.linkType, link: b.link, active: b.active !== false, position: i })));
table('tiles', 'content', 'المربعات المضافة', 'tiles.edit', 'sync', [['title', 'text', 'الاسم'], ['active', 'bool', 'مفعّل'], ['details', 'json', 'الشكل والوجهة']],
  (s) => arr(((s.control || {}).content || {}).tiles).map((t) => ({ id: t.id, title: t.label || t.title, active: t.active !== false, details: t })));
// لوحات الإعلانات: لكل الدول أولاً، ثم ما خُصّص لدولة في بيئتها.
const layersOf = (s, id) => [['', s.control], ...entries(s.countryControl)].flatMap(([cc, l]) => arr(((l || {}).content || {})[id]).map((x, i) => ({ cc, x, i, key: cc ? `${cc}:${x.id}` : x.id })));
// ── طريقة عمل الأقسام: العملية، وعملية كل قسم في كل دولة، ونسخه، وخانات كل نسخة ──
table('operations', 'market', 'العمليات', null, 'sync', [['label', 'text', 'الاسم'], ['hint', 'text', 'المسار'], ['kind', 'text', 'نوع المحتوى'], ['button', 'text', 'زرها الأساسي']],
  () => entries(SECTION_OPS).map(([id, o]) => ({ id, label: o.label, hint: o.hint, kind: o.kind, button: o.button })));
table('section_versions', 'market', 'نسخ الأقسام', 'categories.edit', 'sync', [['section_id', 'text', 'القسم الرئيسي', { fk: 'main_sections', soft: true }], country('country_id', 'الدولة (فارغة = كل الدول)'), ['operation_id', 'text', 'العملية', { fk: 'operations' }], ['no', 'int', 'رقم النسخة'], ['label', 'text', 'الاسم'], ['active', 'bool', 'مفعّل'], admin('admin_id', 'عدّله'), ['at', 'time', 'الوقت']],
  (s) => entries(s.sectionVersions).map(([id, v]) => ({ id, section_id: v.sectionId, country_id: v.country || null, operation_id: v.data.op, no: v.no, label: v.data.label, active: v.data.active !== false, admin_id: low(v.by), at: v.at })));
const sectionLayers = (s) => layersOf(s, 'mainSections').map(({ cc, x, i, key }) => ({ cc, x, i, id: key, version: vals(s.sectionVersions).filter((v) => v.sectionId === x.id && v.country === cc).sort((a, b) => b.no - a.no)[0] }));
table('section_operations', 'market', 'عملية كل قسم في كل دولة', 'listings.view', 'sync', [['section_id', 'text', 'القسم الرئيسي', { fk: 'main_sections', soft: true }], country('country_id', 'الدولة (فارغة = كل الدول)'), ['operation_id', 'text', 'العملية', { fk: 'operations' }], ['version_id', 'text', 'النسخة الحالية', { fk: 'section_versions' }], ['button', 'text', 'الزر الرئيسي'], ['active', 'bool', 'مفعّل'], ['position', 'int', 'الترتيب']],
  (s) => sectionLayers(s).map(({ cc, x, i, id, version }) => ({ id, section_id: x.id, country_id: cc || null, operation_id: x.op, version_id: version ? version.id : null, button: x.button || (SECTION_OPS[x.op] || {}).button, active: x.active !== false, position: i })));
table('section_looks', 'market', 'مظهر الأقسام الرئيسية والفرعية', 'listings.view', 'sync', [['section_id', 'text', 'القسم الرئيسي', { fk: 'main_sections', soft: true }], country('country_id', 'الدولة (فارغة = كل الدول)'), ['category_id', 'text', 'قسم السوق', { fk: 'categories', soft: true }], ['scope', 'text', 'لمن'], ['bg', 'text', 'اللون'], ['ink', 'text', 'لون الاسم'], ['pick_bg', 'text', 'لون المختار'], ['pick_ink', 'text', 'لون اسم المختار'], ['text_size', 'num', 'حجم الاسم'], ['icon_size', 'num', 'حجم الرمز'], ['radius', 'num', 'الاستدارة'], ['hide_name', 'bool', 'بلا اسم'], ['hide_icon', 'bool', 'بلا رمز']],
  (s) => layersOf(s, 'mainSections').flatMap(({ cc, x, key }) => [['main', x.look], ['strip', x.subLook], ...entries(x.subLooks)]
    .filter(([, l]) => l && Object.keys(l).length)
    .map(([scope, l]) => ({ id: `${key}:${scope}`, section_id: x.id, country_id: cc || null, category_id: x.kind === 'market' && scope !== 'main' && scope !== 'strip' ? scope : null, scope, bg: l.bg, ink: l.ink, pick_bg: l.pickBg, pick_ink: l.pickInk, text_size: l.text, icon_size: l.icon, radius: l.radius, hide_name: l.hideName === true, hide_icon: l.hideIcon === true }))));
table('section_fields', 'market', 'خانات كل نسخة', 'listings.view', 'sync', [['version_id', 'text', 'نسخة القسم', { fk: 'section_versions' }], ['key', 'text', 'الخانة'], ['label', 'text', 'الاسم'], ['type', 'text', 'النوع'], ['required', 'bool', 'إجبارية'], ['position', 'int', 'الترتيب']],
  (s) => entries(s.sectionVersions).flatMap(([id, v]) => arr(v.fields).map((f, i) => ({ id: `${id}:${f.key}`, version_id: id, key: f.key, label: f.label, type: f.type, required: f.required, position: i }))));
table('ad_boards', 'content', 'لوحات الإعلانات', 'ads.boards', 'sync', [['label', 'text', 'الاسم'], country('country_id', 'دولة البيئة'), ['place', 'text', 'المكان'], ['shape', 'text', 'الشكل'], ['width', 'num', 'العرض %'], ['height', 'num', 'الارتفاع'], ['motion', 'text', 'الحركة'], ['seconds', 'num', 'مدة كل إعلان'], ['starts_at', 'time', 'البداية'], ['ends_at', 'time', 'النهاية'], ['active', 'bool', 'مفعّلة'], ['position', 'int', 'الترتيب']],
  (s) => layersOf(s, 'boards').map(({ cc, x, i, key }) => ({ id: key, label: x.label, country_id: cc, place: x.place, shape: x.shape, width: x.width, height: x.height, motion: x.motion, seconds: x.seconds, starts_at: x.from, ends_at: x.to, active: x.active !== false, position: i })));
table('ad_board_slides', 'content', 'إعلانات كل لوحة', 'ads.boards', 'sync', [['board_id', 'text', 'اللوحة', { fk: 'ad_boards' }], ['kind', 'text', 'النوع'], ['media', 'text', 'الملف'], ['title', 'text', 'العنوان'], ['body', 'text', 'النص'], ['link_type', 'text', 'نوع الوجهة'], ['category_id', 'text', 'القسم', { fk: 'categories', soft: true }], ['listing_id', 'text', 'الإعلان', { fk: 'listings', soft: true }], ['link', 'text', 'وجهة أخرى'], ['position', 'int', 'الترتيب']],
  (s) => layersOf(s, 'boards').flatMap(({ x, key }) => arr(x.slides).map((b, i) => ({ id: `${key}:${i}`, board_id: key, kind: b.type, media: b.url, title: b.title, body: b.body, link_type: b.target, category_id: b.target === 'category' ? b.value : '', listing_id: b.target === 'listing' ? b.value : '', link: ['screen', 'url'].includes(b.target) ? b.value : '', position: i }))));
table('ad_board_sections', 'content', 'الأقسام التي تظهر فيها كل لوحة', 'ads.boards', 'sync', [['board_id', 'text', 'اللوحة', { fk: 'ad_boards' }], ['section_id', 'text', 'القسم الرئيسي', { fk: 'main_sections', soft: true }]],
  (s) => layersOf(s, 'boards').flatMap(({ x, key }) => arr(x.sections).map((m) => ({ id: `${key}:${m}`, board_id: key, section_id: m }))));
table('landmarks', 'content', 'معالم الدول', 'ads.boards', 'sync', [['label', 'text', 'المعلم'], country('country_id'), ['city', 'text', 'المدينة'], ['image', 'text', 'الصورة'], ['credit', 'text', 'صاحب الصورة'], ['builtin', 'bool', 'جاهز مع التطبيق'], ['active', 'bool', 'مفعّل']],
  (s) => {
    const saved = arr(((s.control || {}).content || {}).landmarks);
    const off = new Set(saved.filter((x) => x.active === false).map((x) => x.id));
    return [
      ...LANDMARKS.map((x) => ({ id: x.id, label: x.label, country_id: x.country, city: x.place, image: imageOf(x, s.mediaLibrary), credit: x.credit, builtin: true, active: !off.has(x.id) })),
      ...saved.filter((x) => x.label).map((x) => ({ id: x.id, label: x.label, country_id: x.country, city: x.place, image: x.imageUrl, credit: x.credit, builtin: false, active: x.active !== false })),
    ];
  });
table('popups', 'content', 'النوافذ المنبثقة', 'popups.manage', 'sync', [['title', 'text', 'العنوان'], ['body', 'text', 'النص'], ['status', 'text', 'الحالة'], ['audience', 'text', 'الجمهور'], country('country_id'), user('user_id', 'المستخدم المقصود', { soft: true }), ['views', 'int', 'المشاهدات'], ['clicks', 'int', 'الضغطات'], ['dismissed', 'int', 'الإغلاق'], admin('created_by', 'أنشأها'), ['created_at', 'time', 'الإنشاء'], ['updated_at', 'time', 'التعديل']],
  (s, x, stats = s.popupStats || {}) => arr(s.popups).map((p) => {
    const a = p.audience || {};
    const st = stats[p.id] || {};
    return { id: p.id, title: p.title, body: p.body, status: p.status, audience: a.who, country_id: a.country, user_id: a.userId, views: st.views, clicks: st.clicks, dismissed: st.dismiss, created_by: low(p.by), created_at: p.createdAt, updated_at: p.updatedAt };
  }));
table('media_files', 'content', 'مكتبة الصور والملفات', 'storage.view', 'sync', [['name', 'text', 'الاسم'], ['kind', 'text', 'النوع'], ['mime', 'text', 'الصيغة'], ['bytes', 'int', 'الحجم'], ['folder', 'text', 'المجلد'], ['url', 'text', 'الرابط'], admin('uploaded_by', 'رفعها'), ['created_at', 'time', 'الرفع'], ['updated_at', 'time', 'التعديل']],
  (s) => entries(s.mediaLibrary).map(([id, f]) => ({ id, name: f.name, kind: f.kind, mime: f.mime, bytes: f.bytes, folder: f.folder, url: f.url, uploaded_by: low(f.by), created_at: f.createdAt, updated_at: f.updatedAt })));
table('themes', 'content', 'الثيمات', 'themes.manage', 'sync', [['name', 'text', 'الاسم'], ['tagline', 'text', 'الوصف'], ['builtin', 'bool', 'أساسي'], ['enabled', 'bool', 'مفعّل'], ['light', 'json', 'ألوان الفاتح'], ['dark', 'json', 'ألوان الداكن'], ['season', 'json', 'الموسم'], ['theme_group', 'text', 'القسم'], country('country_id'), ['occasion', 'text', 'المناسبة السنوية'], ['occasion_on', 'bool', 'تظهر في موعدها'], ['image', 'text', 'صورة الخلفية'], ['video', 'text', 'فيديو الخلفية'], ['effect', 'text', 'التأثير المتحرك'], ['scene', 'json', 'ضبط الخلفية'], ['style', 'json', 'الشكل والأيقونات']],
  (s) => arr(s.themes).map((t) => ({ id: t.id, name: t.name, tagline: t.tagline, builtin: t.builtin === true, enabled: t.enabled !== false, light: t.light, dark: t.dark, season: t.season, theme_group: t.group, country_id: up(t.country), occasion: t.yearly && t.yearly.when, occasion_on: Boolean(t.yearly && t.yearly.on), image: t.scene && t.scene.image, video: t.scene && t.scene.video, effect: t.scene && t.scene.effect, scene: t.scene, style: t.style })));
table('tones', 'content', 'النغمات المرفوعة', 'sounds.manage', 'sync', [['label', 'text', 'الاسم'], ['url', 'text', 'الملف'], ['created_at', 'time', 'الرفع']],
  (s) => entries((s.sounds || {}).tones).map(([id, t]) => ({ id, label: t.label, url: t.url, created_at: t.createdAt })));
table('releases', 'content', 'إصدارات التطبيق', 'stats.view', 'sync', [['tag', 'text', 'الإصدار'], ['build', 'int', 'رقم البناء'], ['bytes', 'int', 'الحجم'], ['url', 'text', 'رابط التحميل'], ['published_at', 'time', 'النشر']],
  (s) => arr((s.releases || {}).list).map((r) => ({ id: String(r.build), tag: r.tag, build: r.build, bytes: r.size, url: r.apkUrl, published_at: r.publishedAt })));

// ───── الإعدادات ─────
// أعمدة `value`: كل قيمة لا تُعرض إلا لمن يملك صلاحية إعدادها (secretOf، ويطبقها clean في database.js).
const SETTING_DOCS = { appearance: 'التصميم', branding: 'هوية التطبيق', ambience: 'الأجواء', appPermissions: 'أذونات الجهاز', messageControl: 'رسائل التطبيق', appConfig: 'التشغيل', pricingRules: 'الأسعار', content: 'المحتوى', ridePricing: 'أسعار المشاوير', backupPlan: 'النسخ الاحتياطي' };
const TABLED = new Set(['content.categories', 'content.banners', 'ridePricing.vehicles']);
table('settings', 'settings', 'الإعدادات', 'control.export', 'sync', [['label', 'text', 'الإعداد'], ['section', 'text', 'القسم'], ['value', 'json', 'القيمة', { secretOf: 'id' }]], (s, x) => {
  const out = new Map();
  const put = (id, label, section, value) => {
    if (out.has(id) || TABLED.has(id) || value === undefined) return;
    out.set(id, { id, label: label || id, section, value });
  };
  for (const d of x.settings ? x.settings() : []) put(d.id, d.label, d.section, d.value);
  // خيارات الاستوديو الدقيقة: سجل لكل خيار باسمه وقيمته الحالية ولو لم يُغيَّر، فيظهر الخيار الجديد هنا وحده.
  const look = s.appearance || {};
  for (const f of LOOK_FIELDS) {
    const fine = f.key.startsWith('fine.');
    const v = fine ? (look.fine || {})[f.key.slice(5)] ?? f.default : look[f.key];
    put(`appearance.${f.key}`, f.label, 'التصميم', fine ? v ?? null : v);
  }
  for (const [doc, section] of entries(SETTING_DOCS)) for (const [k, v] of entries(s[doc])) if (`${doc}.${k}` !== 'appearance.fine') put(`${doc}.${k}`, '', section, v);
  for (const i of x.screenItems ? x.screenItems() : []) put(`layout.${i.screen}`, i.screen_label, 'ترتيب الشاشات', ((s.control || {}).layouts || {})[i.screen] ?? null);
  for (const [k, v] of entries((s.sounds || {}).events)) put(`sound.${k}`, '', 'أصوات التطبيق', v);
  for (const [k, v] of entries((s.push || {}).config)) put(`push.${k}`, '', 'إشعارات الجوال', v);
  for (const [k, v] of entries((s.ids || {}).settings)) put(`ids.${k}`, '', 'الأرقام المميزة', v);
  return [...out.values()];
});
table('screen_items', 'settings', 'عناصر الشاشات وترتيبها', 'control.export', 'sync', [['setting_id', 'text', 'الشاشة', { fk: 'settings' }], ['label', 'text', 'العنصر'], ['visible', 'bool', 'ظاهر'], ['position', 'int', 'الترتيب']],
  (s, x) => (x.screenItems ? x.screenItems() : []).map(({ screen, screen_label: _, ...i }) => ({ ...i, setting_id: `layout.${screen}` })));
// كل القوائم بخياراتها الحالية: المحفوظة من الإدارة، ومعها الأصلية التي أُزيلت لأن سجلات قديمة تشير إليها.
table('setting_options', 'settings', 'قوائم الاختيار', null, 'sync', [['list', 'text', 'القائمة'], ['label', 'text', 'الخيار'], ['active', 'bool', 'مفعّل'], ['position', 'int', 'الترتيب']],
  (s) => entries(OPTION_LISTS).flatMap(([list, { items }]) => {
    const saved = ((s.control || {}).options || {})[list];
    const now = Array.isArray(saved) ? saved : items;
    const gone = items.filter((o) => !now.some((x) => x.id === o.id)).map((o) => ({ ...o, active: false }));
    return [...now, ...gone].map((o, i) => ({ id: `${list}:${o.id}`, list, label: o.label, active: o.active !== false, position: i }));
  }));
table('app_sections', 'settings', 'أقسام التطبيق', null, 'sync', [['name', 'text', 'الاسم'], ['wallet', 'bool', 'له حركات عملات'], ['by_country', 'bool', 'يُوقف حسب الدولة']],
  () => [...new Set([...Object.keys(walletLib.SECTIONS), ...Object.keys(APP_SECTIONS)])].map((id) => ({ id, name: (APP_SECTIONS[id] || {}).label || walletLib.SECTIONS[id], wallet: Boolean(walletLib.SECTIONS[id]), by_country: Boolean(APP_SECTIONS[id]) })));
table('user_actions', 'settings', 'إجراءات المستخدمين', null, 'sync', [['name', 'text', 'الاسم']], () => ACTIONS.map((a) => ({ id: a.id, name: a.label })));
table('text_overrides', 'settings', 'نصوص وأشكال معدّلة', 'texts.edit', 'sync', [['kind', 'text', 'النوع'], ['value', 'json', 'التعديل']],
  (s) => [['text', 'texts'], ['style', 'styles']].flatMap(([kind, box]) => entries((s.control || {})[box]).map(([id, value]) => ({ id: `${kind}:${id}`, kind, value }))));
table('country_settings', 'settings', 'إعدادات خاصة بالدول', 'countries.visibility', 'sync', [country('country_id', 'الدولة'), ['kind', 'text', 'النوع'], ['setting_id', 'text', 'الإعداد', { fk: 'settings', soft: true }], ['key', 'text', 'المفتاح'], ['value', 'json', 'القيمة', { secretOf: 'key' }]],
  (s, x) => entries(s.countryControl).flatMap(([cc, layer]) => ['values', 'texts', 'styles', 'layouts', 'options', 'content', 'pages'].flatMap((kind) => entries((layer || {})[kind]).map(([key, value]) => ({ id: `${cc}:${kind}:${key}`, country_id: cc, kind, setting_id: kind === 'values' ? (x.settingId ? x.settingId(key) : key) : kind === 'layouts' ? `layout.${key}` : null, key, value })))));
table('setting_changes', 'settings', 'سجل تغييرات الإعدادات', 'control.history', 'sync', [['setting_id', 'text', 'الإعداد', { fk: 'settings', soft: true }], ['label', 'text', 'الاسم'], ['key', 'text', 'المفتاح'], ['old_value', 'json', 'قبل', { secretOf: 'key' }], ['new_value', 'json', 'بعد', { secretOf: 'key' }], country('country_id', 'الدولة (فارغة = كل الدول)'), ['source', 'text', 'المصدر'], ['note', 'text', 'ملاحظة'], admin('admin_id', 'غيّره'), ['at', 'time', 'الوقت']],
  (s, x) => arr((s.control || {}).history).flatMap((h) => arr(h.changes).map((c, i) => ({ id: `${h.id}:${i}`, setting_id: (x.settingId ? x.settingId(c.key) : c.key).replace(/^layout:/, 'layout.'), key: c.key, label: c.label, old_value: c.from, new_value: c.to, country_id: h.country || null, source: h.source, note: h.note, admin_id: low(h.by), at: h.at }))));
table('setting_schedules', 'settings', 'تغييرات مجدولة', 'control.schedule', 'sync', [['label', 'text', 'الإعدادات'], ['status', 'text', 'الحالة'], ['note', 'text', 'ملاحظة'], admin('admin_id', 'جدولها'), ['at', 'time', 'التنفيذ'], ['revert_at', 'time', 'التراجع'], ['created_at', 'time', 'الإنشاء']],
  (s) => arr((s.control || {}).scheduled).map((t) => ({ id: t.id, label: arr(t.changes).map((c) => c.label || c.key).join('، '), status: t.status, note: t.note, admin_id: low(t.by), at: t.at, revert_at: t.revertAt, created_at: t.createdAt })));

// ───── المراقبة والإحصاءات ─────
table('abuse_reports', 'monitor', 'مخالفات السب والإساءة', 'monitor.abuse', 'sync', [user('user_id', 'المستخدم'), ['place', 'text', 'المكان'], ['action', 'text', 'الإجراء'], ['words', 'text', 'الكلمات'], ['excerpt', 'text', 'المقتطف'], ['status', 'text', 'الحالة'], admin('closed_by', 'أغلقها'), ['at', 'time', 'الوقت']],
  (s) => arr((s.monitor || {}).abuse).map((a) => ({ id: a.id, user_id: a.userId, place: a.place, action: a.action, words: arr(a.words).join('، '), excerpt: a.excerpt, status: a.status, closed_by: low(a.by), at: a.at })));
table('security_events', 'monitor', 'محاولات الاختراق', 'monitor.security', 'sync', [['kind', 'text', 'النوع'], ['ip', 'text', 'الشبكة'], ['who', 'text', 'الحساب المستهدف'], admin('admin_id', 'حساب الإدارة'), ['count', 'int', 'المرات'], ['path', 'text', 'المسار'], ['agent', 'text', 'البرنامج'], ['first_at', 'time', 'أول مرة'], ['at', 'time', 'آخر مرة']],
  (s) => arr((s.monitor || {}).events).map((e) => ({ id: e.id, kind: e.kind, ip: e.ip, who: e.who, admin_id: low(e.who), count: e.count, path: e.path, agent: e.agent, first_at: e.firstAt, at: e.lastAt })));
table('blocked_networks', 'monitor', 'الشبكات المحظورة', 'monitor.block', 'sync', [['ip', 'text', 'الشبكة'], ['reason', 'text', 'السبب'], ['hits', 'int', 'المحاولات بعد الحظر'], admin('admin_id', 'حظرها'), ['at', 'time', 'الحظر'], ['until', 'time', 'حتى']],
  (s) => entries((s.monitor || {}).blocks).map(([ip, b]) => ({ id: ip, ip, reason: b.reason, hits: b.hits, admin_id: low(b.by), at: b.at, until: b.until })));
table('app_errors', 'monitor', 'الأخطاء البرمجية', 'monitor.errors', 'sync', [['source', 'text', 'المصدر'], ['message', 'text', 'الرسالة'], ['place', 'text', 'المكان'], ['count', 'int', 'المرات'], ['release_id', 'text', 'الإصدار', { fk: 'releases', soft: true }], ['first_at', 'time', 'أول مرة'], ['at', 'time', 'آخر مرة']],
  (s) => arr((s.monitor || {}).errors).map((e) => ({ id: e.id, source: e.source, message: e.message, place: e.where, count: e.count, release_id: e.build, first_at: e.firstAt, at: e.lastAt })));
table('server_starts', 'monitor', 'مرات تشغيل الخادم', 'monitor.performance', 'sync', [['at', 'time', 'الوقت']], (s) => arr((s.monitor || {}).boots).map((at) => ({ id: String(at), at })));
table('daily_stats', 'monitor', 'الإحصاءات اليومية', 'stats.view', 'sync', [['at', 'time', 'اليوم'], ['opens', 'int', 'مرات الفتح'], ['installs', 'int', 'التثبيت']],
  (s) => entries(s.dailyStats).map(([day, d]) => ({ id: day, at: day, opens: d.opens, installs: d.installs })));

/** أقسام في التخزين لا تدخل الجداول، وسبب كل منها. قسم جديد إما جدول أو سطر هنا، ويتأكد من ذلك الاختبار. */
const NOT_TABLED = {
  integrations: 'مفاتيح الربط السرية',
  phoneIndex: 'فهرس داخلي مكرر من أرقام المستخدمين',
  supportSeq: 'عدّاد أرقام التذاكر',
  backupState: 'وقت آخر نسخة احتياطية ونتيجتها',
  database: 'تعريف الجداول والروابط الخاصة نفسها',
};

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

module.exports = { GROUPS, TABLES, NOT_TABLED, TYPE_LABELS, TYPE_SQL, cast, entryId, auditId, hash };
