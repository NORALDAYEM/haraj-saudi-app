'use strict';
// مخطط الإعدادات الموحد: كل مفتاح تتحكم به الإدارة بنوعه وحدوده وعنوانه وصلاحيته.
// المفاتيح القائمة تحمل path فتبقى قيمتها في مكانها الأصلي (appConfig وpricingRules وridePricing)،
// والجديدة تُحفظ في store.control.values. هذا الملف هو المصدر الوحيد للحدود.

const { ACTIONS, WHO } = require('./user_actions');
const { listError } = require('./word_filter');

const FLAG = ['features.toggle', 'settings.edit'];
const MODES = [
  { id: 'required', label: 'إجباري' },
  { id: 'optional', label: 'اختياري' },
  { id: 'off', label: 'متوقف' },
];

const GROUPS = [
  { id: 'critical', title: 'التشغيل الحرج', icon: 'warning' },
  { id: 'features', title: 'تشغيل وإيقاف الخصائص', icon: 'toggle_on' },
  { id: 'actions', title: 'من يستطيع ماذا', icon: 'admin_panel_settings' },
  { id: 'pricing', title: 'الأسعار والعملات', icon: 'payments' },
  { id: 'listings', title: 'الإعلانات والوسائط', icon: 'sell' },
  { id: 'auctions', title: 'المزادات', icon: 'gavel' },
  { id: 'stores', title: 'متاجر حسابات الأعمال', icon: 'storefront' },
  { id: 'jobs', title: 'الوظائف والسير الذاتية', icon: 'work' },
  { id: 'rides', title: 'المشاوير والتوصيل', icon: 'local_taxi' },
  { id: 'social', title: 'التواصل والدردشة', icon: 'forum' },
  { id: 'privacy', title: 'خصوصية الملف الشخصي', icon: 'shield' },
  { id: 'support', title: 'الدعم والبلاغات', icon: 'support_agent' },
  { id: 'uploads', title: 'حدود الرفع', icon: 'upload' },
  { id: 'client', title: 'سرعة تحديث التطبيق', icon: 'speed' },
  { id: 'messages', title: 'الإعلانات العامة للمستخدمين', icon: 'campaign' },
  { id: 'versions', title: 'الإصدارات والتحديث', icon: 'system_update' },
  { id: 'share', title: 'المشاركة والتحميل', icon: 'share' },
  { id: 'security', title: 'الأمان والدخول', icon: 'lock' },
  { id: 'words', title: 'الكلمات المحظورة', icon: 'block' },
  { id: 'monitor', title: 'المراقبة والتنبيهات', icon: 'monitor_heart' },
  { id: 'database', title: 'قاعدة البيانات', icon: 'storage' },
  { id: 'adminApp', title: 'أمان تطبيق الإدارة وهويته', icon: 'admin_panel_settings' },
];

const DEFS = [];
const add = (group, perm, extra, rows) => {
  for (const [key, type, def, label, opt = {}] of rows) {
    const root = key.split('.')[0];
    DEFS.push({
      key,
      type,
      default: def,
      label,
      help: '',
      min: undefined,
      max: undefined,
      unit: '',
      group,
      perms: Array.isArray(perm) ? perm : [perm],
      sensitive: false,
      public: false,
      path: ['appConfig', 'pricingRules', 'ridePricing'].includes(root) ? key : null,
      ...extra,
      ...opt,
    });
  }
};
const r = (min, max, unit = '', help = '', more = {}) => ({ min, max, unit, help, ...more });
const coins = (help = '') => r(0, 100000, 'عملة', help);

