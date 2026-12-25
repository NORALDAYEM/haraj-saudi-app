'use strict';
// مخطط استوديو التصميم: كل خانة يتحكم بها تطبيق الإدارة (النوع، الحدود، الوصف، مكان المعاينة).
// تطبيق الإدارة يبني الواجهة من هذا المخطط، والسيرفر يتحقق منه، فلا حاجة لتعديل أكواد.

const { schemaFields: iconFields, GROUPS: ICON_GROUPS } = require('./app_icons');

const MEDIA_URL = /^https:\/\/[^/\s]+\/api\/media\/[a-f0-9]{32}$/;
const HEX = /^#[0-9a-fA-F]{6}$/;

const SURFACES = {
  appBackground: 'خلفية التطبيق',
  topBar: 'الشريط العلوي',
  homeHeader: 'مستطيل البحث في الرئيسية',
  homeCategories: 'مستطيل الأقسام في الرئيسية',
  bottomNav: 'الشريط السفلي',
  profileHeader: 'رأس الملف الشخصي',
  loginBackground: 'خلفية شاشة الدخول',
};
const COLOR_OVERRIDES = {
  ink: 'لون النصوص',
  muted: 'لون النصوص الثانوية',
  surface: 'لون الخلفية العامة',
  card: 'لون البطاقات',
  inputFill: 'لون خانات الإدخال',
  border: 'لون الحدود والفواصل',
  gold: 'اللون الذهبي (التمييز)',
  danger: 'لون التحذير والحذف',
  success: 'لون النجاح',
  verifiedBlue: 'لون علامة التوثيق',
};
const PROFILE_TILE_KEYS = {
  listings: 'إعلاناتي',
  purchases: 'طلبات الشراء',
  shipping: 'طلبات السيارة',
  cosmetics: 'متجر الزينة',
  business: 'حساب الأعمال (ترقية / رحلاتي / متجري...)',
  moderation: 'لوحة الإشراف',
};

const f = (key, type, label, extra = {}) => ({ key, type, label, ...extra });

// الخطوط المضمّنة في تطبيق المستخدمين (كلها برخصة OFL المجانية).
const FONTS = {
  Tajawal: 'تجوال (الافتراضي)',
  Almarai: 'المراعي',
  IBMPlexSansArabic: 'آي بي إم بلكس العربي',
  Amiri: 'أميري (نسخ كلاسيكي)',
  Lalezar: 'لاله‌زار (عناوين زخرفية)',
};
const WEIGHTS = { '': 'تلقائي', 400: 'عادي', 500: 'متوسط', 700: 'عريض', 800: 'عريض جداً', 900: 'أسود' };
// كل نوع من نصوص التطبيق: [المفتاح، الاسم، أقل حجم، أكبر حجم].
const TEXT_ROLES = [
  ['pageTitle', 'عناوين الصفحات (الشريط العلوي)', 12, 30],
  ['headline', 'العناوين الكبيرة', 14, 40],
  ['title', 'عناوين الأقسام والبطاقات', 11, 30],
  ['body', 'النص الأساسي', 10, 24],
  ['small', 'النصوص الصغيرة والثانوية', 8, 18],
  ['button', 'نصوص الأزرار', 10, 24],
  ['input', 'عناوين وتلميحات خانات الإدخال', 10, 24],
  ['tab', 'التبويبات', 9, 22],
  ['nav', 'أسماء الشريط السفلي', 8, 18],
  ['chip', 'الشرائح والوسوم', 8, 18],
  ['listTile', 'عناصر القوائم', 10, 24],
];

