'use strict';

// الإدارة: حسابات المسؤولين بصلاحيات ديناميكية، والتحكم الكامل بالتطبيق
// (الإعدادات، المحتوى، المظهر، الإشعارات، المستخدمين، العملات، الطلبات).
// وأيضاً واجهات المستخدم لطلبات الشراء والشحن والمحفظة والإشعارات.

const crypto = require('crypto');
const rateLimit = require('express-rate-limit');

const ADMIN_TOKEN_TTL_MS = 12 * 60 * 60 * 1000;
const LOGIN_LOCK_AFTER = 5;
const LOGIN_LOCK_MS = 15 * 60 * 1000;
const MIN_PASSWORD_LENGTH = 6;

const PERMISSIONS = {
  'dashboard.view': 'عرض لوحة الإحصائيات',
  'users.view': 'عرض المستخدمين',
  'users.ban': 'حظر وفك حظر المستخدمين',
  'coins.grant': 'منح وخصم العملات',
  'payments.view': 'عرض المدفوعات',
  'requests.view': 'عرض طلبات الشراء والشحن',
  'requests.manage': 'إدارة حالات الطلبات والسائقين',
  'settings.edit': 'إعدادات التطبيق والأسعار والباقات',
  'content.edit': 'المحتوى: الأقسام والبنرات ومعلومات الدعم',
  'appearance.edit': 'المظهر: الثيم والخلفية والشفافية',
  'notifications.send': 'إرسال الإشعارات',
  'admins.manage': 'إدارة حسابات المسؤولين وصلاحياتهم',
  'audit.view': 'عرض سجل العمليات',
  'listings.manage': 'إدارة الإعلانات والمزادات (إخفاء وتمييز)',
  'kyc.review': 'مراجعة توثيق الهوية',
  'stats.view': 'إحصائيات التثبيت والفتح والمتصلين',
  'support.chat': 'الرد على دردشات الدعم الفني',
  'chats.monitor': 'مراقبة دردشات المستخدمين (بدون علم الأطراف)',
  'badges.manage': 'الشارات والمستويات والأوسمة',
  'reports.manage': 'مراجعة البلاغات والشكاوى',
  'store.manage': 'متجر تزيين البروفايل وأسعاره',
  'partners.manage': 'الجهات والسائقين: مراجعة المستندات والقبول',
  // صلاحيات أدق:
  'users.phone': 'رؤية أرقام جوالات المستخدمين كاملة',
  'users.names': 'اعتماد أو رفض طلبات تغيير الأسماء',
  'coins.deduct': 'خصم العملات من المستخدمين',
  'listings.feature': 'تمييز الإعلانات مجاناً',
  'comments.moderate': 'مراجعة التعليقات وإخفاؤها وحذفها',
  'geo.edit': 'تعديل المناطق والمدن والأحياء',
  'jobs.manage': 'إدارة قسم الوظائف (إخفاء وتمييز وحذف)',
  'listings.edit': 'تعديل أي إعلان وتحويله لمزاد أو إلغاء مزاده',
  'maps.manage': 'إعدادات الخرائط ومزوّدها',
  'messages.edit': 'رسائل التطبيق القصيرة: نصوصها وإيقافها وطريقة ظهورها',
  // صلاحيات دقيقة جديدة (كل قسم بصلاحيته، بلا تكرار):
  'users.edit': 'تعديل بيانات المستخدمين: الاسم والدولة والجنس والنبذة والصور',
  'users.phoneEdit': 'تغيير رقم جوال المستخدم (حساس)',
  'users.location': 'المواقع المباشرة للمستخدمين والسائقين',
  'ids.manage': 'الأرقام المميزة (ID) وأسعارها',
  'features.toggle': 'تشغيل وإيقاف خصائص التطبيق',
  'versions.manage': 'التثبيت والإصدارات وبيانات التحديث (حساس)',
  'branding.manage': 'هوية التطبيق: الاسم والأيقونة',
  'ambience.manage': 'الخلفيات الحية: الموسيقى والفيديو والتأثيرات',
  'appPermissions.manage': 'أذونات الجهاز: متى وكيف يطلبها التطبيق',
  'popups.manage': 'الإشعارات المنبثقة: إنشاؤها وشكلها ونغمتها وجمهورها',
  'texts.edit': 'النصوص وإظهار وإخفاء عناصر التطبيق',
  'storage.view': 'المخازن: عرض الصور والملفات',
  'storage.manage': 'المخازن: رفع وتعديل وحذف الملفات',
  'keys.view': 'المفاتيح والربط: عرض الحالة فقط (بدون القيم)',
  'keys.manage': 'المفاتيح والربط: إضافة وتعديل وحذف المفاتيح (حساس)',
};

// مجموعات الصلاحيات (نفس ترتيب أقسام تطبيق الإدارة، وكل صلاحية في مجموعة واحدة فقط).
const PERMISSION_GROUPS = {
  'نظرة عامة': ['dashboard.view', 'stats.view'],
  'المستخدمون والحسابات': ['users.view', 'users.edit', 'users.phone', 'users.phoneEdit', 'users.ban', 'users.names', 'kyc.review', 'partners.manage', 'badges.manage'],
  'السوق والإعلانات': ['listings.manage', 'listings.feature', 'listings.edit', 'comments.moderate', 'jobs.manage'],
  'المشاوير والطلبات': ['requests.view', 'requests.manage', 'users.location'],
  'الدعم والمراقبة': ['support.chat', 'reports.manage', 'chats.monitor'],
  'المال والمتاجر': ['payments.view', 'coins.grant', 'coins.deduct', 'store.manage', 'ids.manage'],
  'الإشعارات والرسائل': ['notifications.send', 'popups.manage', 'messages.edit'],
  'التحكم بالتطبيق': ['features.toggle', 'settings.edit', 'maps.manage', 'appPermissions.manage', 'ambience.manage', 'branding.manage', 'versions.manage'],
  'المحتوى والتصميم': ['appearance.edit', 'content.edit', 'texts.edit', 'geo.edit'],
  'المخازن': ['storage.view', 'storage.manage'],
  'الأمان والصلاحيات': ['admins.manage', 'keys.view', 'keys.manage', 'audit.view'],
};
// صلاحيات حساسة: تظهر بعلامة حمراء في محرر الصلاحيات، وأغلب عملياتها تطلب تأكيد كلمة المرور.
const SENSITIVE_PERMISSIONS = ['admins.manage', 'keys.manage', 'keys.view', 'users.phoneEdit', 'users.phone', 'chats.monitor', 'coins.grant', 'coins.deduct', 'versions.manage', 'storage.manage', 'users.ban'];

// صلاحيات جديدة تُمنح ضمنياً لمن كان يملك الصلاحية الأوسع قبل تقسيمها
// (حتى لا يفقد أي مشرف حالي قدرته)، إلى أن تُعدَّل صلاحياته من جديد.
const LEGACY_IMPLIES = {
  'users.view': ['users.phone'],
  'users.ban': ['users.names'],
  'coins.grant': ['coins.deduct'],
  'listings.manage': ['listings.feature', 'comments.moderate'],
  'reports.manage': ['comments.moderate'],
  'content.edit': ['geo.edit'],
};
// تقسيم الإصدار 3: أقسام كانت تتشارك صلاحية واحدة صار لكل منها صلاحيته؛ من يملك القديمة يحتفظ بقدرته.
const SPLIT_V3 = {
  'users.view': ['users.location'],
  'settings.edit': ['features.toggle', 'versions.manage', 'ambience.manage', 'appPermissions.manage', 'branding.manage', 'keys.view'],
  'content.edit': ['texts.edit', 'storage.view'],
  'appearance.edit': ['storage.view'],
  'store.manage': ['ids.manage'],
  'messages.edit': ['popups.manage'],
};
function withLegacy(perms, version) {
  const list = Array.isArray(perms) ? perms : [];
  const v = Number(version) || 0;
  const out = new Set(list);
  if (v < 2) for (const p of list) for (const extra of LEGACY_IMPLIES[p] || []) out.add(extra);
  if (v < 3) for (const p of [...out]) for (const extra of SPLIT_V3[p] || []) out.add(extra);
  return [...out].filter((p) => PERMISSIONS[p]);
}
const ALL_PERMISSIONS = Object.keys(PERMISSIONS);

// بوابة المشرفين داخل تطبيق المستخدمين: صلاحيات الإشراف فقط.
// الإدارة العليا (المالك ومن يدير المسؤولين) تدخل من تطبيق الإدارة المنفصل فقط.
// كل الصلاحيات قابلة للمنح والاستخدام من تطبيق المستخدمين، والحساسة منها تتطلب تأكيد كلمة المرور.
const STAFF_PORTAL_BLOCKED = [];
const isTopAdmin = (a) => a && (a.role === 'owner' || (Array.isArray(a.permissions) && a.permissions.includes('admins.manage')));
// صلاحيات يمكن منحها لمستخدم عادي تمت ترقيته لمشرف.
// كل صلاحية في تطبيق الإدارة يمكن منحها لمشرف في تطبيق المستخدمين.
const MODERATOR_GRANTABLE = () => ALL_PERMISSIONS;
/** الصلاحيات الفعلية: المالك كل شيء، الأدوار الجاهزة من قالبها، والمخصص كما حُدد. */
function effectivePermissions(a) {
  if (!a) return [];
  if (a.role === 'owner') return ALL_PERMISSIONS;
  if (a.role && a.role !== 'custom' && ROLE_TEMPLATES[a.role]) return ROLE_TEMPLATES[a.role].permissions;
  return withLegacy(a.permissions, a.permsVersion);
}
const staffPermissions = (a) => effectivePermissions(a).filter((p) => !STAFF_PORTAL_BLOCKED.includes(p));

const ROLE_TEMPLATES = {
  owner: { label: 'المالك', permissions: ALL_PERMISSIONS },
  manager: { label: 'مدير', permissions: ALL_PERMISSIONS.filter((p) => p !== 'admins.manage') },
  support: {
    label: 'دعم فني',
    permissions: [
      'dashboard.view',
      'users.view',
      'requests.view',
      'requests.manage',
      'notifications.send',
      'listings.manage',
      'kyc.review',
      'support.chat',
      'chats.monitor',
      'reports.manage',
      'users.phone',
      'users.names',
      'comments.moderate',
      'jobs.manage',
    ],
  },
  finance: {
    label: 'مالية',
    permissions: ['dashboard.view', 'users.view', 'users.phone', 'payments.view', 'coins.grant', 'coins.deduct'],
  },
  content: {
    label: 'محتوى وتسويق',
    permissions: [
      'dashboard.view',
      'content.edit',
      'appearance.edit',
      'geo.edit',
      'notifications.send',
      'listings.manage',
      'listings.feature',
      'comments.moderate',
    ],
  },
  custom: { label: 'مخصص', permissions: [] },
};

const PURCHASE_STATUSES = ['pending', 'accepted', 'rejected', 'cancelled'];
const SHIPPING_STATUSES = ['pending', 'assigned', 'onTheWay', 'delivered', 'cancelled'];
const {
  RIDE_VEHICLES,
  quote: rideQuote,
  recordCommission,
  RIDE_SERVICES,
  SERVICE_VEHICLES,
  sanitizeParcel,
  newHandoverCode,
} = require('./ride_pricing');
const appearanceSchema = require('./appearance_schema');
const VEHICLES = RIDE_VEHICLES;
const SCHEDULES = ['now', 'today', 'tomorrow'];

const DEFAULT_APP_CONFIG = {
  enableAuctions: true,
  enableRentals: true,
  enablePayPal: true,
  enableShipping: true,
  enableLiveTracking: true,
  notificationSound: true,
  listingsPaid: true,
  // التطبيق يأخذ عمولة على المشوار فقط (نسبة من التسعير)، ورسوم القبول بالعملات اختيارية.
  driverAcceptFeeCoins: 0,
  driverRadiusKm: 30,
  partnerListingCostCoins: 10,
  // ترقية الحساب إلى حساب أعمال (سائق، معرض...) مقابل قطع ذهبية (0 = مجانية).
  partnerUpgradeCostCoins: 0,
  requireKycToBid: false,
  maintenanceMode: false,
  maintenanceMessage: '',
  announcement: '',
  welcomeBonusCoins: 50,
  // قواعد وسائط الإعلان (تتحكم بها الإدارة)
  minPhotos: 4,
  maxPhotos: 10,
  videoMode: 'required', // required | optional | off
  maxVideoMB: 25,
  maxVideoSeconds: 60,
  // الدخول والتوثيق
  passwordLogin: true,
  kycEnabled: true,
  kycDocumentPhoto: 'required', // required | optional | off
  kycSelfieVideo: 'optional', // required | optional | off
  // تشغيل وإيقاف الخصائص في تطبيق المستخدمين.
  enableJobs: true,
  enableRides: true,
  enableParcels: true,
  enablePokes: true,
  enableDirectChats: true,
  enableFriendRequests: true,
  enableIdStore: true,
  enableCosmeticStore: true,
  enableComments: true,
  enableReactions: true,
  // صفحة الدفع تفتح مباشرة على إدخال البطاقة بدل تسجيل الدخول لـ PayPal.
  paypalCardFirst: true,
  // خرائط Google عند ضبط مفتاحها (وإيقافها يعيد OpenStreetMap المجانية).
  mapsUseGoogle: true,
  // مزوّد الخرائط: auto (Google ثم TomTom ثم المجانية) | google | tomtom | osm.
  mapsProvider: 'auto',
  // قسم الوظائف: البحث عن موظفين (السير الذاتية العامة).
  enableCandidates: true,
  maxCvsPerUser: 5,
  jobPostCostCoins: 0,
  jobExpiryDays: 30,
  maxJobsPerUser: 20,
  rideSearchTimeoutSec: 180,
  // الإصدارات والتحديثات: رقم البناء الأحدث والأقل المسموح، ورابط التحديث ورسالته.
  latestBuild: 0,
  minBuild: 0,
  updateUrl: '',
  updateMessage: '',
  updateTitle: '',
  releaseNotes: '',
  latestVersionName: '',
};