add('critical', 'app.critical', { sensitive: true }, [
  ['appConfig.maintenanceMode', 'bool', false, 'وضع الصيانة', { help: 'يوقف التطبيق عن المستخدمين، ويبقى متاحاً للمشرفين.' }],
  ['appConfig.enablePayPal', 'bool', true, 'الشحن عبر PayPal', { help: 'إيقافه يمنع بدء عمليات دفع جديدة، ولا يمس عملية بدأت.' }],
  ['appConfig.passwordLogin', 'bool', true, 'الدخول بكلمة المرور'],
  ['appConfig.kycEnabled', 'bool', true, 'توثيق الهوية'],
  ['appConfig.requireKycToBid', 'bool', false, 'اشتراط التوثيق للمزايدة'],
]);
// متطلبات الهوية: من يملك تشغيل الخصائص فقط لا يعدّلها (app.critical تصله بالترحيل).
add('critical', 'settings.edit', { sensitive: true }, [
  ['appConfig.kycDocumentPhoto', 'enum', 'required', 'صورة وثيقة الهوية عند التوثيق', { options: MODES }],
  ['appConfig.kycSelfieVideo', 'enum', 'optional', 'فيديو السيلفي عند التوثيق', { options: MODES }],
]);
add('features', FLAG, {}, [
  ['appConfig.enableAuctions', 'bool', true, 'المزادات'],
  ['appConfig.enableRentals', 'bool', true, 'الإيجار والحجز'],
  ['appConfig.enableShipping', 'bool', true, 'طلب سيارات الشحن'],
  ['appConfig.enableLiveTracking', 'bool', true, 'مشاركة الموقع المباشر'],
  ['appConfig.notificationSound', 'bool', true, 'نغمة حراج مع الإشعارات'],
  ['appConfig.enableJobs', 'bool', true, 'قسم الوظائف'],
  ['appConfig.enableCandidates', 'bool', true, 'البحث عن موظفين'],
  ['appConfig.enableRides', 'bool', true, 'المشاوير'],
  ['appConfig.enableParcels', 'bool', true, 'توصيل الطرود'],
  ['notices.panel', 'bool', true, 'الجرس يفتح نافذة منسدلة', { public: true, path: null, help: 'إيقافها يفتح صفحة الإشعارات مباشرة.' }],
  ['appConfig.enablePokes', 'bool', true, 'النكز'],
  ['appConfig.enableDirectChats', 'bool', true, 'المراسلة الخاصة'],
  ['appConfig.enableFriendRequests', 'bool', true, 'طلبات الصداقة'],
  ['appConfig.enableIdStore', 'bool', true, 'متجر الأرقام المميزة'],
  ['appConfig.enableCosmeticStore', 'bool', true, 'متجر الزينة'],
  ['appConfig.enableComments', 'bool', true, 'التعليقات'],
  ['appConfig.enableReactions', 'bool', true, 'التفاعلات'],
  ['appConfig.paypalCardFirst', 'bool', true, 'فتح الدفع على إدخال البطاقة مباشرة'],
  ['appConfig.paypalPrefill', 'bool', true, 'تعبئة بيانات المشتري في صفحة الدفع'],
  ['appConfig.mapsUseGoogle', 'bool', true, 'خرائط Google عند ضبط مفتاحها'],
]);
add('features', ['maps.manage', 'settings.edit'], {}, [
  ['appConfig.mapsProvider', 'enum', 'auto', 'مزوّد الخرائط', {
    options: [{ id: 'auto', label: 'تلقائي' }, { id: 'google', label: 'Google' }, { id: 'tomtom', label: 'TomTom' }, { id: 'osm', label: 'OpenStreetMap' }],
  }],
]);
add('pricing', 'pricing.edit', { sensitive: true }, [
  ['payments.sarPerUsd', 'number', 3.75, 'سعر الدولار بالريال', r(3, 5, 'ريال', 'يحوّل سعر الشحن بالريال إلى الدولار الذي يحصّله PayPal.', { public: true })],
  ['payments.topupMaxOpen', 'int', 3, 'أكثر طلبات شحن بالتحويل بانتظار المراجعة للمستخدم', r(1, 50, 'طلب')],
  ['test.coins', 'int', 500, 'رصيد كل حساب تجربة عند إنشائه', r(0, 100000, 'عملة', 'لحسابات التجربة التي تفتحها من صفحة المستخدم.')],
  ['appConfig.listingsPaid', 'bool', true, 'نشر الإعلانات بالعملات', { help: 'إيقافه يجعل النشر مجانياً.' }],
  ['pricingRules.standardAdCostCoins', 'int', 15, 'سعر الإعلان العادي', coins()],
  ['pricingRules.featuredAdCostCoins', 'int', 40, 'سعر الإعلان المميز', coins()],
  ['pricingRules.bumpCostCoins', 'int', 5, 'سعر رفع الإعلان لأعلى', coins()],
  ['pricingRules.auctionEntryFeeCoins', 'int', 10, 'رسوم دخول المزاد', coins()],
  ['pricingRules.adDurationDays', 'int', 30, 'مدة الإعلان', r(1, 365, 'يوم')],
  ['pricingRules.featuredDurationDays', 'int', 7, 'مدة تمييز الإعلان', r(1, 365, 'يوم')],
  ['pricingRules.seekerPostCostCoins', 'int', 5, 'سعر نشر إعلان باحث عن عمل', coins()],
  ['pricingRules.jobFeatureCostCoins', 'int', 30, 'سعر تمييز إعلان وظيفة', coins()],
  ['pricingRules.jobFeatureDays', 'int', 7, 'مدة تمييز الوظيفة', r(1, 365, 'يوم')],
  ['pricingRules.jobBumpCostCoins', 'int', 5, 'سعر رفع إعلان الوظيفة', coins()],
  ['pricingRules.nameChangeCostCoins', 'int', 0, 'سعر تغيير الاسم', coins('0 = مجاني.')],
  ['pricingRules.chatMediaCostCoins', 'int', 0, 'سعر إرسال وسائط في الدردشة', coins('0 = مجاني.')],
  ['pricingRules.coinPriceHalalas', 'int', 38, 'سعر العملة الواحدة', r(0, 100000, 'هللة', '0 يوقف الشحن الحر.')],
  ['pricingRules.customMinCoins', 'int', 20, 'أقل عدد في الشحن الحر', r(1, 1000000, 'عملة')],
  ['pricingRules.customMaxCoins', 'int', 100000, 'أكبر عدد في الشحن الحر', r(1, 1000000, 'عملة')],
  ['appConfig.welcomeBonusCoins', 'int', 50, 'هدية الترحيب', coins()],
  ['appConfig.driverAcceptFeeCoins', 'int', 0, 'رسوم قبول السائق للطلب', coins()],
  ['appConfig.partnerListingCostCoins', 'int', 10, 'سعر نشر إعلان لحسابات الأعمال', coins()],
  ['appConfig.partnerUpgradeCostCoins', 'int', 0, 'سعر الترقية لحساب أعمال', coins('0 = مجانية.')],
  ['appConfig.jobPostCostCoins', 'int', 0, 'سعر نشر وظيفة', coins()],
]);
add('listings', 'settings.edit', {}, [
  ['appConfig.minPhotos', 'int', 4, 'أقل عدد صور للإعلان', r(0, 20, 'صورة')],
  ['appConfig.maxPhotos', 'int', 10, 'أكثر عدد صور للإعلان', r(1, 20, 'صورة')],
  ['appConfig.videoMode', 'enum', 'required', 'فيديو الإعلان', { options: MODES }],
  ['appConfig.maxVideoMB', 'int', 25, 'أكبر حجم للفيديو', r(1, 50, 'ميجا')],
  ['appConfig.maxVideoSeconds', 'int', 60, 'أطول مدة للفيديو', r(5, 300, 'ثانية')],
]);
add('listings', 'limits.manage', { public: true }, [
  ['listings.maxActive', 'int', 50, 'أقصى إعلانات نشطة لكل مستخدم', r(1, 500, 'إعلان')],
  ['listings.titleMin', 'int', 3, 'أقل طول لعنوان الإعلان', r(1, 20, 'حرف')],
  ['listings.titleMax', 'int', 100, 'أقصى طول لعنوان الإعلان', r(20, 100, 'حرف')],
  ['listings.descMax', 'int', 2000, 'أقصى طول لوصف الإعلان', r(200, 5000, 'حرف')],
  ['listings.descMin', 'int', 0, 'أقل طول لوصف الإعلان', r(0, 200, 'حرف', 'صفر يجعل الوصف اختيارياً. رقم أكبر يجعله إلزامياً ويُظهر خانته ولو أُخفيت من «ترتيب الشاشات».')],
]);
add('auctions', 'limits.manage', { public: true }, [
  ['auction.maxHours', 'int', 336, 'أطول مدة للمزاد', r(1, 720, 'ساعة')],
  ['auction.antiSnipeSec', 'int', 120, 'تمديد المزاد عند المزايدة المتأخرة', r(0, 900, 'ثانية', '0 يوقف التمديد.')],
]);
add('jobs', 'settings.edit', {}, [
  ['appConfig.jobExpiryDays', 'int', 30, 'مدة إعلان الوظيفة', r(1, 365, 'يوم')],
  ['appConfig.maxJobsPerUser', 'int', 20, 'أقصى وظائف نشطة لكل مستخدم', r(1, 500, 'وظيفة')],
  ['appConfig.maxCvsPerUser', 'int', 5, 'أقصى سير ذاتية لكل مستخدم', r(1, 20, 'سيرة')],
]);
add('jobs', 'limits.manage', {}, [
  ['jobs.invitesPerDay', 'int', 30, 'دعوات المرشحين في اليوم', r(1, 200, 'دعوة')],
  ['jobs.reinviteDays', 'int', 7, 'المدة قبل دعوة المرشح نفسه', r(1, 60, 'يوم')],
  ['jobs.titleMax', 'int', 90, 'أقصى طول لعنوان الوظيفة', r(20, 120, 'حرف', '', { public: true })],
  ['jobs.descMax', 'int', 3000, 'أقصى طول لوصف الوظيفة', r(200, 5000, 'حرف', '', { public: true })],
  ['jobs.applyMax', 'int', 1500, 'أقصى طول لرسالة التقديم', r(100, 3000, 'حرف', '', { public: true })],
  ['jobs.cvSummaryMax', 'int', 1500, 'أقصى طول لنبذة السيرة الذاتية', r(100, 3000, 'حرف', '', { public: true })],
]);
add('rides', 'settings.edit', {}, [
  ['appConfig.driverRadiusKm', 'int', 30, 'نطاق البحث عن سائق', r(1, 500, 'كم')],
  ['appConfig.rideSearchTimeoutSec', 'int', 180, 'مهلة البحث عن سائق في التطبيق', r(30, 1800, 'ثانية')],
]);
add('stores', 'settings.edit', {}, [
  ['store.staffOn', 'bool', true, 'موظفون لحسابات الأعمال', { help: 'صاحب المتجر يدعو موظفيه بأرقامهم، ولكل موظف حسابه وصلاحياته. إيقافه يقطع وصول كل الموظفين فوراً.', public: true }],
  ['store.alert', 'bool', true, 'شاشة استقبال الطلب للمتجر', { public: true, help: 'تظهر فوق أي صفحة بتفاصيل الطلب ونغمة متكررة حتى القبول أو الاعتذار. النغمة من «الصوتيات».' }],
  ['store.pollSec', 'int', 10, 'كل كم ثانية يُسأل عن طلب جديد والتطبيق مفتوح', r(5, 120, 'ثانية', '', { public: true })],
  ['store.autoRejectMin', 'int', 0, 'الاعتذار تلقائياً إن لم يرد المتجر خلال', r(0, 1440, 'دقيقة', 'صفر يعني بلا مهلة.', { public: true })],
  ['store.rejectReason', 'bool', false, 'سبب الاعتذار عن الطلب إجباري', { public: true }],
  ['store.prepTime', 'enum', 'optional', 'مدة التحضير عند قبول الطلب', { public: true, options: [{ id: 'off', label: 'متوقفة' }, { id: 'optional', label: 'اختيارية' }, { id: 'required', label: 'إجبارية' }] }],
  ['store.hoursOn', 'bool', true, 'ساعات العمل والإغلاق', { public: true, help: 'لا يُستقبل طلب والمتجر مغلق. إيقافها يفتح كل المتاجر دائماً.' }],
  ['store.hoursRequired', 'bool', false, 'ساعات العمل إجبارية', { public: true, help: 'لا يستقبل المتجر طلبات حتى يحدد ساعاته.' }],
  ['store.stockOn', 'bool', true, 'مخزون الأصناف', { public: true, help: 'تنقص الكمية مع كل طلب وتعود إن أُلغي، ولا يُطلب ما نفد.' }],
  ['store.stockRequired', 'bool', false, 'الكمية المتوفرة إجبارية لكل صنف جديد', { public: true }],
  ['store.lowStock', 'int', 3, 'تنبيه المتجر إن وصلت الكمية إلى', r(0, 1000, 'قطعة', 'صفر يوقف التنبيه.')],
  ['store.salesOn', 'bool', true, 'العروض والخصومات', { public: true, help: 'سعر عرض لكل صنف، وخصم على المتجر كله. إيقافها يعيد الأسعار الأصلية فوراً.' }],
  ['store.maxSale', 'int', 90, 'أعلى نسبة خصم', r(1, 99, '%', '', { public: true })],
  ['store.screensOn', 'bool', true, 'شاشات طلبات بحساب خاص للجهاز', { public: true, help: 'صاحب المتجر ينشئ شاشة لتابلت الكاشير أو المطبخ وتُفتح برمز تفعيل. إيقافها يقطع كل الشاشات فوراً.' }],
  ['store.maxScreens', 'int', 5, 'أكثر عدد شاشات طلبات لكل متجر', r(1, 50, 'شاشة')],
  ['store.screenCodeMin', 'int', 15, 'مدة صلاحية رمز تفعيل الشاشة', r(2, 1440, 'دقيقة')],
  ['store.screenDays', 'int', 365, 'تبقى الشاشة مرتبطة بالجهاز', r(1, 730, 'يوم')],
  ['store.printOn', 'bool', true, 'طباعة الطلبات', { public: true, help: 'زر الطباعة والطباعة التلقائية في شاشة الطلبات.' }],
  ['store.invoicesOn', 'bool', true, 'الفواتير والتقارير المالية', { public: true, help: 'فاتورة برقم لا يتكرر لكل بيع مكتمل، وتقرير بيع وشراء وديون لكل حساب.' }],
  ['store.invoicePrefix', 'text', 'INV', 'بداية رقم الفاتورة', { max: 8, help: 'حروف إنجليزية وأرقام، مثل INV-2026-000001. يسري على الفواتير الجديدة.' }],
  ['store.invoiceNote', 'text', '', 'سطر أسفل الفاتورة', { public: true, max: 200, help: 'مثل سياسة الاستبدال. يُترك فارغاً لإخفائه.' }],
  ['ids.emblems', 'bool', true, 'شعارات التميز بجانب الرقم', { help: 'تُمنح تلقائياً حسب مشتريات المنتجات المميزة ولا تُباع. مبالغها في صفحة الأرقام المميزة.' }],
  ['ids.minLength', 'int', 5, 'أقل عدد خانات للرقم المميز المعروض للبيع', { min: 3, max: 8, help: 'الأرقام الأقصر محجوزة للإداريين، وتُمنح من صفحة الأرقام المميزة فقط.' }],
  ['ids.reserveSame', 'int', 6, 'حجز الأرقام المتشابهة كلها للإداريين حتى طول', { min: 0, max: 8, help: 'مثل 55555 و777777. اكتب 0 لعرضها للبيع.' }],
  ['store.receiptNote', 'text', '', 'سطر أسفل ورقة الطلب المطبوعة', { public: true, max: 120, help: 'مثل: شكراً لطلبك. يُترك فارغاً لإخفائه.' }],
  ['store.costsOn', 'bool', true, 'تكلفة الأصناف ونسبة الربح', { public: true, help: 'لا يراها إلا صاحب المتجر، ويُحسب منها سعر البيع والربح.' }],
  ['store.instantOn', 'bool', true, 'البيع الفوري داخل المتجر', { public: true, help: 'يسجل التاجر بيعاً مباشراً فينقص المخزون فوراً.' }],
  ['store.debtsOn', 'bool', true, 'المديونيات', { public: true, help: 'ديون المتاجر على عملائها، والديون بين المستخدمين، ودفعاتها.' }],
  ['store.maxDebtors', 'int', 2000, 'أكثر عدد عملاء في دفتر المديونيات', r(1, 20000, 'عميل')],
  ['store.maxStaff', 'int', 10, 'أكثر عدد موظفين لكل متجر', r(1, 200, 'موظف')],
  ['store.maxSections', 'int', 20, 'أكثر عدد أقسام داخل المتجر', r(1, 60, 'قسم')],
  ['store.maxItems', 'int', 300, 'أكثر عدد أصناف معروضة لكل متجر', r(1, 2000, 'صنف')],
  ['store.itemDays', 'int', 365, 'مدة بقاء صنف المتجر معروضاً', r(1, 3650, 'يوم')],
  ['store.minPhotos', 'int', 1, 'أقل عدد صور لصنف المتجر', r(0, 10, 'صورة')],
  ['store.maxGroups', 'int', 8, 'أكثر عدد مجموعات إضافات للصنف', r(1, 20, 'مجموعة', 'مثل: المقبلات، الحجم، الصلصات.')],
  ['store.maxOptions', 'int', 20, 'أكثر عدد خيارات في المجموعة', r(1, 60, 'خيار')],
]);
add('rides', 'settings.edit', {}, [
  ['rides.rideCodes', 'bool', true, 'رمز الركوب والوصول في المشاوير', { help: 'لا يبدأ السائق المشوار ولا ينهيه إلا برمز من الراكب. يسري على الطلبات الجديدة.' }],
  ['rides.codesParcel', 'bool', true, 'رمز الاستلام والتسليم للطرود', { help: 'إيقافه يكتفي بتأكيد المندوب. الطلبات القائمة تبقى برموزها.' }],
  ['rides.codesTransport', 'bool', true, 'رمز الاستلام والتسليم لنقل العفش والسطحة', { help: 'إيقافه يكتفي بتأكيد السائق. الطلبات القائمة تبقى برموزها.' }],
  ['rides.codesDelivery', 'bool', true, 'رمز الاستلام والتسليم لطلبات المتاجر والمطاعم', { help: 'إيقافه يكتفي بتأكيد المندوب. الطلبات القائمة تبقى برموزها.' }],
  ['rides.codeSteps', 'enum', 'both', 'خطوات الرمز', { options: [{ id: 'both', label: 'الاستلام والتسليم' }, { id: 'delivery', label: 'التسليم فقط' }, { id: 'pickup', label: 'الاستلام فقط' }], help: 'في المشاوير: الركوب والوصول.' }],
  ['rides.handoverPhotos', 'bool', true, 'صور الطلبية إجبارية قبل التوصيل وبعده', { help: 'للطرود ونقل العفش. إن أوقفت الرموز وأبقيت الصور فيلزم أن يحدّث السائقون تطبيقهم أولاً.' }],
  ['rides.codeTries', 'int', 5, 'محاولات الرمز الخاطئة قبل الإيقاف', r(3, 20, 'محاولة')],
  ['rides.codeLockMin', 'int', 10, 'مدة الإيقاف بعد المحاولات الخاطئة', r(1, 120, 'دقيقة')],
  ['rides.jobAlert', 'bool', true, 'شاشة استقبال الطلب للسائق والمندوب', { public: true, help: 'تظهر فوق أي صفحة بخريطة الطلب وسعره ونغمة متكررة حتى القبول أو الرفض أو انتهاء المهلة.' }],
  ['rides.pickServices', 'bool', true, 'السائق يختار أنواع الطلبات التي تصله', { public: true, help: 'إيقافه يرسل له كل ما يناسب مركبته.' }],
  ['rides.vehicleMatch', 'bool', true, 'الطلب للسيارة المناسبة فقط', { help: 'يصل لأقرب مركبة بالمواصفات المطلوبة أو أكبر منها في الطلبات الصغيرة. إيقافه يرسله لكل القريبين.' }],
  ['cart.delivery', 'bool', true, 'التوصيل في المتاجر', { public: true, help: 'إيقافه يجعل كل طلبات المتاجر استلاماً من المتجر. ويستطيع كل متجر إيقاف توصيله وحده.' }],
  ['cart.courier', 'bool', true, 'توصيل طلبات السلة بمندوب التطبيق', { public: true, help: 'تُحسب أجرة التوصيل عند الطلب ويصل لأقرب مندوب. إيقافه يجعل التوصيل على المطعم أو المتجر.' }],
  ['cart.courierWhen', 'enum', 'accepted', 'متى يُطلب المندوب', { options: [{ id: 'accepted', label: 'عند قبول البائع' }, { id: 'ready', label: 'عند جاهزية الطلب' }] }],
  ['cart.motorcycleMax', 'int', 10, 'أكثر عدد قطع يحملها الدباب', r(0, 100, 'قطعة', 'ما زاد عنها يذهب لسيارة. صفر يعني سيارة دائماً.')],
  ['cart.receipt', 'enum', 'optional', 'فاتورة الدفع من المندوب', { options: [{ id: 'required', label: 'إجبارية قبل التحرك' }, { id: 'optional', label: 'اختيارية' }, { id: 'off', label: 'متوقفة' }], help: 'يصوّر المندوب فاتورة المتجر ويكتب المبلغ الذي دفعه، ويراها العميل والمتجر والإدارة.' }],
  ['cart.receiptGap', 'int', 1, 'فرق مبلغ الفاتورة الذي ينبّه الإدارة', r(0, 1000, 'ريال', 'يصل التنبيه إذا زاد الفرق بين الفاتورة وقيمة الطلب عن هذا الرقم.')],
  ['cart.maxOpen', 'int', 10, 'أقصى طلبات سلة بانتظار القبول للمستخدم', r(1, 100, 'طلب')],
  ['rides.liveRequired', 'bool', true, 'الموقع المباشر إجباري للسائق والمندوب', { help: 'بلا موقع مباشر لا تصله طلبات ولا يقبلها ولا يبدأ التوصيل.' }],
  ['rides.liveMaxAgeSec', 'int', 180, 'أقصى عمر للموقع حتى يُعد مباشراً', r(60, 1800, 'ثانية')],
  ['rides.liveLostAlert', 'bool', true, 'تنبيه السائق إن انقطع موقعه أثناء الطلب'],
  ['rides.partiesTrack', 'bool', true, 'المستلم والبائع يتتبعان المندوب', { help: 'المستلم حتى التسليم، والبائع حتى الاستلام منه فقط. صاحب الطلب يتتبع دائماً.' }],
  ['rides.lateAlerts', 'bool', true, 'تنبيه المشرفين عند تأخر المندوب', { help: 'يصل لكل مشرف يرى الطلبات، ويظهر في لوحة المعلومات.' }],
  ['rides.pickupLateMin', 'int', 90, 'مهلة استلام الطلبية بعد قبولها', r(10, 1440, 'دقيقة')],
  ['rides.deliveryLateMin', 'int', 60, 'مهلة التسليم فوق وقت الطريق', r(10, 1440, 'دقيقة')],
  ['rides.lateRepeatMin', 'int', 60, 'تكرار التنبيه حتى المتابعة', { ...r(0, 1440, 'دقيقة'), help: 'صفر يعني تنبيهاً واحداً فقط.' }],
]);
add('rides', 'limits.manage', {}, [
  ['rides.maxCandidates', 'int', 20, 'عدد السائقين قبل النشر للجميع', r(1, 50, 'سائق')],
]);
add('rides', 'ridePricing.edit', { sensitive: true }, [
  ['ridePricing.commissionPercent', 'number', 10, 'عمولة التطبيق', r(0, 50, '%')],
  ['ridePricing.counterLimitPercent', 'number', 20, 'أقصى تعديل للسعر من السائق', r(0, 100, '%')],
  ['ridePricing.roadFactor', 'number', 1.25, 'معامل مسافة الطريق', r(1, 2)],
  ['ridePricing.minKm', 'number', 2, 'أقل مسافة محتسبة', r(0, 50, 'كم')],
  ['ridePricing.helperFee', 'number', 100, 'أجرة العامل المساعد', r(0, 2000, 'ريال')],
  ['ridePricing.roundTo', 'number', 5, 'تقريب السعر', r(1, 100, 'ريال')],
  ['ridePricing.dispatchTimeoutSec', 'number', 45, 'مهلة السائق لقبول الطلب', r(15, 600, 'ثانية')],
  ['ridePricing.customerOfferTimeoutSec', 'number', 120, 'مهلة العميل للرد على السعر', r(30, 1800, 'ثانية')],
  ['ridePricing.maxDriverDuesSar', 'number', 500, 'حد مستحقات السائق قبل الإيقاف', r(0, 100000, 'ريال', '0 = بلا حد.')],
]);
add('social', 'limits.manage', {}, [
  ['chat.maxMessages', 'int', 500, 'الرسائل المحفوظة لكل محادثة', r(200, 1000, 'رسالة', 'تحذير: خفضه يحذف الرسائل الأقدم نهائياً، والتراجع لا يعيدها.', { sensitive: true })],
  ['presence.onlineSec', 'int', 180, 'مدة اعتبار المستخدم متصلاً', r(60, 900, 'ثانية')],
  ['listing.summaryCard', 'bool', true, 'بيانات الإعلان في بطاقة واحدة', { public: true, help: 'السعر والموقع وصاحب الإعلان في بطاقة واحدة. إيقافه يفصلها كما كانت.' }],
  ['listing.videoFirst', 'bool', false, 'الفيديو قبل الصور في صفحة الإعلان', { public: true, help: 'إيقافه يضع الفيديو بعد الصورة الأولى.' }],
  ['chat.listingCard', 'bool', true, 'إظهار الإعلان داخل المحادثة', { public: true, help: 'بطاقة بصورة الإعلان وسعره أعلى المحادثة وفي أول رسالة.' }],
  ['chat.textMax', 'int', 1000, 'أقصى طول للرسالة', r(200, 3000, 'حرف', 'ما زاد يُقص من النسخ القديمة.', { public: true })],
  ['chat.videoSec', 'int', 60, 'أقصى مدة لتصوير فيديو في المحادثة', r(10, 120, 'ثانية', 'ويبقى حد حجم الملف سارياً.', { public: true })],
  ['chat.voiceSec', 'int', 120, 'أقصى مدة للرسالة الصوتية', r(10, 300, 'ثانية', '', { public: true })],
  ['chat.deleteMessage', 'bool', true, 'حذف رسالة قبل قراءتها', { public: true, help: 'يحذفها المرسل من الطرفين ما دام الآخر لم يقرأها.' }],
  ['chat.deleteChat', 'bool', true, 'حذف المحادثة كاملة', { public: true, help: 'تُحذف ممن حذفها فقط، وتبقى عند الطرف الآخر.' }],
  ['chat.autoDeleteUser', 'bool', true, 'السماح للمستخدم بالحذف التلقائي لرسائله', { public: true, help: 'يختار مدة من إعدادات الرسائل، وتُحذف من عنده فقط.' }],
  ['chat.autoDeleteDays', 'int', 0, 'حذف كل الرسائل القديمة تلقائياً بعد', r(0, 3650, 'يوم', '0 = متوقف. تحذير: يحذف من كل المستخدمين نهائياً، المقروء وغيره، والتراجع لا يعيدها.', { public: true, sensitive: true })],
  ['chat.emoji', 'bool', true, 'زر الوجوه التعبيرية في المحادثة', { public: true }],
  ['chat.emojis', 'text', '', 'الوجوه المعروضة في اللوحة', { public: true, max: 1500, multiline: true, help: 'افصل بين كل وجه والآخر بمسافة، وتظهر بترتيبك. فارغ = المجموعة المعتادة.' }],
  ['comments.textMax', 'int', 1000, 'أقصى طول للتعليق', r(100, 2000, 'حرف', '', { public: true })],
  ['social.bioMax', 'int', 300, 'أقصى طول للنبذة الشخصية', r(50, 1000, 'حرف', '', { public: true })],
  ['comments.perMinute', 'int', 6, 'التعليقات في الدقيقة لكل مستخدم', r(1, 30, 'تعليق')],
  ['social.pokeCooldownMin', 'int', 10, 'المدة بين نكزتين للشخص نفسه', r(1, 1440, 'دقيقة')],
  ['social.maxFollowing', 'int', 2000, 'أقصى عدد متابَعين', r(100, 5000, 'حساب')],
  ['blocks.max', 'int', 1000, 'أقصى عدد محظورين', r(50, 2000, 'حساب')],
]);
add('support', 'limits.manage', {}, [
  ['reports.perDay', 'int', 20, 'البلاغات في اليوم لكل مستخدم', r(3, 100, 'بلاغ')],
  ['reports.detailsMax', 'int', 500, 'أقصى طول لتفاصيل البلاغ', r(100, 2000, 'حرف', '', { public: true })],
  ['kyc.videoSec', 'int', 15, 'مدة فيديو التوثيق', r(5, 30, 'ثانية', '', { public: true })],
  ['support.refs', 'bool', true, 'الدعم من داخل الطلب والإعلان', { public: true, help: 'زر «الدعم الفني» لكل طرف في الطلب، فتصل المشكلة للقسم المختص ومعها الطلب نفسه.' }],
  ['support.userPerMinute', 'int', 15, 'رسائل الدعم في الدقيقة لكل مستخدم', r(3, 60, 'رسالة')],
  ['support.guestPerHour', 'int', 30, 'طلبات الدعم للزائر في الساعة', r(5, 100, 'طلب')],
]);
add('uploads', 'limits.manage', {}, [
  ['uploads.filesPerDay', 'int', 80, 'الملفات المرفوعة في اليوم لكل مستخدم', r(5, 200, 'ملف')],
  ['uploads.videosPerDay', 'int', 10, 'الفيديوهات المرفوعة في اليوم لكل مستخدم', r(0, 20, 'فيديو')],
]);
add('client', 'limits.manage', { public: true }, [
  ['client.notifyRemindDays', 'int', 3, 'تذكير من لم يسمح بإشعارات الجوال', r(0, 30, 'يوم', 'يظهر عند فتح التطبيق كل هذه المدة حتى يسمح. صفر يوقف التذكير.')],
  ['client.homePollSec', 'int', 45, 'تحديث الإشعارات والرئيسية', r(30, 300, 'ثانية', 'القيمة الأصغر أسرع وأثقل على الخادم.')],
  ['client.chatPollSec', 'int', 5, 'تحديث المحادثة المفتوحة', r(3, 30, 'ثانية')],
  ['client.chatListPollSec', 'int', 20, 'تحديث قائمة المحادثات', r(10, 120, 'ثانية')],
  ['client.driverSendSec', 'int', 10, 'إرسال موقع السائق المباشر', r(5, 60, 'ثانية', 'القيمة الأصغر أدق وتستهلك بطارية أكثر.')],
  ['client.trackPollSec', 'int', 5, 'تحديث تتبع السائق', r(5, 60, 'ثانية')],
  ['client.auctionPollSec', 'int', 10, 'تحديث صفحة المزاد', r(5, 60, 'ثانية')],
  ['client.supportPollSec', 'int', 8, 'تحديث محادثة الدعم', r(5, 60, 'ثانية')],
  ['client.configMinutes', 'int', 5, 'وصول تعديلات الإدارة للتطبيق المفتوح', r(1, 60, 'دقيقة')],
  ['client.listingsCount', 'int', 60, 'عدد الإعلانات في كل دفعة بالرئيسية والبحث', r(20, 120, 'إعلان', 'تُحمّل دفعة جديدة عند التمرير. العدد الأكبر أثقل على الجوال والخادم.')],
  ['client.mapPins', 'int', 100, 'أكثر الإعلانات المعروضة على الخريطة معاً', r(20, 120, 'إعلان', 'عند تقريب الخريطة تظهر إعلانات المنطقة كلها.')],
  ['client.nearKm', 'int', 25, 'نطاق «القريبة مني» عند فتحها', r(1, 200, 'كم', 'ويختار المستخدم غيره من الخريطة.')],
]);
add('messages', 'settings.edit', {}, [
  ['appConfig.announcement', 'text', '', 'إعلان عام أعلى التطبيق', { max: 300 }],
  ['appConfig.maintenanceMessage', 'text', '', 'رسالة الصيانة', { max: 300 }],
]);
add('versions', 'versions.manage', { sensitive: true }, [
  ['appConfig.latestBuild', 'int', 0, 'رقم أحدث بناء', r(0, 1000000)],
  ['appConfig.minBuild', 'int', 0, 'أقل بناء مسموح', r(0, 1000000, '', 'من نسخته أقدم يُجبر على التحديث.')],
  ['appConfig.latestVersionName', 'text', '', 'اسم أحدث إصدار', { max: 30 }],
  ['appConfig.updateUrl', 'url', '', 'رابط التحديث', { max: 500 }],
  ['appConfig.updateTitle', 'text', '', 'عنوان التحديث', { max: 60 }],
  ['appConfig.updateMessage', 'text', '', 'رسالة التحديث', { max: 300 }],
  ['appConfig.releaseNotes', 'text', '', 'ملاحظات الإصدار', { max: 2000, multiline: true }],
]);
add('versions', 'updates.auto', { sensitive: true }, [
  ['update.auto', 'bool', false, 'التحديث التلقائي', { help: 'كل إصدار جديد يُعتمد وحده وتظهر رسالته لمن نسخته أقدم، بلا تدخل منك.' }],
  ['update.mode', 'enum', 'optional', 'طريقة التحديث التلقائي', {
    help: 'الإلزامي يوقف النسخة القديمة حتى يحدّثها صاحبها.',
    options: [{ id: 'optional', label: 'اختياري' }, { id: 'grace', label: 'اختياري ثم إلزامي بعد مهلة' }, { id: 'required', label: 'إلزامي فوراً' }],
  }],
  ['update.graceHours', 'int', 72, 'المهلة قبل أن يصبح إلزامياً', r(1, 720, 'ساعة')],
  ['update.delayMin', 'int', 15, 'الانتظار بعد صدور الإصدار', r(0, 10080, 'دقيقة', 'وقت تجرّب فيه النسخة قبل أن تصل للمستخدمين.')],
  ['update.push', 'bool', true, 'إشعار الجوال عند صدور إصدار', { help: 'إشعار واحد لكل إصدار، يصل والتطبيق مغلق.' }],
]);
add('versions', 'updates.auto', { sensitive: true, public: true }, [
  ['update.style', 'enum', 'sheet', 'شكل رسالة التحديث', { options: [{ id: 'dialog', label: 'نافذة وسط الشاشة' }, { id: 'sheet', label: 'بطاقة من الأسفل' }, { id: 'full', label: 'شاشة كاملة' }] }],
  ['update.remindHours', 'int', 24, 'التذكير بعد «لاحقاً»', r(1, 720, 'ساعة')],
]);
add('share', 'settings.edit', { public: true }, [
  ['share.listingText', 'text', '✨ {العنوان}\n💰 السعر: {السعر}\n📍 {الموقع}\n\nشاهد الصور والتفاصيل وراسل البائع مباشرة في {التطبيق} 👇\n{الرابط}', 'رسالة مشاركة الإعلان', {
    max: 600, multiline: true, help: 'الكلمات بين القوسين تُستبدل تلقائياً: {العنوان} {السعر} {الموقع} {البائع} {التطبيق} {الرابط}. السطر الذي لا قيمة له يُحذف.',
  }],
  ['share.profileText', 'text', '🌟 {الاسم} على {التطبيق}\n🆔 {المعرف}\n\nتابع إعلاناته وراسله مباشرة 👇\n{الرابط}', 'رسالة مشاركة الملف الشخصي', {
    max: 600, multiline: true, help: 'المتاح: {الاسم} {المعرف} {التطبيق} {الرابط}.',
  }],
]);
add('share', 'settings.edit', {}, [
  ['share.pageTitle', 'text', 'حمّل التطبيق مجاناً وأكمل من داخله', 'عنوان دعوة التحميل في صفحة الرابط', { max: 80 }],
  ['share.pagePoints', 'text', 'راسل البائع مباشرة وبلا وسيط\nمزادات وعروض تصلك أولاً بأول\nبيع واشترِ في مدينتك خلال دقائق', 'مزايا التطبيق في صفحة الرابط', { max: 400, multiline: true, help: 'كل سطر ميزة، حتى 6 أسطر.' }],
  ['share.pageButton', 'text', '⬇️ تحميل التطبيق الآن', 'نص زر التحميل', { max: 40 }],
  ['share.pageNote', 'text', 'بعد التحميل افتح الملف وثبّته، ثم اضغط الرابط من داخل التطبيق.', 'ملاحظة تحت الزر', { max: 160 }],
  ['share.autoDownload', 'bool', true, 'بدء التحميل تلقائياً', { help: 'يبدأ تنزيل التطبيق فور فتح الرابط من جوال أندرويد، مرة كل أسبوع لكل جوال.' }],
  ['share.imageUrl', 'url', '', 'صورة المعاينة الاحتياطية', { max: 500, help: 'تظهر في واتساب لما ليست له صورة.' }],
  ['share.androidUrl', 'url', '', 'رابط متجر أندرويد', { max: 500, help: 'اتركه فارغاً ليُحمَّل آخر إصدار مباشرة. ضع رابط Google Play بعد نشر التطبيق فيه.' }],
  ['share.iosUrl', 'url', '', 'رابط App Store للآيفون', { max: 500 }],
]);
add('features', 'geo.edit', { public: true }, [
  ['countries.onlyListed', 'bool', false, 'التسجيل من الدول المضافة فقط', { help: 'تظهر الدول التي أضفتها في «الدول والمناطق» فقط، ولا يُنشأ حساب جديد من غيرها. الحسابات الموجودة لا تتأثر.' }],
]);
add('security', 'security.tune', { sensitive: true }, [
  ['otp.resendSec', 'int', 60, 'المدة قبل إعادة إرسال الرمز', r(60, 300, 'ثانية')],
  ['otp.sendsPerHour', 'int', 5, 'رموز التحقق في الساعة لكل رقم', r(2, 5, 'رمز')],
  ['otp.maxAttempts', 'int', 5, 'محاولات إدخال الرمز', r(3, 5, 'محاولة')],
  ['otp.ttlSec', 'int', 600, 'صلاحية رمز التحقق', r(120, 600, 'ثانية', 'لا يؤثر عند الإرسال عبر Twilio.')],
  ['admin.sessionHours', 'int', 12, 'مدة جلسة الإدارة', r(1, 24, 'ساعة', 'يُطبّق على عمليات الدخول الجديدة.')],
  ['admin.lockAfter', 'int', 5, 'محاولات دخول الإدارة قبل القفل', r(3, 10, 'محاولة')],
  ['admin.lockMinutes', 'int', 15, 'مدة قفل دخول الإدارة', r(5, 120, 'دقيقة')],
  ['session.userDays', 'int', 30, 'مدة جلسة المستخدم', r(1, 30, 'يوم', 'يُطبّق على عمليات الدخول الجديدة.')],
]);