const SCHEMA = [
  {
    id: 'brand',
    title: 'الهوية والألوان الأساسية',
    icon: 'palette',
    fields: [
      f('appName', 'text', 'اسم التطبيق', { max: 30, required: true, preview: 'topBar', help: 'يظهر أعلى الرئيسية وفي شاشة الدخول.' }),
      f('tagline', 'text', 'الشعار النصي', { max: 60, preview: 'login', help: 'سطر قصير تحت اسم التطبيق.' }),
      f('logoUrl', 'image', 'الشعار', { preview: 'topBar', help: 'صورة مربعة واضحة، تظهر بدل أيقونة المتجر.' }),
      f('defaultPreset', 'select', 'هوية الألوان الجاهزة', {
        options: { emerald: 'زمردي', royal: 'ملكي أزرق', desert: 'صحراوي', burgundy: 'عنابي', slate: 'رمادي فاخر' },
        preview: 'app',
      }),
      f('defaultMode', 'select', 'الوضع الافتراضي', { options: { light: 'فاتح', dark: 'داكن', system: 'حسب الجهاز' }, preview: 'app' }),
      f('allowUserThemeChange', 'bool', 'السماح للمستخدم بتغيير الثيم', { preview: 'app' }),
      f('primaryColor', 'color', 'اللون الأساسي', { allowEmpty: true, preview: 'buttons', help: 'الأزرار والعناوين البارزة. فارغ = لون الهوية الجاهزة.' }),
      f('accentColor', 'color', 'لون التمييز', { allowEmpty: true, preview: 'buttons', help: 'الذهبي: العملات والشارات والإطارات.' }),
    ],
  },
  {
    id: 'colors',
    title: 'ألوان دقيقة لكل عنصر',
    icon: 'format_color_fill',
    fields: Object.entries(COLOR_OVERRIDES).map(([k, label]) =>
      f(`colorOverrides.${k}`, 'color', label, { allowEmpty: true, preview: k === 'card' || k === 'border' ? 'cards' : 'app', help: 'فارغ = اللون الافتراضي للهوية (يُطبّق في الوضع الفاتح).' }),
    ),
  },
  {
    id: 'surfaces',
    title: 'الخلفيات: لون أو تدرج أو صورة',
    icon: 'wallpaper',
    fields: Object.entries(SURFACES).map(([k, label]) =>
      f(`surfaces.${k}`, 'surface', label, { preview: k, help: 'اختر لوناً أو تدرجاً أو صورة، مع الشفافية والحجم وطريقة الملء.' }),
    ),
  },
  {
    id: 'shape',
    title: 'الأشكال والخطوط والزجاج',
    icon: 'rounded_corner',
    fields: [
      f('buttonStyle', 'select', 'شكل الأزرار', { options: { filled: 'ممتلئ', soft: 'ناعم', outlined: 'محدد بإطار' }, preview: 'buttons' }),
      f('buttonRadius', 'number', 'استدارة الأزرار', { min: 0, max: 60, step: 1, unit: 'px', preview: 'buttons' }),
      f('cardRadius', 'number', 'استدارة البطاقات', { min: 0, max: 60, step: 1, unit: 'px', preview: 'cards' }),
      f('fontScale', 'percent', 'حجم الخط العام', { min: 0.7, max: 1.6, step: 0.01, preview: 'app', help: '100% هو الحجم الطبيعي.' }),
      f('glassOpacity', 'percent', 'كثافة الزجاج', { min: 0.1, max: 1, step: 0.01, preview: 'cards' }),
      f('blurSigma', 'number', 'قوة الضبابية خلف الزجاج', { min: 0, max: 40, step: 1, unit: '', preview: 'topBar' }),
    ],
  },
  {
    id: 'typography',
    title: 'الخطوط والنصوص',
    icon: 'text_fields',
    fields: [
      f('fontFamily', 'select', 'شكل خط التطبيق (كل النصوص)', { options: FONTS, preview: 'app', help: 'يُطبّق على كل الكتابات في التطبيق بلا استثناء.' }),
      f('headingFontFamily', 'select', 'شكل خط العناوين', { options: { '': 'نفس خط التطبيق', ...FONTS }, preview: 'app' }),
      f('fontWeightBoost', 'select', 'سماكة الخط العامة', { options: { light: 'أخف', normal: 'عادي', bold: 'أعرض' }, preview: 'app' }),
      ...TEXT_ROLES.flatMap(([k, label, min, max]) => [
        f(`text.${k}Size`, 'number', `${label}: الحجم`, { min, max, step: 0.5, unit: 'px', preview: 'app' }),
        f(`text.${k}Color`, 'color', `${label}: اللون`, { allowEmpty: true, preview: 'app', help: 'فارغ = لون الهوية (يُطبّق في الوضع الفاتح).' }),
        f(`text.${k}Weight`, 'select', `${label}: السماكة`, { options: WEIGHTS, preview: 'app' }),
      ]),
    ],
  },
  {
    id: 'boxes',
    title: 'أحجام المربعات والحركة',
    icon: 'crop_square',
    fields: [
      f('boxDensity', 'select', 'كثافة المربعات والعناصر', { options: { compact: 'مضغوطة', standard: 'عادية', spacious: 'واسعة' }, preview: 'app', help: 'تكبّر أو تصغّر المربعات والأزرار والقوائم معاً.' }),
      f('buttonHeight', 'number', 'ارتفاع الأزرار', { min: 32, max: 72, step: 1, unit: 'px', preview: 'buttons' }),
      f('inputPadding', 'number', 'ارتفاع خانات الإدخال (المسافة الداخلية)', { min: 6, max: 26, step: 1, unit: 'px', preview: 'app' }),
      f('listTilePadding', 'number', 'المسافة الجانبية لعناصر القوائم', { min: 4, max: 32, step: 1, unit: 'px', preview: 'app' }),
      f('cardMargin', 'number', 'المسافة بين البطاقات', { min: 0, max: 20, step: 1, unit: 'px', preview: 'cards' }),
      f('dialogRadius', 'number', 'استدارة النوافذ المنبثقة', { min: 0, max: 40, step: 1, unit: 'px', preview: 'app' }),
      f('sheetRadius', 'number', 'استدارة القوائم السفلية', { min: 0, max: 40, step: 1, unit: 'px', preview: 'app' }),
      f('boxMotion', 'select', 'حركة المربعات عند اللمس أو مرور المؤشر', {
        options: { none: 'ثابتة', press: 'تنضغط عند اللمس', lift: 'ترتفع مع ظل عند اللمس أو المرور', '3d': 'بارزة ثلاثية الأبعاد تدخل للداخل عند اللمس' },
        preview: 'cards',
        help: 'تشمل بطاقات الإعلانات والوظائف ومربعات الأقسام والملف الشخصي.',
      }),
    ],
  },
  {
    id: 'nav',
    title: 'الشريط السفلي وزر الإضافة',
    icon: 'space_bar',
    fields: [
      f('navBarHeight', 'number', 'ارتفاع الشريط', { min: 40, max: 110, step: 1, unit: 'px', preview: 'bottomNav' }),
      f('navIconSize', 'number', 'حجم الأيقونات', { min: 12, max: 48, step: 1, unit: 'px', preview: 'bottomNav' }),
      f('navColorful', 'bool', 'أيقونات ملونة', { preview: 'bottomNav' }),
      f('addButtonSize', 'number', 'حجم زر الإضافة', { min: 36, max: 110, step: 1, unit: 'px', preview: 'bottomNav' }),
      f('navHideOnScroll', 'bool', 'إخفاء الشريط السفلي أثناء التمرير لأسفل', { preview: 'bottomNav', help: 'متوقف: الشريط ثابت دائماً. مفعّل: يختفي عند النزول ويعود عند الصعود. بقية خياراته تحته.' }),
    ],
  },
  {
    id: 'home',
    title: 'الصفحة الرئيسية',
    icon: 'home',
    fields: [
      f('homePinnedTop', 'bool', 'تثبيت الشريط والأقسام والبحث أعلى الشاشة', { preview: 'home', help: 'مفعّل: الشريط العلوي والأقسام والبحث ثابتة، والإعلانات تتحرك.' }),
      f('homeGap', 'number', 'المسافة بين المستطيلات', { min: 0, max: 40, step: 1, unit: 'px', preview: 'home' }),
      f('homeSideMargin', 'number', 'الهامش الجانبي للمستطيلات', { min: 0, max: 40, step: 1, unit: 'px', preview: 'home' }),
      f('topBarHeight', 'number', 'ارتفاع الشريط العلوي', { min: 52, max: 110, step: 1, unit: 'px', preview: 'topBar' }),
      f('homeSearchPadding', 'number', 'حجم مستطيل البحث (المسافة الداخلية)', { min: 4, max: 32, step: 1, unit: 'px', preview: 'home' }),
      f('homeSearchRadius', 'number', 'استدارة مستطيل البحث', { min: 0, max: 40, step: 1, unit: 'px', preview: 'home' }),
      f('bannerHeight', 'number', 'ارتفاع البنر', { min: 60, max: 360, step: 1, unit: 'px', preview: 'banner' }),
      f('bannerRadius', 'number', 'استدارة البنر', { min: 0, max: 40, step: 1, unit: 'px', preview: 'banner' }),
      f('bannerOpacity', 'percent', 'شفافية البنر', { min: 0.2, max: 1, step: 0.01, preview: 'banner' }),
      f('categoryIconSize', 'number', 'حجم أيقونات الأقسام', { min: 40, max: 140, step: 1, unit: 'px', preview: 'categories' }),
      f('categorySpacing', 'number', 'المسافة بين أيقونات الأقسام', { min: 0, max: 30, step: 1, unit: 'px', preview: 'categories' }),
      f('categoryPanelPadding', 'number', 'حجم مستطيل الأقسام (المسافة الداخلية)', { min: 0, max: 24, step: 1, unit: 'px', preview: 'categories' }),
      f('categoryPanelRadius', 'number', 'استدارة مستطيل الأقسام', { min: 0, max: 40, step: 1, unit: 'px', preview: 'categories' }),
    ],
  },
  {
    id: 'icons',
    title: 'أيقونات التطبيق',
    icon: 'apps',
    fields: [
      f('iconStyle', 'select', 'شكل الأيقونات', { options: { classic: 'الشكل الحالي', color: 'مجسّمة ملوّنة' }, preview: 'home', help: 'الشكل الحالي يتبع ألوان الثيم. والصورة التي تختارها لأيقونة بعينها تظهر بألوانها في الحالتين.' }),
      ...iconFields().map(({ key, label, ...x }) => f(key, 'imageMap', label, x)),
    ],
  },
  {
    id: 'listingCards',
    title: 'بطاقات الإعلانات',
    icon: 'view_agenda',
    fields: [
      f('listingCardStyle', 'select', 'شكل البطاقة', { options: { compact: 'شريحة مختصرة', large: 'صورة كبيرة' }, preview: 'cards' }),
      f('listingImageHeight', 'number', 'ارتفاع صورة الإعلان (للصورة الكبيرة)', { min: 120, max: 320, step: 1, unit: 'px', preview: 'cards' }),
      f('listingCardRadius', 'number', 'استدارة البطاقة', { min: 0, max: 36, step: 1, unit: 'px', preview: 'cards' }),
      f('listingCardSpacing', 'number', 'المسافة بين البطاقات', { min: 4, max: 30, step: 1, unit: 'px', preview: 'cards' }),
      f('listingTitleSize', 'number', 'حجم عنوان الإعلان', { min: 12, max: 22, step: 0.5, unit: 'px', preview: 'cards' }),
      f('listingShowSeller', 'bool', 'إظهار البائع وصورته', { preview: 'cards' }),
      f('listingShowStats', 'bool', 'إظهار المشاهدات والتعليقات والتفاعلات', { preview: 'cards' }),
      f('listingShowDistance', 'bool', 'إظهار المسافة عن المستخدم', { preview: 'cards' }),
    ],
  },
  {
    id: 'profile',
    title: 'الملف الشخصي',
    icon: 'account_circle',
    fields: [
      f('profileCoverHeight', 'number', 'ارتفاع الغلاف', { min: 100, max: 420, step: 1, unit: 'px', preview: 'profileHeader' }),
      f('profileAvatarRadius', 'number', 'حجم الصورة الشخصية (نصف القطر)', { min: 24, max: 96, step: 1, unit: 'px', preview: 'profileHeader' }),
      f('profileStatsScale', 'percent', 'حجم مستطيل المتابعين', { min: 0.6, max: 1.6, step: 0.01, preview: 'profileHeader' }),
      f('profileTileStyle', 'select', 'شكل مربعات الملف', { options: { color: 'ألوان', photo: 'صور' }, preview: 'profileTiles' }),
      f('profileTileAspect', 'number', 'نسبة عرض المربع إلى ارتفاعه', { min: 0.8, max: 3, step: 0.05, unit: '×', preview: 'profileTiles' }),
      f('profileTileColumns', 'number', 'عدد المربعات في الصف', { min: 1, max: 5, step: 1, unit: '', preview: 'profileTiles' }),
      f('profileTileImages', 'imageMap', 'صور المربعات', { options: PROFILE_TILE_KEYS, preview: 'profileTiles' }),
    ],
  },
  {
    id: 'login',
    title: 'شاشة الدخول',
    icon: 'login',
    fields: [
      f('loginImageUrl', 'image', 'صورة خلفية الدخول', { preview: 'login' }),
      f('backgroundStyle', 'select', 'نمط خلفية التطبيق الافتراضية', { options: { gradient: 'متدرجة', image: 'صورة', plain: 'لون واحد' }, preview: 'app' }),
      f('backgroundImageUrl', 'image', 'صورة الخلفية الافتراضية', { preview: 'app' }),
      f('loginFieldFontSize', 'number', 'حجم خط الخانات', { min: 10, max: 28, step: 0.5, unit: 'px', preview: 'login' }),
      f('loginLabelFontSize', 'number', 'حجم خط العناوين', { min: 9, max: 24, step: 0.5, unit: 'px', preview: 'login' }),
      f('loginFontWeight', 'select', 'سماكة الخط', { options: { normal: 'عادي', bold: 'عريض', black: 'عريض جداً' }, preview: 'login' }),
      f('loginFieldTextColor', 'color', 'لون نص الخانات', { allowEmpty: true, preview: 'login' }),
      f('loginLabelColor', 'color', 'لون العناوين', { allowEmpty: true, preview: 'login' }),
      f('loginFieldRadius', 'number', 'استدارة الخانات', { min: 0, max: 40, step: 1, unit: 'px', preview: 'login' }),
      f('loginFieldHeight', 'number', 'ارتفاع الخانات (الحشو)', { min: 4, max: 28, step: 1, unit: 'px', preview: 'login' }),
      f('loginButtonHeight', 'number', 'ارتفاع زر الدخول', { min: 32, max: 80, step: 1, unit: 'px', preview: 'login' }),
      f('loginButtonColor', 'color', 'لون زر الدخول', { allowEmpty: true, preview: 'login' }),
      f('loginCardOpacity', 'percent', 'شفافية بطاقة الدخول', { min: 0, max: 1, step: 0.01, preview: 'login' }),
      f('loginCardBorderColor', 'color', 'لون إطار بطاقة الدخول', { allowEmpty: true, preview: 'login' }),
      f('loginTabsWidth', 'number', 'عرض تبويبات الدخول', { min: 180, max: 520, step: 1, unit: 'px', preview: 'login' }),
    ],
  },
];