const VIDEO_MODES = ['required', 'optional', 'off'];

const DEFAULT_APPEARANCE = {
  defaultPreset: 'emerald',
  defaultMode: 'light',
  allowUserThemeChange: true,
  backgroundStyle: 'gradient',
  backgroundImageUrl: '',
  glassOpacity: 0.72,
  blurSigma: 14,
  // هوية التطبيق داخل تطبيق المستخدمين.
  appName: 'حراج السعودية',
  tagline: 'بيع واشترِ بثقة',
  logoUrl: '',
  loginImageUrl: '',
  primaryColor: '',
  accentColor: '',
  buttonStyle: 'filled',
  buttonRadius: 14,
  cardRadius: 18,
  fontScale: 1,
  // الخطوط والنصوص (القيم الافتراضية = شكل التطبيق الحالي).
  fontFamily: 'Tajawal',
  headingFontFamily: '',
  fontWeightBoost: 'normal',
  text: {
    pageTitleSize: 18, pageTitleWeight: '800',
    headlineSize: 24, headlineWeight: '',
    titleSize: 16, titleWeight: '',
    bodySize: 14, bodyWeight: '',
    smallSize: 12, smallWeight: '',
    buttonSize: 15, buttonWeight: '700',
    inputSize: 16, inputWeight: '',
    tabSize: 14, tabWeight: '800',
    navSize: 12, navWeight: '',
    chipSize: 14, chipWeight: '',
    listTileSize: 16, listTileWeight: '',
  },
  // أحجام المربعات والحركة.
  boxDensity: 'standard',
  buttonHeight: 48,
  inputPadding: 14,
  listTilePadding: 16,
  cardMargin: 4,
  dialogRadius: 24,
  sheetRadius: 24,
  boxMotion: 'press',
  navHideOnScroll: false,
  // أبعاد التصميم: كلها قابلة للتغيير من تطبيق الإدارة بدون برمجة.
  navBarHeight: 60,
  navIconSize: 22,
  navColorful: true,
  addButtonSize: 62,
  profileCoverHeight: 240,
  profileAvatarRadius: 52,
  profileStatsScale: 0.9,
  profileTileStyle: 'color',
  profileTileAspect: 1.6,
  profileTileColumns: 3,
  profileTileImages: {},
  categoryIconSize: 74,
  bannerHeight: 180,
  // تخطيط الرئيسية: الجزء العلوي ثابت حتى الأقسام، والمسافات والأحجام من استوديو التصميم.
  homePinnedTop: true,
  homeGap: 10,
  homeSideMargin: 12,
  topBarHeight: 66,
  homeSearchPadding: 14,
  homeSearchRadius: 26,
  bannerRadius: 22,
  bannerOpacity: 1,
  categorySpacing: 2,
  categoryPanelPadding: 8,
  categoryPanelRadius: 22,
  // بطاقات الإعلانات المنشورة.
  listingImageHeight: 200,
  listingCardRadius: 20,
  listingCardSpacing: 14,
  listingTitleSize: 15.5,
  listingShowSeller: true,
  listingShowStats: true,
  listingShowDistance: true,
  // شاشة الدخول: الخطوط والأحجام والألوان والأشكال.
  loginFieldFontSize: 15.5,
  loginLabelFontSize: 13.5,
  loginFontWeight: 'bold',
  loginFieldTextColor: '#0F172A',
  loginLabelColor: '',
  loginFieldRadius: 14,
  loginFieldHeight: 12,
  loginButtonHeight: 46,
  loginButtonColor: '',
  loginCardOpacity: 0.2,
  loginCardBorderColor: '',
  loginTabsWidth: 300,
  // خلفيات العناصر (لون أو تدرج أو صورة) وألوان دقيقة لكل عنصر — من استوديو التصميم.
  surfaces: {},
  colorOverrides: {},
};
// حدود كل خانة تصميم موجودة في appearance_schema.js (استوديو التصميم).
// صور مرفوعة على السيرفر نفسه (وليست روابط خارجية).
const MEDIA_URL = /^https:\/\/[^/\s]+\/api\/media\/[a-f0-9]{32}$/;

const DEFAULT_CONTENT = {
  categories: [
    { id: 'furniture', name: 'أثاث', icon: 'chair', active: true, order: 1 },
    { id: 'rentals', name: 'شقق وغرف', icon: 'apartment', active: true, order: 2 },
    { id: 'cars', name: 'سيارات', icon: 'car', active: true, order: 3 },
    { id: 'phones', name: 'هواتف', icon: 'phone', active: true, order: 4 },
    { id: 'auctions', name: 'مزاد', icon: 'gavel', active: true, order: 5 },
  ],
  homeBanner: {
    active: true,
    badge: 'عروض مميزة اليوم',
    title: 'اكتشف أفضل الصفقات والمزادات الموثوقة في الرياض وجدة والقصيم',
    imageUrl: '',
  },
  banners: [],
  bannerIntervalSec: 5,
  categoryIconShape: 'rounded',
  loginBackgroundUrl: '',
  supportPhone: '',
  supportWhatsapp: '',
  termsUrl: '',
};

// نصوص وأقسام واجهة تطبيق المستخدمين قابلة للتعديل من الإدارة بدون برمجة.
const UI_TEXTS = {
  'nav.home': { label: 'شريط التنقل: الرئيسية', def: 'الرئيسية' },
  'nav.auctions': { label: 'شريط التنقل: المزاد', def: 'المزاد' },
  'nav.add': { label: 'شريط التنقل: أضف إعلان', def: 'أضف إعلان' },
  'nav.chats': { label: 'شريط التنقل: الرسائل', def: 'الرسائل' },
  'nav.profile': { label: 'شريط التنقل: حسابي', def: 'حسابي' },
  'home.partnersCta': { label: 'الرئيسية: نص شريط الانضمام كشريك', def: 'انضم كشريك: سائق · تاجر · معرض · مكتب عقار · فندق' },
  'home.subtitle': { label: 'الرئيسية: السطر تحت اسم التطبيق', def: 'تصفح أحدث العروض في جميع مناطق المملكة' },
  'home.searchHint': { label: 'الرئيسية: نص خانة البحث', def: 'ابحث عن سيارة، شقة، جوال...' },
  'home.listingsTitle': { label: 'الرئيسية: عنوان قائمة الإعلانات', def: 'الإعلانات المتاحة' },
  'login.guest': { label: 'الدخول: زر التصفح كزائر', def: 'تصفح كزائر بدون تسجيل' },
  'chat.placeholder': { label: 'الدردشة: نص خانة الكتابة', def: 'اكتب رسالة...' },
  'support.welcome': { label: 'الدعم: رسالة الترحيب', def: 'كيف نقدر نساعدك؟' },
  'home.rideCategory': { label: 'الرئيسية: اسم قسم المشاوير', def: 'مشاوير' },
  'home.jobsCategory': { label: 'الرئيسية: اسم قسم الوظائف', def: 'وظائف' },
  'ride.whereTo': { label: 'المشاوير: عنوان اختيار الوجهة', def: 'إلى أين تريد الذهاب؟' },
  'ride.searching': { label: 'المشاوير: نص البحث عن كابتن', def: 'نبحث لك عن كابتن' },
  'jobs.empty': { label: 'الوظائف: نص عدم وجود نتائج', def: 'لا توجد وظائف مطابقة حالياً' },
  'jobs.seekersEmpty': { label: 'الوظائف: نص عدم وجود باحثين عن عمل', def: 'لا توجد إعلانات باحثين عن عمل حالياً' },
  'profile.qrHint': { label: 'الحساب: نص بطاقة رمز QR', def: 'امسح الرمز لفتح الملف الشخصي' },
};
const UI_SECTIONS = {
  'home.banner': 'الرئيسية: البنر والإعلانات المتحركة',
  'home.categories': 'الرئيسية: أيقونات الأقسام',
  'home.partners': 'الرئيسية: شريط «انضم كشريك» (سائق، تاجر، معرض...)',
  'login.guest': 'الدخول: زر التصفح كزائر',
  'chat.media': 'الدردشة: إرسال الصور والفيديو',
  'chat.voice': 'الدردشة: الرسائل الصوتية',
  'chat.location': 'الدردشة: مشاركة الموقع',
  'profile.support': 'الحساب: الدعم الفني',
  'profile.coins': 'الحساب: متجر العملات',
  'home.rideRequest': 'الرئيسية: قسم مشاوير (توصيل مشوار وتوصيل طرد)',
  'profile.id': 'الحساب: رقم المعرّف (ID) تحت الاسم',
  'home.jobs': 'الرئيسية: قسم الوظائف',
  'profile.qr': 'الحساب: رمز QR والمسح ومشاركة الملف',
  'profile.resetEffects': 'الحساب: زر مسح التأثيرات',
  'listing.share': 'الإعلان: زر المشاركة',
  'listing.menu': 'الإعلان: زر النقاط الثلاث على البطاقة (الخيارات)',
  'listing.featureAction': 'الإعلان: خيار «تمييز الإعلان» لصاحبه',
  'listing.bumpAction': 'الإعلان: خيار «رفع لأعلى القائمة» لصاحبه',
  'jobs.seekers': 'الوظائف: تبويب «باحثون عن عمل» وإعلاناتهم',
  'jobs.promote': 'الوظائف: تمييز ورفع إعلانات الوظائف بالعملات',
  'jobs.candidates': 'الوظائف: تبويب «ابحث عن موظف» (المرشحون)',
  'jobs.cvs': 'الوظائف: السير الذاتية المحفوظة',
  'maps.search': 'الخرائط: البحث عن مكان',
  'maps.satellite': 'الخرائط: زر القمر الصناعي',
};

const ICONS = ['chair', 'apartment', 'car', 'phone', 'gavel', 'label', 'home', 'pets', 'sports', 'computer', 'tools', 'fashion', 'baby', 'game', 'camera', 'gift'];

// أحداث داخلية بين الوحدات (مثل: طلب شحن جديد ← تنبيه السائقين القريبين).
const events = new (require('events').EventEmitter)();

function str(value, max = 200) {
  return String(value === undefined || value === null ? '' : value)
    .replace(/[\u0000-\u001f\u007f]/g, ' ')
    .trim()
    .slice(0, max);
}

function num(value, min, max) {
  const n = Number(value);
  if (!Number.isFinite(n) || n < min || n > max) return null;
  return n;
}

function httpsUrl(value) {
  const v = str(value, 500);
  if (!v) return '';
  try {
    const u = new URL(v);
    return u.protocol === 'https:' ? u.toString() : null;
  } catch (_) {
    return null;
  }
}

function geo(value) {
  if (!value || typeof value !== 'object') return null;
  const lat = num(value.lat, -90, 90);
  const lng = num(value.lng, -180, 180);
  if (lat === null || lng === null) return null;
  const out = { lat, lng };
  const acc = num(value.acc, 0, 100000);
  if (acc !== null) out.acc = acc;
  for (const k of ['district', 'city', 'region', 'country']) {
    if (value[k]) out[k] = str(value[k], 80);
  }
  if (value.at && !Number.isNaN(Date.parse(value.at))) out.at = new Date(value.at).toISOString();
  return out;
}

function sha(value) {
  return crypto.createHash('sha256').update(String(value || ''), 'utf8').digest();
}

function hashPassword(password, salt = crypto.randomBytes(16).toString('hex')) {
  const hash = crypto.scryptSync(String(password), salt, 64).toString('hex');
  return { salt, hash };
}

function checkPassword(password, admin) {
  if (!admin || !admin.salt || !admin.hash) return false;
  const { hash } = hashPassword(password, admin.salt);
  return crypto.timingSafeEqual(Buffer.from(hash, 'hex'), Buffer.from(admin.hash, 'hex'));
}