// التمييز بعدد أيام يكتبه صاحب الإعلان. السعر يحسبه الخادم (feature_price.js).
add('pricing', 'pricing.edit', { sensitive: true, public: true }, [
  ['feature.freeDays', 'bool', true, 'المستخدم يكتب أيام التمييز بنفسه', { help: 'إيقافه يعيد المدة الثابتة وسعرها.' }],
  ['feature.minDays', 'int', 1, 'أقل أيام للتمييز', r(1, 365, 'يوم')],
  ['feature.maxDays', 'int', 90, 'أكثر أيام للتمييز', r(1, 365, 'يوم')],
  ['feature.dayCostCoins', 'int', 0, 'سعر يوم التمييز للإعلان', coins('0 = يُحسب من سعر الإعلان المميز مقسوماً على مدته.')],
  ['feature.jobDayCostCoins', 'int', 0, 'سعر يوم التمييز للوظيفة', coins('0 = يُحسب من سعر تمييز الوظيفة مقسوماً على مدته.')],
]);
add('auctions', 'auctions.tune', { public: true }, [
  ['auction.topBidder', 'bool', true, 'أعلى مزايد على صورة الإعلان', { help: 'السعر الحالي مع صورة المزايد واسمه، والضغط عليه يفتح ملفه.' }],
  ['auction.bidderNames', 'enum', 'seller', 'ظهور أسماء المزايدين', {
    options: [{ id: 'seller', label: 'صاحب المزاد يقرر' }, { id: 'show', label: 'ظاهرة دائماً' }, { id: 'hide', label: 'مخفية دائماً' }],
    help: 'عند الإخفاء يظهر «مزايد 1» بدل الاسم والصورة، ويبقى الاسم لصاحب المزاد.',
  }],
  ['auction.hideBiddersDefault', 'bool', false, 'إخفاء الأسماء افتراضياً في المزاد الجديد'],
  ['auction.freeHours', 'bool', true, 'كتابة مدة المزاد بحرية', { help: 'بجانب المدد الجاهزة، حتى أطول مدة للمزاد.' }],
  ['auction.hammer', 'bool', true, 'حركة المطرقة عند وجود مزاد يعمل'],
  ['auction.hammerMs', 'int', 1400, 'مدة ضربة المطرقة', r(500, 5000, 'جزء من الثانية', 'الأصغر أسرع.')],
]);
// إجراءات المستخدمين: كل صلاحية تعدّل مجموعتها فقط.
for (const a of ACTIONS) add('actions', a.perm, { public: true }, [[`act.${a.id}`, 'enum', 'everyone', a.label, { options: WHO, help: a.help }]]);
const AUDIENCE = [{ id: 'everyone', label: 'الجميع' }, { id: 'followers', label: 'المتابعون والأصدقاء' }, { id: 'friends', label: 'الأصدقاء فقط' }, { id: 'nobody', label: 'لا أحد' }];
const OPEN = [{ id: 'everyone', label: 'مفتوح' }, { id: 'nobody', label: 'مغلق' }];
add('privacy', 'privacy.tune', {}, [
  ['privacy.userControl', 'bool', true, 'المستخدم يتحكم بخصوصية ملفه', { help: 'إيقافه يطبّق الافتراضات التالية على الجميع.' }],
  ['privacy.follow', 'enum', 'everyone', 'المتابعة (افتراضي)', { options: OPEN }],
  ['privacy.friend', 'enum', 'everyone', 'طلبات الصداقة (افتراضي)', { options: OPEN }],
  ['privacy.followers', 'enum', 'everyone', 'من يرى قائمة المتابعين (افتراضي)', { options: AUDIENCE }],
  ['privacy.following', 'enum', 'everyone', 'من يرى قائمة من يتابعهم (افتراضي)', { options: AUDIENCE }],
  ['privacy.details', 'enum', 'everyone', 'من يرى بيانات الملف (افتراضي)', { options: AUDIENCE }],
  ['privacy.stats', 'enum', 'everyone', 'من يرى أعداد المبيعات (افتراضي)', { options: AUDIENCE }],
  ['privacy.message', 'enum', 'everyone', 'من يراسله مباشرة (افتراضي)', { options: AUDIENCE, help: 'مراسلة البائع من الإعلان لا تتأثر.' }],
  ['privacy.poke', 'enum', 'everyone', 'من ينكزه (افتراضي)', { options: AUDIENCE }],
  ['chat.readReceipts', 'bool', true, 'علامات قراءة الرسائل', { public: true, help: 'صح للمرسلة وصحّان للمقروءة. ومن يوقفها من خصوصيته لا يراها عند غيره.' }],
]);
const { parseIps } = require('./admin_guard');
add('adminApp', 'adminApp.security', { sensitive: true }, [
  ['adminApp.deviceApproval', 'bool', false, 'الأجهزة الجديدة تحتاج موافقة', { help: 'أول دخول من جهاز جديد يُسجَّل طلباً في «أجهزة الإدارة»، ولا يفتح إلا بعد اعتماده.' }],
  ['adminApp.maxDevices', 'int', 0, 'أقصى أجهزة لكل مسؤول', r(0, 20, 'جهاز', '0 = بلا حد.')],
  ['adminApp.singleSession', 'bool', false, 'جلسة واحدة لكل مسؤول', { help: 'الدخول من جهاز يُخرج الجهاز السابق.' }],
  ['adminApp.web', 'bool', true, 'الدخول من المتصفح'],
  ['adminApp.staffPortal', 'bool', true, 'لوحة الإشراف داخل تطبيق المستخدمين'],
  ['adminApp.hourFrom', 'int', 0, 'بداية ساعات الدخول', r(0, 24, '', 'بتوقيت السعودية. تساوي البداية والنهاية = كل اليوم.')],
  ['adminApp.hourTo', 'int', 0, 'نهاية ساعات الدخول', r(0, 24, '', 'يمكن أن تعبر منتصف الليل: من 16 إلى 2.')],
  ['adminApp.ipAllow', 'text', '', 'الشبكات المسموح لها', { max: 2000, multiline: true, check: (s) => parseIps(s).error, help: 'عنوان IP أو نطاق في كل سطر. فارغة = كل الشبكات. عنوان الجوال يتغير، فاستخدمها لشبكة مكتب ثابتة.' }],
  ['adminApp.idleMinutes', 'int', 0, 'الخروج عند عدم الاستخدام', r(0, 240, 'دقيقة', '0 = لا يخرج.')],
]);
// استثناء المالك يحمي من إقفال الإدارة على صاحبها، فلا يغيّره غيره.
add('adminApp', '#owner', { sensitive: true }, [
  ['adminApp.ownerExempt', 'bool', true, 'استثناء المالك من قيود الدخول', { help: 'أبقه مفعّلاً حتى لا تُقفل الإدارة عليك. للطوارئ: أضف ADMIN_SECURITY_OFF=true في متغيرات Render.' }],
]);
const USER_CHOICE = { id: 'user', label: 'كل مسؤول يختار' };
add('adminApp', 'adminApp.identity', {}, [
  ['adminApp.title', 'text', 'حراج — الإدارة', 'اسم تطبيق الإدارة', { max: 40 }],
  ['adminApp.subtitle', 'text', 'لوحة التحكم الكاملة بالتطبيق والمستخدمين والطلبات', 'الوصف تحت الاسم', { max: 120 }],
  ['adminApp.note', 'text', '', 'ملاحظة في صفحة الدخول', { max: 200 }],
  ['adminApp.logoUrl', 'url', '', 'شعار صفحة الدخول', { max: 500, help: 'رابط صورة من المخزن. فارغ = الشعار الحالي.' }],
  ['adminApp.installName', 'text', '', 'الاسم تحت أيقونة الجوال', { max: 30, help: 'يظهر بعد بناء إصدار جديد. فارغ = حراج الإدارة.' }],
  ['adminApp.accent', 'enum', 'user', 'لون تطبيق الإدارة', {
    options: [USER_CHOICE, ...[['10B981', 'زمردي'], ['3B82F6', 'أزرق ملكي'], ['8B5CF6', 'بنفسجي'], ['F59E0B', 'ذهبي'], ['EC4899', 'وردي'], ['06B6D4', 'فيروزي'], ['EF4444', 'أحمر'], ['6366F1', 'نيلي'], ['F97316', 'برتقالي'], ['84CC16', 'ليموني']].map(([id, label]) => ({ id, label }))],
  }],
  ['adminApp.tone', 'enum', 'user', 'خلفية تطبيق الإدارة', {
    options: [USER_CHOICE, { id: 'midnight', label: 'ليلي أزرق' }, { id: 'graphite', label: 'رمادي فحمي' }, { id: 'royal', label: 'ملكي بنفسجي' }, { id: 'emerald', label: 'زمردي داكن' }, { id: 'black', label: 'أسود فاخر' }],
  }],
]);