// ── الخانات الدقيقة (fine.*): معرّفة في تطبيق المستخدمين ويولّد ملفها scripts/build_control_catalog.js ──
const FINE = require('./fine_look.json');
const FINE_TYPE = { n: 'number', p: 'percent', c: 'color', b: 'bool', s: 'select' };
const FINE_GROUPS = [
  { id: 'buttons', title: 'الأزرار والتأثيرات', icon: 'smart_button' },
  { id: 'menus', title: 'القوائم والنوافذ المنبثقة', icon: 'menu_open' },
  { id: 'chats', title: 'الرسائل والمحادثة', icon: 'forum' },
  { id: 'bell', title: 'نافذة الجرس', icon: 'notifications' },
  { id: 'details', title: 'صفحة الإعلان', icon: 'article' },
  { id: 'rides', title: 'المشاوير والتتبع والسائق', icon: 'local_taxi' },
  { id: 'orders', title: 'الطلبات وإدارة المتجر', icon: 'receipt_long' },
  { id: 'market', title: 'التعليقات والمزادات والوظائف', icon: 'gavel' },
  { id: 'map', title: 'خريطة الإعلانات', icon: 'map' },
  { id: 'refresh', title: 'السحب للتحديث', icon: 'refresh' },
  { id: 'pages', title: 'كل شاشة على حدة', icon: 'devices' },
];
const FINE_HELP = {
  lgLogo: '0 = بلا شعار. الصورة هي «شعار التطبيق» من الهوية.',
  lgOtpFace: '0 = بلا رمز.',
  ridePanel: 'في الرئيسية، فوق الشريط السفلي.',
  navHideWhen: 'يعمل مع «إخفاء الشريط السفلي أثناء التمرير». «أي حركة» يخفيه في الصعود أيضاً حتى ترفع إصبعك.',
  navHideAfter: '0 = يختفي فور بدء السحب.',
  navHideTime: '0 = يختفي فوراً بلا حركة.',
  navShowTime: '0 = يعود فوراً بلا حركة.',
  navReturn: '0 = لا يعود إلا عند السحب لأعلى، أو عند توقف الحركة إن كان يختفي مع أي حركة.',
  navStay: 'تُحسب من لحظة عودته. 0 = يبقى ظاهراً حتى السحب التالي.',
  detBarHeight: '0 = ارتفاع أزرار التطبيق.',
  detBarText: '0 = حجم كتابة أزرار التطبيق.',
  navDim: 'لطريقة «يبقى مكانه شفافاً».',
  mapFieldColor: 'فارغ = لون خانة بحث الرئيسية.',
  mapFieldInk: 'فارغ = لون خانة بحث الرئيسية.',
  mapFieldIconColor: 'فارغ = لون خانة بحث الرئيسية.',
  menuOpacity: '100% = غير شفافة. كلما قلّت ظهر ما خلف القائمة.',
  menuBg: 'فارغ = اللون المعتاد. يُطبّق في الوضع الفاتح.',
  menuInk: 'فارغ = اللون المعتاد. يُطبّق في الوضع الفاتح، وخيارات الحذف والحظر تبقى بلونها.',
  menuIconInk: 'فارغ = اللون المعتاد. يُطبّق في الوضع الفاتح، وخيارات الحذف والحظر تبقى بلونها.',
  menuRow: 'أقل ارتفاع للسطر، ويزيد وحده إن كبر الخط.',
  dropMax: '1000 = بلا حد. ما زاد عن الطول يظهر بالتمرير داخل القائمة.',
  popMax: '1000 = بلا حد. ما زاد عن الطول يظهر بالتمرير داخل القائمة.',
  dropShadow: 'لا يظهر الظل إن كانت القائمة شفافة.',
  dropPicked: 'فارغ = اللون المعتاد. يُطبّق في الوضع الفاتح.',
  dropArrowInk: 'فارغ = اللون المعتاد. يُطبّق في الوضع الفاتح.',
  topCorner: 'للمستطيل المستدير والورقة والزوايا المقصوصة.',
  topBg1: 'يحل محل ألوان النمط المختار.',
  navBg1: 'يحل محل ألوان النمط المختار.',
  navOpacity: '0% = بلا خلفية. لا يظهر الظل والبروز مع الخلفية الشفافة.',
  topOpacity: '0% = بلا خلفية. لا يظهر الظل والبروز مع الخلفية الشفافة.',
  navBlur: '0 = حسب النمط. تظهر حين تكون الخلفية شفافة.',
  topBlur: '0 = حسب النمط. تظهر حين تكون الخلفية شفافة.',
  navTintHome: 'فارغ = اللون المعتاد. للرموز البسيطة، أما الصور فبألوانها.',
  navMove: 'المستمرة تتحرك ما دامت الأيقونة مختارة. تتوقف إن فعّل المستخدم «تقليل الحركة» في جهازه.',
  navBareStyle: 'تعمل مع «مكان الشريط: أيقونات عائمة بلا شريط». صورة كل أيقونة تُستبدل من «صور الأيقونات».',
  navSkin: '«خلفية الشريط (لون أو صورة)» تظهر فوق النمط إن وُضعت.',
  navPulse: 'بالمئة من حجم الكرة. 0 = بلا حركة.',
  navGap: 'اجعله أكبر إن كبّرت قوة الحركة حتى لا تلمس الكرة الشريط.',
  homeFold: 'يعود عند السحب لأعلى. يعمل مع «تثبيت الجزء العلوي».',
  homeBannerAfter: 'يعمل حين يكون البنر بين الإعلانات. 0 = قبل أول إعلان.',
  catStyle: 'أحجام «الأقسام» السابقة (حجم الأيقونات والمستطيل) تخص المستطيل الكبير.',
  homeBoxStyle: 'الشعار والاسم والسطر تحته تظهر في المستطيل الملون فقط.',
  mapGroup: 'الصور القريبة من بعضها تظهر كصورة واحدة عليها العدد، وتتفرق عند التقريب.',
  refMotion: '«الحركة المناسبة للشكل» تكفي غالباً. غيّرها لتجربة حركة أخرى على الشكل نفسه.',
  refSize: 'الرسومات الملونة تظهر تفاصيلها أوضح من 40 فأكثر.',
  refSpeed: '100% = السرعة المعتادة، و200% ضعفها.',
  refMin: 'حتى تُرى الحركة إن انتهى التحديث بسرعة. لا تؤخر ظهور البيانات.',
  refInk: 'فارغ = ألوان الرسمة الأصلية، أو لون الثيم في نمط اللون الواحد.',
  refInk2: 'للأشكال ذات اللونين. فارغ = اللون الذهبي للثيم.',
  refGap: 'لا أثر له في وسط الشاشة.',
  btnHaptic: 'يعمل في الجوالات التي تدعم الاهتزاز.',
};
const fineField = (key, type, label, section, preview, extra) =>
  f(`fine.${key}`, FINE_TYPE[type], label, { section, preview, ...(type === 'c' ? { allowEmpty: true, help: 'فارغ = اللون المعتاد.' } : {}), ...(type === 'n' ? { unit: key === 'btnSpeed' || key === 'refMin' || key === 'navHideAfter' ? '' : key.startsWith('nav') ? 'ثانية' : 'px' } : {}), ...(FINE_HELP[key] ? { help: FINE_HELP[key] } : {}), ...extra });