/** بيانات المستخدم بدون أي أسرار (بصمة كلمة المرور). */
function publicUserRecord(u) {
  if (!u) return u;
  const { pw, ...rest } = u;
  return { ...rest, hasPassword: Boolean(pw && pw.hash) };
}

/** يخفي منتصف رقم الجوال لمن لا يملك صلاحية رؤية الأرقام: +9665••••876 */
function maskPhone(phone) {
  const p = String(phone || '');
  if (p.length < 8) return p ? '••••' : '';
  return p.slice(0, 5) + '•'.repeat(Math.max(3, p.length - 8)) + p.slice(-3);
}

/** مرجع حيّ لقسم من المخزن: يبقى صحيحاً بعد تحميل البيانات من قاعدة البيانات (يُستبدل الكائن عند التحميل). */
function liveSection(store, key) {
  return new Proxy(
    {},
    {
      get: (_, k) => store[key][k],
      set: (_, k, v) => {
        store[key][k] = v;
        return true;
      },
      has: (_, k) => k in store[key],
      deleteProperty: (_, k) => delete store[key][k],
    },
  );
}

/// رقم الجوال كاملاً لمن يملك صلاحية «رؤية أرقام الجوالات»، ومُقنَّعاً لغيره.
function phoneFor(admin, phone) {
  const ok = admin && (admin.role === 'owner' || (Array.isArray(admin.permissions) && admin.permissions.includes('users.phone')));
  return ok ? String(phone || '') : maskPhone(phone);
}

function cleanPermissions(list) {
  if (!Array.isArray(list)) return [];
  return [...new Set(list.filter((p) => ALL_PERMISSIONS.includes(p)))];
}

function publicAdmin(a) {
  return {
    username: a.username,
    name: a.name || a.username,
    avatarUrl: a.avatarUrl || '',
    role: a.role,
    roleLabel: a.roleLabel || (ROLE_TEMPLATES[a.role] || ROLE_TEMPLATES.custom).label,
    // جلسات المشرفين تحمل صلاحياتها المفلترة مسبقاً.
    permissions: a.staffPortal || a.staffUser ? a.permissions : effectivePermissions(a),
    active: a.active !== false,
    createdAt: a.createdAt,
    createdBy: a.createdBy || '',
    lastLoginAt: a.lastLoginAt || null,
    passwordChangedAt: a.passwordChangedAt || null,
  };
}