add('adminApp', 'adminApp.updates', { sensitive: true }, [
  ['adminApp.installLink', 'bool', true, 'رابط التثبيت المباشر', { help: 'إيقافه يعطل ‎/download/admin‎ وزر التحديث. الملف نفسه يبقى في صفحة الإصدارات العامة.' }],
  ['adminApp.updateMode', 'enum', 'optional', 'تحديث تطبيق الإدارة', { options: [{ id: 'off', label: 'بلا رسالة' }, { id: 'optional', label: 'اختياري' }, { id: 'required', label: 'إلزامي لآخر نسخة' }], help: 'الإلزامي يوقف النسخ الأقدم عند كل المسؤولين. المالك مستثنى ما دام «استثناء المالك» مفعّلاً.' }],
  ['adminApp.minBuild', 'int', 0, 'أقل نسخة مسموحة', r(0, 1000000, '', '0 = كل النسخ. تُطبّق مهما كان الخيار السابق.')],
  ['adminApp.updateStyle', 'enum', 'sheet', 'شكل رسالة التحديث', { options: [{ id: 'sheet', label: 'بطاقة من الأسفل' }, { id: 'dialog', label: 'نافذة في الوسط' }, { id: 'full', label: 'شاشة كاملة' }, { id: 'bar', label: 'شريط أعلى الصفحات فقط' }] }],
  ['adminApp.remindHours', 'int', 24, 'التذكير بعد «لاحقاً» خلال', r(0, 720, 'ساعة', '0 = عند كل فتح للتطبيق.')],
  ['adminApp.updateTitle', 'text', 'تحديث جديد لتطبيق الإدارة', 'عنوان رسالة التحديث', { max: 80 }],
  ['adminApp.updateMessage', 'text', 'نسخة أحدث من تطبيق الإدارة جاهزة. ثبّتها فوق الحالية دون حذفها.', 'رسالة التحديث', { max: 300 }],
]);
const PLACE = (label, def) => ['enum', def, label, { options: [{ id: 'off', label: 'بلا فحص' }, { id: 'flag', label: 'تُرسل وتُسجّل للمراجعة' }, { id: 'mask', label: 'تُستبدل بنجوم وتُسجّل' }, { id: 'block', label: 'يُرفض النص ويُسجّل' }] }];
add('pricing', 'pricing.edit', { sensitive: true }, [
  ['wallet.refundAcceptFee', 'bool', true, 'إعادة عمولة القبول للسائق عند الإلغاء', { help: 'إذا أُلغي الطلب أو نُقل من السائق قبل التسليم تعود عملاته تلقائياً، مرة واحدة.' }],
  ['wallet.duplicateSeconds', 'int', 15, 'منع الخصم المكرر خلال', r(0, 120, 'ثانية', 'الطلب نفسه من المستخدم نفسه خلال هذه المدة لا يُخصم مرتين. 0 = متوقف.')],
]);
add('database', 'database.tune', {}, [
  ['database.syncSeconds', 'int', 30, 'مطابقة الجداول بعد كل تعديل خلال', r(5, 3600, 'ثانية', 'حركات العملات تُكتب فوراً، وهذه المدة لبقية الجداول.')],
  ['database.keepDays', 'int', 0, 'حفظ سجل العمليات الدائم', r(0, 3650, 'يوم', '0 = دائماً.')],
  ['database.mirrorHours', 'int', 0, 'النسخ التلقائي إلى القاعدة الثانية كل', r(0, 168, 'ساعة', '0 = يدوي فقط. يحتاج رابط القاعدة الثانية.')],
]);
add('words', 'words.manage', {}, [
  ['words.list', 'text', 'يا كلب، يا حمار، يا حيوان، يا حقير، يا وسخ، يا تافه، ابن الكلب، بنت الكلب، عديم الشرف، قليل الأدب، الله يلعنك، يلعن أبوك، يلعن أمك', 'الكلمات والعبارات', { max: 8000, multiline: true, check: listError, help: 'افصل بينها بفاصلة أو سطر. تُكتشف ولو كُتبت بتشكيل أو نقاط بين الحروف أو حرف مكرر.' }],
  ['words.chat', ...PLACE('رسائل المحادثات', 'flag')],
  ['words.comments', ...PLACE('التعليقات', 'flag')],
  ['words.listings', ...PLACE('عناوين الإعلانات وأوصافها', 'flag')],
  ['words.profile', ...PLACE('أسماء المستخدمين ونبذاتهم', 'flag')],
  ['words.jobs', ...PLACE('الوظائف والسير الذاتية', 'flag')],
  ['words.strikes', 'int', 0, 'تقييد المستخدم بعد مخالفات في يوم', r(0, 50, 'مخالفة', '0 = لا يُقيّد تلقائياً. التقييد يوقف المراسلة والتعليقات فقط.')],
  ['words.strikeDays', 'int', 1, 'مدة التقييد التلقائي', r(1, 365, 'يوم')],
]);
add('monitor', 'monitor.tune', { sensitive: true }, [
  ['monitor.alerts', 'bool', true, 'تنبيه المشرفين على جوالهم', { help: 'يصل لمن يملك صلاحية الباب نفسه، مرة لكل محاولة.' }],
  ['monitor.alertCount', 'int', 5, 'المحاولات قبل اعتبارها خطرة', r(2, 100, 'محاولة', 'من الشبكة نفسها خلال نصف ساعة.')],
  ['monitor.autoBlock', 'bool', false, 'حظر الشبكة المشبوهة تلقائياً', { help: 'لا تُحظر شبكة استخدمها ثلاثة مستخدمين أو أكثر خلال ساعة، لأن شبكات الجوال مشتركة.' }],
  ['monitor.autoBlockCount', 'int', 20, 'المحاولات قبل الحظر التلقائي', r(5, 500, 'محاولة', 'خلال ساعة.')],
  ['monitor.autoBlockMinutes', 'int', 60, 'مدة الحظر التلقائي', r(5, 10080, 'دقيقة')],
  ['monitor.slowMs', 'int', 1000, 'الطلب البطيء يبدأ من', r(100, 30000, 'جزء من الألف', 'ألف = ثانية واحدة.')],
  ['monitor.memoryMb', 'int', 512, 'ذاكرة الخادم المتاحة', r(128, 65536, 'ميجا', '512 في خطة Render المجانية.')],
  ['monitor.keepDays', 'int', 30, 'مدة حفظ السجلات', r(1, 365, 'يوم')],
]);