for (const g of FINE_GROUPS) SCHEMA.push({ ...g, fields: [] });
for (const { key, type, label, group, section, preview, def, min, max, step, options } of FINE.items) {
  const g = SCHEMA.find((x) => x.id === group);
  g.fields.push(fineField(key, type, label, section, preview, { default: options ? Object.keys(options)[0] : def, ...(options ? { options } : {}), ...(min === undefined ? {} : { min, max, step }) }));
}
for (const { id, label, preview } of FINE.pages) {
  const scale = { default: 1, min: 0.7, max: 1.6, step: 0.01 };
  const tint = { help: 'فارغ = اللون المعتاد. يُطبّق في الوضع الفاتح.' };
  SCHEMA.find((x) => x.id === 'pages').fields.push(
    fineField(`pg_${id}_text`, 'p', `${label}: حجم الكتابة`, label, preview, scale),
    fineField(`pg_${id}_icons`, 'p', `${label}: حجم الرموز`, label, preview, scale),
    fineField(`pg_${id}_radius`, 'p', `${label}: استدارة البطاقات والخانات والأزرار`, label, preview, { ...scale, min: 0, max: 2.5 }),
    fineField(`pg_${id}_button`, 'p', `${label}: ارتفاع الأزرار`, label, preview, scale),
    fineField(`pg_${id}_field`, 'p', `${label}: ارتفاع خانات الكتابة`, label, preview, { ...scale, min: 0.5, max: 2 }),
    fineField(`pg_${id}_photo`, 'p', `${label}: حجم الصور`, label, preview, { ...scale, min: 0.6 }),
    fineField(`pg_${id}_gap`, 'p', `${label}: المسافة حول البطاقات`, label, preview, { ...scale, min: 0, max: 3 }),
    fineField(`pg_${id}_font`, 's', `${label}: نوع الخط`, label, preview, { default: 'app', options: { app: 'خط التطبيق', ...FONTS } }),
    fineField(`pg_${id}_ink`, 'c', `${label}: لون الكتابة`, label, preview, tint),
    fineField(`pg_${id}_bg`, 'c', `${label}: لون الخلفية`, label, preview, tint),
    fineField(`pg_${id}_card`, 'c', `${label}: لون البطاقات`, label, preview, tint),
  );
}