function registerAdminAndRequestRoutes(app, deps) {
  const { store, saveStore, signToken, verifyToken, requireAppKey, isConfigured, smsProvider, paypalMode, keys } = deps;

  store.appConfig = { ...DEFAULT_APP_CONFIG, ...(store.appConfig || {}) };
  store.appearance = { ...DEFAULT_APPEARANCE, ...(store.appearance || {}) };
  store.content = { ...DEFAULT_CONTENT, ...(store.content || {}) };
  store.purchaseRequests = store.purchaseRequests || {};
  store.shippingRequests = store.shippingRequests || {};
  store.auditLog = Array.isArray(store.auditLog) ? store.auditLog : [];
  store.notifications = Array.isArray(store.notifications) ? store.notifications : [];
  store.admins = store.admins && typeof store.admins === 'object' ? store.admins : {};

  // إنشاء حساب المالك الأول من متغيرات البيئة (مرة واحدة فقط).
  function bootstrapOwner() {
    if (Object.keys(store.admins).length > 0) return;
    const username = str(process.env.ADMIN_USERNAME, 32);
    const password = String(process.env.ADMIN_PASSWORD || '');
    if (!username || !password) return;
    const { salt, hash } = hashPassword(password);
    store.admins[username.toLowerCase()] = {
      username,
      salt,
      hash,
      role: 'owner',
      permissions: ALL_PERMISSIONS,
      active: true,
      tokenVersion: 1,
      createdAt: new Date().toISOString(),
      createdBy: 'system',
    };
    saveStore(store);
  }
  bootstrapOwner();

  const startedAt = Date.now();
  const loginFailures = new Map();

  function audit(req, action, details) {
    store.auditLog.push({
      at: new Date().toISOString(),
      action,
      by: (req.admin && req.admin.username) || 'system',
      ip: req.ip,
      details,
    });
    if (store.auditLog.length > 3000) store.auditLog.splice(0, store.auditLog.length - 3000);
  }

  function notify({ title, body, audience = 'all', kind = 'admin', ref = null, by = 'system', imageUrl = '' }) {
    store.notifications.push({
      id: 'n' + crypto.randomBytes(8).toString('hex'),
      title: str(title, 120),
      body: str(body, 500),
      audience,
      kind,
      ref,
      by,
      imageUrl: /^https:\/\//.test(String(imageUrl || '')) ? String(imageUrl).slice(0, 300) : '',
      createdAt: new Date().toISOString(),
    });
    if (store.notifications.length > 5000) store.notifications.splice(0, store.notifications.length - 5000);
  }

  function bearer(req) {
    const header = String(req.headers.authorization || '');
    return header.startsWith('Bearer ') ? header.slice(7).trim() : '';
  }

  function issueAdminToken(admin, staffPortal = false) {
    const expiresAt = Date.now() + ADMIN_TOKEN_TTL_MS;
    return {
      token: signToken({
        role: 'admin',
        username: admin.username,
        tv: admin.tokenVersion || 1,
        ...(staffPortal ? { sp: 1 } : {}),
        iat: Date.now(),
        exp: expiresAt,
      }),
      expiresAt: new Date(expiresAt).toISOString(),
    };
  }

  // ─────────────────────────── الصلاحيات ───────────────────────────

  /** مستخدم عادي تمت ترقيته لمشرف: يدخل بنفس حسابه وتظهر له صلاحياته فقط. */
  function moderatorOf(user) {
    const m = user && user.moderator;
    if (!m || m.active === false || user.banned) return null;
    const permissions = withLegacy(cleanPermissions(m.permissions), m.permsVersion);
    if (!permissions.length) return null;
    return {
      username: 'u:' + user.userId,
      name: user.name || 'مشرف',
      avatarUrl: user.avatarUrl || '',
      userId: user.userId,
      role: 'moderator',
      roleLabel: m.title || 'مشرف',
      permissions,
      active: true,
      createdAt: m.since,
      createdBy: m.by || '',
      staffPortal: true,
      staffUser: true,
    };
  }

  function resolveAdmin(req) {
    const payload = verifyToken(bearer(req));
    if (payload && payload.role !== 'admin' && payload.uid) {
      const user = store.users[payload.uid];
      const mod = moderatorOf(user);
      if (mod) user.moderator.lastActiveAt = new Date().toISOString();
      return mod;
    }
    if (payload && payload.role === 'admin') {
      const admin = store.admins[String(payload.username || '').toLowerCase()];
      if (admin && admin.active !== false && (admin.tokenVersion || 1) === payload.tv) {
        admin.lastActiveAt = new Date().toISOString();
        if (payload.sp) {
          // جلسة من تطبيق المستخدمين: صلاحيات الإشراف فقط مهما كان الدور.
          if (isTopAdmin(admin)) return null;
          return { ...admin, permissions: staffPermissions(admin), staffPortal: true };
        }
        return { ...admin, permissions: effectivePermissions(admin) };
      }
      return null;
    }
    // مفتاح قديم للتوافق: يعطي صلاحيات المالك.
    const key = process.env.ADMIN_API_KEY || '';
    const provided = String(req.headers['x-admin-key'] || '');
    if (key && provided && crypto.timingSafeEqual(sha(provided), sha(key))) {
      return { username: 'admin-key', role: 'owner', permissions: ALL_PERMISSIONS, active: true };
    }
    return null;
  }

  function hasPerm(admin, perm) {
    if (!admin) return false;
    if (admin.role === 'owner') return true;
    return Array.isArray(admin.permissions) && admin.permissions.includes(perm);
  }

  function requirePerm(...perms) {
    return (req, res, next) => {
      const admin = resolveAdmin(req);
      if (!admin) {
        if (Object.keys(store.admins).length === 0 && !process.env.ADMIN_API_KEY) {
          return res.status(503).json({ error: 'Admin access is not configured.', code: 'ADMIN_NOT_CONFIGURED' });
        }
        return res.status(401).json({ error: 'Admin login required.', code: 'UNAUTHORIZED' });
      }
      req.admin = admin;
      if (perms.length && !perms.some((p) => hasPerm(admin, p))) {
        return res.status(403).json({ error: 'You do not have permission for this action.', code: 'FORBIDDEN' });
      }
      return next();
    };
  }

  // ───── تأكيد كلمة المرور للإجراءات الحساسة (المفاتيح، المسؤولون، الصلاحيات، العملات) ─────
  // يُكتفى بتسجيل دخول أو تأكيد خلال آخر 5 دقائق، وإلا يُطلب إدخال كلمة المرور من جديد.
  const REAUTH_WINDOW_MS = 5 * 60 * 1000;
  const reauthTokens = new Map();
  const reauthFails = new Map();
  function requireReauth(req, res, next) {
    const payload = verifyToken(bearer(req));
    if (payload && payload.iat && Date.now() - payload.iat < REAUTH_WINDOW_MS) return next();
    if (req.admin && req.admin.username === 'admin-key') return next();
    const t = String(req.headers['x-admin-reauth'] || '');
    const rec = t ? reauthTokens.get(t) : null;
    if (rec && req.admin && rec.who === req.admin.username && rec.exp > Date.now()) return next();
    return res.status(428).json({ error: 'لحماية الحساب: أدخل كلمة المرور لتأكيد هذا الإجراء.', code: 'REAUTH_REQUIRED' });
  }

  function requireUser(req, res, next) {
    const payload = verifyToken(bearer(req));
    if (!payload || payload.role === 'admin' || !payload.uid) {
      return res.status(401).json({ error: 'Login required.', code: 'SESSION_EXPIRED' });
    }
    const user = store.users[payload.uid];
    if (!user) {
      return res.status(401).json({ error: 'Unknown user.', code: 'SESSION_EXPIRED' });
    }
    if (user.banned) {
      return res.status(403).json({ error: 'This account is suspended.', code: 'USER_BANNED' });
    }
    // حالة الاتصال: آخر نشاط (في الذاكرة، يُحفظ مع أول عملية حفظ).
    user.lastSeenAt = new Date().toISOString();
    req.user = user;
    return next();
  }

  function optionalUser(req) {
    const payload = verifyToken(bearer(req));
    if (!payload || payload.role === 'admin' || !payload.uid) return null;
    const user = store.users[payload.uid];
    return user && !user.banned ? user : null;
  }

  // ─────────────────────── دخول المسؤول وحسابه ───────────────────────

  const loginLimiter = rateLimit({
    windowMs: 15 * 60 * 1000,
    max: 20,
    standardHeaders: true,
    legacyHeaders: false,
    message: { error: 'Too many login attempts.', code: 'RATE_LIMITED' },
  });

  // ───────────── الإعداد الأول: إنشاء حساب المالك من داخل تطبيق الإدارة ─────────────
  app.get('/api/admin/setup-status', (req, res) => {
    bootstrapOwner();
    res.json({
      ok: true,
      needsSetup: Object.keys(store.admins).length === 0,
      suggestedUsername: str(process.env.ADMIN_USERNAME, 32) || 'ADMIN',
    });
  });

  app.post('/api/admin/setup', loginLimiter, (req, res) => {
    bootstrapOwner();
    if (Object.keys(store.admins).length > 0) {
      return res.status(409).json({ error: 'Owner already exists.', code: 'SETUP_DONE' });
    }
    const username = str(req.body && req.body.username, 32);
    const password = String((req.body && req.body.password) || '');
    if (!/^[A-Za-z0-9_.-]{3,32}$/.test(username)) {
      return res.status(400).json({ error: 'Invalid username.', code: 'INVALID_INPUT' });
    }
    if (password.length < 6 || password.length > 200) {
      return res.status(400).json({ error: 'Password must be at least 6 characters.', code: 'WEAK_PASSWORD' });
    }
    const { salt, hash } = hashPassword(password);
    const admin = {
      username,
      salt,
      hash,
      role: 'owner',
      permissions: ALL_PERMISSIONS,
      active: true,
      tokenVersion: 1,
      createdAt: new Date().toISOString(),
      createdBy: 'setup',
      lastLoginAt: new Date().toISOString(),
    };
    store.admins[username.toLowerCase()] = admin;
    req.admin = admin;
    audit(req, 'admin.setup', { username });
    saveStore(store);
    return res.status(201).json({ ok: true, ...issueAdminToken(admin), admin: publicAdmin(admin) });
  });

  // ───────────── الربط بالخدمات الخارجية (مفاتيح تُكتب من تطبيق الإدارة) ─────────────
  const integrations = () => {
    if (!store.integrations || typeof store.integrations !== 'object') store.integrations = {};
    return store.integrations;
  };
  const hint = (v) => (v ? `••••${String(v).slice(-4)}` : '');

  function integrationsView() {
    const k = keys();
    const apiKey = k.get('textbee.apiKey');
    return {
      textbee: {
        configured: Boolean(apiKey),
        source: k.source('textbee.apiKey'),
        keyHint: hint(apiKey),
        deviceId: k.get('textbee.deviceId'),
      },
    };
  }

  // ───────────── صفحة المفاتيح (صلاحيتا «عرض المفاتيح» و«إدارة المفاتيح») ─────────────
  app.post('/api/admin/reauth', requirePerm(), (req, res) => {
    const who = req.admin.username;
    const f = reauthFails.get(who);
    if (f && f.until > Date.now()) {
      return res.status(429).json({ error: 'محاولات خاطئة كثيرة. حاول بعد 10 دقائق.', code: 'RATE_LIMITED' });
    }
    const password = String((req.body && req.body.password) || '');
    let ok = false;
    if (req.admin.staffUser) {
      const u = store.users[req.admin.userId];
      if (!u || !u.pw || !u.pw.hash) {
        return res.status(400).json({ error: 'عيّن كلمة مرور لحسابك أولاً من «حسابي» ثم أعد المحاولة.', code: 'NO_PASSWORD' });
      }
      ok = checkPassword(password, u.pw);
    } else {
      ok = checkPassword(password, store.admins[String(who).toLowerCase()]);
    }
    if (!ok) {
      const n = ((f && f.n) || 0) + 1;
      reauthFails.set(who, { n, until: n >= 5 ? Date.now() + 10 * 60 * 1000 : 0 });
      audit(req, 'reauth.failed', {});
      return res.status(400).json({ error: 'كلمة المرور غير صحيحة.', code: 'WRONG_PASSWORD' });
    }
    reauthFails.delete(who);
    for (const [k, v] of reauthTokens) if (v.exp < Date.now()) reauthTokens.delete(k);
    const token = crypto.randomBytes(24).toString('hex');
    reauthTokens.set(token, { who, exp: Date.now() + REAUTH_WINDOW_MS });
    res.json({ ok: true, reauthToken: token, expiresIn: REAUTH_WINDOW_MS / 1000 });
  });

  app.get('/api/admin/keys', requirePerm('keys.view', 'keys.manage'), (req, res) => {
    res.json({ ok: true, groups: keys().view(), smsProvider: smsProvider(), paypalConfigured: isConfigured() });
  });
  // اختبار التخزين السحابي: رفع ملف صغير ثم قراءته وحذفه.
  app.post('/api/admin/keys/test-storage', requirePerm('keys.manage'), async (req, res) => {
    const os = deps.storage && deps.storage.objectStore();
    if (!os) return res.status(400).json({ error: 'Cloud storage keys are incomplete.', code: 'STORAGE_NOT_CONFIGURED' });
    const key = `healthcheck/${crypto.randomBytes(6).toString('hex')}.txt`;
    try {
      await os.put(key, Buffer.from('haraj ok'), 'text/plain');
      const got = await os.get(key);
      await os.del(key);
      if (!got) throw new Error('Object not found after upload');
      events.emit('storage.ready');
      res.json({ ok: true, storage: os.name, bucket: os.bucket || os.name });
    } catch (e) {
      res.status(502).json({ error: `Storage test failed: ${String((e && e.name) || e).slice(0, 120)}`, code: 'STORAGE_TEST_FAILED' });
    }
  });

  app.put('/api/admin/keys', requirePerm('keys.manage'), requireReauth, (req, res) => {
    const values = req.body && typeof req.body.values === 'object' && req.body.values ? req.body.values : {};
    const changed = [];
    for (const [id, value] of Object.entries(values).slice(0, 40)) {
      const r = keys().set(id, value);
      if (r.error) return res.status(400).json({ error: r.error, code: 'INVALID_KEY', key: id });
      changed.push(`${id}:${String(value || '').trim() ? 'set' : 'cleared'}`);
    }
    audit(req, 'keys.update', { changed });
    saveStore(store);
    res.json({ ok: true, groups: keys().view(), smsProvider: smsProvider(), paypalConfigured: isConfigured() });
  });

  app.get('/api/admin/integrations', requirePerm('settings.edit'), (req, res) => {
    res.json({ ok: true, integrations: integrationsView() });
  });

  app.put('/api/admin/integrations', requirePerm('settings.edit'), (req, res) => {
    if (req.admin.role !== 'owner') {
      return res.status(403).json({ error: 'Only the owner can change integrations.', code: 'FORBIDDEN' });
    }
    const body = req.body || {};
    for (const [field, id] of [['textbeeApiKey', 'textbee.apiKey'], ['textbeeDeviceId', 'textbee.deviceId']]) {
      if (body[field] === undefined) continue;
      const r = keys().set(id, str(body[field], 200));
      if (r.error) return res.status(400).json({ error: r.error, code: 'INVALID_INPUT' });
    }
    integrations();
    audit(req, 'integrations.update', { textbee: keys().get('textbee.apiKey') ? 'set' : 'cleared' });
    saveStore(store);
    res.json({ ok: true, integrations: integrationsView() });
  });

  app.post('/api/admin/login', loginLimiter, (req, res) => {
    bootstrapOwner();
    if (Object.keys(store.admins).length === 0) {
      return res.status(503).json({ error: 'Admin login is not configured.', code: 'ADMIN_NOT_CONFIGURED' });
    }
    const username = str(req.body && req.body.username, 32);
    const password = String((req.body && req.body.password) || '');
    const key = username.toLowerCase();
    const lock = loginFailures.get(key);
    if (lock && lock.count >= LOGIN_LOCK_AFTER && Date.now() - lock.last < LOGIN_LOCK_MS) {
      const retryAfterSec = Math.ceil((LOGIN_LOCK_MS - (Date.now() - lock.last)) / 1000);
      return res.status(429).json({ error: 'Account temporarily locked.', code: 'ADMIN_LOCKED', retryAfterSec });
    }
    const admin = store.admins[key];
    const ok = admin && admin.active !== false && checkPassword(password, admin);
    if (!ok) {
      const entry = lock && Date.now() - lock.last < LOGIN_LOCK_MS ? lock : { count: 0, last: 0 };
      entry.count += 1;
      entry.last = Date.now();
      loginFailures.set(key, entry);
      if (admin && admin.active === false) {
        return res.status(403).json({ error: 'This admin account is disabled.', code: 'ADMIN_DISABLED' });
      }
      return res.status(401).json({ error: 'Wrong username or password.', code: 'BAD_CREDENTIALS' });
    }
    loginFailures.delete(key);
    const staffPortal = req.body && req.body.portal === 'staff';
    if (staffPortal && isTopAdmin(admin)) {
      return res.status(403).json({ error: 'Top administrators sign in from the admin app only.', code: 'TOP_ADMIN_USE_ADMIN_APP' });
    }
    admin.lastLoginAt = new Date().toISOString();
    req.admin = admin;
    audit(req, staffPortal ? 'staff.login' : 'admin.login', {});
    saveStore(store);
    const view = staffPortal ? { ...admin, permissions: staffPermissions(admin), staffPortal: true } : admin;
    return res.json({ ok: true, ...issueAdminToken(admin, staffPortal), admin: { ...publicAdmin(view), staffPortal } });
  });

  app.get('/api/admin/me', requirePerm(), (req, res) => {
    res.json({
      ok: true,
      admin: { ...publicAdmin(req.admin), name: req.admin.name || req.admin.username, avatarUrl: req.admin.avatarUrl || '', staffUserProfile: Boolean(req.admin.userId), staffPortal: Boolean(req.admin.staffPortal), staffUser: Boolean(req.admin.staffUser) },
      permissionCatalog: PERMISSIONS,
      permissionGroups: PERMISSION_GROUPS,
      sensitivePermissions: SENSITIVE_PERMISSIONS,
      roleTemplates: ROLE_TEMPLATES,
    });
  });

  // تعديل ملف المسؤول: الاسم الظاهر وصورة البروفايل.
  app.patch('/api/admin/me/profile', requirePerm(), (req, res) => {
    const b = req.body || {};
    const admin = store.admins[String(req.admin.username || '').toLowerCase()];
    if (admin) {
      if (b.name !== undefined) {
        const name = str(b.name, 40);
        if (name.length < 2) return res.status(400).json({ error: 'الاسم حرفان على الأقل.', code: 'INVALID_INPUT' });
        admin.name = name;
      }
      if (b.avatarUrl !== undefined) {
        if (b.avatarUrl === '') admin.avatarUrl = '';
        else {
          const url = httpsUrl(b.avatarUrl);
          if (!url) return res.status(400).json({ error: 'رابط الصورة غير صالح.', code: 'INVALID_INPUT' });
          admin.avatarUrl = url;
        }
      }
      admin.updatedAt = new Date().toISOString();
      audit(req, 'admin.profile.update', { fields: Object.keys(b) });
      saveStore(store);
      return res.json({ ok: true, admin: publicAdmin(admin) });
    }
    // مشرف من تطبيق المستخدمين: الصورة فقط (الاسم يُعدّل من ملفه الشخصي بموافقة الإدارة).
    const user = req.admin.userId ? store.users[req.admin.userId] : null;
    if (!user) return res.status(400).json({ error: 'تعذّر تحديث الملف.', code: 'INVALID_INPUT' });
    if (b.avatarUrl !== undefined) {
      if (b.avatarUrl === '') user.avatarUrl = '';
      else {
        const url = httpsUrl(b.avatarUrl);
        if (!url) return res.status(400).json({ error: 'رابط الصورة غير صالح.', code: 'INVALID_INPUT' });
        user.avatarUrl = url;
      }
      user.updatedAt = new Date().toISOString();
      saveStore(store);
    }
    return res.json({ ok: true, admin: { username: 'u:' + user.userId, name: user.name || 'مشرف', avatarUrl: user.avatarUrl || '', staffUserProfile: true } });
  });

  app.post('/api/admin/me/password', requirePerm(), (req, res) => {
    const admin = store.admins[String(req.admin.username).toLowerCase()];
    if (!admin) {
      return res.status(400).json({ error: 'Use an admin account to change the password.', code: 'INVALID_INPUT' });
    }
    const current = String((req.body && req.body.currentPassword) || '');
    const next = String((req.body && req.body.newPassword) || '');
    if (!checkPassword(current, admin)) {
      return res.status(401).json({ error: 'Current password is wrong.', code: 'BAD_CREDENTIALS' });
    }
    if (next.length < MIN_PASSWORD_LENGTH || next.length > 128) {
      return res.status(400).json({ error: `Password must be at least ${MIN_PASSWORD_LENGTH} characters.`, code: 'WEAK_PASSWORD' });
    }
    Object.assign(admin, hashPassword(next));
    admin.tokenVersion = (admin.tokenVersion || 1) + 1;
    admin.passwordChangedAt = new Date().toISOString();
    audit(req, 'admin.password.change', {});
    saveStore(store);
    return res.json({ ok: true, ...issueAdminToken(admin), admin: publicAdmin(admin) });
  });

  // ───────────────────── إدارة حسابات المسؤولين ─────────────────────

  function ownersCount() {
    return Object.values(store.admins).filter((a) => a.role === 'owner' && a.active !== false).length;
  }

  app.get('/api/admin/admins', requirePerm('admins.manage'), (req, res) => {
    res.json({
      ok: true,
      admins: Object.values(store.admins).map(publicAdmin),
      permissionCatalog: PERMISSIONS,
      permissionGroups: PERMISSION_GROUPS,
      sensitivePermissions: SENSITIVE_PERMISSIONS,
      roleTemplates: ROLE_TEMPLATES,
    });
  });

  app.post('/api/admin/admins', requirePerm('admins.manage'), requireReauth, (req, res) => {
    // حسابات تطبيق الإدارة تُدار من تطبيق الإدارة نفسه فقط (وليس من حساب مشرف).
    if (req.admin.staffUser) return res.status(403).json({ error: 'Admin accounts are managed from the admin app only.', code: 'FORBIDDEN' });
    const username = str(req.body && req.body.username, 32);
    const password = String((req.body && req.body.password) || '');
    const role = ROLE_TEMPLATES[req.body && req.body.role] ? req.body.role : 'custom';
    if (!/^[A-Za-z0-9_.\-\u0600-\u06FF]{3,32}$/.test(username)) {
      return res.status(400).json({ error: 'Username must be 3–32 letters or digits.', code: 'INVALID_INPUT' });
    }
    if (store.admins[username.toLowerCase()]) {
      return res.status(409).json({ error: 'This username already exists.', code: 'CONFLICT' });
    }
    if (password.length < MIN_PASSWORD_LENGTH) {
      return res.status(400).json({ error: `Password must be at least ${MIN_PASSWORD_LENGTH} characters.`, code: 'WEAK_PASSWORD' });
    }
    if (role === 'owner' && req.admin.role !== 'owner') {
      return res.status(403).json({ error: 'Only an owner can create owners.', code: 'FORBIDDEN' });
    }
    const permissions =
      role === 'custom' ? cleanPermissions(req.body.permissions) : ROLE_TEMPLATES[role].permissions;
    const admin = {
      username,
      ...hashPassword(password),
      role,
      permissions,
      permsVersion: 3,
      active: true,
      tokenVersion: 1,
      createdAt: new Date().toISOString(),
      createdBy: req.admin.username,
    };
    store.admins[username.toLowerCase()] = admin;
    audit(req, 'admins.create', { username, role, permissions });
    saveStore(store);
    res.json({ ok: true, admin: publicAdmin(admin) });
  });

  app.patch('/api/admin/admins/:username', requirePerm('admins.manage'), requireReauth, (req, res) => {
    // حسابات تطبيق الإدارة تُدار من تطبيق الإدارة نفسه فقط (وليس من حساب مشرف).
    if (req.admin.staffUser) return res.status(403).json({ error: 'Admin accounts are managed from the admin app only.', code: 'FORBIDDEN' });
    const admin = store.admins[str(req.params.username, 32).toLowerCase()];
    if (!admin) return res.status(404).json({ error: 'Admin not found.', code: 'NOT_FOUND' });
    const body = req.body || {};
    const isSelf = admin.username.toLowerCase() === String(req.admin.username).toLowerCase();
    if (admin.role === 'owner' && req.admin.role !== 'owner') {
      return res.status(403).json({ error: 'Only an owner can change an owner.', code: 'FORBIDDEN' });
    }
    if (body.role !== undefined) {
      if (!ROLE_TEMPLATES[body.role]) return res.status(400).json({ error: 'Invalid role.', code: 'INVALID_INPUT' });
      if (body.role === 'owner' && req.admin.role !== 'owner') {
        return res.status(403).json({ error: 'Only an owner can grant ownership.', code: 'FORBIDDEN' });
      }
      if (admin.role === 'owner' && body.role !== 'owner' && ownersCount() <= 1) {
        return res.status(409).json({ error: 'At least one owner must remain.', code: 'LAST_OWNER' });
      }
      admin.role = body.role;
      if (body.role !== 'custom') admin.permissions = ROLE_TEMPLATES[body.role].permissions;
    }
    if (body.permissions !== undefined && admin.role === 'custom') {
      admin.permissions = cleanPermissions(body.permissions);
      admin.permsVersion = 3;
    }
    if (body.active !== undefined) {
      if (typeof body.active !== 'boolean') return res.status(400).json({ error: 'active must be boolean.', code: 'INVALID_INPUT' });
      if (isSelf && body.active === false) {
        return res.status(409).json({ error: 'You cannot disable your own account.', code: 'CONFLICT' });
      }
      if (admin.role === 'owner' && body.active === false && ownersCount() <= 1) {
        return res.status(409).json({ error: 'At least one owner must remain.', code: 'LAST_OWNER' });
      }
      admin.active = body.active;
      admin.tokenVersion = (admin.tokenVersion || 1) + 1;
    }
    if (body.password !== undefined) {
      const pw = String(body.password);
      if (pw.length < MIN_PASSWORD_LENGTH) {
        return res.status(400).json({ error: `Password must be at least ${MIN_PASSWORD_LENGTH} characters.`, code: 'WEAK_PASSWORD' });
      }
      Object.assign(admin, hashPassword(pw));
      admin.tokenVersion = (admin.tokenVersion || 1) + 1;
      admin.passwordChangedAt = new Date().toISOString();
    }
    audit(req, 'admins.update', {
      username: admin.username,
      role: admin.role,
      permissions: admin.permissions,
      active: admin.active,
      passwordReset: body.password !== undefined,
    });
    saveStore(store);
    res.json({ ok: true, admin: publicAdmin(admin) });
  });

  app.delete('/api/admin/admins/:username', requirePerm('admins.manage'), requireReauth, (req, res) => {
    // حسابات تطبيق الإدارة تُدار من تطبيق الإدارة نفسه فقط (وليس من حساب مشرف).
    if (req.admin.staffUser) return res.status(403).json({ error: 'Admin accounts are managed from the admin app only.', code: 'FORBIDDEN' });
    const key = str(req.params.username, 32).toLowerCase();
    const admin = store.admins[key];
    if (!admin) return res.status(404).json({ error: 'Admin not found.', code: 'NOT_FOUND' });
    if (key === String(req.admin.username).toLowerCase()) {
      return res.status(409).json({ error: 'You cannot delete your own account.', code: 'CONFLICT' });
    }
    if (admin.role === 'owner' && (req.admin.role !== 'owner' || ownersCount() <= 1)) {
      return res.status(409).json({ error: 'Cannot delete this owner.', code: 'LAST_OWNER' });
    }
    delete store.admins[key];
    audit(req, 'admins.delete', { username: admin.username });
    saveStore(store);
    res.json({ ok: true });
  });

  // ─────────────────────────── نظرة عامة ───────────────────────────

  function ledgerFor(userId) {
    let balance = 0;
    let credited = 0;
    for (const g of store.grants) {
      if (g.userId !== userId) continue;
      const coins = Number(g.coins) || 0;
      if (g.type === 'REVOKE' || g.type === 'ADMIN_DEDUCT' || g.type === 'SPEND') balance -= Math.abs(coins);
      else {
        balance += coins;
        credited += coins;
      }
    }
    return { balance, credited };
  }

  app.get('/api/admin/overview', requirePerm('dashboard.view'), (req, res) => {
    const users = Object.values(store.users);
    const weekAgo = Date.now() - 7 * 24 * 60 * 60 * 1000;
    const orders = Object.values(store.orders);
    const captured = Object.values(store.capturedOrders);
    const completed = captured.filter((o) => o.status === 'COMPLETED');
    const revenue = completed.reduce((s, o) => s + (Number(o.amount) || 0), 0);
    const purchases = Object.values(store.purchaseRequests);
    const shipping = Object.values(store.shippingRequests);
    const can = (p) => hasPerm(req.admin, p);
    res.json({
      ok: true,
      users: {
        total: users.length,
        banned: users.filter((u) => u.banned).length,
        newLast7Days: users.filter((u) => Date.parse(u.createdAt) > weekAgo).length,
      },
      payments: can('payments.view')
        ? {
            ordersCreated: orders.length,
            completed: completed.length,
            refundedOrReversed: captured.filter((o) => o.status !== 'COMPLETED').length,
            revenueUsd: Number(revenue.toFixed(2)),
            coinsSold: completed.reduce((s, o) => s + (Number(o.coins) || 0), 0),
          }
        : null,
      coins: {
        adminGranted: store.grants.filter((g) => g.type === 'ADMIN_GRANT').reduce((s, g) => s + (Number(g.coins) || 0), 0),
        adminDeducted: store.grants.filter((g) => g.type === 'ADMIN_DEDUCT').reduce((s, g) => s + Math.abs(Number(g.coins) || 0), 0),
      },
      requests: {
        purchaseOpen: purchases.filter((r) => r.status === 'pending').length,
        purchaseTotal: purchases.length,
        shippingOpen: shipping.filter((r) => !['delivered', 'cancelled'].includes(r.status)).length,
        shippingTotal: shipping.length,
      },
      system: {
        paypalConfigured: isConfigured(),
        paypalMode: typeof paypalMode === 'function' ? paypalMode() : paypalMode,
        smsProvider: smsProvider(),
        uptimeSec: Math.round((Date.now() - startedAt) / 1000),
        maintenanceMode: store.appConfig.maintenanceMode,
        admins: Object.keys(store.admins).length,
        storage: require('./storage').usingDatabase() ? 'postgres' : 'file',
        mediaStorage: require('./storage').objectStore() ? 'cloud' : 'database',
      },
      market: (() => {
        const now = Date.now();
        const listings = Object.values(store.listings || {});
        const live = listings.filter((l) => l.status === 'active' && Date.parse(l.expiresAt) > now);
        return {
          activeListings: live.length,
          openAuctions: live.filter((l) => l.isAuction && l.auction && Date.parse(l.auction.endsAt) > now).length,
          hiddenListings: listings.filter((l) => l.status === 'hidden').length,
          newListings7d: listings.filter((l) => Date.parse(l.createdAt) > weekAgo).length,
          chats: Object.keys(store.chats || {}).length,
          kycPending: Object.values(store.kyc || {}).filter((k) => k.status === 'pending').length,
        };
      })(),
      appConfig: store.appConfig,
      appearance: store.appearance,
      content: store.content,
      pricingRules: store.pricingRules,
      packages: store.packages,
      recentAudit: can('audit.view') ? store.auditLog.slice(-10).reverse() : [],
    });
  });

  // ─────────────────────────── المستخدمون ───────────────────────────

  app.get('/api/admin/users', requirePerm('users.view'), (req, res) => {
    const q = str(req.query.q, 64).toLowerCase();
    const limit = num(req.query.limit, 1, 200) || 50;
    const offset = num(req.query.offset, 0, 1e9) || 0;
    const filter = str(req.query.filter, 16);
    let list = Object.values(store.users);
    if (q) {
      // البحث بجزء من الرقم بأي صيغة (05.. أو 9665.. أو +9665..) أو بالاسم أو المعرّف.
      const digits = q.replace(/[^0-9٠-٩]/g, '').replace(/[٠-٩]/g, (c) => String(c.charCodeAt(0) - 0x660));
      const local = digits.startsWith('0') ? digits.replace(/^0+/, '') : '';
      list = list.filter((u) => {
        const phone = String(u.phone || '').replace(/\D/g, '');
        if (digits.length >= 2 && (phone.includes(digits) || (local.length >= 2 && phone.includes(local)))) return true;
        // البحث برقم المعرّف (ID) العادي أو المميز.
        if (digits.length >= 1 && (String(u.publicId || '') === digits || String((u.premiumId && u.premiumId.id) || '') === digits)) return true;
        return String(u.userId).toLowerCase().includes(q) || String(u.name || '').toLowerCase().includes(q);
      });
      // الأقرب للبحث أولاً: من يبدأ رقمه أو اسمه بما كُتب.
      const starts = (u) => {
        const phone = String(u.phone || '').replace(/\D/g, '');
        const name = String(u.name || '').toLowerCase();
        return (local && phone.replace(/^\d{1,3}/, '').startsWith(local)) || (digits && phone.startsWith(digits)) || name.startsWith(q) ? 1 : 0;
      };
      list.sort((a, b) => starts(b) - starts(a));
    }
    if (filter === 'banned') list = list.filter((u) => u.banned);
    if (!q) list.sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)));
    const seePhone = hasPerm(req.admin, 'users.phone');
    const page = list.slice(offset, offset + limit).map((u) => {
      const ledger = ledgerFor(u.userId);
      return {
        ...publicUserRecord(u),
        ...(seePhone ? {} : { phone: maskPhone(u.phone), phoneMasked: true }),
        balance: ledger.balance,
        coinsCredited: ledger.credited,
        purchaseRequests: Object.values(store.purchaseRequests).filter((r) => r.userId === u.userId).length,
        shippingRequests: Object.values(store.shippingRequests).filter((r) => r.userId === u.userId).length,
      };
    });
    res.json({ ok: true, total: list.length, users: page });
  });

  app.post('/api/admin/users/:userId/ban', requirePerm('users.ban'), (req, res) => {
    const user = store.users[str(req.params.userId, 64)];
    if (!user) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    const banned = req.body && req.body.banned === true;
    if (req.admin.staffUser && (user.userId === req.admin.userId || moderatorOf(user))) {
      return res.status(403).json({ error: 'Moderators cannot ban other moderators.', code: 'FORBIDDEN' });
    }
    user.banned = banned;
    user.bannedReason = banned ? str(req.body.reason, 200) : '';
    user.bannedAt = banned ? new Date().toISOString() : null;
    audit(req, banned ? 'user.ban' : 'user.unban', { userId: user.userId, reason: user.bannedReason });
    saveStore(store);
    res.json({ ok: true, user: publicUserRecord(user) });
  });

  // ───────────── المناطق والمدن والأحياء لكل دولة (قابلة للتعديل من الإدارة) ─────────────
  const { GEO } = require('./geo_data');
  store.geo = store.geo && typeof store.geo === 'object' ? store.geo : {};
  const geoFor = (cc) => (store.geo && store.geo[cc]) || GEO[cc] || {};

  app.get('/api/geo', requireAppKey, (req, res) => {
    const cc = str(req.query.country, 2).toUpperCase();
    res.json({ ok: true, country: cc, regions: geoFor(cc), custom: Boolean(store.geo && store.geo[cc]) });
  });

  app.get('/api/admin/geo/:country', requirePerm('geo.edit'), (req, res) => {
    const cc = str(req.params.country, 2).toUpperCase();
    res.json({ ok: true, country: cc, regions: geoFor(cc), custom: Boolean(store.geo[cc]), countries: Object.keys(GEO) });
  });

  app.put('/api/admin/geo/:country', requirePerm('geo.edit'), (req, res) => {
    const cc = str(req.params.country, 2).toUpperCase();
    if (!/^[A-Z]{2}$/.test(cc)) return res.status(400).json({ error: 'Invalid country.', code: 'INVALID_INPUT' });
    const b = req.body || {};
    if (b.reset === true) {
      delete store.geo[cc];
    } else {
      const regions = b.regions && typeof b.regions === 'object' ? b.regions : null;
      if (!regions || Object.keys(regions).length > 80) {
        return res.status(400).json({ error: 'Invalid regions.', code: 'INVALID_INPUT' });
      }
      const clean = {};
      for (const [r, cities] of Object.entries(regions)) {
        const rn = str(r, 60);
        if (!rn || !cities || typeof cities !== 'object' || Object.keys(cities).length > 600) {
          return res.status(400).json({ error: `Invalid region ${rn}.`, code: 'INVALID_INPUT' });
        }
        clean[rn] = {};
        for (const [c, dists] of Object.entries(cities)) {
          const cn = str(c, 60);
          if (!cn) continue;
          clean[rn][cn] = [...new Set((Array.isArray(dists) ? dists : []).map((x) => str(x, 60)).filter(Boolean))].slice(0, 800);
        }
      }
      store.geo[cc] = clean;
    }
    audit(req, 'geo.update', { country: cc, reset: b.reset === true });
    saveStore(store);
    res.json({ ok: true, country: cc, regions: geoFor(cc), custom: Boolean(store.geo[cc]) });
  });

  // ───────────── ترقية مستخدم عادي لمشرف (من تطبيق الإدارة العليا فقط) ─────────────

  app.get('/api/admin/moderators', requirePerm('admins.manage'), (req, res) => {
    const list = Object.values(store.users)
      .filter((u) => u.moderator && u.moderator.active !== false)
      .map((u) => ({ userId: u.userId, name: u.name || '', phone: phoneFor(req.admin, u.phone), ...u.moderator }));
    res.json({
      ok: true,
      moderators: list,
      grantable: MODERATOR_GRANTABLE().map((key) => ({
        key,
        label: PERMISSIONS[key],
        group: Object.keys(PERMISSION_GROUPS).find((g) => PERMISSION_GROUPS[g].includes(key)) || 'أخرى',
      })),
    });
  });

  app.put('/api/admin/users/:userId/moderator', requirePerm('admins.manage'), requireReauth, (req, res) => {
    const user = store.users[str(req.params.userId, 64)];
    if (!user) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    // المشرف المخوّل بإدارة المشرفين لا يعدّل نفسه، ولا يمنح صلاحية لا يملكها.
    if (req.admin.staffUser && user.userId === req.admin.userId) {
      return res.status(403).json({ error: 'You cannot change your own permissions.', code: 'FORBIDDEN' });
    }
    if (req.admin.staffPortal && !req.admin.staffUser) return res.status(403).json({ error: 'Top admins only.', code: 'FORBIDDEN' });
    const b = req.body || {};
    if (b.active === false) {
      delete user.moderator;
      audit(req, 'moderator.remove', { userId: user.userId });
      notify({ title: 'تم إنهاء صلاحيات الإشراف', body: 'شكراً لجهودك مع فريق حراج.', audience: user.userId, kind: 'admin' });
    } else {
      const permissions = cleanPermissions(b.permissions);
      if (!permissions.length) return res.status(400).json({ error: 'Choose at least one permission.', code: 'INVALID_INPUT' });
      if (req.admin.staffUser && permissions.some((x) => !hasPerm(req.admin, x))) {
        return res.status(403).json({ error: 'You can only grant permissions you have.', code: 'FORBIDDEN' });
      }
      const isNew = !user.moderator;
      user.moderator = {
        active: true,
        title: str(b.title, 40) || 'مشرف',
        permsVersion: 3,
        // شارة «مشرف» في البروفايل: تظهر افتراضياً ويمكن للمشرف أو الإدارة إخفاؤها.
        showBadge: b.showBadge === undefined ? !(user.moderator && user.moderator.showBadge === false) : b.showBadge !== false,
        permissions,
        since: (user.moderator && user.moderator.since) || new Date().toISOString(),
        by: req.admin.username,
      };
      audit(req, isNew ? 'moderator.add' : 'moderator.update', { userId: user.userId, permissions });
      notify({
        title: isNew ? 'تمت ترقيتك لمشرف 🎖️' : 'تم تحديث صلاحياتك',
        body: `${user.moderator.title}: افتح «لوحة الإشراف» من حسابك.`,
        audience: user.userId,
        kind: 'admin',
      });
    }
    saveStore(store);
    res.json({ ok: true, user: publicUserRecord(user) });
  });

  // ─────────────────────────── العملات ───────────────────────────

  app.get('/api/admin/grants', requirePerm('coins.grant', 'payments.view'), (req, res) => {
    const userId = str(req.query.userId, 64);
    const list = store.grants.filter((g) => !userId || g.userId === userId).slice(-500).reverse();
    res.json({ ok: true, grants: list });
  });

  app.post('/api/admin/grants', requirePerm('coins.grant', 'coins.deduct'), requireReauth, (req, res) => {
    const userId = str(req.body && req.body.userId, 64);
    const coins = num(req.body && req.body.coins, -1000000, 1000000);
    const needed = Number(coins) < 0 ? 'coins.deduct' : 'coins.grant';
    if (!hasPerm(req.admin, needed)) {
      return res.status(403).json({ error: 'You do not have permission for this action.', code: 'FORBIDDEN' });
    }
    const reason = str(req.body && req.body.reason, 200);
    if (!store.users[userId]) {
      return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    }
    if (coins === null || !Number.isInteger(coins) || coins === 0) {
      return res.status(400).json({ error: 'coins must be a non-zero integer.', code: 'INVALID_INPUT' });
    }
    const entry = {
      id: 'g' + crypto.randomBytes(8).toString('hex'),
      type: coins > 0 ? 'ADMIN_GRANT' : 'ADMIN_DEDUCT',
      source: 'admin',
      userId,
      coins: Math.abs(coins),
      reason: reason || (coins > 0 ? 'منحة من الإدارة' : 'خصم من الإدارة'),
      by: req.admin.username,
      recordedAt: new Date().toISOString(),
    };
    store.grants.push(entry);
    notify({
      title: coins > 0 ? `أُضيفت ${entry.coins} عملة إلى رصيدك` : `خُصمت ${entry.coins} عملة من رصيدك`,
      body: entry.reason,
      audience: userId,
      kind: 'wallet',
      ref: entry.id,
      by: req.admin.username,
    });
    audit(req, entry.type === 'ADMIN_GRANT' ? 'coins.grant' : 'coins.deduct', { userId, coins: entry.coins, reason: entry.reason });
    saveStore(store);
    res.json({ ok: true, grant: entry, balance: ledgerFor(userId).balance });
  });

  // ─────────────────────────── المدفوعات ───────────────────────────

  app.get('/api/admin/orders', requirePerm('payments.view'), (req, res) => {
    const status = str(req.query.status, 20).toUpperCase();
    const list = Object.values(store.orders).map((o) => {
      const cap = store.capturedOrders[o.orderId];
      return { ...o, status: cap ? cap.status : o.status, capturedAt: cap ? cap.capturedAt : null };
    });
    for (const cap of Object.values(store.capturedOrders)) {
      if (!store.orders[cap.orderId]) list.push({ ...cap });
    }
    const filtered = status ? list.filter((o) => o.status === status) : list;
    filtered.sort((a, b) => String(b.createdAt || b.capturedAt).localeCompare(String(a.createdAt || a.capturedAt)));
    res.json({ ok: true, total: filtered.length, orders: filtered.slice(0, 500) });
  });

  // ───────────────── الإعدادات والمحتوى والمظهر ─────────────────

  // الخانات المنطقية (تشغيل/إيقاف) لصلاحية «تشغيل وإيقاف الخصائص»، وبيانات التحديث لصلاحية «الإصدارات»،
  // وباقي الإعدادات لصلاحية «إعدادات التطبيق».
  const VERSION_FIELDS = ['latestBuild', 'minBuild', 'updateUrl', 'updateMessage', 'updateTitle', 'releaseNotes', 'latestVersionName'];
  // تعديل بيانات الإصدار (أحدث بناء، الحد الأدنى، رابط التحديث...) حساس: يتطلب تأكيد كلمة المرور.
  const reauthForVersions = (req, res, next) =>
    Object.keys(req.body || {}).some((k) => VERSION_FIELDS.includes(k)) ? requireReauth(req, res, next) : next();
  app.put('/api/admin/app-config', requirePerm('settings.edit', 'features.toggle', 'versions.manage'), reauthForVersions, (req, res) => {
    const body = req.body || {};
    for (const k of Object.keys(body)) {
      const need = VERSION_FIELDS.includes(k) ? 'versions.manage' : typeof body[k] === 'boolean' ? 'features.toggle' : 'settings.edit';
      if (!hasPerm(req.admin, need) && !(need === 'features.toggle' && hasPerm(req.admin, 'settings.edit'))) {
        return res.status(403).json({ error: `لا تملك صلاحية تعديل «${k}».`, code: 'FORBIDDEN' });
      }
    }
    const next = { ...store.appConfig };
    for (const key of [
      'enableAuctions', 'enableRentals', 'enablePayPal', 'enableShipping', 'requireKycToBid', 'maintenanceMode', 'passwordLogin',
      'kycEnabled', 'enableLiveTracking', 'notificationSound', 'listingsPaid', 'enableJobs', 'enableRides', 'enableParcels',
      'enablePokes', 'enableDirectChats', 'enableFriendRequests', 'enableIdStore', 'enableCosmeticStore', 'enableComments', 'enableReactions',
      'paypalCardFirst', 'mapsUseGoogle', 'enableCandidates',
    ]) {
      if (body[key] !== undefined) {
        if (typeof body[key] !== 'boolean') {
          return res.status(400).json({ error: `${key} must be true or false.`, code: 'INVALID_CONFIG' });
        }
        next[key] = body[key];
      }
    }
    if (body.welcomeBonusCoins !== undefined) {
      const v = num(body.welcomeBonusCoins, 0, 100000);
      if (v === null || !Number.isInteger(v)) {
        return res.status(400).json({ error: 'welcomeBonusCoins must be 0–100000.', code: 'INVALID_CONFIG' });
      }
      next.welcomeBonusCoins = v;
    }
    if (body.maintenanceMessage !== undefined) next.maintenanceMessage = str(body.maintenanceMessage, 300);
    if (body.announcement !== undefined) next.announcement = str(body.announcement, 300);
    if (body.updateMessage !== undefined) next.updateMessage = str(body.updateMessage, 300);
    if (body.updateTitle !== undefined) next.updateTitle = str(body.updateTitle, 60);
    if (body.releaseNotes !== undefined) next.releaseNotes = String(body.releaseNotes || '').replace(/\r/g, '').trim().slice(0, 2000);
    if (body.latestVersionName !== undefined) next.latestVersionName = str(body.latestVersionName, 30);
    if (body.updateUrl !== undefined) {
      const url = httpsUrl(body.updateUrl);
      if (url === null) return res.status(400).json({ error: 'Update link must start with https://', code: 'INVALID_CONFIG' });
      next.updateUrl = url;
    }
    const ints = [
      ['minPhotos', 0, 20],
      ['maxPhotos', 1, 20],
      ['maxVideoMB', 1, 50],
      ['maxVideoSeconds', 5, 300],
      ['driverAcceptFeeCoins', 0, 100000],
      ['latestBuild', 0, 1000000],
      ['minBuild', 0, 1000000],
      ['driverRadiusKm', 1, 500],
      ['partnerListingCostCoins', 0, 100000],
      ['partnerUpgradeCostCoins', 0, 100000],
      ['jobPostCostCoins', 0, 100000],
      ['jobExpiryDays', 1, 365],
      ['maxJobsPerUser', 1, 500],
      ['rideSearchTimeoutSec', 30, 1800],
      ['maxCvsPerUser', 1, 20],
    ];
    for (const [key, min, max] of ints) {
      if (body[key] === undefined) continue;
      const v = num(body[key], min, max);
      if (v === null || !Number.isInteger(v)) {
        return res.status(400).json({ error: `${key} must be ${min}–${max}.`, code: 'INVALID_CONFIG' });
      }
      next[key] = v;
    }
    if (body.videoMode !== undefined) {
      if (!VIDEO_MODES.includes(body.videoMode)) {
        return res.status(400).json({ error: 'videoMode must be required, optional or off.', code: 'INVALID_CONFIG' });
      }
      next.videoMode = body.videoMode;
    }
    for (const key of ['kycDocumentPhoto', 'kycSelfieVideo']) {
      if (body[key] === undefined) continue;
      if (!VIDEO_MODES.includes(body[key])) {
        return res.status(400).json({ error: `${key} must be required, optional or off.`, code: 'INVALID_CONFIG' });
      }
      next[key] = body[key];
    }
    if (next.minPhotos > next.maxPhotos) {
      return res.status(400).json({ error: 'minPhotos cannot exceed maxPhotos.', code: 'INVALID_CONFIG' });
    }
    store.appConfig = next;
    audit(req, 'app-config.update', next);
    saveStore(store);
    res.json({ ok: true, appConfig: store.appConfig });
  });

  // استوديو التصميم: المخطط (الخانات وأنواعها وحدودها وقيمها الأساسية) يبني واجهة تطبيق الإدارة.
  app.get('/api/admin/appearance/schema', requirePerm('appearance.edit'), (req, res) => {
    res.json({ ok: true, groups: appearanceSchema.schemaWithDefaults(DEFAULT_APPEARANCE), appearance: store.appearance });
  });

  app.put('/api/admin/appearance', requirePerm('appearance.edit'), (req, res) => {
    const result = appearanceSchema.applyPatch(store.appearance, req.body || {}, MEDIA_URL);
    if (result.error) {
      const media = /ارفع/.test(result.error);
      return res.status(400).json({ error: result.error, code: media ? 'MEDIA_REQUIRED' : 'INVALID_CONFIG' });
    }
    store.appearance = result.value;
    audit(req, 'appearance.update', Object.keys(req.body || {}));
    saveStore(store);
    res.json({ ok: true, appearance: store.appearance });
  });

  // إعادة الضبط الأساسي: لخانات محددة أو للمظهر كله.
  app.post('/api/admin/appearance/reset', requirePerm('appearance.edit'), (req, res) => {
    const keys = Array.isArray(req.body && req.body.keys) ? req.body.keys.map(String).slice(0, 200) : null;
    store.appearance = appearanceSchema.resetKeys(store.appearance, DEFAULT_APPEARANCE, keys);
    audit(req, 'appearance.reset', { keys: keys || 'all' });
    saveStore(store);
    res.json({ ok: true, appearance: store.appearance });
  });

  app.put('/api/admin/content', requirePerm('content.edit'), (req, res) => {
    const body = req.body || {};
    const next = JSON.parse(JSON.stringify(store.content));
    if (body.categories !== undefined) {
      if (!Array.isArray(body.categories) || body.categories.length > 40) {
        return res.status(400).json({ error: 'categories must be a list (max 40).', code: 'INVALID_CONFIG' });
      }
      const seen = new Set();
      const cats = [];
      for (const [i, c] of body.categories.entries()) {
        const id = str(c && c.id, 32);
        const name = str(c && c.name, 40);
        if (!/^[a-z0-9_]{2,32}$/.test(id) || !name || seen.has(id)) {
          return res.status(400).json({ error: `Invalid category at position ${i + 1}.`, code: 'INVALID_CONFIG' });
        }
        seen.add(id);
        const iconUrl = String((c && c.iconUrl) || '').trim();
        if (iconUrl && !MEDIA_URL.test(iconUrl)) {
          return res.status(400).json({ error: 'Upload the category image first.', code: 'MEDIA_REQUIRED' });
        }
        cats.push({
          id,
          name,
          icon: ICONS.includes(c.icon) ? c.icon : 'label',
          iconUrl,
          active: c.active !== false,
          order: num(c.order, 0, 1000) ?? i + 1,
        });
      }
      next.categories = cats.sort((a, b) => a.order - b.order);
    }
    if (body.homeBanner !== undefined) {
      const b = body.homeBanner || {};
      const url = httpsUrl(b.imageUrl);
      if (url === null) return res.status(400).json({ error: 'Banner image URL must start with https://', code: 'INVALID_CONFIG' });
      next.homeBanner = {
        active: b.active !== false,
        badge: str(b.badge, 40),
        title: str(b.title, 160),
        imageUrl: url,
      };
    }
    if (body.categoryIconShape !== undefined) {
      if (!['circle', 'rounded', 'square'].includes(body.categoryIconShape)) {
        return res.status(400).json({ error: 'Invalid icon shape.', code: 'INVALID_CONFIG' });
      }
      next.categoryIconShape = body.categoryIconShape;
    }
    if (body.bannerIntervalSec !== undefined) {
      const v = num(body.bannerIntervalSec, 2, 30);
      if (v === null) return res.status(400).json({ error: 'Interval must be 2–30 seconds.', code: 'INVALID_CONFIG' });
      next.bannerIntervalSec = v;
    }
    // شرائح الإعلانات المتحركة في الرئيسية: صورة مرفوعة + نص + وجهة عند الضغط.
    if (body.banners !== undefined) {
      if (!Array.isArray(body.banners) || body.banners.length > 15) {
        return res.status(400).json({ error: 'banners must be a list (max 15).', code: 'INVALID_CONFIG' });
      }
      const out = [];
      for (const [i, raw] of body.banners.entries()) {
        const x = raw || {};
        const imageUrl = String(x.imageUrl || '').trim();
        if (!MEDIA_URL.test(imageUrl)) {
          return res.status(400).json({ error: `Banner ${i + 1}: upload an image.`, code: 'MEDIA_REQUIRED' });
        }
        const linkType = ['none', 'url', 'listing', 'category'].includes(x.linkType) ? x.linkType : 'none';
        let link = str(x.link, 300).trim();
        if (linkType === 'url' && !/^https:\/\/[^\s]+$/.test(link)) {
          return res.status(400).json({ error: `Banner ${i + 1}: link must start with https://`, code: 'INVALID_CONFIG' });
        }
        if (linkType === 'listing' && !/^[A-Za-z0-9_-]{3,64}$/.test(link)) {
          return res.status(400).json({ error: `Banner ${i + 1}: invalid listing id.`, code: 'INVALID_CONFIG' });
        }
        if (linkType === 'category' && !(next.categories || []).some((c) => c.id === link)) {
          return res.status(400).json({ error: `Banner ${i + 1}: unknown category.`, code: 'INVALID_CONFIG' });
        }
        if (linkType === 'none') link = '';
        out.push({
          id: /^[a-z0-9]{4,20}$/.test(String(x.id || '')) ? x.id : crypto.randomBytes(5).toString('hex'),
          imageUrl,
          badge: str(x.badge, 30),
          title: str(x.title, 80),
          subtitle: str(x.subtitle, 120),
          buttonText: str(x.buttonText, 24),
          linkType,
          link,
          active: x.active !== false,
        });
      }
      next.banners = out;
    }
    for (const key of ['loginBackgroundUrl', 'termsUrl']) {
      if (body[key] !== undefined) {
        const url = httpsUrl(body[key]);
        if (url === null) return res.status(400).json({ error: `${key} must start with https://`, code: 'INVALID_CONFIG' });
        next[key] = url;
      }
    }
    for (const key of ['supportPhone', 'supportWhatsapp']) {
      if (body[key] !== undefined) next[key] = str(body[key], 32);
    }
    store.content = next;
    audit(req, 'content.update', { keys: Object.keys(body) });
    saveStore(store);
    res.json({ ok: true, content: store.content });
  });

  // ─────────────────────── نصوص وأقسام الواجهة ───────────────────────
  app.get('/api/admin/ui', requirePerm('texts.edit'), (req, res) => {
    const ui = store.content.ui || { texts: {}, hidden: [] };
    res.json({ ok: true, texts: UI_TEXTS, sections: UI_SECTIONS, current: ui });
  });

  app.put('/api/admin/ui', requirePerm('texts.edit'), (req, res) => {
    const body = req.body || {};
    const texts = {};
    for (const [k, v] of Object.entries(body.texts && typeof body.texts === 'object' ? body.texts : {})) {
      if (!UI_TEXTS[k]) continue;
      const t = str(v, 80);
      if (t && t !== UI_TEXTS[k].def) texts[k] = t;
    }
    const hidden = [...new Set((Array.isArray(body.hidden) ? body.hidden : []).filter((k) => UI_SECTIONS[k]))];
    store.content = { ...store.content, ui: { texts, hidden } };
    audit(req, 'ui.update', { texts: Object.keys(texts), hidden });
    saveStore(store);
    res.json({ ok: true, current: store.content.ui });
  });

  // ─────────────────────────── الإشعارات ───────────────────────────

  app.post('/api/admin/notifications', requirePerm('notifications.send'), (req, res) => {
    const title = str(req.body && req.body.title, 120);
    const body = str(req.body && req.body.body, 500);
    const audience = str(req.body && req.body.audience, 64) || 'all';
    if (!title) return res.status(400).json({ error: 'Title is required.', code: 'INVALID_INPUT' });
    if (audience !== 'all' && !store.users[audience]) {
      return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    }
    const imageUrl = String((req.body && req.body.imageUrl) || '').trim();
    if (imageUrl && !MEDIA_URL.test(imageUrl)) {
      return res.status(400).json({ error: 'Upload the notification image first.', code: 'MEDIA_REQUIRED' });
    }
    notify({ title, body, audience, kind: 'admin', by: req.admin.username, imageUrl });
    audit(req, 'notifications.send', { title, audience });
    saveStore(store);
    res.json({ ok: true, notification: store.notifications[store.notifications.length - 1] });
  });

  app.get('/api/admin/notifications', requirePerm('notifications.send'), (req, res) => {
    res.json({ ok: true, notifications: store.notifications.slice(-300).reverse() });
  });

  app.get('/api/notifications', requireAppKey, (req, res) => {
    const user = optionalUser(req);
    const since = Date.parse(String(req.query.since || '')) || 0;
    const list = store.notifications
      .filter((n) => n.audience === 'all' || (user && n.audience === user.userId))
      .filter((n) => Date.parse(n.createdAt) > since)
      .slice(-100)
      .reverse();
    res.json({ ok: true, notifications: list });
  });

  // ─────────────────────── طلبات الشراء والشحن ───────────────────────

  function collection(kind) {
    if (kind === 'purchase') return store.purchaseRequests;
    if (kind === 'shipping') return store.shippingRequests;
    return null;
  }

  function sanitizeRequest(kind, body, user) {
    const id = str(body.id, 64);
    if (!/^[A-Za-z0-9_-]{3,64}$/.test(id)) return { error: 'Invalid request id.' };
    const base = {
      id,
      kind,
      userId: user.userId,
      phone: user.phone,
      userName: user.name || '',
      createdAt: Number.isNaN(Date.parse(body.createdAt)) ? new Date().toISOString() : new Date(body.createdAt).toISOString(),
      updatedAt: new Date().toISOString(),
    };
    if (kind === 'purchase') {
      const location = geo(body.location);
      const offerPrice = num(body.offerPrice, 1, 1e9);
      if (!location) return { error: 'Location is required.' };
      if (offerPrice === null) return { error: 'Invalid offer price.' };
      return {
        value: {
          ...base,
          listingId: str(body.listingId, 64),
          listingTitle: str(body.listingTitle, 150),
          sellerName: str(body.sellerName, 80),
          listedPrice: num(body.listedPrice, 0, 1e9) || 0,
          offerPrice,
          note: str(body.note, 300),
          location,
          shippingRequestId: body.shippingRequestId ? str(body.shippingRequestId, 64) : null,
          status: 'pending',
          adminNote: '',
        },
      };
    }
    if (!store.appConfig.enableShipping) return { error: 'Shipping is currently disabled.' };
    const dropoff = geo(body.dropoff);
    if (!dropoff) return { error: 'Drop-off location is required.' };
    const vehicle = VEHICLES.includes(body.vehicle) ? body.vehicle : null;
    if (!vehicle) return { error: 'Invalid vehicle type.' };
    // الخدمة: مشوار أو توصيل طرد أو نقل عفش وبضائع (النسخ القديمة تُستنتج من نوع السيارة).
    const service = RIDE_SERVICES.includes(body.service) ? body.service : SERVICE_VEHICLES.ride.includes(vehicle) ? 'ride' : 'transport';
    if (!SERVICE_VEHICLES[service].includes(vehicle)) return { error: 'هذه السيارة لا تناسب الخدمة المختارة.' };
    if (service === 'ride' && store.appConfig.enableRides === false) return { error: 'خدمة المشاوير متوقفة حالياً.' };
    if (service === 'parcel' && store.appConfig.enableParcels === false) return { error: 'خدمة توصيل الطرود متوقفة حالياً.' };
    let parcel = null;
    if (service === 'parcel') {
      const pr = sanitizeParcel(body.parcel);
      if (pr.error) return { error: pr.error };
      parcel = pr.value;
    }
    // السعر يحسبه السيرفر بالكيلو حسب نوع السيارة (لا يُقبل سعر من التطبيق).
    const listing = body.listingId ? (store.listings || {})[str(body.listingId, 64)] : null;
    const pickup = geo(body.pickup) || (listing && geo(listing.location)) || null;
    const helpers = num(body.helpers, 0, 4) || 0;
    const q = rideQuote(store, { pickup, dropoff, vehicle, helpers });
    return {
      value: {
        ...base,
        listingId: body.listingId ? str(body.listingId, 64) : null,
        itemTitle: str(body.itemTitle, 150) || (parcel ? `طرد: ${parcel.contents.slice(0, 60)}` : ''),
        service,
        parcel,
        // الطرود ونقل العفش: كود الاستلام يُعطى للمندوب عند استلام الطلبية، وكود التسليم عند المستلم.
        pickupCode: service === 'ride' ? null : newHandoverCode(),
        deliveryCode: service === 'ride' ? null : newHandoverCode(),
        pickupPhotos: [],
        deliveryPhotos: [],
        vehicle,
        pickup,
        pickupLabel: str(body.pickupLabel, 150),
        dropoff,
        dropoffLabel: str(body.dropoffLabel, 150),
        distanceKm: q.distanceKm,
        estimatedCost: q.price,
        priceMin: q.minPrice,
        priceMax: q.maxPrice,
        commissionPercent: q.commissionPercent,
        paymentMethod: 'cash',
        schedule: SCHEDULES.includes(body.schedule) ? body.schedule : 'now',
        helpers,
        note: str(body.note, 300),
        photos: (Array.isArray(body.photos) ? body.photos : [])
          .map((u) => String(u || ''))
          .filter((u) => MEDIA_URL.test(u))
          .slice(0, 8),
        contactPhone: user.phone,
        status: 'pending',
        driverName: '',
        driverPhone: '',
        finalCost: null,
        adminNote: '',
      },
    };
  }

  app.post('/api/requests/:kind', requireAppKey, requireUser, (req, res) => {
    const kind = req.params.kind;
    const coll = collection(kind);
    if (!coll) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const result = sanitizeRequest(kind, req.body || {}, req.user);
    if (result.error) return res.status(400).json({ error: result.error, code: 'INVALID_INPUT' });
    const existing = coll[result.value.id];
    if (existing) {
      if (existing.userId !== req.user.userId) {
        return res.status(409).json({ error: 'Request id conflict.', code: 'CONFLICT' });
      }
      return res.json({ ok: true, request: existing, duplicate: true });
    }
    const userOpen = Object.values(coll).filter((r) => r.userId === req.user.userId && r.status === 'pending').length;
    if (userOpen >= 30) {
      return res.status(429).json({ error: 'Too many open requests.', code: 'RATE_LIMITED' });
    }
    coll[result.value.id] = result.value;
    saveStore(store);
    if (kind === 'shipping') events.emit('shipping.created', result.value);
    return res.json({ ok: true, request: result.value });
  });

  app.post('/api/requests/:kind/:id/cancel', requireAppKey, requireUser, (req, res) => {
    const coll = collection(req.params.kind);
    const item = coll && coll[str(req.params.id, 64)];
    if (!item || item.userId !== req.user.userId) {
      return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    }
    if (['delivered', 'cancelled', 'rejected'].includes(item.status)) {
      return res.status(409).json({ error: 'Request can no longer be cancelled.', code: 'CONFLICT' });
    }
    // مثل أوبر: بعد استلام العميل أو الطلبية لا يُلغى المشوار من التطبيق.
    if (req.params.kind === 'shipping' && item.status === 'onTheWay') {
      return res.status(409).json({ error: 'بدأت الرحلة، لا يمكن الإلغاء الآن. تواصل مع السائق.', code: 'CONFLICT' });
    }
    const hadDriver = req.params.kind === 'shipping' && item.driverId && item.status === 'assigned';
    item.status = 'cancelled';
    item.cancelReason = str(req.body && req.body.reason, 120);
    item.cancelledBy = 'customer';
    item.updatedAt = new Date().toISOString();
    if (hadDriver) {
      notify({
        title: 'أُلغي المشوار ❌',
        body: `ألغى العميل ${item.itemTitle || 'الطلب'}${item.cancelReason ? ` — ${item.cancelReason}` : ''}`,
        audience: item.driverId,
        kind: 'request',
        ref: item.id,
      });
    }
    saveStore(store);
    return res.json({ ok: true, request: item });
  });

  app.get('/api/requests/mine', requireAppKey, requireUser, (req, res) => {
    const mine = (coll) => Object.values(coll).filter((r) => r.userId === req.user.userId);
    res.json({ ok: true, purchase: mine(store.purchaseRequests), shipping: mine(store.shippingRequests) });
  });

  app.get('/api/wallet', requireAppKey, requireUser, (req, res) => {
    const txs = store.grants.filter((g) => g.userId === req.user.userId).slice(-200);
    res.json({ ok: true, balance: ledgerFor(req.user.userId).balance, transactions: txs });
  });

  app.get('/api/admin/requests', requirePerm('requests.view'), (req, res) => {
    const kind = str(req.query.kind, 16) || 'shipping';
    const coll = collection(kind);
    if (!coll) return res.status(400).json({ error: 'kind must be purchase or shipping.', code: 'INVALID_INPUT' });
    const status = str(req.query.status, 16);
    let list = Object.values(coll);
    if (status) list = list.filter((r) => r.status === status);
    list.sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)));
    // من يدير الطلبات يحتاج رقم التواصل للتنسيق؛ المشاهد فقط يراه مُقنَّعاً.
    const full = hasPerm(req.admin, 'users.phone') || hasPerm(req.admin, 'requests.manage');
    // أكواد الاستلام والتسليم سرية بين المرسل والمستلم والسائق، ولا تظهر في لوحة الإدارة.
    const shown = list.slice(0, 500).map((r) => {
      const { pickupCode, deliveryCode, ...rest } = r;
      const out = { ...rest, hasCodes: Boolean(pickupCode || deliveryCode) };
      if (full) return out;
      return { ...out, phone: maskPhone(r.phone), contactPhone: r.contactPhone ? maskPhone(r.contactPhone) : r.contactPhone };
    });
    res.json({ ok: true, total: list.length, requests: shown });
  });

  const STATUS_TEXT = {
    accepted: 'قُبل طلب الشراء',
    rejected: 'رُفض طلب الشراء',
    assigned: 'تم تعيين سائق لطلب الشحن',
    onTheWay: 'السائق في الطريق إليك',
    delivered: 'تم توصيل الشحنة',
    cancelled: 'أُلغي الطلب',
  };

  app.patch('/api/admin/requests/:kind/:id', requirePerm('requests.manage'), (req, res) => {
    const kind = req.params.kind;
    const coll = collection(kind);
    const item = coll && coll[str(req.params.id, 64)];
    if (!item) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const body = req.body || {};
    const allowed = kind === 'purchase' ? PURCHASE_STATUSES : SHIPPING_STATUSES;
    const before = item.status;
    if (body.status !== undefined) {
      if (!allowed.includes(body.status)) {
        return res.status(400).json({ error: 'Invalid status.', code: 'INVALID_INPUT' });
      }
      item.status = body.status;
    }
    if (kind === 'shipping') {
      if (body.driverName !== undefined) item.driverName = str(body.driverName, 80);
      if (body.driverPhone !== undefined) item.driverPhone = str(body.driverPhone, 32);
      if (body.finalCost !== undefined) {
        const cost = body.finalCost === null ? null : num(body.finalCost, 0, 1e7);
        if (body.finalCost !== null && cost === null) {
          return res.status(400).json({ error: 'Invalid final cost.', code: 'INVALID_INPUT' });
        }
        item.finalCost = cost;
      }
      // عند التوصيل تُسجَّل عمولة التطبيق على السائق (الدفع كاش بين العميل والسائق).
      if (item.status === 'delivered' && before !== 'delivered') recordCommission(store, item);
    }
    if (body.adminNote !== undefined) item.adminNote = str(body.adminNote, 300);
    item.updatedAt = new Date().toISOString();
    if (item.status !== before && STATUS_TEXT[item.status]) {
      const title = item.listingTitle || item.itemTitle || '';
      notify({
        title: STATUS_TEXT[item.status],
        body:
          title +
          (item.driverName ? ` • السائق: ${item.driverName}${item.driverPhone ? ' ' + item.driverPhone : ''}` : '') +
          (item.adminNote ? ` • ${item.adminNote}` : ''),
        audience: item.userId,
        kind,
        ref: item.id,
        by: req.admin.username,
      });
    }
    audit(req, `request.${kind}.update`, { id: item.id, status: item.status });
    saveStore(store);
    return res.json({ ok: true, request: item });
  });

  // سجل العمليات: تصفية بالفئة والمسؤول والتاريخ والبحث، مع صفحات (الأحدث أولاً).
  const AUDIT_CATEGORIES = {
    users: ['user', 'users', 'ban', 'kyc', 'name', 'moderator', 'partner', 'badge'],
    market: ['listing', 'comment', 'job', 'cv', 'report'],
    money: ['grant', 'coins', 'payment', 'paypal', 'cosmetic', 'ids', 'package', 'pricing'],
    content: ['appearance', 'content', 'ui', 'geo', 'messages', 'library', 'storage', 'branding'],
    app: ['app-config', 'config', 'maps', 'ambience', 'appPermissions', 'versions', 'popup', 'notification', 'integrations'],
    security: ['admin', 'keys', 'reauth', 'login', 'password'],
  };
  const categoryOf = (action) => {
    const head = String(action || '').split('.')[0];
    for (const [cat, prefixes] of Object.entries(AUDIT_CATEGORIES)) if (prefixes.includes(head)) return cat;
    return 'other';
  };
  app.get('/api/admin/audit', requirePerm('audit.view'), (req, res) => {
    const q = str(req.query.q, 60).toLowerCase();
    const cat = str(req.query.category, 20);
    const by = str(req.query.by, 60);
    const from = Date.parse(String(req.query.from || '')) || 0;
    const to = Date.parse(String(req.query.to || '')) || 0;
    const limit = Math.max(10, Math.min(300, parseInt(req.query.limit, 10) || 100));
    const offset = Math.max(0, parseInt(req.query.offset, 10) || 0);
    const all = store.auditLog.slice().reverse();
    const actors = {};
    const categories = {};
    for (const e of all) {
      actors[e.by] = (actors[e.by] || 0) + 1;
      const c = categoryOf(e.action);
      categories[c] = (categories[c] || 0) + 1;
    }
    let list = all;
    if (cat) list = list.filter((e) => categoryOf(e.action) === cat);
    if (by) list = list.filter((e) => e.by === by);
    if (from) list = list.filter((e) => Date.parse(e.at) >= from);
    if (to) list = list.filter((e) => Date.parse(e.at) <= to + 86400000 - 1);
    if (q) list = list.filter((e) => `${e.action} ${e.by} ${JSON.stringify(e.details || {})}`.toLowerCase().includes(q));
    res.json({
      ok: true,
      total: list.length,
      entries: list.slice(offset, offset + limit).map((e) => ({ ...e, category: categoryOf(e.action) })),
      actors,
      categories,
      hasMore: offset + limit < list.length,
    });
  });

  /// يمنح هدية الترحيب مرة واحدة لكل مستخدم جديد.
  function welcomeBonus(userId) {
    const coins = Number(store.appConfig.welcomeBonusCoins) || 0;
    if (coins <= 0 || store.grants.some((g) => g.userId === userId && g.type === 'WELCOME')) return;
    store.grants.push({
      id: 'g' + crypto.randomBytes(8).toString('hex'),
      type: 'WELCOME',
      source: 'system',
      userId,
      coins,
      reason: 'هدية الترحيب',
      recordedAt: new Date().toISOString(),
    });
  }

  /// يخصم عملات من محفظة المستخدم على السيرفر. يعيد null عند نقص الرصيد.
  function spend(userId, coins, reason, ref = null) {
    const amount = Math.max(0, Math.round(Number(coins) || 0));
    if (amount === 0) return { id: null, coins: 0 };
    if (ledgerFor(userId).balance < amount) return null;
    const entry = {
      id: 'g' + crypto.randomBytes(8).toString('hex'),
      type: 'SPEND',
      source: 'app',
      userId,
      coins: amount,
      reason: str(reason, 200),
      ref,
      recordedAt: new Date().toISOString(),
    };
    store.grants.push(entry);
    return entry;
  }

  /// مسؤول صالح يملك صلاحية معينة (لعرض مرفقات التوثيق الخاصة).
  function adminWithPerm(req, perm) {
    const admin = resolveAdmin(req);
    return admin && hasPerm(admin, perm) ? admin : null;
  }

  /** صلاحيات المشرف الفعلية (بعد ترقية الصلاحيات القديمة) ليُخفي التطبيق ما ليس من صلاحياته. */
  const moderatorPermissions = (user) => {
    const m = moderatorOf(user);
    return m ? m.permissions : [];
  };

  return { requirePerm, requireUser, optionalUser, audit, notify, ledgerFor, spend, welcomeBonus, adminWithPerm, resolveAdmin, hasPerm, moderatorPermissions, requireReauth };
}

module.exports = {
  events,
  maskPhone,
  phoneFor,
  liveSection,
  PERMISSION_GROUPS,
  STAFF_PORTAL_BLOCKED,
  registerAdminAndRequestRoutes,
  publicUserRecord,
  hashPassword,
  checkPassword,
  str,
  num,
  geo,
  httpsUrl,
  DEFAULT_APP_CONFIG,
  DEFAULT_APPEARANCE,
  DEFAULT_CONTENT,
  PERMISSIONS,
  ROLE_TEMPLATES,
};