const DEF_BY_KEY = new Map(DEFS.map((d) => [d.key, d]));

// علاقات بين المفاتيح: الأول لا يتجاوز الثاني.
const ORDERED = [
  ['appConfig.minPhotos', 'appConfig.maxPhotos', 'أقل عدد صور لا يتجاوز الأكثر.'],
  ['feature.minDays', 'feature.maxDays', 'أقل أيام للتمييز لا يتجاوز الأكثر.'],
  ['pricingRules.customMinCoins', 'pricingRules.customMaxCoins', 'أقل عدد في الشحن الحر لا يتجاوز الأكبر.'],
];

/** يتحقق من قيمة مفتاح بلا تحويل للأنواع. يعيد { value } أو { error }. */
function validate(def, v) {
  const bad = (error) => ({ error: `${def.label}: ${error}` });
  switch (def.type) {
    case 'bool':
      return typeof v === 'boolean' ? { value: v } : bad('القيمة تشغيل أو إيقاف فقط.');
    case 'int':
    case 'number':
      if (typeof v !== 'number' || !Number.isFinite(v) || (def.type === 'int' && !Number.isInteger(v))) {
        return bad(def.type === 'int' ? 'اكتب رقماً صحيحاً.' : 'اكتب رقماً.');
      }
      return v < def.min || v > def.max ? bad(`القيمة من ${def.min} إلى ${def.max}.`) : { value: v };
    case 'enum':
      return def.options.some((o) => o.id === v) ? { value: v } : bad('اختيار غير صحيح.');
    case 'text':
    case 'url': {
      if (typeof v !== 'string') return bad('اكتب نصاً.');
      const s = (def.multiline ? v.replace(/\r/g, '').replace(/[\u0000-\u0009\u000b-\u001f\u007f]/g, ' ') : v.replace(/[\u0000-\u001f\u007f]/g, ' ')).trim();
      if (s.length > def.max) return bad(`النص أطول من ${def.max} حرفاً.`);
      const wrong = def.check && def.check(s);
      if (wrong) return bad(wrong);
      if (def.type === 'url' && s) {
        try {
          if (new URL(s).protocol !== 'https:') return bad('الرابط يجب أن يبدأ بـ https://');
        } catch (_) {
          return bad('الرابط يجب أن يبدأ بـ https://');
        }
      }
      return { value: s };
    }
    default:
      return bad('نوع غير معروف.');
  }
}