// صلاحية كل مجموعة في الاستوديو: من يملك واحدة لا يرى غيرها ولا يحفظه.
const GROUP_PERMS = {
  brand: 'appearance.edit', colors: 'appearance.edit', surfaces: 'appearance.edit', shape: 'appearance.edit', boxes: 'appearance.buttons', buttons: 'appearance.buttons', menus: 'appearance.buttons',
  typography: 'appearance.fonts', icons: 'appearance.icons', home: 'appearance.home', nav: 'appearance.home', rides: 'appearance.home', orders: 'appearance.home', market: 'appearance.home', listingCards: 'appearance.listings',
  details: 'appearance.listings', map: 'appearance.listings', refresh: 'appearance.buttons', profile: 'appearance.profile', chats: 'appearance.chats', bell: 'appearance.chats', pages: 'appearance.pages', login: 'appearance.login',
};
const STUDIO_PERMS = [...new Set(Object.values(GROUP_PERMS))];
const PERM_BY_KEY = Object.fromEntries(SCHEMA.flatMap((g) => g.fields.map((x) => [x.key, GROUP_PERMS[g.id]])));
/** ما تغيّر فعلاً بين مظهرين، ولا يملك [can] صلاحيته. */
function deniedField(before, after, can) {
  return FIELDS.find((x) => !can(PERM_BY_KEY[x.key]) && JSON.stringify(getPath(before, x.key) ?? null) !== JSON.stringify(getPath(after, x.key) ?? null)) || null;
}