// قوائم الاختيارات المدمجة. المعرّف هو القيمة المخزنة في البيانات، فلا يُحذف بل يُعطّل.
const item = (id, label = id) => ({ id, label });
const OPTION_LISTS = {
  'report.reasons': {
    title: 'أسباب البلاغ',
    items: [
      item('fake', 'إعلان أو حساب مزيف'),
      item('scam', 'احتيال أو نصب'),
      item('offensive', 'محتوى مسيء'),
      item('prohibited', 'سلعة ممنوعة'),
      item('spam', 'إزعاج أو تكرار'),
      item('other', 'سبب آخر'),
    ],
  },
  'support.categories': {
    title: 'أنواع مشاكل الدعم الفني',
    items: [
      item('account', 'مشكلة في الحساب أو الدخول'),
      item('payment', 'الدفع والعملات'),
      item('listing', 'الإعلانات'),
      item('fraud', 'بلاغ احتيال أو مخالفة'),
      item('shipping', 'الشحن والتوصيل'),
      item('orders', 'الطلبات والمشتريات'),
      item('technical', 'مشكلة تقنية في التطبيق'),
      item('other', 'أخرى'),
    ],
  },
  'listing.conditions': {
    title: 'حالات السلعة',
    items: [item('جديد'), item('مستعمل'), item('مستعمل نظيف'), item('يحتاج صيانة')],
  },
  'listing.rentalPeriods': { title: 'فترات الإيجار', items: [item('يومي'), item('شهري'), item('سنوي')] },
  'rides.cancelReasons': {
    title: 'أسباب إلغاء المشوار',
    items: [item('تأخر الكابتن'), item('غيّرت خطتي'), item('طلبت بالخطأ'), item('وجدت وسيلة أخرى'), item('سبب آخر')],
  },
  // المعرّف h ثم عدد الساعات.
  'auction.durations': {
    title: 'مدد المزاد',
    fixed: true,
    items: [
      { ...item('h1', 'ساعة'), active: false }, { ...item('h3', '3 ساعات'), active: false }, item('h6', '6 ساعات'), item('h12', '12 ساعة'),
      item('h24', 'يوم'), { ...item('h48', 'يومان'), active: false }, item('h72', '3 أيام'), { ...item('h120', '5 أيام'), active: false },
      item('h168', 'أسبوع'), item('h336', 'أسبوعان'), { ...item('h720', '30 يوماً'), active: false },
    ],
  },
  'kyc.documents': {
    title: 'وثائق الهوية المقبولة',
    items: [item('national_id', 'هوية وطنية'), item('iqama', 'إقامة'), item('passport', 'جواز سفر')],
  },
};
// قوائم تُخزَّن فيها التسمية نفسها كقيمة، فمعرّف العنصر الجديد هو نصه.
const LABEL_IS_ID = new Set(['rides.cancelReasons', 'listing.conditions', 'listing.rentalPeriods']);