const FIELDS = SCHEMA.flatMap((g) => g.fields);
const FIELD_BY_KEY = Object.fromEntries(FIELDS.map((x) => [x.key, x]));

function getPath(obj, key) {
  return key.split('.').reduce((o, k) => (o && typeof o === 'object' ? o[k] : undefined), obj);
}
function setPath(obj, key, value) {
  const parts = key.split('.');
  let o = obj;
  for (const k of parts.slice(0, -1)) {
    o[k] = o[k] && typeof o[k] === 'object' && !Array.isArray(o[k]) ? { ...o[k] } : {};
    o = o[k];
  }
  if (value === undefined) delete o[parts[parts.length - 1]];
  else o[parts[parts.length - 1]] = value;
}

const httpsUrl = (v) => {
  const s = String(v || '').trim();
  if (!s) return '';
  return /^https:\/\/[^\s]+$/.test(s) && s.length <= 500 ? s : null;
};

/** يتحقق من خانة «خلفية»: لون أو تدرج أو صورة مع الشفافية والحجم. */
function validSurface(v) {
  if (v === null || v === '' || (v && v.mode === 'default')) return { value: undefined };
  if (!v || typeof v !== 'object') return { error: 'Invalid surface.' };
  const mode = ['color', 'gradient', 'image'].includes(v.mode) ? v.mode : null;
  if (!mode) return { error: 'Surface mode must be color, gradient or image.' };
  const out = { mode };
  for (const k of ['color', 'color2', 'tint']) {
    if (v[k] === undefined || v[k] === '') continue;
    if (!HEX.test(String(v[k]))) return { error: `${k} must be #RRGGBB.` };
    out[k] = String(v[k]).toUpperCase();
  }
  if (mode !== 'image' && !out.color) return { error: 'Choose a color.' };
  if (mode === 'gradient' && !out.color2) return { error: 'Choose the second gradient color.' };
  if (mode === 'image') {
    const url = String(v.imageUrl || '').trim();
    if (!MEDIA_URL.test(url) && httpsUrl(url) === null) return { error: 'Upload the image first.' };
    if (!url) return { error: 'Upload the image first.' };
    out.imageUrl = url;
    out.fit = ['cover', 'contain', 'fill', 'repeat'].includes(v.fit) ? v.fit : 'cover';
    out.scale = Math.min(3, Math.max(0.3, Number(v.scale) || 1));
    out.align = ['center', 'top', 'bottom'].includes(v.align) ? v.align : 'center';
  }
  const op = Number(v.opacity);
  out.opacity = Number.isFinite(op) ? Math.min(1, Math.max(0, op)) : 1;
  const top = Number(v.tintOpacity);
  if (out.tint) out.tintOpacity = Number.isFinite(top) ? Math.min(1, Math.max(0, top)) : 0.3;
  const ang = Number(v.angle);
  if (mode === 'gradient') out.angle = Number.isFinite(ang) ? Math.round(((ang % 360) + 360) % 360) : 135;
  return { value: out };
}

/** يطبّق تعديلات الإدارة على المظهر حسب المخطط. يعيد { value } أو { error }. */
function applyPatch(current, body, mediaOk = MEDIA_URL) {
  const next = JSON.parse(JSON.stringify(current || {}));
  for (const field of FIELDS) {
    const raw = field.key.includes('.') ? getPath(body, field.key) : body[field.key];
    const present = field.key.includes('.')
      ? (() => {
          const [a, b] = field.key.split('.');
          return body[a] && typeof body[a] === 'object' && Object.prototype.hasOwnProperty.call(body[a], b);
        })()
      : Object.prototype.hasOwnProperty.call(body, field.key);
    if (!present) continue;
    const v = raw;
    switch (field.type) {
      case 'text': {
        const s = String(v ?? '').trim().slice(0, field.max || 100);
        if (field.required && !s) return { error: `${field.label} مطلوب.` };
        setPath(next, field.key, s);
        break;
      }
      case 'image': {
        const s = String(v ?? '').trim();
        if (s && !mediaOk.test(s) && httpsUrl(s) === null) return { error: `${field.label}: ارفع الصورة أولاً.` };
        setPath(next, field.key, s);
        break;
      }
      case 'color': {
        const s = String(v ?? '').trim();
        if (!s && field.allowEmpty) {
          setPath(next, field.key, field.key.includes('.') ? undefined : '');
          break;
        }
        if (!HEX.test(s)) return { error: `${field.label}: اللون يجب أن يكون بصيغة #RRGGBB.` };
        setPath(next, field.key, s.toUpperCase());
        break;
      }
      case 'number':
      case 'percent': {
        const n = Number(v);
        if (!Number.isFinite(n) || n < field.min || n > field.max) {
          return { error: `${field.label}: القيمة بين ${field.min} و${field.max}.` };
        }
        setPath(next, field.key, field.step && field.step >= 1 ? Math.round(n) : Math.round(n * 1000) / 1000);
        break;
      }
      case 'bool':
        if (typeof v !== 'boolean') return { error: `${field.label}: قيمة غير صالحة.` };
        setPath(next, field.key, v);
        break;
      case 'select':
        if (!Object.prototype.hasOwnProperty.call(field.options, v)) return { error: `${field.label}: اختيار غير صالح.` };
        setPath(next, field.key, v);
        break;
      case 'surface': {
        const r = validSurface(v);
        if (r.error) return { error: `${field.label}: ${r.error}` };
        setPath(next, field.key, r.value);
        break;
      }
      case 'imageMap': {
        const out = {};
        for (const [k, url] of Object.entries(v && typeof v === 'object' ? v : {})) {
          if (!field.options[k]) continue;
          const s = String(url || '').trim();
          if (s && !mediaOk.test(s)) return { error: `${field.label}: ارفع الصور أولاً.` };
          if (s) out[k] = s;
        }
        setPath(next, field.key, out);
        break;
      }
      default:
        break;
    }
    // الدقيقة المساوية لأساسها لا تُحفظ، فيبقى ما يصل للتطبيق صغيراً.
    if (field.key.startsWith('fine.') && getPath(next, field.key) === field.default) setPath(next, field.key, undefined);
  }
  return { value: next };
}

/** خيارات «هوية الألوان» تُقرأ حيّة من مكتبة الثيمات. */
function setPresets(get) {
  Object.defineProperty(FIELD_BY_KEY.defaultPreset, 'options', { get, enumerable: true, configurable: true });
}