/** رقم من لوحة الإدارة: يرفض null والفارغ وغير الأرقام بدل أن يصيّرها صفراً. الصفر الصريح مقبول. */
function strictNum(v, min, max, { int = false } = {}) {
  const n = typeof v === 'number' ? v : typeof v === 'string' && /^\s*\d+(\.\d+)?\s*$/.test(v) ? Number(v) : NaN;
  return Number.isFinite(n) && (!int || Number.isInteger(n)) && n >= min && n <= max ? n : null;
}

const list = (map) => Object.entries(map).map(([id, label]) => item(id, label));
Object.assign(OPTION_LISTS, {
  'jobs.categories': {
    title: 'تصنيفات الوظائف',
    items: list({
      sales: 'مبيعات وتسويق',
      drivers: 'سائقون وتوصيل',
      tech: 'تقنية وبرمجة',
      admin: 'إدارة وسكرتارية',
      accounting: 'محاسبة ومالية',
      engineering: 'هندسة',
      medical: 'صحة وتمريض',
      education: 'تعليم وتدريب',
      hospitality: 'مطاعم وضيافة',
      crafts: 'حرف وصيانة',
      security: 'حراسة وأمن',
      design: 'تصميم وإعلام',
      other: 'أخرى',
    }),
  },
  'jobs.types': {
    title: 'أنواع الدوام',
    items: list({ full: 'دوام كامل', part: 'دوام جزئي', remote: 'عن بُعد', contract: 'عقد مؤقت', freelance: 'عمل حر', training: 'تدريب' }),
  },
  'jobs.experience': {
    title: 'سنوات الخبرة',
    items: list({ none: 'بدون خبرة', junior: 'سنة إلى سنتين', mid: '3 إلى 5 سنوات', senior: 'أكثر من 5 سنوات' }),
  },
  'parcel.categories': {
    title: 'فئات الطرود',
    items: list({ documents: 'مستندات وأوراق', electronics: 'أجهزة إلكترونية', clothes: 'ملابس وأقمشة', food: 'أطعمة مغلّفة', gifts: 'هدايا', parts: 'قطع غيار', other: 'أخرى' }),
  },
  'parcel.sizes': {
    title: 'أحجام الطرود',
    items: list({ small: 'صغير حتى 5 كجم', medium: 'متوسط حتى 20 كجم', large: 'كبير حتى 50 كجم' }),
  },
  // النوع المضاف تُطلب منه وثائق النشاط العامة (السجل التجاري وهوية المالك).
  'partner.types': {
    title: 'أنواع حسابات الأعمال',
    items: list({
      driver: 'سائق أو مندوب توصيل',
      car_showroom: 'معرض سيارات',
      furniture_showroom: 'معرض أثاث',
      real_estate: 'مكتب عقار',
      hotel: 'فندق أو شقق فندقية',
      merchant: 'تاجر',
      restaurant: 'مطعم أو أسرة منتجة',
      apartment_owner: 'صاحب شقق',
    }),
  },
});