/** إعادة خانات محددة (أو الكل) إلى القيم الأساسية. */
function resetKeys(current, defaults, keys) {
  if (!Array.isArray(keys)) return JSON.parse(JSON.stringify(defaults));
  const next = JSON.parse(JSON.stringify(current || {}));
  for (const key of keys) {
    if (!FIELD_BY_KEY[key]) continue;
    const def = getPath(defaults, key);
    setPath(next, key, def === undefined ? undefined : JSON.parse(JSON.stringify(def)));
  }
  return next;
}

/** المخطط مع القيم الأساسية لكل خانة (لزر «إعادة الضبط» والمعاينة). */
// أقسام فرعية داخل كل مجموعة (المستوى الثالث في استوديو التصميم).
const SECTIONS = {
  brand: [['الاسم والشعار', ['appName', 'tagline', 'logoUrl']], ['الألوان الأساسية', ['defaultPreset', 'primaryColor', 'accentColor']], ['الوضع والثيم', ['defaultMode', 'allowUserThemeChange']]],
  colors: [['النصوص', ['colorOverrides.ink', 'colorOverrides.muted']], ['الخلفيات والبطاقات', ['colorOverrides.surface', 'colorOverrides.card', 'colorOverrides.inputFill', 'colorOverrides.border']], ['ألوان الحالات', ['colorOverrides.gold', 'colorOverrides.danger', 'colorOverrides.success', 'colorOverrides.verifiedBlue']]],
  surfaces: [['التطبيق', ['surfaces.appBackground', 'surfaces.topBar', 'surfaces.bottomNav']], ['الرئيسية', ['surfaces.homeHeader', 'surfaces.homeCategories']], ['الملف والدخول', ['surfaces.profileHeader', 'surfaces.loginBackground']]],
  shape: [['الأزرار', ['buttonStyle', 'buttonRadius']], ['البطاقات والخط', ['cardRadius', 'fontScale']], ['الزجاج والتمويه', ['glassOpacity', 'blurSigma']]],
  typography: [
    ['شكل الخط', ['fontFamily', 'headingFontFamily', 'fontWeightBoost']],
    ...TEXT_ROLES.map(([k, label]) => [label, [`text.${k}Size`, `text.${k}Color`, `text.${k}Weight`]]),
  ],
  boxes: [
    ['الأحجام', ['boxDensity', 'buttonHeight', 'inputPadding', 'listTilePadding', 'cardMargin']],
    ['الاستدارة', ['dialogRadius', 'sheetRadius']],
    ['الحركة', ['boxMotion']],
  ],
  nav: [['الألوان والنمط', []], ['الشكل والأبعاد', ['navBarHeight']], ['الشفافية والبروز', []], ['أيقونات الشريط', ['navIconSize', 'navColorful']], ['زر الوسط', ['addButtonSize']], ['اختفاء الشريط عند التمرير', ['navHideOnScroll']]],
  home: [['التخطيط', ['homePinnedTop', 'homeGap', 'homeSideMargin', 'topBarHeight']], ['البحث', ['homeSearchPadding', 'homeSearchRadius']], ['البنر', ['bannerHeight', 'bannerRadius', 'bannerOpacity']], ['الأقسام', ['categoryIconSize', 'categorySpacing', 'categoryPanelPadding', 'categoryPanelRadius']]],
  icons: [['الشكل', ['iconStyle']], ...Object.entries(ICON_GROUPS).map(([id, title]) => [title, [`appIcons.${id}`]])],
  listingCards: [['الشكل والأبعاد', ['listingCardStyle', 'listingImageHeight', 'listingCardRadius', 'listingCardSpacing', 'listingTitleSize']], ['المعلومات الظاهرة', ['listingShowSeller', 'listingShowStats', 'listingShowDistance']]],
  profile: [['الغلاف والصورة', ['profileCoverHeight', 'profileAvatarRadius', 'profileStatsScale']], ['مربعات الخيارات', ['profileTileStyle', 'profileTileAspect', 'profileTileColumns', 'profileTileImages']]],
  login: [['الخلفية', ['loginImageUrl', 'backgroundStyle', 'backgroundImageUrl']], ['الخطوط والألوان', ['loginFieldFontSize', 'loginLabelFontSize', 'loginFontWeight', 'loginFieldTextColor', 'loginLabelColor']], ['الخانات والأزرار', ['loginFieldRadius', 'loginFieldHeight', 'loginButtonHeight', 'loginButtonColor', 'loginTabsWidth']], ['البطاقة', ['loginCardOpacity', 'loginCardBorderColor']]],
};
function sectionOf(groupId, key) {
  const hit = (SECTIONS[groupId] || []).find(([, keys]) => keys.includes(key));
  return hit ? hit[0] : 'أخرى';
}

function schemaWithDefaults(defaults) {
  return SCHEMA.map((g) => ({
    ...g,
    sections: [...new Set([...(SECTIONS[g.id] || []).map(([title]) => title), ...g.fields.map((x) => x.section).filter(Boolean)])],
    fields: g.fields.map((x) => ({ ...x, section: x.section || sectionOf(g.id, x.key), default: x.default ?? getPath(defaults, x.key) ?? null })),
  }));
}

module.exports = { STUDIO_PERMS, GROUP_PERMS, PERM_BY_KEY, deniedField, setPresets, SCHEMA, FIELDS, SURFACES, COLOR_OVERRIDES, FONTS, TEXT_ROLES, applyPatch, resetKeys, schemaWithDefaults, validSurface };