// ما يُضبط لدولة وحدها من مركز التحكم. البقية تخص الخادم أو المال المشترك، أو لها خانة في «التحكم حسب الدولة».
const COUNTRY_GROUPS = new Set(['features', 'actions', 'pricing', 'listings', 'auctions', 'stores', 'jobs', 'rides', 'social', 'privacy', 'support', 'uploads', 'client', 'share']);
const COMMON_KEYS = new Set([
  ...['enableAuctions', 'enableRentals', 'enableJobs', 'enableCandidates', 'enableShipping', 'enableRides', 'enableParcels', 'enableCosmeticStore', 'enableIdStore', 'enableComments', 'paypalCardFirst', 'paypalPrefill', 'mapsUseGoogle', 'mapsProvider'].map((k) => `appConfig.${k}`),
  'countries.onlyListed', 'payments.sarPerUsd', 'test.coins', 'pricingRules.coinPriceHalalas', 'pricingRules.customMinCoins', 'pricingRules.customMaxCoins',
  'wallet.refundAcceptFee', 'wallet.duplicateSeconds', 'chat.maxMessages', 'chat.autoDeleteDays', 'support.guestPerHour', 'presence.onlineSec',
  'store.maxScreens', 'store.screenCodeMin', 'store.screenDays',
]);
const perCountry = (d) => COUNTRY_GROUPS.has(d.group) && !COMMON_KEYS.has(d.key) && (d.group !== 'share' || d.public);

module.exports = { perCountry, strictNum, OPTION_LISTS, LABEL_IS_ID, GROUPS, DEFS, DEF_BY_KEY, ORDERED, validate };
