'use strict';

// الإدارة: حسابات المسؤولين بصلاحيات ديناميكية، والتحكم الكامل بالتطبيق
// (الإعدادات، المحتوى، المظهر، الإشعارات، المستخدمين، العملات، الطلبات).
// وأيضاً واجهات المستخدم لطلبات الشراء والشحن والمحفظة والإشعارات.

const { settingsOf, pageOf, countryNow } = require('./country_env');
const scope = require('./admin_scope');
const { createHandover, newCodes } = require('./handover');
const { own } = require('./safe');
const { createAdminGuard } = require('./admin_guard');
const { createAccounts } = require('./accounts');
const { limited, idle } = require('./dashboard');
const crypto = require('crypto');
const rateLimit = require('express-rate-limit');

const MIN_PASSWORD_LENGTH = 6;

const PERMISSIONS = {
  'dashboard.view': 'عرض لوحة الإحصائيات',
  'users.view': 'عرض المستخدمين',
  'users.ban': 'حظر وفك حظر المستخدمين',
  'coins.grant': 'منح وخصم العملات',
  'payments.view': 'عرض المدفوعات',
  'requests.view': 'عرض طلبات الشراء والشحن',
  'requests.manage': 'إدارة حالات الطلبات وتكلفتها',
  'settings.edit': 'إعدادات التطبيق والأسعار والباقات',
  'content.edit': 'المحتوى: البنرات ومعلومات الدعم والروابط',
  'appearance.edit': 'المظهر: الثيم والخلفية والشفافية',
  'notifications.send': 'إرسال الإشعارات',
  'admins.manage': 'إدارة حسابات المسؤولين وصلاحياتهم',
  'audit.view': 'عرض سجل العمليات',
  'listings.manage': 'إخفاء الإعلانات وإظهارها وملاحظات الإدارة',
  'kyc.review': 'مراجعة توثيق الهوية',
  'stats.view': 'إحصائيات التثبيت والفتح والمتصلين',
  'support.chat': 'الرد على دردشات الدعم الفني',
  'chats.monitor': 'مراقبة دردشات المستخدمين (بدون علم الأطراف)',
  'badges.manage': 'الشارات والمستويات والأوسمة',
  'reports.manage': 'مراجعة البلاغات والشكاوى',
  'store.manage': 'متجر تزيين البروفايل وأسعاره',
  'partners.manage': 'مراجعة حسابات الأعمال ومستنداتها وقبولها أو رفضها',
  // صلاحيات أدق:
  'users.phone': 'رؤية أرقام جوالات المستخدمين كاملة',
  'users.names': 'اعتماد أو رفض طلبات تغيير الأسماء',
  'coins.deduct': 'خصم العملات من المستخدمين',
  'listings.feature': 'تمييز الإعلانات مجاناً',
  'comments.moderate': 'مراجعة التعليقات وإخفاؤها',
  'geo.edit': 'تعديل المناطق والمدن والأحياء',
  'jobs.manage': 'إدارة قسم الوظائف (إخفاء وإظهار)',
  'listings.edit': 'تعديل أي إعلان وتحويله لمزاد أو إلغاء مزاده',
  'maps.manage': 'إعدادات الخرائط ومزوّدها',
  'messages.edit': 'رسائل التطبيق القصيرة: نصوصها وإيقافها وطريقة ظهورها',
  // صلاحيات دقيقة جديدة (كل قسم بصلاحيته، بلا تكرار):
  'users.edit': 'تعديل بيانات المستخدمين: الاسم والدولة والجنس والنبذة والصور',
  'users.phoneEdit': 'تغيير رقم جوال المستخدم (حساس)',
  'users.location': 'المواقع المباشرة للمستخدمين والسائقين',
  'ids.manage': 'الأرقام المميزة (ID) وأسعارها',
  'features.toggle': 'تشغيل وإيقاف خصائص التطبيق',
  'versions.manage': 'الإصدارات وبيانات التحديث (حساس)',
  'branding.manage': 'هوية التطبيق: الاسم والأيقونة',
  'ambience.manage': 'الخلفيات الحية: الموسيقى والفيديو والتأثيرات',
  'appPermissions.manage': 'أذونات الجهاز: متى وكيف يطلبها التطبيق',
  'popups.manage': 'الإشعارات المنبثقة: إنشاؤها وشكلها ونغمتها وجمهورها',
  'texts.edit': 'النصوص وإظهار وإخفاء عناصر التطبيق',
  'storage.view': 'المخازن: عرض الصور والملفات',
  'storage.manage': 'المخازن: رفع الملفات وتعديل بياناتها',
  'keys.view': 'المفاتيح والربط: عرض الحالة فقط (بدون القيم)',
  'keys.manage': 'المفاتيح والربط: إضافة وتعديل وحذف المفاتيح (حساس)',
  // الإصدار 4: فصل الصلاحيات المالية والحرجة والتحكم الموحد.
  'pricing.edit': 'أسعار الخدمات والرسوم (حساس)',
  'ridePricing.edit': 'تسعير المشاوير والعمولة (حساس)',
  'app.critical': 'الإعدادات الحرجة: الصيانة والدفع والدخول والتوثيق (حساس)',
  'limits.manage': 'حدود الاستخدام وسرعة التحديث',
  'control.history': 'عرض سجل تغييرات الإعدادات',
  'control.schedule': 'جدولة تغييرات الإعدادات',
  'control.transfer': 'تصدير واستيراد الإعدادات (حساس)',
  'security.tune': 'ضبط الأمان: رموز التحقق ومدة الجلسات (حساس)',
  'layout.edit': 'ترتيب وإظهار أقسام وعناصر التطبيق',
  'options.edit': 'قوائم الاختيارات: أسباب البلاغ وحالات السلعة وغيرها',
  'dues.settle': 'تسجيل سداد مستحقات السائقين (حساس)',
  'ids.grant': 'منح وسحب الأرقام المميزة (حساس)',
  'badges.grant': 'منح وسحب الشارات للمستخدمين',
  'notifications.broadcast': 'إرسال إشعار لكل المستخدمين (حساس)',
  'push.manage': 'تنبيهات شاشة الجوال: صوت كل نوع ولونه وصورته وتجربته',
  'sounds.manage': 'الصوتيات: رفع النغمات وأصوات التطبيق',
  'themes.manage': 'مكتبة الثيمات: إنشاؤها وتعديلها وجدولتها واختيار الافتراضي',
  'cvs.view': 'عرض السير الذاتية وملفاتها',
  'users.sessions': 'إنهاء جلسات المستخدمين',
  // الإصدار 5: صلاحيات «عرض فقط»، وفصل الحذف والعمليات المؤثرة عن الإدارة اليومية.
  'users.dossier': 'الملف الكامل للمستخدم: طلباته ومدفوعاته ودردشاته حسب صلاحياتها',
  'kyc.view': 'عرض طلبات توثيق الهوية فقط (بدون صور الهوية)',
  'users.password': 'توليد كلمة مرور جديدة لأي مستخدم (حساس)',
  'users.create': 'إضافة مستخدمين جدد برقم الجوال وكلمة مرور مؤقتة (حساس)',
  'partners.create': 'إنشاء حسابات أعمال جاهزة بكلمة مرور (حساس)',
  'partners.view': 'عرض حسابات الأعمال فقط (بدون المستندات)',
  'partners.suspend': 'إيقاف حسابات الأعمال وإعادة تفعيلها',
  'listings.view': 'عرض الإعلانات والمزادات فقط',
  'listings.delete': 'حذف الإعلانات نهائياً (حساس)',
  'comments.delete': 'حذف التعليقات وردودها نهائياً',
  'jobs.feature': 'تمييز الوظائف مجاناً',
  'jobs.delete': 'حذف الوظائف نهائياً (حساس)',
  'cvs.manage': 'إخفاء السير الذاتية المخالفة عن أصحاب العمل',
  'requests.assign': 'تعيين السائقين للطلبات وتغييرهم',
  'support.view': 'عرض دردشات الدعم الفني فقط بدون رد',
  'reports.view': 'عرض البلاغات والشكاوى فقط',
  'payments.resolve': 'مراجعة المدفوعات وطلبات الشحن بالتحويل (حساس)',
  'support.topup': 'شحن العملات من محادثة الدعم بعد استلام المبلغ (حساس)',
  'payments.methods': 'طرق الدفع وأرقام حسابات التحويل لكل دولة (حساس)',
  'packages.edit': 'باقات شحن العملات وأسعارها (حساس)',
  'categories.edit': 'الأقسام الرئيسية والفرعية: إضافتها وترتيبها وإخفاؤها',
  'control.rollback': 'التراجع عن تغييرات الإعدادات واستعادة القيم السابقة (حساس)',
  'versions.build': 'بناء إصدار جديد من التطبيقين ونشره (حساس)',
  'storage.delete': 'المخازن: حذف الملفات نهائياً (حساس)',
  'storage.backup': 'النسخ الاحتياطي ونقل الملفات للسحابة (حساس)',
  'moderators.manage': 'ترقية المستخدمين لمشرفين وتعديل صلاحياتهم (حساس)',
  // الإصدار 6: أدق فصل: التراجع عن الإجراء والحذف والمستندات والأسعار، كل واحد بصلاحيته.
  'users.photos': 'تغيير صور المستخدم: الشخصية والغلاف',
  'users.bio': 'تعديل نبذة المستخدم وتفاصيل ملفه',
  'users.unban': 'فك حظر المستخدمين',
  'users.privacy': 'تعديل خصوصية ملف المستخدم وظهوره متصلاً',
  'kyc.documents': 'رؤية صور الهوية وفيديو التحقق (حساس)',
  'kyc.revoke': 'سحب توثيق حساب موثق (حساس)',
  'partners.documents': 'رؤية مستندات حسابات الأعمال (حساس)',
  'badges.delete': 'حذف الشارات نهائياً من كل حامليها',
  'listings.restore': 'إظهار الإعلانات المخفية من جديد',
  'listings.notes': 'ملاحظات الإدارة على الإعلانات',
  'listings.price': 'تعديل أسعار إعلانات المستخدمين',
  'auctions.cancel': 'إلغاء مزاد أي مستخدم قبل المزايدة',
  'auctions.bidders': 'رؤية المزايدين وأسمائهم ولو أخفاها صاحب المزاد',
  'auctions.tune': 'إعدادات المزادات: الأسماء والمطرقة والمدد',
  'comments.restore': 'إظهار التعليقات المخفية من جديد',
  'jobs.restore': 'إظهار الوظائف المخفية من جديد',
  'fields.edit': 'خانات نموذج إضافة الإعلان',
  'requests.price': 'تحديد التكلفة النهائية لطلبات الشحن',
  'support.close': 'إغلاق محادثات الدعم الفني',
  'store.delete': 'إيقاف قطع متجر الزينة',
  'push.test': 'إرسال إشعار تجريبي لجوال مستخدم',
  'sounds.tones': 'رفع النغمات وتسميتها وحذفها',
  'popups.delete': 'حذف الإشعارات المنبثقة',
  'privacy.tune': 'افتراضات خصوصية الملفات وعلامات القراءة',
  'control.export': 'تصدير نسخة من الإعدادات',
  'updates.auto': 'التحديث التلقائي وطريقة إلزامه (حساس)',
  'themes.default': 'اختيار الثيم الافتراضي للتطبيق',
  'themes.delete': 'حذف الثيمات المضافة',
  'tiles.edit': 'المربعات المضافة ووجهاتها',
  'ads.boards': 'لوحات الإعلانات ومعالم الدول',
  'adminApp.security': 'قيود دخول تطبيق الإدارة: الأجهزة والشبكات والساعات (حساس)',
  'adminApp.devices': 'أجهزة الإدارة: اعتمادها وحظرها (حساس)',
  'adminApp.identity': 'اسم تطبيق الإدارة وشعاره وألوانه',
  'adminApp.updates': 'تثبيت تطبيق الإدارة وتحديثه: الرابط والرسالة والإلزام (حساس)',
  // الإصدار 7: تفصيل استوديو التصميم، والتحكم حسب الدولة.
  'appearance.fonts': 'التصميم: خطوط النصوص وأحجامها وألوانها',
  'appearance.icons': 'التصميم: الأيقونات والرموز وصورها',
  'appearance.buttons': 'التصميم: شكل الأزرار والمربعات والقوائم المنسدلة',
  'appearance.home': 'التصميم: الرئيسية ومربع البحث والشريط العلوي والسفلي',
  'appearance.listings': 'التصميم: بطاقات الإعلانات وصفحة الإعلان',
  'appearance.profile': 'التصميم: الملف الشخصي وقياساته',
  'appearance.chats': 'التصميم: الرسائل ونافذة الجرس',
  'appearance.pages': 'التصميم: مقاس نصوص كل شاشة ورموزها وخلفيتها',
  'appearance.login': 'التصميم: شاشة الدخول',
  'countries.visibility': 'الدول: من يرى إعلانات من',
  'countries.block': 'الدول: حظر دولة أو إيقاف التسجيل منها (حساس)',
  'countries.sections': 'الدول: إيقاف أقسام لدولة محددة',
  'countries.messages': 'الدول: إعلان ورسالة ترحيب لكل دولة',
  'countries.design': 'الدول: ثيم وتصميم ونغمة لكل دولة',
  'actions.listings': 'إجراءات الإعلانات: من ينشر ويعدّل ويحذف ويرفع ويميّز ويشتري',
  'actions.social': 'إجراءات التواصل: من يتابع ويرسل الوسائط ويعدّل تعليقه ويحذفه',
  'actions.account': 'إجراءات الحساب: من يغيّر اسمه وصورته ورقمه ونبذته',
  'actions.jobs': 'إجراءات الوظائف: من ينشر ويتقدم ويضيف سيرته ويدعو المرشحين',
  'users.restrict': 'تقييد مستخدم عن إجراءات محددة لمدة دون حظر حسابه',
  // الإصدار 8: المراقبة، كل باب بصلاحيته.
  'actions.service': 'إجراءات الخدمة: من يقيّم المشوار ويراسل الدعم',
  'monitor.security': 'المراقبة: محاولات الاختراق والدخول الخاطئ (حساس)',
  'monitor.block': 'المراقبة: حظر الشبكات المشبوهة ورفع حظرها (حساس)',
  'monitor.abuse': 'المراقبة: السب والإساءة وما كُتب فيها (حساس)',
  'words.manage': 'الكلمات المحظورة وما يحدث لمن يكتبها',
  'monitor.performance': 'المراقبة: سرعة الخادم والذاكرة والحفظ والخدمات',
  'monitor.cache': 'المراقبة: تحديث النسخ المخزنة مؤقتاً',
  'monitor.errors': 'المراقبة: أخطاء الخادم والتطبيق ومسحها',
  'monitor.tune': 'المراقبة: الحدود والتنبيهات والحظر التلقائي (حساس)',
  'coins.refund': 'إعادة عملات عملية خصم محددة إلى صاحبها (حساس)',
  'database.view': 'قاعدة البيانات: بنية الجداول والروابط وحالة المطابقة',
  'database.browse': 'قاعدة البيانات: تصفح السجلات، حسب صلاحية كل قسم (حساس)',
  'database.check': 'قاعدة البيانات: فحص الترابط والأرصدة وإعادة المطابقة',
  'database.design': 'قاعدة البيانات: إضافة الروابط والجداول الخاصة وخاناتها (حساس)',
  'database.records': 'قاعدة البيانات: سجلات الجداول الخاصة',
  'database.tune': 'قاعدة البيانات: مدد المطابقة والحفظ',
  'database.mirror': 'قاعدة البيانات: النسخ إلى قاعدة ثانية (حساس)',
};

// مجموعات الصلاحيات (نفس ترتيب أقسام تطبيق الإدارة، وكل صلاحية في مجموعة واحدة فقط).
const PERMISSION_GROUPS = {
  'نظرة عامة': ['dashboard.view', 'stats.view'],
  'المستخدمون والحسابات': ['users.view', 'users.create', 'users.edit', 'users.photos', 'users.bio', 'users.privacy', 'users.phone', 'users.phoneEdit', 'users.password', 'users.ban', 'users.unban', 'users.restrict', 'users.sessions', 'users.names', 'users.dossier', 'kyc.view', 'kyc.documents', 'kyc.review', 'kyc.revoke', 'partners.view', 'partners.documents', 'partners.manage', 'partners.create', 'partners.suspend', 'badges.manage', 'badges.delete', 'badges.grant'],
  'السوق والإعلانات': ['listings.view', 'listings.manage', 'listings.restore', 'listings.notes', 'listings.feature', 'listings.edit', 'listings.price', 'listings.delete', 'auctions.bidders', 'auctions.cancel', 'auctions.tune', 'comments.moderate', 'comments.restore', 'comments.delete', 'jobs.manage', 'jobs.restore', 'jobs.feature', 'jobs.delete', 'cvs.view', 'cvs.manage', 'categories.edit', 'fields.edit'],
  'المشاوير والطلبات': ['requests.view', 'requests.manage', 'requests.price', 'requests.assign', 'users.location', 'ridePricing.edit', 'dues.settle'],
  'الدعم والبلاغات': ['support.view', 'support.chat', 'support.close', 'reports.view', 'reports.manage', 'chats.monitor'],
  'المال والمتاجر': ['payments.view', 'payments.resolve', 'support.topup', 'payments.methods', 'pricing.edit', 'packages.edit', 'coins.grant', 'coins.deduct', 'coins.refund', 'store.manage', 'store.delete', 'ids.manage', 'ids.grant'],
  'الإشعارات والرسائل': ['notifications.send', 'notifications.broadcast', 'push.manage', 'push.test', 'sounds.manage', 'sounds.tones', 'popups.manage', 'popups.delete', 'messages.edit'],
  'التحكم بالتطبيق': ['features.toggle', 'actions.listings', 'actions.social', 'actions.account', 'actions.jobs', 'actions.service', 'settings.edit', 'app.critical', 'limits.manage', 'privacy.tune', 'options.edit', 'control.history', 'control.rollback', 'control.schedule', 'control.export', 'control.transfer', 'maps.manage', 'appPermissions.manage', 'ambience.manage', 'branding.manage', 'versions.manage', 'updates.auto', 'versions.build'],
  'المحتوى والتصميم': ['appearance.edit', 'appearance.fonts', 'appearance.icons', 'appearance.buttons', 'appearance.home', 'appearance.listings', 'appearance.profile', 'appearance.chats', 'appearance.pages', 'appearance.login', 'themes.manage', 'themes.default', 'themes.delete', 'layout.edit', 'tiles.edit', 'ads.boards', 'content.edit', 'texts.edit', 'geo.edit'],
  'الدول': ['countries.visibility', 'countries.block', 'countries.sections', 'countries.messages', 'countries.design'],
  'المخازن': ['storage.view', 'storage.manage', 'storage.delete', 'storage.backup'],
  'قاعدة البيانات': ['database.view', 'database.browse', 'database.check', 'database.design', 'database.records', 'database.tune', 'database.mirror'],
  'المراقبة': ['monitor.security', 'monitor.block', 'monitor.abuse', 'words.manage', 'monitor.performance', 'monitor.cache', 'monitor.errors', 'monitor.tune'],
  'تطبيق الإدارة': ['adminApp.devices', 'adminApp.security', 'adminApp.identity', 'adminApp.updates'],
  'الأمان والصلاحيات': ['admins.manage', 'moderators.manage', 'security.tune', 'keys.view', 'keys.manage', 'audit.view'],
};
// صلاحيات حساسة: تظهر بعلامة حمراء في محرر الصلاحيات، وأغلب عملياتها تطلب تأكيد كلمة المرور.
const SENSITIVE_PERMISSIONS = ['admins.manage', 'keys.manage', 'keys.view', 'users.phoneEdit', 'users.phone', 'chats.monitor', 'coins.grant', 'coins.deduct', 'versions.manage', 'storage.manage', 'users.ban',
  'pricing.edit', 'ridePricing.edit', 'app.critical', 'control.transfer', 'security.tune', 'dues.settle', 'ids.grant', 'notifications.broadcast', 'cvs.view', 'users.sessions',
  'users.password', 'users.create', 'partners.create', 'users.dossier', 'listings.delete', 'jobs.delete', 'payments.resolve', 'packages.edit', 'control.rollback', 'versions.build', 'storage.delete', 'storage.backup', 'moderators.manage',
  'kyc.documents', 'kyc.revoke', 'partners.documents', 'updates.auto', 'adminApp.security', 'adminApp.devices', 'countries.block', 'adminApp.updates', 'monitor.security', 'monitor.block', 'monitor.abuse', 'monitor.tune',
  'coins.refund', 'database.browse', 'database.design', 'database.mirror', 'payments.methods', 'support.topup'];
// نسخة الصلاحيات الحالية: ما يُحفظ بها لا تُضاف إليه صلاحيات ضمنية.
const PERMS_VERSION = 9;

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
// تقسيم الإصدار 4: من يملك القديمة يحتفظ بما كان يستطيعه فقط.
// security.tune وcontrol.transfer وcontrol.schedule لا تُمنح ضمنياً لأحد.
const SPLIT_V4 = {
  'settings.edit': ['pricing.edit', 'ridePricing.edit', 'app.critical', 'limits.manage', 'control.history', 'options.edit'],
  'features.toggle': ['app.critical'],
  'appearance.edit': ['layout.edit'],
  'content.edit': ['layout.edit'],
  'partners.manage': ['dues.settle'],
  'payments.view': ['dues.settle'],
  'ids.manage': ['ids.grant'],
  'badges.manage': ['badges.grant'],
  'notifications.send': ['notifications.broadcast'],
  // كان يصل صندوق كل المستخدمين عبر خيار «إرسال للصندوق».
  'popups.manage': ['notifications.broadcast'],
  'jobs.manage': ['cvs.view'],
  'users.ban': ['users.sessions'],
};
// تقسيم الإصدار 5: العمليات المفصولة تبقى لمن كانت متاحة له.
const SPLIT_V5 = {
  'users.view': ['users.dossier'],
  'kyc.review': ['kyc.view'],
  'partners.manage': ['partners.view', 'partners.suspend'],
  'listings.manage': ['listings.view'],
  'listings.feature': ['listings.view'],
  'listings.edit': ['listings.view', 'listings.delete'],
  'comments.moderate': ['comments.delete'],
  'jobs.manage': ['jobs.feature', 'jobs.delete', 'cvs.manage'],
  'requests.manage': ['requests.assign'],
  'support.chat': ['support.view'],
  'reports.manage': ['reports.view'],
  'coins.grant': ['payments.resolve'],
  'pricing.edit': ['packages.edit'],
  'content.edit': ['categories.edit'],
  'control.history': ['control.rollback'],
  'versions.manage': ['versions.build'],
  'storage.manage': ['storage.delete', 'storage.backup'],
  'admins.manage': ['moderators.manage'],
};
// تقسيم الإصدار 6: كل قدرة مفصولة تبقى لمن كانت عنده. الجديدة كلياً (كشف المزايدين، خصوصية المستخدم،
// أمان تطبيق الإدارة وأجهزته) لا تُمنح ضمنياً لأحد.
const SPLIT_V6 = {
  'users.edit': ['users.photos', 'users.bio'],
  'users.ban': ['users.unban'],
  'kyc.review': ['kyc.documents', 'kyc.revoke'],
  'partners.manage': ['partners.documents'],
  'badges.manage': ['badges.delete'],
  'listings.manage': ['listings.restore', 'listings.notes'],
  'listings.edit': ['listings.price', 'auctions.cancel'],
  'limits.manage': ['auctions.tune'],
  'comments.moderate': ['comments.restore'],
  'jobs.manage': ['jobs.restore'],
  'options.edit': ['fields.edit'],
  'requests.manage': ['requests.price'],
  'support.chat': ['support.close'],
  'store.manage': ['store.delete'],
  'push.manage': ['push.test'],
  'sounds.manage': ['sounds.tones'],
  'popups.manage': ['popups.delete'],
  'control.transfer': ['control.export'],
  'versions.manage': ['updates.auto'],
  'themes.manage': ['themes.default', 'themes.delete'],
  'layout.edit': ['tiles.edit'],
  'settings.edit': ['privacy.tune'],
};
// تقسيم الإصدار 7: من كان يعدّل التصميم كله يحتفظ به. صلاحيات الدول جديدة فلا تُمنح ضمنياً.
const SPLIT_V7 = {
  'appearance.edit': ['appearance.fonts', 'appearance.icons', 'appearance.buttons', 'appearance.home', 'appearance.listings', 'appearance.profile', 'appearance.chats', 'appearance.pages', 'appearance.login'],
};
// الإصدار 8: من كان يمنح العملات يستطيع إعادة عملية بعينها.
const SPLIT_V8 = { 'coins.grant': ['coins.refund'] };
// الإصدار 9: من كان يعدّل البنرات يدير لوحات الإعلانات.
const SPLIT_V9 = { 'content.edit': ['ads.boards'] };
function withLegacy(perms, version) {
  const list = Array.isArray(perms) ? perms : [];
  const v = Number(version) || 0;
  const out = new Set(list);
  if (v < 2) for (const p of list) for (const extra of LEGACY_IMPLIES[p] || []) out.add(extra);
  if (v < 3) for (const p of [...out]) for (const extra of SPLIT_V3[p] || []) out.add(extra);
  if (v < 4) for (const p of [...out]) for (const extra of SPLIT_V4[p] || []) out.add(extra);
  if (v < 5) for (const p of [...out]) for (const extra of SPLIT_V5[p] || []) out.add(extra);
  if (v < 6) for (const p of [...out]) for (const extra of SPLIT_V6[p] || []) out.add(extra);
  if (v < 7) for (const p of [...out]) for (const extra of SPLIT_V7[p] || []) out.add(extra);
  if (v < 8) for (const p of [...out]) for (const extra of SPLIT_V8[p] || []) out.add(extra);
  if (v < 9) for (const p of [...out]) for (const extra of SPLIT_V9[p] || []) out.add(extra);
  return [...out].filter((p) => PERMISSIONS[p]);
}
const ALL_PERMISSIONS = Object.keys(PERMISSIONS);

// بوابة المشرفين داخل تطبيق المستخدمين: صلاحيات الإشراف فقط.
// الإدارة العليا (المالك ومن يدير المسؤولين) تدخل من تطبيق الإدارة المنفصل فقط.
// كل الصلاحيات قابلة للمنح والاستخدام من تطبيق المستخدمين، والحساسة منها تتطلب تأكيد كلمة المرور.
const STAFF_PORTAL_BLOCKED = [];
const isTopAdmin = (a) => a && (a.role === 'owner' || effectivePermissions(a).includes('admins.manage'));
// صلاحيات يمكن منحها لمستخدم عادي تمت ترقيته لمشرف.
// كل صلاحية في تطبيق الإدارة يمكن منحها لمشرف في تطبيق المستخدمين.
const MODERATOR_GRANTABLE = () => ALL_PERMISSIONS;
// الأدوار المخصصة (store.roles): تُقرأ حيّة فيصل تعديل الدور لكل حامليه فوراً.
let customRole = () => null;
// الأدوار المخصصة بدأت مع الإصدار 4 ولم تكن تحفظ رقمه.
const rolePermissions = (role) => cleanPermissions(withLegacy(role.permissions, role.permsVersion || 4));
/** الصلاحيات الفعلية: المالك كل شيء، الأدوار الجاهزة من قالبها، والمخصص كما حُدد. */
function effectivePermissions(a) {
  if (!a) return [];
  if (a.role === 'owner') return ALL_PERMISSIONS;
  const role = a.roleId ? customRole(a.roleId) : null;
  if (role) return scope.scopedPerms(a, rolePermissions(role));
  if (a.role && a.role !== 'custom' && ROLE_TEMPLATES[a.role]) return scope.scopedPerms(a, ROLE_TEMPLATES[a.role].permissions);
  return scope.scopedPerms(a, withLegacy(a.permissions, a.permsVersion));
}
const staffPermissions = (a) => effectivePermissions(a).filter((p) => !STAFF_PORTAL_BLOCKED.includes(p));

const ROLE_TEMPLATES = {
  country: { label: 'مدير دولة (كل الصلاحيات)', permissions: scope.COUNTRY_PERMS },
  owner: { label: 'المالك', permissions: ALL_PERMISSIONS },
  manager: { label: 'مدير', permissions: ALL_PERMISSIONS.filter((p) => !['admins.manage', 'moderators.manage', 'security.tune', 'adminApp.security', 'adminApp.devices', 'adminApp.updates', 'monitor.tune', 'database.mirror'].includes(p)) },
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
      'cvs.view',
      'notifications.broadcast',
    ],
  },
  supportOrders: {
    label: 'دعم الطلبات والتوصيل',
    support: ['orders', 'shipping'],
    permissions: ['dashboard.view', 'support.chat', 'support.close', 'requests.view', 'requests.manage', 'requests.assign', 'users.view', 'users.phone', 'partners.view'],
  },
  supportListings: {
    label: 'دعم الإعلانات',
    support: ['listing', 'fraud'],
    permissions: ['dashboard.view', 'support.chat', 'support.close', 'listings.view', 'listings.manage', 'reports.view', 'reports.manage', 'comments.moderate', 'users.view'],
  },
  finance: {
    label: 'مالية',
    permissions: ['dashboard.view', 'users.view', 'users.phone', 'payments.view', 'coins.grant', 'coins.deduct', 'dues.settle'],
  },
  content: {
    label: 'محتوى وتسويق',
    permissions: [
      'dashboard.view',
      'content.edit',
      'appearance.edit',
      'geo.edit',
      'layout.edit',
      'notifications.send',
      'notifications.broadcast',
      'listings.manage',
      'listings.feature',
      'comments.moderate',
    ],
  },
  custom: { label: 'مخصص', permissions: [] },
};
// قوالب كُتبت قبل الإصدار 6: تأخذ ما انفصل عن صلاحياتها.
for (const id of ['support', 'finance', 'content']) ROLE_TEMPLATES[id].permissions = withLegacy(ROLE_TEMPLATES[id].permissions, 5);
// الأدوار الجاهزة مكتوبة بصلاحيات الإصدار 4، فتأخذ ما فُصل عنها.
for (const t of Object.values(ROLE_TEMPLATES)) t.permissions = withLegacy(t.permissions, 4);

/** أقسام الدعم التي يعالجها الحساب، أو null لكلها. */
function supportCats(a) {
  if (!a || a.role === 'owner') return null;
  const own_ = a.limits && Array.isArray(a.limits.support) ? a.limits.support : [];
  if (own_.length) return own_;
  const t = !a.roleId && ROLE_TEMPLATES[a.role];
  return (t && t.support) || null;
}

const PURCHASE_STATUSES = ['pending', 'accepted', 'rejected', 'cancelled'];
const SHIPPING_STATUSES = ['pending', 'assigned', 'onTheWay', 'delivered', 'cancelled'];
const {
  RIDE_VEHICLES,
  quote: rideQuote,
  recordCommission,
  RIDE_SERVICES,
  SERVICE_VEHICLES,
  sanitizeParcel,
  serviceOf,
} = require('./ride_pricing');
const appearanceSchema = require('./appearance_schema');
const { STUDIO_PERMS } = appearanceSchema;
const { createCountryRules, sectionOf } = require('./country_rules');
const userActions = require('./user_actions');
const testAccounts = require('./test_accounts');
const { pickMethod } = require('./payment_methods');
const { routePath } = userActions;
const { createPush } = require('./push');
const { createSounds } = require('./sounds');
const { readExtras, EFFECT_LABELS } = require('./notice_extras');
const { createWallet } = require('./wallet');
const { TILE_SCREENS } = require('./control_content');
const { DEFS, validate } = require('./control_schema');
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
  // تعبئة اسم المشتري وجواله ودولته في صفحة الدفع من حسابه.
  paypalPrefill: true,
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
  addButtonSize: 74,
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
  topBarHeight: 54,
  homeSearchPadding: 14,
  homeSearchRadius: 26,
  bannerRadius: 22,
  bannerOpacity: 1,
  categorySpacing: 2,
  categoryPanelPadding: 8,
  categoryPanelRadius: 22,
  // بطاقات الإعلانات المنشورة.
  listingCardStyle: 'compact',
  iconStyle: 'classic',
  appIcons: {},
  listingImageHeight: 200,
  listingCardRadius: 20,
  listingCardSpacing: 10,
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
    { id: 'rentals', name: 'شقق وغرف', icon: 'apartment', active: true, rental: true, order: 2 },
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
  'nav.deliver': { label: 'نافذة طلب السيارة: العنوان', def: 'توصيل' },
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

const { ICONS, CATEGORIES_MAX } = require('./control_content');

// أحداث داخلية بين الوحدات (مثل: طلب شحن جديد ← تنبيه السائقين القريبين).
const events = new (require('events').EventEmitter)();
// كل وحدة تضيف مستمعاً واحداً عند التشغيل، فالعدد ثابت وليس تسرباً.
events.setMaxListeners(40);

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
  const { pw, keptSessions, sessionVersion, formerModerator, ...rest } = u;
  return { ...rest, hasPassword: Boolean(pw && pw.hash) };
}

const MODERATOR_PERMS = (m) => effectivePermissions({ ...m, role: 'custom' });

/** سجل المستخدم كما يراه مسؤول: الهاتف والموقع والصلاحيات حسب صلاحياته هو. */
function adminUserRecord(admin, u) {
  if (!u) return u;
  const can = (p) => Boolean(admin && (admin.role === 'owner' || (Array.isArray(admin.permissions) && admin.permissions.includes(p))));
  const out = publicUserRecord(u);
  if (!can('users.phone')) Object.assign(out, { phone: maskPhone(u.phone), phoneMasked: true });
  if (!can('users.location')) for (const k of ['liveLocation', 'locationTrail', 'location', 'payAddress']) delete out[k];
  // الصلاحيات الفعلية لا المخزنة: حفظ القائمة كما وصلت لا يُسقط صلاحية مُرحَّلة.
  if (u.moderator) out.moderator = { ...u.moderator, permissions: MODERATOR_PERMS(u.moderator), permsVersion: PERMS_VERSION };
  return out;
}

/** قيود الحساب: تاريخ انتهاء الوصول وحدود منح العملات. يعيد { value } أو { error }. */
function sanitizeConstraints(b) {
  const value = {};
  if (b.accessExpiresAt !== undefined) {
    if (b.accessExpiresAt === null || b.accessExpiresAt === '') value.accessExpiresAt = null;
    else {
      const t = typeof b.accessExpiresAt === 'string' ? Date.parse(b.accessExpiresAt) : NaN;
      if (!Number.isFinite(t) || t <= Date.now()) return { error: 'تاريخ انتهاء الوصول يجب أن يكون في المستقبل.' };
      value.accessExpiresAt = new Date(t).toISOString();
    }
  }
  if (b.limits !== undefined) {
    const l = b.limits === null ? {} : b.limits;
    if (!l || typeof l !== 'object' || Array.isArray(l)) return { error: 'حدود المنح غير صحيحة.' };
    value.limits = {};
    for (const k of ['coinsPerDay', 'coinsPerGrant']) {
      const v = l[k] === undefined || l[k] === null ? 0 : l[k];
      if (!Number.isInteger(v) || v < 0 || v > 1e8) return { error: 'حد المنح رقم صحيح من 0 فأكثر.' };
      if (l[k] !== undefined || !['countries', 'support', 'readOnly', 'actionsPerDay', 'hours'].some((x) => l[x] !== undefined)) value.limits[k] = v;
    }
    const extra = scope.readLimits(l);
    if (extra.error) return extra;
    Object.assign(value.limits, extra.value);
  }
  return { value };
}
// بداية فريدة: رمز حساب محذوف لا يصلح لحساب جديد بالاسم نفسه.
const firstTokenVersion = () => Date.now();
const accessExpired = (a) => Boolean(a && a.accessExpiresAt && Date.parse(a.accessExpiresAt) <= Date.now());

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
      // حتى يصح فحص الملكية (hasOwnProperty) على القسم الحي.
      getOwnPropertyDescriptor: (_, k) =>
        Object.prototype.hasOwnProperty.call(store[key], k) ? { value: store[key][k], writable: true, enumerable: true, configurable: true } : undefined,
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

const splitPerms = (a, perms) => (scope.scopeOf(a) ? { permissions: perms.filter((p) => scope.SCOPED.has(p)), envPermissions: perms.filter((p) => scope.ENV.has(p)) } : { permissions: perms, envPermissions: [] });
function publicAdmin(a) {
  return {
    username: a.username,
    name: a.name || a.username,
    avatarUrl: a.avatarUrl || '',
    role: a.role,
    roleLabel: a.roleLabel || (ROLE_TEMPLATES[a.role] || ROLE_TEMPLATES.custom).label,
    // جلسات المشرفين تحمل صلاحياتها المفلترة مسبقاً.
    // ما يعمل داخل بيئة دولة فقط يُرسل وحده، فلا يفتح التطبيق به صفحات عامة.
    ...splitPerms(a, a.staffPortal || a.staffUser ? a.permissions : effectivePermissions(a)),
    roleId: a.roleId && customRole(a.roleId) ? a.roleId : null,
    roleName: a.roleId && customRole(a.roleId) ? customRole(a.roleId).name : '',
    accessExpiresAt: a.accessExpiresAt || null,
    limits: { coinsPerDay: 0, coinsPerGrant: 0, ...(a.limits || {}) },
    active: a.active !== false,
    createdAt: a.createdAt,
    createdBy: a.createdBy || '',
    lastLoginAt: a.lastLoginAt || null,
    passwordChangedAt: a.passwordChangedAt || null,
  };
}

function registerAdminAndRequestRoutes(app, deps) {
  const { store, saveStore, signToken, verifyToken, requireAppKey, isConfigured, smsProvider, paypalMode, keys, control, monitor } = deps;
  customRole = (id) => (store.roles && Object.prototype.hasOwnProperty.call(store.roles, id) ? store.roles[id] : null);

  store.appConfig = { ...DEFAULT_APP_CONFIG, ...(store.appConfig || {}) };
  store.appearance = { ...DEFAULT_APPEARANCE, ...(store.appearance || {}) };
  store.content = { ...DEFAULT_CONTENT, ...(store.content || {}) };
  store.purchaseRequests = store.purchaseRequests || {};
  store.shippingRequests = store.shippingRequests || {};
  store.auditLog = Array.isArray(store.auditLog) ? store.auditLog : [];
  store.notifications = Array.isArray(store.notifications) ? store.notifications : [];
  store.admins = store.admins && typeof store.admins === 'object' ? store.admins : {};

  // إنشاء حساب المالك الأول من متغيرات البيئة (مرة واحدة فقط).
  // بيانات المالك من متغيرات البيئة في Render: تُنشئ حسابه أول مرة، وأي تغيير لها يحل محل بيانات دخوله.
  // بصمتها على الحساب (ownerEnv) تمنع إعادة تطبيقها، فتبقى كلمة مرور غيّرها من التطبيق حتى تتغير المتغيرات.
  let envApplied = null;
  function bootstrapOwner() {
    const username = str(process.env.ADMIN_USERNAME, 32);
    const password = String(process.env.ADMIN_PASSWORD || '');
    if (!username || !password) return;
    const key = username.toLowerCase();
    const empty = Object.keys(store.admins).length === 0;
    if (!empty && password.length < 6) return;
    let admin = own(store.admins, key);
    if (admin && admin === envApplied) return;
    if (admin && admin.ownerEnv && checkPassword(password, admin.ownerEnv)) {
      envApplied = admin;
      return;
    }
    const owners = Object.values(store.admins).filter((a) => a.role === 'owner').sort((a, b) => String(a.createdAt || '').localeCompare(String(b.createdAt || '')));
    const main = owners.find((a) => a.ownerEnv) || owners.find((a) => a.createdBy === 'system') || owners[0];
    const now = new Date().toISOString();
    const from = main ? main.username : '';
    if (!admin && main) {
      // الحساب نفسه بسجله وأجهزته، باسم دخول جديد.
      const old = from.toLowerCase();
      delete store.admins[old];
      if (own(store.adminDevices, old)) {
        store.adminDevices[key] = store.adminDevices[old];
        delete store.adminDevices[old];
      }
      admin = main;
    } else if (admin && main && main !== admin) {
      main.active = false;
      main.tokenVersion = (main.tokenVersion || 1) + 1;
    }
    if (!admin) admin = { tokenVersion: firstTokenVersion() - 1, createdAt: now, createdBy: 'system' };
    Object.assign(admin, {
      username,
      ...hashPassword(password),
      ownerEnv: hashPassword(password),
      role: 'owner',
      permissions: ALL_PERMISSIONS,
      roleId: null,
      accessExpiresAt: null,
      limits: {},
      active: true,
      tokenVersion: (admin.tokenVersion || 1) + 1,
    });
    store.admins[key] = admin;
    envApplied = admin;
    loginFailures.delete(key);
    if (!empty) audit({ headers: {} }, 'admin.owner.env', { username, from });
    saveStore(store);
  }

  const wallet = createWallet({ store });
  const startedAt = Date.now();
  const loginFailures = new Map();
  bootstrapOwner();
  events.on('store.loaded', bootstrapOwner);
  const guard = createAdminGuard({ store, control });
  const sounds = createSounds({ store });
  const accounts = createAccounts({ store, control });
  const countries = createCountryRules({ store, events, control, moderatorOf: (u) => moderatorOf(u), scopeOf: scope.scopeOf });
  const push = createPush({ store, saveStore, keys, events, sounds, accountOf: accounts.of, toneFor: (cc) => countries.tone(cc) });

  // قسم موقوف لدولة المستخدم، أو إجراء أوقفته الإدارة عنه، يرفضه الخادم لا الواجهة فقط.
  app.use((req, res, next) => {
    if (!req.path.toLowerCase().startsWith('/api/') || /^\/api\/admin\//i.test(req.path)) return next();
    const section = sectionOf(req.method, routePath(req.path), req.body);
    if (!section && req.method === 'GET') return next();
    const user = optionalUser(req);
    if (!user) return next();
    const outside = req.method === 'GET' ? null : testAccounts.guard(store, user, req.path, req.body);
    if (outside) return res.status(403).json(outside);
    const denied = req.method === 'GET' ? null : userActions.check({ store, control, user, method: req.method, path: req.path, body: req.body });
    if (denied) return res.status(403).json(denied);
    const rude = req.method === 'GET' || !monitor ? null : monitor.speech(req, user);
    if (rude) return res.status(400).json(rude);
    if (moderatorOf(user)) return next();
    // من يتصفح دولة سُمح له برؤيتها يتعامل مع أقسامها، والنشر يبقى بقواعد دولته.
    const view = req.method === 'POST' && /^\/api\/(listings|jobs)\/?$/i.test(req.path) ? '' : countries.viewOf(req, user);
    const seer = view ? { ...user, country: view } : user;
    if ((section && countries.offFor(seer, section)) || countries.denied(seer, req.method, req.path, req.body, req.query)) {
      return res.status(403).json({ error: 'هذا القسم غير متاح لك.', code: 'FEATURE_DISABLED' });
    }
    return next();
  });

  function audit(req, action, details) {
    store.auditLog.push({
      id: 'a' + crypto.randomBytes(8).toString('hex'),
      at: new Date().toISOString(),
      action,
      by: (req.admin && req.admin.username) || 'system',
      ip: req.ip,
      ...(countryNow() ? { country: countryNow() } : {}),
      details,
    });
    if (store.auditLog.length > 3000) store.auditLog.splice(0, store.auditLog.length - 3000);
  }

  function notify({ title, body, audience, kind = 'admin', ref = null, by = 'system', imageUrl = '', iconUrl = '', category = '', raw = '', extras = null }) {
    // بلا مستلم محدد لا يُرسل شيء: الإرسال للجميع يُطلب صراحة بقيمة all.
    if (typeof audience !== 'string' || !audience) return;
    const link = (v) => (/^https:\/\//.test(String(v || '')) ? String(v).slice(0, 300) : '');
    // النص كما كتبته الإدارة لدولة المستلم.
    const cc = audience === 'all' ? '' : audience.startsWith('country:') ? audience.slice(8) : (own(store.users, audience) || {}).country || '';
    const say = (t) => control.inCountry(cc, () => control.translate(t));
    const n = {
      id: 'n' + crypto.randomBytes(8).toString('hex'),
      // raw: ما كتبه شخص (body أو all) فلا يُستبدل بنص من الإدارة.
      title: str(raw === 'all' ? title : say(title), 120),
      body: str(raw ? body : say(body), 500),
      audience,
      kind,
      ref,
      by,
      imageUrl: link(imageUrl),
      iconUrl: link(iconUrl),
      createdAt: new Date().toISOString(),
    };
    // extras: ما أضافته الإدارة للإشعار (أزرار، تأثير، نغمة، لون، بطاقة إعلان). ref يفتح تفاصيله من شاشة الجوال.
    if (extras) Object.assign(n, extras, { ref: n.id });
    n.category = push.categoryOf({ ...n, category });
    store.notifications.push(n);
    if (n.scope !== 'bell') push.send(n);
    if (store.notifications.length > 5000) store.notifications.splice(0, store.notifications.length - 5000);
    return n;
  }

  function bearer(req) {
    const header = String(req.headers.authorization || '');
    return header.startsWith('Bearer ') ? header.slice(7).trim() : '';
  }

  function issueAdminToken(admin, staffPortal = false, claims = {}) {
    const expiresAt = Date.now() + control.get('admin.sessionHours') * 3600000;
    return {
      token: signToken({
        role: 'admin',
        username: admin.username,
        tv: admin.tokenVersion || 1,
        ...(staffPortal ? { sp: 1 } : {}),
        ...claims,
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
    if (accessExpired(m)) return null;
    const permissions = MODERATOR_PERMS(m);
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
      roleId: m.roleId || null,
      accessExpiresAt: m.accessExpiresAt || null,
      limits: m.limits || {},
      staffPortal: true,
      staffUser: true,
    };
  }

  function resolveAdmin(req) {
    const payload = verifyToken(bearer(req));
    if (payload && payload.role !== 'admin' && payload.uid) {
      const user = store.users[payload.uid];
      const mod = moderatorOf(user);
      if (mod && (req.adminDenied = guard.check(req, mod))) return null;
      if (mod) user.moderator.lastActiveAt = new Date().toISOString();
      return mod;
    }
    if (payload && payload.role === 'admin') {
      const admin = store.admins[String(payload.username || '').toLowerCase()];
      if (admin && admin.active !== false && !accessExpired(admin) && (admin.tokenVersion || 1) === payload.tv) {
        if ((req.adminDenied = guard.check(req, admin, payload))) return null;
        req.adminClaims = { ...(payload.dv ? { dv: payload.dv } : {}), ...(payload.w ? { w: 1 } : {}) };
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
    if (!scope.usable(admin, perm)) return false;
    if (admin.role === 'owner') return true;
    return Array.isArray(admin.permissions) && admin.permissions.includes(perm);
  }

  const { scopeOf } = scope;
  const countryOfUser = (u) => String((u && u.country) || 'SA').toUpperCase();
  /** هل المستخدم (سجله أو معرّفه) ضمن دول هذا المسؤول؟ */
  function inScope(admin, u) {
    const s = scopeOf(admin);
    if (!s) return true;
    const user = typeof u === 'string' ? own(store.users, u) : u;
    return Boolean(user) && s.has(countryOfUser(user));
  }

  /** بيئة الدولة التي يعمل فيها المسؤول: null إن لم يختر دولة، أو false إن لم تكن من دوله. */
  function envOf(req, admin) {
    const cc = String(req.headers['x-admin-country'] || '').toUpperCase();
    if (!cc) return null;
    const s = scopeOf(admin);
    return scope.NAMES.has(cc) && (!s || s.has(cc)) ? cc : false;
  }

  function requirePerm(...perms) {
    return (req, res, next) => {
      let admin = resolveAdmin(req);
      if (!admin && req.adminDenied) {
        const { status, error, code } = req.adminDenied;
        return res.status(status).json({ error, code });
      }
      if (!admin) {
        if (Object.keys(store.admins).length === 0 && !process.env.ADMIN_API_KEY) {
          return res.status(503).json({ error: 'Admin access is not configured.', code: 'ADMIN_NOT_CONFIGURED' });
        }
        return res.status(401).json({ error: 'Admin login required.', code: 'UNAUTHORIZED' });
      }
      let env = perms.length ? envOf(req, admin) : null;
      if (env === false) return forbidden(res, 'هذه الدولة خارج نطاق حسابك.');
      if (env) {
        const whole = admin;
        admin = { ...admin, env, envPath: scope.isEnvPath(req.path) };
        // من يدير كل الدول يفتح كل الصفحات وهو داخل دولة: ما لا يُضبط لها وحدها يعمل كما في «كل الدول».
        req.admin = admin;
        if (!scopeOf(whole) && (!perms.some((p) => hasPerm(admin, p)) || scope.targetCountry(store, req) === '')) {
          admin = whole;
          env = null;
        }
      }
      req.admin = admin;
      if (perms.length && !perms.some((p) => hasPerm(admin, p))) {
        return res.status(403).json({ error: 'You do not have permission for this action.', code: 'FORBIDDEN' });
      }
      const mine = scopeOf(admin);
      if (mine) {
        const cc = scope.targetCountry(store, req);
        if (cc !== undefined && !mine.has(cc)) return forbidden(res, 'هذا العنصر خارج الدول المحددة لحسابك.');
      }
      const limited = perms.length ? scope.check(store, admin, req) : null;
      if (limited) return res.status(403).json({ error: limited, code: 'ACCOUNT_LIMIT' });
      return env ? control.inCountry(env, next) : next();
    };
  }

  // ───── تأكيد كلمة المرور للإجراءات الحساسة (المفاتيح، المسؤولون، الصلاحيات، العملات) ─────
  // يُكتفى بتسجيل دخول أو تأكيد خلال آخر 5 دقائق، وإلا يُطلب إدخال كلمة المرور من جديد.
  const REAUTH_WINDOW_MS = 5 * 60 * 1000;
  const reauthTokens = new Map();
  const reauthFails = new Map();
  // وقت إثبات الهوية فعلاً: رمز صدر بعد تغيير الرقم أو كلمة المرور يحمل وقت الدخول الأصلي.
  const authTime = (payload) => Number(payload.authAt || payload.iat) || 0;
  function reauthOk(req) {
    const payload = verifyToken(bearer(req));
    if (payload && Date.now() - authTime(payload) < REAUTH_WINDOW_MS) return true;
    if (req.admin && req.admin.username === 'admin-key') return true;
    const t = String(req.headers['x-admin-reauth'] || '');
    const rec = t ? reauthTokens.get(t) : null;
    return Boolean(rec && req.admin && rec.who === req.admin.username && rec.exp > Date.now());
  }
  function requireReauth(req, res, next) {
    if (reauthOk(req)) return next();
    return res.status(428).json({ error: 'لحماية الحساب: أدخل كلمة المرور لتأكيد هذا الإجراء.', code: 'REAUTH_REQUIRED' });
  }

  const forbidden = (res, error, extra = {}) => res.status(403).json({ error, code: 'FORBIDDEN', ...extra });

  /**
   * هل يستطيع المسؤول تعديل حساب آخر؟ يعيد سبب الرفض أو null.
   * غير المالك لا يعدّل نفسه، ولا من يملك صلاحية لا يملكها، ولا يمنح ما لا يملك.
   * target: مسؤول من store.admins أو مستخدم من store.users.
   */
  function canManage(actor, target, nextPerms = []) {
    if (!actor || !target || !(own(target, 'userId') || own(target, 'username'))) return 'غير مسموح.';
    if (actor.role === 'owner') return null;
    const isUser = Boolean(target.userId);
    const same = isUser ? actor.userId === target.userId : String(actor.username).toLowerCase() === String(target.username || '').toLowerCase();
    if (same) return 'لا يمكنك تعديل صلاحيات حسابك أو قيوده بنفسك.';
    if (target.role === 'owner') return 'حساب المالك يعدّله المالك فقط.';
    const current = isUser
      ? target.moderator && target.moderator.active !== false ? MODERATOR_PERMS(target.moderator) : []
      : effectivePermissions(target);
    if (current.some((p) => !hasPerm(actor, p))) return 'هذا الحساب يملك صلاحيات لا تملكها.';
    if (nextPerms.includes('admins.manage')) return 'صلاحية إدارة المسؤولين يمنحها المالك فقط.';
    if (nextPerms.includes('moderators.manage') && !hasPerm(actor, 'admins.manage')) return 'صلاحية ترقية المشرفين يمنحها من يدير المسؤولين فقط.';
    if (nextPerms.some((p) => !hasPerm(actor, p))) return 'لا يمكنك منح صلاحية لا تملكها.';
    if (current.length && widerThan(actor, isUser ? target.moderator : target, current)) return 'هذا الحساب أوسع حدوداً أو أطول مدة من حسابك.';
    return null;
  }

  // ── قيود الحساب: غياب تاريخ الانتهاء أو الحد (0) يعني بلا قيد ──
  const LIMIT_KEYS = ['coinsPerDay', 'coinsPerGrant'];
  const endOf = (a) => (a && a.accessExpiresAt ? Date.parse(a.accessExpiresAt) : Infinity);
  const limitOf = (a, k) => Number(a && a.limits && a.limits[k]) || Infinity;
  /** حدود المنح لا تُقارن إلا لمن يستطيع المنح أصلاً. */
  function widerThan(actor, target, perms) {
    return scope.looser(target.limits, actor.limits) || endOf(target) > endOf(actor) || (perms.includes('coins.grant') && LIMIT_KEYS.some((k) => limitOf(target, k) > limitOf(actor, k)));
  }
  /**
   * قيود الحساب بعد التعديل. غير المالك لا يخفف قيداً قائماً، وما يمنحه لا يتجاوز قيوده هو.
   * current: الحساب قبل التعديل، أو null لحساب جديد. يعيد { value } أو { error }.
   */
  function constraintsFor(actor, current, given) {
    const next = {
      accessExpiresAt: given.accessExpiresAt !== undefined ? given.accessExpiresAt : (current && current.accessExpiresAt) || null,
      limits: { coinsPerDay: 0, coinsPerGrant: 0, ...((current && current.limits) || {}), ...(given.limits || {}) },
    };
    if (actor.role === 'owner') return { value: next };
    if (current && (scope.looser(next.limits, current.limits) || endOf(next) > endOf(current) || LIMIT_KEYS.some((k) => limitOf(next, k) > limitOf(current, k)))) {
      return { error: 'تخفيف قيود الحساب للمالك فقط.' };
    }
    const end = Math.min(endOf(next), endOf(actor));
    next.accessExpiresAt = Number.isFinite(end) ? new Date(end).toISOString() : null;
    for (const k of LIMIT_KEYS) {
      const v = Math.min(limitOf(next, k), limitOf(actor, k));
      next.limits[k] = Number.isFinite(v) ? v : 0;
    }
    // من عليه حدود (دول، ساعات، عمليات) يورثها كما هي لمن يمنحه، ما لم تكن حدوده أضيق.
    if (scope.looser(next.limits, actor.limits)) {
      for (const k of ['countries', 'support', 'readOnly', 'actionsPerDay', 'hours']) next.limits[k] = (actor.limits || {})[k];
    }
    return { value: next };
  }

  /** صلاحية مسؤول باسمه وقت التنفيذ (للتغييرات المجدولة). */
  function actorCan(username, perms) {
    const name = String(username || '');
    if (name === 'admin-key') return Boolean(process.env.ADMIN_API_KEY);
    const a = name.startsWith('u:') ? moderatorOf(store.users[name.slice(2)]) : store.admins[name.toLowerCase()];
    if (!a || a.active === false || accessExpired(a)) return false;
    const eff = { role: a.role, limits: a.limits, permissions: a.staffUser ? a.permissions : effectivePermissions(a) };
    return [].concat(perms).some((p) => hasPerm(eff, p));
  }

  /** ينهي كل جلسات المستخدم على كل أجهزته. */
  function endSessions(user) {
    user.sessionVersion = (Number(user.sessionVersion) || 0) + 1;
    user.keptSessions = [];
    push.dropUser(user.userId);
    // حسابات التجربة تُفتح من جلسة صاحبها، فتنتهي معها.
    if (user.tester === true) tests.personas(user).forEach(endSessions);
  }
  const tests = testAccounts.createTestAccounts({ store, control, wallet, endSessions, hashPassword });

  /** حظر أو فك حظر مستخدم بكل فحوصه. يعيد سبب الرفض أو null. */
  function setBanned(req, user, banned, reason) {
    if (!hasPerm(req.admin, banned ? 'users.ban' : 'users.unban')) return banned ? 'لا تملك صلاحية حظر المستخدمين.' : 'لا تملك صلاحية فك الحظر.';
    if (req.admin.staffUser && (user.userId === req.admin.userId || moderatorOf(user))) return 'المشرف لا يحظر نفسه ولا مشرفاً آخر.';
    const deny = canManage(req.admin, user);
    if (deny) return deny;
    if (banned && !user.banned) endSessions(user);
    user.banned = banned;
    user.bannedReason = banned ? str(reason, 200) : '';
    user.bannedAt = banned ? new Date().toISOString() : null;
    audit(req, banned ? 'user.ban' : 'user.unban', { userId: user.userId, reason: user.bannedReason });
    return null;
  }

  /** الحساب ما زال على كلمة المرور المؤقتة التي أنشأتها الإدارة. لا يُفرض إن كان الدخول بكلمة المرور متوقفاً. */
  const mustChangePassword = (u) => Boolean(u && u.mustChangePassword === true && store.appConfig.passwordLogin !== false);
  const PASSWORD_CHANGE_REQUIRED = { error: 'غيّر كلمة المرور المؤقتة أولاً من «حسابي» ثم «تغيير كلمة المرور».', code: 'PASSWORD_CHANGE_REQUIRED' };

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
    if (countryBlocked(user)) return res.status(403).json(countries.blockError(user.country));
    if (mustChangePassword(user)) return res.status(403).json(PASSWORD_CHANGE_REQUIRED);
    // حالة الاتصال: آخر نشاط (في الذاكرة، يُحفظ مع أول عملية حفظ).
    user.lastSeenAt = new Date().toISOString();
    req.user = user;
    return next();
  }

  function optionalUser(req) {
    const payload = verifyToken(bearer(req));
    if (!payload || payload.role === 'admin' || !payload.uid) return null;
    const user = store.users[payload.uid];
    return user && !user.banned && !countryBlocked(user) ? user : null;
  }
  /** صاحب الجلسة ولو كانت دولته محظورة: لتصله شاشة الحظر برسالتها. */
  const sessionUser = (req) => {
    const payload = verifyToken(bearer(req));
    return payload && payload.role !== 'admin' && payload.uid ? own(store.users, payload.uid) || null : null;
  };
  /** المشرف يبقى قادراً على العمل ولو حُظرت دولته. */
  const countryBlocked = (user) => countries.blocked(user.country || 'SA') && !moderatorOf(user);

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
      tokenVersion: firstTokenVersion(),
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

  app.get('/api/admin/integrations', requirePerm('settings.edit', 'keys.manage'), (req, res) => {
    const view = integrationsView();
    // خانات المفتاح ومعرّف الجهاز لمن يدير المفاتيح؛ غيره يرى هل الربط مضبوط فقط.
    if (!hasPerm(req.admin, 'keys.manage')) Object.assign(view.textbee, { keyHint: '', deviceId: '' });
    res.json({ ok: true, integrations: view });
  });

  app.put('/api/admin/integrations', requirePerm('settings.edit', 'keys.manage'), requireReauth, (req, res) => {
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
    const LOGIN_LOCK_MS = control.get('admin.lockMinutes') * 60000;
    if (lock && lock.count >= control.get('admin.lockAfter') && Date.now() - lock.last < LOGIN_LOCK_MS) {
      const retryAfterSec = Math.ceil((LOGIN_LOCK_MS - (Date.now() - lock.last)) / 1000);
      return res.status(429).json({ error: 'Account temporarily locked.', code: 'ADMIN_LOCKED', retryAfterSec });
    }
    const admin = own(store.admins, key);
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
    if (accessExpired(admin)) {
      return res.status(403).json({ error: 'انتهت مدة صلاحية هذا الحساب. تواصل مع المالك.', code: 'ADMIN_ACCESS_EXPIRED' });
    }
    const staffPortal = req.body && req.body.portal === 'staff';
    if (staffPortal && isTopAdmin(admin)) {
      return res.status(403).json({ error: 'Top administrators sign in from the admin app only.', code: 'TOP_ADMIN_USE_ADMIN_APP' });
    }
    const gate = guard.login(req, admin, { staff: staffPortal });
    if (gate.deny) {
      req.admin = admin;
      audit(req, 'admin.login.denied', { reason: gate.deny.code });
      saveStore(store);
      return res.status(gate.deny.status).json({ error: gate.deny.error, code: gate.deny.code });
    }
    if (!staffPortal && control.get('adminApp.singleSession')) admin.tokenVersion = (admin.tokenVersion || 1) + 1;
    admin.lastLoginAt = new Date().toISOString();
    req.admin = admin;
    audit(req, staffPortal ? 'staff.login' : 'admin.login', {});
    saveStore(store);
    const view = staffPortal ? { ...admin, permissions: staffPermissions(admin), staffPortal: true } : admin;
    return res.json({ ok: true, ...issueAdminToken(admin, staffPortal, gate.claims), admin: { ...publicAdmin(view), staffPortal }, adminApp: guard.identity() });
  });

  app.get('/api/admin/me', requirePerm(), (req, res) => {
    res.json({
      ok: true,
      admin: { ...publicAdmin(req.admin), name: req.admin.name || req.admin.username, avatarUrl: req.admin.avatarUrl || '', staffUserProfile: Boolean(req.admin.userId), staffPortal: Boolean(req.admin.staffPortal), staffUser: Boolean(req.admin.staffUser) },
      permissionCatalog: PERMISSIONS,
      countryPermissions: { always: [...scope.SCOPED], env: [...scope.ENV] },
      permissionGroups: PERMISSION_GROUPS,
      sensitivePermissions: SENSITIVE_PERMISSIONS,
      roleTemplates: ROLE_TEMPLATES,
      adminApp: guard.identity(),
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
    return res.json({ ok: true, ...issueAdminToken(admin, false, req.adminClaims), admin: publicAdmin(admin) });
  });

  // ───────────────────── إدارة حسابات المسؤولين ─────────────────────

  const NEED_COUNTRY = 'اختر دولة واحدة على الأقل لمدير الدولة.';
  function ownersCount() {
    return Object.values(store.admins).filter((a) => a.role === 'owner' && a.active !== false).length;
  }

  app.get('/api/admin/admins', requirePerm('admins.manage'), (req, res) => {
    res.json({
      ok: true,
      // للمحرر كل ما مُنح للحساب، ولو لم يعمل ضمن دوله، فلا يسقط شيء عند الحفظ.
      admins: Object.values(store.admins).map((a) => ({ ...publicAdmin(a), permissions: effectivePermissions({ ...a, limits: undefined }) })),
      permissionCatalog: PERMISSIONS,
      countryPermissions: { always: [...scope.SCOPED], env: [...scope.ENV] },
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
    const roleId = str(req.body && req.body.roleId, 40);
    if (roleId && !customRole(roleId)) return res.status(400).json({ error: 'الدور غير موجود.', code: 'INVALID_INPUT' });
    const role = !roleId && own(ROLE_TEMPLATES, req.body && req.body.role) ? req.body.role : 'custom';
    const limitsIn = sanitizeConstraints(req.body || {});
    if (limitsIn.error) return res.status(400).json({ error: limitsIn.error, code: 'INVALID_INPUT' });
    if (!/^[A-Za-z0-9_.\-\u0600-\u06FF]{3,32}$/.test(username)) {
      return res.status(400).json({ error: 'Username must be 3–32 letters or digits.', code: 'INVALID_INPUT' });
    }
    if (own(store.admins, username.toLowerCase())) {
      return res.status(409).json({ error: 'This username already exists.', code: 'CONFLICT' });
    }
    if (password.length < MIN_PASSWORD_LENGTH) {
      return res.status(400).json({ error: `Password must be at least ${MIN_PASSWORD_LENGTH} characters.`, code: 'WEAK_PASSWORD' });
    }
    if (role === 'owner' && req.admin.role !== 'owner') {
      return res.status(403).json({ error: 'Only an owner can create owners.', code: 'FORBIDDEN' });
    }
    const permissions = roleId
      ? effectivePermissions({ roleId })
      : role === 'custom' ? cleanPermissions(req.body.permissions) : ROLE_TEMPLATES[role].permissions;
    const deny = canManage(req.admin, { username, role: 'custom', permissions: [] }, permissions);
    if (deny) return forbidden(res, deny);
    const bounds = constraintsFor(req.admin, null, limitsIn.value).value;
    if (role === 'country' && !(bounds.limits.countries || []).length) return res.status(400).json({ error: NEED_COUNTRY, code: 'INVALID_INPUT' });
    const admin = {
      username,
      ...hashPassword(password),
      role,
      permissions,
      permsVersion: PERMS_VERSION,
      ...(roleId ? { roleId } : {}),
      ...(role === 'owner' ? {} : bounds),
      active: true,
      tokenVersion: firstTokenVersion(),
      createdAt: new Date().toISOString(),
      createdBy: req.admin.username,
    };
    store.admins[username.toLowerCase()] = admin;
    audit(req, 'admins.create', { username, role, roleId: roleId || undefined, permissions, ...(role === 'owner' ? {} : bounds) });
    saveStore(store);
    res.json({ ok: true, admin: publicAdmin(admin) });
  });

  app.patch('/api/admin/admins/:username', requirePerm('admins.manage'), requireReauth, (req, res) => {
    // حسابات تطبيق الإدارة تُدار من تطبيق الإدارة نفسه فقط (وليس من حساب مشرف).
    if (req.admin.staffUser) return res.status(403).json({ error: 'Admin accounts are managed from the admin app only.', code: 'FORBIDDEN' });
    const admin = own(store.admins, str(req.params.username, 32).toLowerCase());
    if (!admin) return res.status(404).json({ error: 'Admin not found.', code: 'NOT_FOUND' });
    const body = req.body || {};
    const isSelf = admin.username.toLowerCase() === String(req.admin.username).toLowerCase();
    if (admin.role === 'owner' && req.admin.role !== 'owner') {
      return res.status(403).json({ error: 'Only an owner can change an owner.', code: 'FORBIDDEN' });
    }
    // كل الفحوص قبل أي تعديل، حتى لا يبقى الحساب معدّلاً جزئياً عند الرفض.
    const nextRole = body.role !== undefined ? body.role : admin.role;
    const roleId = body.roleId ? str(body.roleId, 40) : '';
    if (roleId && !customRole(roleId)) return res.status(400).json({ error: 'الدور غير موجود.', code: 'INVALID_INPUT' });
    const nextPerms = roleId
      ? effectivePermissions({ roleId })
      : body.permissions !== undefined && nextRole === 'custom'
        ? cleanPermissions(body.permissions)
        : body.role !== undefined && own(ROLE_TEMPLATES, body.role) ? own(ROLE_TEMPLATES, body.role).permissions : [];
    const deny = canManage(req.admin, admin, nextPerms);
    if (deny) return forbidden(res, deny);
    const constraints = sanitizeConstraints(body);
    if (constraints.error) return res.status(400).json({ error: constraints.error, code: 'INVALID_INPUT' });
    const bounds = constraintsFor(req.admin, admin, constraints.value);
    if (bounds.error) return forbidden(res, bounds.error);
    if (nextRole === 'country' && !roleId && !admin.roleId && !(bounds.value.limits.countries || []).length) return res.status(400).json({ error: NEED_COUNTRY, code: 'INVALID_INPUT' });
    if (body.accessExpiresAt && nextRole === 'owner' && !roleId) {
      return res.status(400).json({ error: 'حساب المالك لا تنتهي صلاحيته.', code: 'INVALID_INPUT' });
    }
    if (roleId && admin.role === 'owner' && ownersCount() <= 1) {
      return res.status(409).json({ error: 'At least one owner must remain.', code: 'LAST_OWNER' });
    }
    if (body.active !== undefined && typeof body.active !== 'boolean') {
      return res.status(400).json({ error: 'active must be boolean.', code: 'INVALID_INPUT' });
    }
    if (body.password !== undefined && String(body.password).length < MIN_PASSWORD_LENGTH) {
      return res.status(400).json({ error: `Password must be at least ${MIN_PASSWORD_LENGTH} characters.`, code: 'WEAK_PASSWORD' });
    }
    if (isSelf && body.active === false) {
      return res.status(409).json({ error: 'You cannot disable your own account.', code: 'CONFLICT' });
    }
    if (admin.role === 'owner' && body.active === false && ownersCount() <= 1) {
      return res.status(409).json({ error: 'At least one owner must remain.', code: 'LAST_OWNER' });
    }
    if (body.role !== undefined) {
      if (!own(ROLE_TEMPLATES, body.role)) return res.status(400).json({ error: 'Invalid role.', code: 'INVALID_INPUT' });
      if (body.role === 'owner' && req.admin.role !== 'owner') {
        return res.status(403).json({ error: 'Only an owner can grant ownership.', code: 'FORBIDDEN' });
      }
      if (admin.role === 'owner' && body.role !== 'owner' && ownersCount() <= 1) {
        return res.status(409).json({ error: 'At least one owner must remain.', code: 'LAST_OWNER' });
      }
      // قبل ترك الدور المخصص تُثبَّت صلاحياته الفعلية على الحساب.
      if (body.role === 'custom' && admin.role !== 'custom') {
        admin.permissions = effectivePermissions(admin);
        admin.permsVersion = PERMS_VERSION;
      }
      admin.role = body.role;
      if (body.role !== 'custom') {
        admin.permissions = own(ROLE_TEMPLATES, body.role).permissions;
        delete admin.roleId;
      }
    }
    if (roleId) {
      Object.assign(admin, { role: 'custom', roleId, permissions: nextPerms, permsVersion: PERMS_VERSION });
    } else if (body.permissions !== undefined && admin.role === 'custom') {
      const cur = admin.roleId ? effectivePermissions(admin) : null;
      // إرسال صلاحيات الدور نفسها بلا تغيير يبقي الحساب مرتبطاً بدوره.
      const sameAsRole = cur && body.roleId === undefined && cur.length === nextPerms.length && cur.every((p) => nextPerms.includes(p));
      if (!sameAsRole) {
        delete admin.roleId;
        admin.permissions = nextPerms;
        admin.permsVersion = PERMS_VERSION;
      }
    } else if (body.roleId !== undefined && admin.roleId) {
      admin.permissions = effectivePermissions(admin);
      admin.permsVersion = PERMS_VERSION;
      delete admin.roleId;
    }
    if (admin.role === 'owner') {
      delete admin.accessExpiresAt;
      delete admin.limits;
    } else Object.assign(admin, bounds.value);
    if (body.active !== undefined) {
      admin.active = body.active;
      admin.tokenVersion = (admin.tokenVersion || 1) + 1;
    }
    if (body.password !== undefined) {
      const pw = String(body.password);
      Object.assign(admin, hashPassword(pw));
      admin.tokenVersion = (admin.tokenVersion || 1) + 1;
      admin.passwordChangedAt = new Date().toISOString();
    }
    audit(req, 'admins.update', {
      username: admin.username,
      role: admin.role,
      roleId: admin.roleId,
      permissions: admin.permissions,
      active: admin.active,
      ...(admin.role === 'owner' ? {} : bounds.value),
      passwordReset: body.password !== undefined,
    });
    saveStore(store);
    res.json({ ok: true, admin: publicAdmin(admin) });
  });

  app.delete('/api/admin/admins/:username', requirePerm('admins.manage'), requireReauth, (req, res) => {
    // حسابات تطبيق الإدارة تُدار من تطبيق الإدارة نفسه فقط (وليس من حساب مشرف).
    if (req.admin.staffUser) return res.status(403).json({ error: 'Admin accounts are managed from the admin app only.', code: 'FORBIDDEN' });
    const key = str(req.params.username, 32).toLowerCase();
    const admin = own(store.admins, key);
    if (!admin) return res.status(404).json({ error: 'Admin not found.', code: 'NOT_FOUND' });
    if (key === String(req.admin.username).toLowerCase()) {
      return res.status(409).json({ error: 'You cannot delete your own account.', code: 'CONFLICT' });
    }
    if (admin.role === 'owner' && (req.admin.role !== 'owner' || ownersCount() <= 1)) {
      return res.status(409).json({ error: 'Cannot delete this owner.', code: 'LAST_OWNER' });
    }
    const deny = canManage(req.admin, admin);
    if (deny) return forbidden(res, deny);
    delete store.admins[key];
    guard.forget(key);
    audit(req, 'admins.delete', { username: admin.username });
    saveStore(store);
    res.json({ ok: true });
  });

  // ───────────── أجهزة الإدارة وهوية تطبيقها ─────────────
  app.get('/api/public/admin-app', (req, res) => {
    const base = keys().get('server.publicBaseUrl') || `https://${req.get('host')}`;
    res.set('Cache-Control', 'no-store').json({ ok: true, ...guard.identity(), ...(guard.release() ? { update: guard.release().view(base) } : {}) });
  });

  app.get('/api/admin/admin-release', requirePerm('adminApp.updates'), async (req, res) => {
    const rel = guard.release();
    if (req.query.refresh === '1') await rel.refresh();
    const base = keys().get('server.publicBaseUrl') || `https://${req.get('host')}`;
    const devices = Object.values(store.admins).flatMap((a) => guard.devicesOf(a.username).filter((d) => !d.web && d.status === 'approved').map((d) => ({ name: a.name || a.username, device: d.name, build: d.build || 0, lastAt: d.lastAt })));
    devices.sort((x, y) => x.build - y.build || String(y.lastAt).localeCompare(String(x.lastAt)));
    res.json({ ok: true, release: rel.state(), update: rel.view(base), devices });
  });

  // عنوان الشبكة للمالك أو من يضبط القيود، ليعرف ما يكتبه في القائمة.
  app.get('/api/admin/devices', requirePerm('adminApp.devices'), (req, res) => {
    const devices = Object.values(store.admins).flatMap((a) => guard.devicesOf(a.username).map((d) => ({
      ...d,
      username: a.username,
      name: a.name || a.username,
      deviceName: d.name,
      owner: a.role === 'owner',
      current: req.admin.username === a.username && (req.adminClaims || {}).dv === d.id,
      canEdit: req.admin.role === 'owner' || canManage(req.admin, a) === null,
    })));
    const rank = { pending: 0, approved: 1, blocked: 2 };
    devices.sort((a, b) => rank[a.status] - rank[b.status] || String(b.lastAt).localeCompare(String(a.lastAt)));
    res.json({ ok: true, devices, approval: control.get('adminApp.deviceApproval'), ip: guard.ip(req) });
  });

  app.patch('/api/admin/devices/:username/:id', requirePerm('adminApp.devices'), requireReauth, (req, res) => {
    const admin = own(store.admins, str(req.params.username, 32).toLowerCase());
    const d = admin && guard.find(admin.username, str(req.params.id, 64));
    if (!d) return res.status(404).json({ error: 'الجهاز غير موجود.', code: 'NOT_FOUND' });
    const status = req.body && req.body.status;
    if (!['approved', 'blocked', 'removed'].includes(status)) return res.status(400).json({ error: 'حالة الجهاز غير صحيحة.', code: 'INVALID_INPUT' });
    const deny = canManage(req.admin, admin);
    if (deny) return forbidden(res, deny);
    if ((req.adminClaims || {}).dv === d.id && req.admin.username === admin.username && status !== 'approved') {
      return res.status(409).json({ error: 'هذا جهازك الحالي. سجّل الخروج منه بدلاً من ذلك.', code: 'CONFLICT' });
    }
    const max = control.get('adminApp.maxDevices');
    if (status === 'approved' && d.status !== 'approved' && max > 0 && admin.role !== 'owner' && guard.devicesOf(admin.username).filter((x) => x.status === 'approved').length >= max) {
      return res.status(409).json({ error: `لهذا الحساب ${max} أجهزة معتمدة، وهو الحد الأعلى. احذف جهازاً أولاً.`, code: 'LIMIT' });
    }
    if (status === 'removed') guard.devicesOf(admin.username).splice(guard.devicesOf(admin.username).indexOf(d), 1);
    else d.status = status;
    audit(req, 'admins.device', { username: admin.username, device: d.name, status });
    saveStore(store);
    res.json({ ok: true });
  });

  // ─────────────────────── إنهاء الجلسات ───────────────────────

  app.post('/api/admin/admins/:username/sessions/revoke', requirePerm('admins.manage'), requireReauth, (req, res) => {
    if (req.admin.staffUser) return forbidden(res, 'حسابات الإدارة تُدار من تطبيق الإدارة فقط.');
    const admin = own(store.admins, str(req.params.username, 32).toLowerCase());
    if (!admin) return res.status(404).json({ error: 'المسؤول غير موجود.', code: 'NOT_FOUND' });
    const deny = canManage(req.admin, admin);
    if (deny) return forbidden(res, deny);
    admin.tokenVersion = (admin.tokenVersion || 1) + 1;
    audit(req, 'admins.sessions.revoke', { username: admin.username });
    saveStore(store);
    res.json({ ok: true });
  });

  app.post('/api/admin/users/:userId/sessions/revoke', requirePerm('users.sessions'), (req, res) => {
    const user = own(store.users, str(req.params.userId, 64));
    if (!user) return res.status(404).json({ error: 'المستخدم غير موجود.', code: 'NOT_FOUND' });
    const deny = canManage(req.admin, user);
    if (deny) return forbidden(res, deny);
    endSessions(user);
    audit(req, 'user.sessions.revoke', { userId: user.userId });
    saveStore(store);
    res.json({ ok: true });
  });

  // ─────────────────────── الأدوار المخصصة ───────────────────────

  const ensureRoles = () => {
    store.roles = store.roles && typeof store.roles === 'object' && !Array.isArray(store.roles) ? store.roles : {};
  };
  ensureRoles();
  events.on('store.loaded', ensureRoles);
  const holdersOf = (id) => [
    ...Object.values(store.admins).filter((a) => a.roleId === id),
    ...Object.values(store.users).filter((u) => u.moderator && u.moderator.roleId === id),
  ];
  const roleView = (x) => ({ id: x.id, name: x.name, permissions: rolePermissions(x), members: holdersOf(x.id).length, createdAt: x.createdAt, updatedAt: x.updatedAt });
  const ownerOnly = (req, res, next) => (req.admin.role === 'owner' ? next() : forbidden(res, 'الأدوار يديرها المالك فقط.'));
  /** يتحقق من بيانات الدور. يعيد { value } أو { error, status }. */
  function sanitizeRole(b, current = null) {
    const value = {};
    if (!current || b.name !== undefined) {
      value.name = str(b.name, 40);
      if (value.name.length < 2) return { error: 'اسم الدور حرفان على الأقل.' };
      const taken = Object.values(store.roles).some((x) => x !== current && x.name === value.name);
      if (taken) return { error: 'يوجد دور بالاسم نفسه.', status: 409 };
    }
    if (!current || b.permissions !== undefined) {
      if (!Array.isArray(b.permissions) || b.permissions.some((p) => !Object.prototype.hasOwnProperty.call(PERMISSIONS, p))) {
        return { error: 'قائمة الصلاحيات غير صحيحة.' };
      }
      value.permissions = cleanPermissions(b.permissions);
      value.permsVersion = PERMS_VERSION;
      if (!value.permissions.length) return { error: 'اختر صلاحية واحدة على الأقل.' };
    }
    return { value };
  }

  app.get('/api/admin/roles', requirePerm('admins.manage', 'moderators.manage'), (req, res) => {
    res.json({ ok: true, roles: Object.values(store.roles).sort((a, b) => String(a.createdAt).localeCompare(String(b.createdAt))).map(roleView), supportCategories: control.optionMap('support.categories') });
  });

  app.post('/api/admin/roles', requirePerm('admins.manage'), ownerOnly, requireReauth, (req, res) => {
    const v = sanitizeRole(req.body || {});
    if (v.error) return res.status(v.status || 400).json({ error: v.error, code: v.status ? 'CONFLICT' : 'INVALID_INPUT' });
    if (Object.keys(store.roles).length >= 50) return res.status(429).json({ error: 'الحد الأقصى 50 دوراً.', code: 'LIMIT' });
    const at = new Date().toISOString();
    const role = { id: 'r' + crypto.randomBytes(6).toString('hex'), ...v.value, createdAt: at, updatedAt: at, by: req.admin.username };
    store.roles[role.id] = role;
    audit(req, 'roles.create', { id: role.id, name: role.name, permissions: role.permissions });
    saveStore(store);
    res.status(201).json({ ok: true, role: roleView(role) });
  });

  app.patch('/api/admin/roles/:id', requirePerm('admins.manage'), ownerOnly, requireReauth, (req, res) => {
    const role = customRole(str(req.params.id, 40));
    if (!role) return res.status(404).json({ error: 'الدور غير موجود.', code: 'NOT_FOUND' });
    const v = sanitizeRole(req.body || {}, role);
    if (v.error) return res.status(v.status || 400).json({ error: v.error, code: v.status ? 'CONFLICT' : 'INVALID_INPUT' });
    Object.assign(role, v.value, { updatedAt: new Date().toISOString() });
    audit(req, 'roles.update', { id: role.id, name: role.name, permissions: role.permissions });
    saveStore(store);
    res.json({ ok: true, role: roleView(role) });
  });

  app.delete('/api/admin/roles/:id', requirePerm('admins.manage'), ownerOnly, requireReauth, (req, res) => {
    const role = customRole(str(req.params.id, 40));
    if (!role) return res.status(404).json({ error: 'الدور غير موجود.', code: 'NOT_FOUND' });
    const members = holdersOf(role.id).length;
    if (members) return res.status(409).json({ error: `الدور مستخدم في ${members} حساب. غيّر أدوارهم أولاً.`, code: 'ROLE_IN_USE', members });
    delete store.roles[role.id];
    audit(req, 'roles.delete', { id: role.id, name: role.name });
    saveStore(store);
    res.json({ ok: true });
  });

  // ─────────────────────────── نظرة عامة ───────────────────────────

  const { ledgerFor, spend } = wallet;

  // أجزاء الإعدادات لمن يملك صلاحية تعديلها، والإحصاءات لمن يملك «لوحة الإحصائيات» فقط.
  const CONFIG_READERS = {
    appConfig: ['settings.edit', 'features.toggle', 'app.critical', 'pricing.edit', 'versions.manage', 'limits.manage', 'maps.manage'],
    pricingRules: ['pricing.edit', 'settings.edit'],
    packages: ['packages.edit', 'pricing.edit', 'settings.edit'],
    content: ['content.edit', 'categories.edit', 'texts.edit', 'layout.edit'],
    appearance: [...STUDIO_PERMS, 'content.edit', 'layout.edit', 'branding.manage'],
  };
  /** ما يحتاج تدخلاً الآن: مدفوعات لم تُضف عملاتها، وتغييرات مجدولة فشلت خلال أسبوع. */
  function alertsFor(admin) {
    const out = [];
    const payments = hasPerm(admin, 'payments.view') ? store.paymentReviews.filter((x) => x.status === 'open' && inScope(admin, x.userId)).length : 0;
    const topups = hasPerm(admin, 'payments.view') || hasPerm(admin, 'payments.resolve') ? Object.values(store.topups || {}).filter((t) => t.status === 'pending' && inScope(admin, t.userId)).length : 0;
    if (topups) out.push({ id: 'topups', count: topups, text: `${topups} طلب شحن بالتحويل بانتظار مراجعة الإيصال.` });
    if (payments) out.push({ id: 'paymentReviews', count: payments, text: `${payments} عملية دفع وصلت ولم تُضف عملاتها، وتحتاج مراجعة.` });
    const failed = hasPerm(admin, 'control.schedule')
      ? store.control.scheduled.filter((t) => t.status === 'failed' && Date.now() - Date.parse(t.finishedAt) < 7 * 86400000).length
      : 0;
    if (failed) out.push({ id: 'scheduleFailed', count: failed, text: `${failed} تغيير مجدول فشل تنفيذه أو إرجاعه.` });
    if (monitor) out.push(...monitor.alerts(admin, { hasPerm, inScope }));
    return out;
  }

  // ── مدفوعات وصلت من PayPal ولم يمكن مطابقتها بطلب: لا تُضاف تلقائياً ولا تضيع ──
  const ensureReviews = () => {
    if (!Array.isArray(store.paymentReviews)) store.paymentReviews = [];
  };
  ensureReviews();
  events.on('store.loaded', ensureReviews);
  function addPaymentReview(entry) {
    const list = store.paymentReviews;
    if (list.some((x) => x.captureId === entry.captureId)) return false;
    // المفتوحة لا تُحذف أبداً؛ يُختصر المنتهي فقط.
    const done = list.filter((x) => x.status !== 'open');
    if (done.length >= 500) list.splice(list.indexOf(done[0]), 1);
    list.push({ id: 'pr' + crypto.randomBytes(8).toString('hex'), status: 'open', at: new Date().toISOString(), ...entry });
    audit({}, 'payment.review', { orderId: entry.orderId, amount: entry.amount, currency: entry.currency, reason: entry.reason });
    for (const u of Object.values(store.users)) {
      if (u.moderator && hasPerm(moderatorOf(u), 'payments.view') && inScope(moderatorOf(u), entry.userId)) {
        notify({ title: 'عملية دفع تحتاج مراجعة', body: `وصل ${entry.amount} ${entry.currency} ولم تُضف عملاته.`, audience: u.userId, kind: 'payment', ref: entry.orderId });
      }
    }
    return true;
  }
  app.get('/api/admin/payment-reviews', requirePerm('payments.view', 'payments.resolve'), (req, res) => {
    const all = req.query.status === 'all';
    const list = store.paymentReviews.filter((x) => (all || x.status === 'open') && inScope(req.admin, x.userId)).slice(-300).reverse();
    res.json({ ok: true, reviews: list.map((x) => ({ ...x, userName: (own(store.users, x.userId) || {}).name || '' })) });
  });
  // الإغلاق بعد المعالجة (منح العملات من صفحة المنح أو إرجاع المبلغ من PayPal) مع ملاحظة تبقى في السجل.
  app.post('/api/admin/payment-reviews/:id/resolve', requirePerm('payments.resolve'), requireReauth, (req, res) => {
    const x = store.paymentReviews.find((r) => r.id === str(req.params.id, 40));
    if (!x) return res.status(404).json({ error: 'العملية غير موجودة.', code: 'NOT_FOUND' });
    if (x.status !== 'open') return res.status(409).json({ error: 'سبق إغلاق هذه المراجعة.', code: 'CONFLICT' });
    const note = str(req.body && req.body.note, 300);
    if (note.length < 3) return res.status(400).json({ error: 'اكتب ما تم بشأن العملية.', code: 'INVALID_INPUT' });
    Object.assign(x, { status: 'resolved', note, resolvedBy: req.admin.username, resolvedAt: new Date().toISOString() });
    audit(req, 'payment.review.resolve', { id: x.id, orderId: x.orderId, note });
    saveStore(store);
    res.json({ ok: true, review: x });
  });

  const systemInfo = () => ({
    paypalConfigured: isConfigured(),
    paypalMode: typeof paypalMode === 'function' ? paypalMode() : paypalMode,
    smsProvider: smsProvider(),
    uptimeSec: Math.round((Date.now() - startedAt) / 1000),
    maintenanceMode: store.appConfig.maintenanceMode,
    admins: Object.keys(store.admins).length,
    storage: require('./storage').usingDatabase() ? 'postgres' : 'file',
    mediaStorage: require('./storage').objectStore() ? 'cloud' : 'database',
  });

  app.get('/api/admin/overview', requirePerm('dashboard.view', ...new Set(Object.values(CONFIG_READERS).flat())), (req, res) => {
    // أرقام كل الدول لمن يعمل عليها كلها؛ وتقرير الدولة من /api/admin/dashboard.
    const full = hasPerm(req.admin, 'dashboard.view') && !scopeOf(req.admin);
    const config = {};
    for (const [k, perms] of Object.entries(CONFIG_READERS)) {
      if (full || perms.some((p) => hasPerm(req.admin, p))) config[k] = k === 'content' ? pageOf(store, k) : settingsOf(store, k);
    }
    // لعرض أسعار الباقات والإيرادات بالريال.
    if (config.packages) config.sarPerUsd = control.get('payments.sarPerUsd');
    if (!full) return res.json({ ok: true, ...config });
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
        shippingLate: can('requests.view') || can('requests.manage') ? shipping.filter((r) => r.late && !r.late.ackBy && inScope(req.admin, r.userId)).length : 0,
      },
      system: systemInfo(),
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
      alerts: alertsFor(req.admin),
      ...config,
      recentAudit: can('audit.view') ? store.auditLog.slice(-10).reverse() : [],
    });
  });

  // ─────────────────────────── المستخدمون ───────────────────────────

  /** مطابقة رقم الجوال: بجزء منه لمن يرى الأرقام، وبالرقم كاملاً لغيره (حتى لا يُستنتج رقم مُقنَّع). */
  function phoneMatches(admin, phone, digits) {
    if (!phone || !digits) return false;
    const local = digits.startsWith('0') ? digits.replace(/^0+/, '') : '';
    if (hasPerm(admin, 'users.phone')) return digits.length >= 2 && (phone.includes(digits) || (local.length >= 2 && phone.includes(local)));
    if (digits === phone || (local && local === phone)) return true;
    // بلا رمز الدولة (1 إلى 3 خانات): الجزء الوطني كاملاً فقط.
    const national = local || digits;
    const parsed = national.length >= 7 && phone.endsWith(national) ? phone.length - national.length : 0;
    return parsed > 0 && parsed === countryCodeLength(phone);
  }
  const { parsePhoneNumberFromString } = require('libphonenumber-js/max');
  function countryCodeLength(phone) {
    const p = parsePhoneNumberFromString('+' + phone);
    return p ? String(p.countryCallingCode).length : -1;
  }
  const digitsOf = (q) => String(q).replace(/[^0-9٠-٩]/g, '').replace(/[٠-٩]/g, (c) => String(c.charCodeAt(0) - 0x660));

  // اختيار مستخدم في الصفحات التي تحتاجه (منح، إشعار، شارة...) دون منح قائمة المستخدمين كاملة.
  const USER_LIST_PERMS = [ // تطابقها kUserPagePermissions في تطبيق الإدارة
    'users.view', 'users.create', 'users.edit', 'users.photos', 'users.bio', 'users.privacy', 'users.phone', 'users.phoneEdit', 'users.password',
    'users.ban', 'users.unban', 'users.restrict', 'users.sessions', 'users.dossier', 'moderators.manage',
  ];
  const LOOKUP_PERMS = ['users.view', 'notifications.send', 'payments.view', 'coins.grant', 'coins.deduct', 'coins.refund', 'ids.grant', 'badges.grant', 'popups.manage', 'requests.manage', 'push.test'];
  app.get('/api/admin/users/lookup', requirePerm(...LOOKUP_PERMS), (req, res) => {
    const q = str(req.query.q, 64).toLowerCase();
    if (!q) return res.json({ ok: true, users: [] });
    const digits = digitsOf(q);
    const users = [];
    for (const u of Object.values(store.users)) {
      const hit =
        phoneMatches(req.admin, String(u.phone || '').replace(/\D/g, ''), digits) ||
        (digits && (String(u.publicId || '') === digits || String((u.premiumId && u.premiumId.id) || '') === digits)) ||
        String(u.userId).toLowerCase() === q ||
        String(u.name || '').toLowerCase().includes(q);
      if (!hit || !inScope(req.admin, u)) continue;
      users.push({ userId: u.userId, name: u.name || '', avatarUrl: u.avatarUrl || '', phone: phoneFor(req.admin, u.phone) });
      if (users.length >= 20) break;
    }
    res.json({ ok: true, users });
  });

  // من يملك عملية على المستخدمين يحتاج أن يجدهم، فتفتح له القائمة. الرقم يبقى مخفياً بلا users.phone.
  app.get('/api/admin/users', requirePerm(...USER_LIST_PERMS), (req, res) => {
    const q = str(req.query.q, 64).toLowerCase();
    const limit = num(req.query.limit, 1, 200) || 50;
    const offset = num(req.query.offset, 0, 1e9) || 0;
    const filter = str(req.query.filter, 16);
    let list = Object.values(store.users).filter((u) => inScope(req.admin, u));
    const cc = str(req.query.country, 2).toUpperCase();
    if (cc) list = list.filter((u) => countryOfUser(u) === cc);
    const type = str(req.query.type, 30);
    if (type) list = list.filter((u) => accounts.matches(u, type));
    if (q) {
      // البحث بجزء من الرقم بأي صيغة (05.. أو 9665.. أو +9665..) أو بالاسم أو المعرّف.
      const digits = q.replace(/[^0-9٠-٩]/g, '').replace(/[٠-٩]/g, (c) => String(c.charCodeAt(0) - 0x660));
      const local = digits.startsWith('0') ? digits.replace(/^0+/, '') : '';
      list = list.filter((u) => {
        const phone = String(u.phone || '').replace(/\D/g, '');
        if (phoneMatches(req.admin, phone, digits)) return true;
        // البحث برقم المعرّف (ID) العادي أو المميز.
        if (digits.length >= 1 && (String(u.publicId || '') === digits || String((u.premiumId && u.premiumId.id) || '') === digits)) return true;
        return String(u.userId).toLowerCase().includes(q) || String(u.name || '').toLowerCase().includes(q);
      });
      // الأقرب للبحث أولاً: من يبدأ رقمه أو اسمه بما كُتب.
      const starts = (u) => {
        const phone = String(u.phone || '').replace(/\D/g, '');
        const name = String(u.name || '').toLowerCase();
        const seen = hasPerm(req.admin, 'users.phone');
        return (seen && local && phone.replace(/^\d{1,3}/, '').startsWith(local)) || (seen && digits && phone.startsWith(digits)) || name.startsWith(q) ? 1 : 0;
      };
      list.sort((a, b) => starts(b) - starts(a));
    }
    if (filter === 'banned') list = list.filter((u) => u.banned);
    // تصفية تقارير الرئيسية: جدد ونشطون خلال أيام، ومتصلون الآن، وموثقون.
    const since = Date.now() - (num(req.query.days, 1, 365) || 7) * 86400000;
    if (filter === 'new') list = list.filter((u) => Date.parse(u.createdAt) > since);
    if (filter === 'active') list = list.filter((u) => Date.parse(u.lastSeenAt) > since);
    if (filter === 'idle') list = list.filter(idle);
    if (filter === 'restricted') list = list.filter((u) => limited(u));
    if (filter === 'online') list = list.filter((u) => Date.parse(u.lastSeenAt) > Date.now() - control.get('presence.onlineSec') * 1000);
    if (filter === 'verified') list = list.filter((u) => (own(store.kyc || {}, u.userId) || {}).status === 'verified');
    if (!q) list.sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)));
    const page = list.slice(offset, offset + limit).map((u) => {
      const ledger = ledgerFor(u.userId);
      return {
        ...adminUserRecord(req.admin, u),
        account: accounts.of(u),
        balance: ledger.balance,
        coinsCredited: ledger.credited,
        purchaseRequests: Object.values(store.purchaseRequests).filter((r) => r.userId === u.userId).length,
        shippingRequests: Object.values(store.shippingRequests).filter((r) => r.userId === u.userId).length,
      };
    });
    res.json({ ok: true, total: list.length, users: page, limits: userActions.LIMIT_LABELS, counts: scopeOf(req.admin) ? { all: list.length } : accounts.counts(), countries: audienceCountries().filter((c) => !scopeOf(req.admin) || scopeOf(req.admin).has(c.id)) });
  });

  app.post('/api/admin/users/:userId/ban', requirePerm('users.ban', 'users.unban'), (req, res) => {
    const user = own(store.users, str(req.params.userId, 64));
    if (!user) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    const banned = req.body && req.body.banned === true;
    const deny = setBanned(req, user, banned, req.body && req.body.reason);
    if (deny) return forbidden(res, deny);
    saveStore(store);
    res.json({ ok: true, user: adminUserRecord(req.admin, user) });
  });

  /** منع مستخدم من إجراءات محددة لمدة. قائمة فارغة ترفع القيد. */
  app.post('/api/admin/users/:userId/restrict', requirePerm('users.restrict'), (req, res) => {
    const user = own(store.users, str(req.params.userId, 64));
    if (!user) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    if (req.admin.staffUser && (user.userId === req.admin.userId || moderatorOf(user))) return forbidden(res, 'المشرف لا يقيّد نفسه ولا مشرفاً آخر.');
    const deny = canManage(req.admin, user);
    if (deny) return forbidden(res, deny);
    const { value, error } = userActions.readRestriction(req.body);
    if (error) return res.status(400).json({ error, code: 'INVALID_INPUT' });
    const had = Boolean(userActions.restrictionOf(user));
    if (value) user.restriction = { ...value, by: req.admin.username };
    else delete user.restriction;
    audit(req, value ? 'user.restrict' : 'user.unrestrict', { userId: user.userId, ids: value ? value.ids : [], until: value ? value.until : null, reason: value ? value.reason : '' });
    if (value) {
      const names = value.ids.map((id) => userActions.LIMIT_LABELS[id]).join('، ');
      const day = value.until ? value.until.slice(0, 10) : '';
      notify({ title: 'قيود على حسابك', body: day ? `أوقفت الإدارة حتى ${day}: ${names}` : `أوقفت الإدارة: ${names}`, audience: user.userId, kind: 'profile', by: req.admin.username });
    } else if (had) notify({ title: 'رُفعت القيود عن حسابك', body: 'يمكنك استخدام كل مزايا التطبيق من جديد.', audience: user.userId, kind: 'profile', by: req.admin.username });
    saveStore(store);
    res.json({ ok: true, user: adminUserRecord(req.admin, user) });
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
    res.json({ ok: true, country: cc, regions: geoFor(cc), custom: Boolean(store.geo[cc]), countries: [...new Set([...Object.keys(GEO), ...Object.keys(store.geo), ...control.content('countries').map((c) => c.id)])] });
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

  app.get('/api/admin/moderators', requirePerm('admins.manage', 'moderators.manage'), (req, res) => {
    const list = Object.values(store.users)
      .filter((u) => u.moderator && u.moderator.active !== false && inScope(req.admin, u))
      .map((u) => ({ userId: u.userId, name: u.name || '', phone: phoneFor(req.admin, u.phone), ...u.moderator, permissions: MODERATOR_PERMS(u.moderator), permsVersion: PERMS_VERSION, roleId: u.moderator.roleId || null }));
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

  app.put('/api/admin/users/:userId/moderator', requirePerm('admins.manage', 'moderators.manage'), requireReauth, (req, res) => {
    const user = own(store.users, str(req.params.userId, 64));
    if (!user) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    // المشرف المخوّل بإدارة المشرفين لا يعدّل نفسه، ولا يمنح صلاحية لا يملكها.
    if (req.admin.staffUser && user.userId === req.admin.userId) {
      return res.status(403).json({ error: 'You cannot change your own permissions.', code: 'FORBIDDEN' });
    }
    if (req.admin.staffPortal && !req.admin.staffUser) return res.status(403).json({ error: 'Top admins only.', code: 'FORBIDDEN' });
    const b = req.body || {};
    const roleId = b.roleId ? str(b.roleId, 40) : '';
    if (roleId && !customRole(roleId)) return res.status(400).json({ error: 'الدور غير موجود.', code: 'INVALID_INPUT' });
    const nextPerms = b.active === false ? [] : roleId ? effectivePermissions({ roleId }) : cleanPermissions(b.permissions);
    const deny = canManage(req.admin, user, nextPerms);
    if (deny) return forbidden(res, deny);
    const constraints = sanitizeConstraints(b);
    if (constraints.error) return res.status(400).json({ error: constraints.error, code: 'INVALID_INPUT' });
    // القيود تبقى معروفة بعد إنهاء الإشراف حتى لا تُرفع بإزالة المشرف ثم إعادته.
    const former = user.formerModerator ? { ...user.formerModerator } : null;
    // تاريخ انتهى سابقًا لا يعطّل مشرفًا أعاده المالك.
    if (former && req.admin.role === 'owner' && Date.parse(former.accessExpiresAt || '') <= Date.now()) former.accessExpiresAt = null;
    const bounds = constraintsFor(req.admin, user.moderator || former, constraints.value);
    if (bounds.error && b.active !== false) return forbidden(res, bounds.error);
    if (b.active === false) {
      if (user.moderator && (scope.hasAny(user.moderator.limits) || user.moderator.accessExpiresAt || LIMIT_KEYS.some((k) => limitOf(user.moderator, k) < Infinity))) {
        user.formerModerator = { accessExpiresAt: user.moderator.accessExpiresAt || null, limits: user.moderator.limits || {} };
      }
      delete user.moderator;
      audit(req, 'moderator.remove', { userId: user.userId });
      notify({ title: 'تم إنهاء صلاحيات الإشراف', body: 'شكراً لجهودك مع فريق حراج.', audience: user.userId, kind: 'admin' });
    } else {
      const permissions = nextPerms;
      if (!permissions.length) return res.status(400).json({ error: 'Choose at least one permission.', code: 'INVALID_INPUT' });
      const isNew = !user.moderator;
      const prev = user.moderator || {};
      // الدور المخصص يبقى إن أُرسلت صلاحياته نفسها بلا roleId (نسخ الإدارة القديمة).
      const prevRole = b.roleId === undefined && prev.roleId ? MODERATOR_PERMS(prev) : null;
      const keepRole = prevRole && prevRole.length === permissions.length && prevRole.every((p) => permissions.includes(p)) ? prev.roleId : '';
      user.moderator = {
        active: true,
        title: str(b.title, 40) || 'مشرف',
        permsVersion: PERMS_VERSION,
        ...(roleId || keepRole ? { roleId: roleId || keepRole } : {}),
        ...bounds.value,
        // شارة «مشرف» في البروفايل: تظهر افتراضياً ويمكن للمشرف أو الإدارة إخفاؤها.
        showBadge: b.showBadge === undefined ? !(user.moderator && user.moderator.showBadge === false) : b.showBadge !== false,
        permissions,
        since: (user.moderator && user.moderator.since) || new Date().toISOString(),
        by: req.admin.username,
      };
      delete user.formerModerator;
      audit(req, isNew ? 'moderator.add' : 'moderator.update', { userId: user.userId, permissions, ...bounds.value });
      notify({
        title: isNew ? 'تمت ترقيتك لمشرف 🎖️' : 'تم تحديث صلاحياتك',
        body: `${user.moderator.title}: افتح «لوحة الإشراف» من حسابك.`,
        audience: user.userId,
        kind: 'admin',
      });
    }
    saveStore(store);
    res.json({ ok: true, user: adminUserRecord(req.admin, user) });
  });

  // ─────────────────────────── العملات ───────────────────────────

  app.get('/api/admin/grants', requirePerm('coins.grant', 'payments.view'), (req, res) => {
    const userId = str(req.query.userId, 64);
    const list = store.grants.filter((g) => (!userId || g.userId === userId) && inScope(req.admin, g.userId)).slice(-500).reverse();
    res.json({ ok: true, grants: list });
  });

  /** ما منحه المسؤول منذ بداية اليوم بتوقيت الرياض (UTC+3 طوال السنة). */
  function grantedToday(username) {
    const day = (t) => new Date(t + 3 * 3600000).toISOString().slice(0, 10);
    const today = day(Date.now());
    let sum = 0;
    for (let i = store.grants.length - 1; i >= 0; i--) {
      const g = store.grants[i];
      // الدفتر مرتب زمنياً، فنتوقف عند أول قيد من يوم سابق.
      if (day(Date.parse(g.recordedAt)) < today) break;
      if ((g.type === 'ADMIN_GRANT' || g.source === 'support') && g.by === username) sum += Number(g.coins) || 0;
    }
    return sum;
  }
  /** ما يمنع هذا الحساب من إضافة عملات لمستخدم: نفسه، أو حد المرة، أو حد اليوم. null إن كان مسموحاً. */
  function grantBlocked(admin, userId, coins) {
    if (admin.role === 'owner') return null;
    if (admin.userId === userId) return { status: 403, error: 'لا يمكنك منح نفسك عملات.', code: 'FORBIDDEN' };
    const { coinsPerGrant = 0, coinsPerDay = 0 } = admin.limits || {};
    if (coinsPerGrant > 0 && coins > coinsPerGrant) return { status: 429, error: `أقصى منحة مسموحة لك ${coinsPerGrant} عملة.`, code: 'GRANT_LIMIT', limit: coinsPerGrant, used: 0 };
    if (coinsPerDay > 0) {
      const used = grantedToday(admin.username);
      if (used + coins > coinsPerDay) return { status: 429, error: `حدك اليومي للمنح ${coinsPerDay} عملة، واستخدمت منه ${used}.`, code: 'GRANT_LIMIT', limit: coinsPerDay, used };
    }
    return null;
  }

  app.post('/api/admin/grants', requirePerm('coins.grant', 'coins.deduct'), requireReauth, (req, res) => {
    const userId = str(req.body && req.body.userId, 64);
    const coins = num(req.body && req.body.coins, -1000000, 1000000);
    const needed = Number(coins) < 0 ? 'coins.deduct' : 'coins.grant';
    if (!hasPerm(req.admin, needed)) {
      return res.status(403).json({ error: 'You do not have permission for this action.', code: 'FORBIDDEN' });
    }
    const reason = str(req.body && req.body.reason, 200);
    if (!own(store.users, userId)) {
      return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    }
    if (!inScope(req.admin, userId)) return forbidden(res, 'هذا المستخدم خارج الدول المحددة لحسابك.');
    if (coins === null || !Number.isInteger(coins) || coins === 0) {
      return res.status(400).json({ error: 'coins must be a non-zero integer.', code: 'INVALID_INPUT' });
    }
    const blocked = coins > 0 ? grantBlocked(req.admin, userId, coins) : null;
    if (blocked) {
      const { status, ...why } = blocked;
      return res.status(status).json(why);
    }
    const entry = wallet.add({
      type: coins > 0 ? 'ADMIN_GRANT' : 'ADMIN_DEDUCT',
      source: 'admin',
      userId,
      coins: Math.abs(coins),
      reason: reason || (coins > 0 ? 'منحة من الإدارة' : 'خصم من الإدارة'),
      by: req.admin.username,
    });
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
    const filtered = list.filter((o) => (!status || o.status === status) && inScope(req.admin, o.userId));
    filtered.sort((a, b) => String(b.createdAt || b.capturedAt).localeCompare(String(a.createdAt || a.capturedAt)));
    res.json({ ok: true, total: filtered.length, orders: filtered.slice(0, 500) });
  });

  // ───────────────── الإعدادات والمحتوى والمظهر ─────────────────

  // الصلاحية والنوع والحدود لكل حقل من control_schema.js، ولا يُفحص إلا ما تغيّر فعلاً
  // (صفحات الإدارة ترسل كل الحقول معاً، ومنها ما لا يملكه المسؤول ولم يغيّره).
  app.put('/api/admin/app-config', requirePerm('settings.edit', 'features.toggle', 'versions.manage', 'app.critical', 'pricing.edit'), (req, res) => {
    const body = req.body || {};
    const next = { ...store.appConfig };
    let sensitive = false;
    for (const def of DEFS) {
      if (!def.key.startsWith('appConfig.')) continue;
      const k = def.key.slice('appConfig.'.length);
      if (body[k] === undefined || body[k] === store.appConfig[k]) continue;
      // النصوص الأطول تُقص كما كانت، وما عداها يُرفض.
      const raw = def.type === 'text' && typeof body[k] === 'string' ? body[k].trim().slice(0, def.max) : body[k];
      const v = validate(def, raw);
      if (v.error) return res.status(400).json({ error: v.error, code: 'INVALID_CONFIG', key: k });
      if (v.value === (store.appConfig[k] === undefined ? def.default : store.appConfig[k])) continue;
      if (!def.perms.some((p) => hasPerm(req.admin, p))) return forbidden(res, `لا تملك صلاحية تعديل «${def.label}».`, { key: k });
      sensitive = sensitive || def.sensitive;
      next[k] = v.value;
    }
    if (next.minPhotos > next.maxPhotos) {
      return res.status(400).json({ error: 'أقل عدد صور لا يتجاوز الأكثر.', code: 'INVALID_CONFIG' });
    }
    if (sensitive && !reauthOk(req)) return requireReauth(req, res);
    const changed = Object.keys(next).filter((k) => next[k] !== store.appConfig[k]);
    if (changed.length) {
      const before = control.snapshot();
      store.appConfig = next;
      control.recordDiff(req, before);
      audit(req, 'app-config.update', Object.fromEntries(changed.map((k) => [k, next[k]])));
      saveStore(store);
    }
    res.json({ ok: true, appConfig: store.appConfig });
  });

  // استوديو التصميم: المخطط (الخانات وأنواعها وحدودها وقيمها الأساسية) يبني واجهة تطبيق الإدارة.
  // كل مجموعة في الاستوديو بصلاحيتها: ما لا يملكه المسؤول لا يظهر له ولا يُقبل منه.
  const studioCan = (admin) => (p) => hasPerm(admin, p);
  app.get('/api/admin/appearance/schema', requirePerm(...STUDIO_PERMS), (req, res) => {
    const groups = appearanceSchema.schemaWithDefaults(DEFAULT_APPEARANCE)
      .map((g) => ({ ...g, fields: g.fields.filter((x) => hasPerm(req.admin, appearanceSchema.PERM_BY_KEY[x.key])) }))
      .filter((g) => g.fields.length);
    res.json({ ok: true, groups, appearance: store.appearance });
  });
  function saveLook(req, res, next, action, details) {
    const denied = appearanceSchema.deniedField(store.appearance, next, studioCan(req.admin));
    if (denied) return forbidden(res, `لا تملك صلاحية تعديل «${denied.label}».`);
    store.appearance = next;
    audit(req, action, details);
    saveStore(store);
    return res.json({ ok: true, appearance: store.appearance });
  }

  app.put('/api/admin/appearance', requirePerm(...STUDIO_PERMS), (req, res) => {
    const result = appearanceSchema.applyPatch(store.appearance, req.body || {}, MEDIA_URL);
    if (result.error) {
      const media = /ارفع/.test(result.error);
      return res.status(400).json({ error: result.error, code: media ? 'MEDIA_REQUIRED' : 'INVALID_CONFIG' });
    }
    return saveLook(req, res, result.value, 'appearance.update', Object.keys(req.body || {}));
  });

  // إعادة الضبط الأساسي: لخانات محددة أو للمظهر كله.
  app.post('/api/admin/appearance/reset', requirePerm(...STUDIO_PERMS), (req, res) => {
    const keys = Array.isArray(req.body && req.body.keys) ? req.body.keys.map(String).slice(0, 400) : null;
    return saveLook(req, res, appearanceSchema.resetKeys(store.appearance, DEFAULT_APPEARANCE, keys), 'appearance.reset', { keys: keys || 'all' });
  });

  app.put('/api/admin/content', requirePerm('content.edit', 'categories.edit'), (req, res) => {
    const body = req.body || {};
    const now = pageOf(store, 'content');
    const next = JSON.parse(JSON.stringify(now));
    if (body.categories !== undefined) {
      if (!Array.isArray(body.categories) || body.categories.length > CATEGORIES_MAX) {
        return res.status(400).json({ error: `categories must be a list (max ${CATEGORIES_MAX}).`, code: 'INVALID_CONFIG' });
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
          // إعلاناته إيجار بمدة. نسخة إدارة قديمة لا ترسلها، فتبقى كما هي.
          rental: typeof c.rental === 'boolean' ? c.rental : ((store.content.categories || []).find((x) => x.id === id) || { rental: id === 'rentals' }).rental === true || id === 'rentals',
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
        const linkType = ['none', 'url', 'listing', 'category', 'screen'].includes(x.linkType) ? x.linkType : 'none';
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
        if (linkType === 'screen' && !Object.prototype.hasOwnProperty.call(TILE_SCREENS, link)) {
          return res.status(400).json({ error: `البنر ${i + 1}: اختر شاشة من القائمة.`, code: 'INVALID_CONFIG' });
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
    // الأقسام بصلاحيتها وبقية المحتوى بصلاحيته. تُقارن القيم لأن النسخ القديمة ترسل ما لم يتغير أيضاً.
    const catsOf = (c) => JSON.stringify((c.categories || []).map((x) => [x.id, x.name, x.icon || 'label', x.iconUrl || '', x.active !== false, Number(x.order) || 0]));
    const restOf = (c) => JSON.stringify(Object.keys(DEFAULT_CONTENT).filter((k) => !['categories', 'categoryIconShape'].includes(k)).map((k) => c[k] ?? null));
    const catsChanged = catsOf(next) !== catsOf(now) || next.categoryIconShape !== now.categoryIconShape;
    if (catsChanged && countryNow()) return res.status(400).json({ error: 'أقسام السوق الفرعية واحدة لكل الدول. أخفِ ما لا تريده لهذه الدولة من «الأقسام الرئيسية» أو «التحكم حسب الدولة».', code: 'SHARED_SETTING' });
    if (catsChanged && !hasPerm(req.admin, 'categories.edit')) return forbidden(res, 'لا تملك صلاحية تعديل أقسام السوق.');
    if (restOf(next) !== restOf(now) && !hasPerm(req.admin, 'content.edit')) return forbidden(res, 'لا تملك صلاحية تعديل المحتوى.');
    if (countryNow()) {
      next.categories = now.categories;
      return res.json({ ok: true, content: control.savePage(req, 'content', next) });
    }
    store.content = next;
    audit(req, 'content.update', { keys: Object.keys(body) });
    saveStore(store);
    res.json({ ok: true, content: store.content });
  });

  // ─────────────────────── نصوص وأقسام الواجهة ───────────────────────
  app.get('/api/admin/ui', requirePerm('texts.edit'), (req, res) => {
    const ui = { texts: {}, hidden: [], ...pageOf(store, 'ui') };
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
    if (countryNow()) return res.json({ ok: true, current: control.savePage(req, 'ui', { texts, hidden }) });
    store.content = { ...store.content, ui: { texts, hidden } };
    audit(req, 'ui.update', { texts: Object.keys(texts), hidden });
    saveStore(store);
    res.json({ ok: true, current: store.content.ui });
  });

  // ─────────────────────────── الإشعارات ───────────────────────────

  app.post('/api/admin/notifications', requirePerm('notifications.send'), (req, res) => {
    const b = req.body || {};
    const title = str(b.title, 120);
    const body = str(b.body, 500);
    const audience = str(b.audience, 64) || 'all';
    if (!title) return res.status(400).json({ error: 'Title is required.', code: 'INVALID_INPUT' });
    const wide = audience === 'all' || /^group:(customer|driver|business)$/.test(audience) || /^country:[A-Z]{2}$/.test(audience);
    if (!wide && !own(store.users, audience)) {
      return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    }
    const mine = scopeOf(req.admin);
    if (mine && !(wide ? mine.has(audience.replace('country:', '')) : inScope(req.admin, audience))) return forbidden(res, 'أرسل لدولة من الدول المحددة لحسابك أو لمستخدم منها.');
    if (wide) {
      if (!hasPerm(req.admin, 'notifications.broadcast')) return forbidden(res, 'لا تملك صلاحية الإرسال لكل المستخدمين.');
      if (!reauthOk(req)) return requireReauth(req, res);
    }
    const imageUrl = String(b.imageUrl || '').trim();
    if (imageUrl && !MEDIA_URL.test(imageUrl)) {
      return res.status(400).json({ error: 'Upload the notification image first.', code: 'MEDIA_REQUIRED' });
    }
    const x = readExtras(b, { toneOk: push.toneOk, categoryIds: new Set((((store.content || {}).categories) || []).map((c) => c.id)) });
    if (x.error) return res.status(400).json({ error: x.error, code: 'INVALID_INPUT' });
    notify({ title, body, audience, kind: 'admin', by: req.admin.username, imageUrl, raw: 'all', extras: x.value });
    audit(req, 'notifications.send', { title, audience, scope: x.value.scope });
    saveStore(store);
    const sent = store.notifications[store.notifications.length - 1];
    res.json({ ok: true, notification: sent });
  });

  const audienceCountries = () => {
    const names = Object.fromEntries(require('./countries.json').map((c) => [c.iso, c.name]));
    for (const c of control.content('countries')) names[c.id] = c.label;
    const used = new Set(Object.values(store.users).map((u) => String(u.country || 'SA').toUpperCase()));
    return [...used].filter((c) => own(names, c)).sort().map((id) => ({ id, label: names[id] }));
  };
  // خيارات صفحة الإرسال: النغمات والتأثيرات والوجهات كما يقبلها الخادم.
  app.get('/api/admin/notifications/options', requirePerm('notifications.send'), (req, res) => {
    res.json({ ok: true, tones: push.toneLabels(), customTones: sounds.tones().map(({ id, url }) => ({ id, url })), effects: EFFECT_LABELS, screens: TILE_SCREENS, categories: Object.fromEntries((((store.content || {}).categories) || []).map((c) => [c.id, c.name || c.label || c.id])), countries: audienceCountries().filter((c) => !scopeOf(req.admin) || scopeOf(req.admin).has(c.id)) });
  });

  app.get('/api/admin/notifications', requirePerm('notifications.send'), (req, res) => {
    res.json({ ok: true, notifications: store.notifications.filter((n) => n.kind === 'admin' && (!scopeOf(req.admin) || scopeOf(req.admin).has(String(n.audience).replace('country:', '')) || inScope(req.admin, String(n.audience)))).slice(-300).reverse() });
  });

  app.get('/api/notifications', requireAppKey, (req, res) => {
    const user = optionalUser(req);
    const since = Date.parse(String(req.query.since || '')) || 0;
    const list = store.notifications
      .filter((n) => push.inAudience(n.audience, user))
      .filter((n) => Date.parse(n.createdAt) > since)
      .slice(-100)
      .reverse();
    res.json({ ok: true, notifications: list });
  });

  // ─────────────────────── طلبات الشراء والشحن ───────────────────────

  const handover = createHandover({ store, saveStore, control, notify, moderatorOf, hasPerm, inScope, normalizePhone: deps.normalizePhone, userIdForPhone: deps.userIdForPhone, serviceOf });
  handover.register(app, { requireAppKey, requireUser, requirePerm, requireReauth, audit, adminRequestView });

  // تُحمَّل هنا لأن blocks.js يعتمد على هذا الملف.
  const business = require('./business_store').createBusinessStore({ store, saveStore, control, notify });
  const cart = require('./cart_orders').createCartOrders({ store, saveStore, control, notify, geo, str, business, handover, newShipping: (s) => events.emit('shipping.created', s), returnAcceptFee });
  cart.register(app, { requireAppKey, requireUser });
  require('./order_screens').createOrderScreens({ store, saveStore, control, business, cart, signToken, verifyToken }).register(app, { requireAppKey, requireUser, requirePerm, audit, inScope, notify });

  function collection(kind) {
    if (kind === 'purchase') return store.purchaseRequests;
    if (kind === 'cart') return cart.all();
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
    if (!settingsOf(store, 'appConfig').enableShipping) return { error: 'Shipping is currently disabled.' };
    const dropoff = geo(body.dropoff);
    if (!dropoff) return { error: 'Drop-off location is required.' };
    const vehicle = VEHICLES.includes(body.vehicle) ? body.vehicle : null;
    if (!vehicle) return { error: 'Invalid vehicle type.' };
    // الخدمة: مشوار أو توصيل طرد أو نقل عفش وبضائع (النسخ القديمة تُستنتج من نوع السيارة).
    const service = RIDE_SERVICES.includes(body.service) ? body.service : SERVICE_VEHICLES.ride.includes(vehicle) ? 'ride' : 'transport';
    if (!SERVICE_VEHICLES[service].includes(vehicle)) return { error: 'هذه السيارة لا تناسب الخدمة المختارة.' };
    if (service === 'ride' && settingsOf(store, 'appConfig').enableRides === false) return { error: 'خدمة المشاوير متوقفة حالياً.' };
    if (service === 'parcel' && settingsOf(store, 'appConfig').enableParcels === false) return { error: 'خدمة توصيل الطرود متوقفة حالياً.' };
    let parcel = null;
    if (service === 'parcel') {
      const pr = sanitizeParcel(body.parcel, control);
      if (pr.error) return { error: pr.error };
      parcel = pr.value;
    }
    // السعر يحسبه السيرفر بالكيلو حسب نوع السيارة (لا يُقبل سعر من التطبيق).
    const listing = body.listingId ? own(store.listings, str(body.listingId, 64)) : null;
    const pickup = geo(body.pickup) || (listing && geo(listing.location)) || null;
    const helpers = num(body.helpers, 0, 4) || 0;
    const q = rideQuote(store, { pickup, dropoff, vehicle, helpers });
    const pay = pickMethod(control, 'rides', str(body.paymentMethod, 40));
    if (pay.error) return { error: pay.error };
    return {
      value: {
        ...base,
        listingId: body.listingId ? str(body.listingId, 64) : null,
        itemTitle: str(body.itemTitle, 150) || (parcel ? `طرد: ${parcel.contents.slice(0, 60)}` : ''),
        service,
        ...control.stampSection((m) => m.kind === 'services' && m.items.includes(service)),
        parcel,
        // الطرود ونقل العفش: كود الاستلام يُعطى للمندوب عند استلام الطلبية، وكود التسليم عند المستلم.
        // المشوار: رمز الركوب ورمز الوصول مع الراكب.
        ...newCodes(control, service),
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
        ...pay.value,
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
    const coll = kind === 'cart' ? null : collection(kind);
    if (!coll) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const result = sanitizeRequest(kind, req.body || {}, req.user);
    if (result.error) return res.status(400).json({ error: result.error, code: 'INVALID_INPUT' });
    const existing = coll[result.value.id];
    if (existing) {
      if (existing.userId !== req.user.userId) {
        return res.status(409).json({ error: 'Request id conflict.', code: 'CONFLICT' });
      }
      return res.json({ ok: true, request: kind === 'shipping' ? handover.ownerView(existing) : existing, duplicate: true });
    }
    const userOpen = Object.values(coll).filter((r) => r.userId === req.user.userId && r.status === 'pending').length;
    if (userOpen >= 30) {
      return res.status(429).json({ error: 'Too many open requests.', code: 'RATE_LIMITED' });
    }
    coll[result.value.id] = result.value;
    saveStore(store);
    if (kind === 'shipping') events.emit('shipping.created', result.value);
    return res.json({ ok: true, request: kind === 'shipping' ? handover.ownerView(result.value) : result.value });
  });

  app.post('/api/requests/:kind/:id/cancel', requireAppKey, requireUser, (req, res) => {
    // طلب السلة يُلغى من مساره، لأن البائع قد يكون بدأ تحضيره.
    const coll = req.params.kind === 'cart' ? null : collection(req.params.kind);
    const item = coll && own(coll, str(req.params.id, 64));
    if (!item || item.userId !== req.user.userId) {
      return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    }
    if (['delivered', 'cancelled', 'rejected'].includes(item.status)) {
      return res.status(409).json({ error: 'Request can no longer be cancelled.', code: 'CONFLICT' });
    }
    // مثل أوبر: بعد استلام العميل أو الطلبية لا يُلغى المشوار من التطبيق.
    if (item.cartOrderId) return res.status(409).json({ error: 'هذا توصيل طلب من مطعم أو متجر. تواصل مع البائع أو الدعم لإلغائه.', code: 'CONFLICT' });
    if (req.params.kind === 'shipping' && item.status === 'onTheWay') {
      return res.status(409).json({ error: 'بدأت الرحلة، لا يمكن الإلغاء الآن. تواصل مع السائق.', code: 'CONFLICT' });
    }
    const hadDriver = req.params.kind === 'shipping' && item.driverId && item.status === 'assigned';
    item.status = 'cancelled';
    item.cancelReason = str(req.body && req.body.reason, 120);
    item.cancelledBy = 'customer';
    item.updatedAt = new Date().toISOString();
    if (hadDriver) {
      returnAcceptFee(item, item.driverId, 'إعادة عمولة القبول بعد إلغاء العميل');
      notify({
        title: 'أُلغي المشوار ❌',
        body: `ألغى العميل ${item.itemTitle || 'الطلب'}${item.cancelReason ? ` — ${item.cancelReason}` : ''}`,
        audience: item.driverId,
        kind: 'request',
        ref: item.id,
      });
    }
    saveStore(store);
    return res.json({ ok: true, request: req.params.kind === 'shipping' ? handover.ownerView(item) : item });
  });

  /** طلب أُلغي أو نُقل قبل تنفيذه: تعود عمولة القبول لمحفظة السائق مرة واحدة. */
  function returnAcceptFee(item, driverId, reason) {
    if (!control.get('wallet.refundAcceptFee')) return;
    const back = wallet.refund(wallet.lastSpend(driverId, item.id, 'rides'), reason);
    if (back) notify({ title: `عادت ${back.coins} عملة إلى رصيدك`, body: reason, audience: driverId, kind: 'wallet', ref: back.id });
  }

  app.get('/api/requests/mine', requireAppKey, requireUser, (req, res) => {
    const mine = (coll) => Object.values(coll).filter((r) => r.userId === req.user.userId);
    res.json({ ok: true, purchase: mine(store.purchaseRequests), shipping: mine(store.shippingRequests).map(handover.ownerView) });
  });

  app.get('/api/wallet', requireAppKey, requireUser, (req, res) => {
    const s = wallet.statement(req.user.userId, { limit: 200 });
    // النسخ المثبتة تقرأ الحركات من الأقدم، وبالحقلين recordedAt وcoins.
    res.json({ ok: true, balance: s.balance, transactions: s.items.reverse().map(({ by, refundable, ...e }) => ({ ...e, recordedAt: e.at })) });
  });

  /** الطلب كما يراه مسؤول: بلا أكواد الاستلام والتسليم، والأرقام والمسار الحي حسب صلاحياته. */
  function adminRequestView(admin, r) {
    // الأكواد سرية بين المرسل والمستلم والسائق، ولا تظهر في لوحة الإدارة.
    const { pickupCode, deliveryCode, ...out } = r;
    out.hasCodes = Boolean(pickupCode || deliveryCode);
    out.codeSteps = { pickup: Boolean(pickupCode), delivery: Boolean(deliveryCode) };
    // من يدير الطلبات يحتاج رقم التواصل للتنسيق؛ المشاهد فقط يراه مُقنَّعاً.
    const manage = hasPerm(admin, 'requests.manage');
    if (!manage && !hasPerm(admin, 'users.location')) delete out.track;
    if (manage || hasPerm(admin, 'users.phone')) return out;
    for (const k of ['phone', 'contactPhone', 'driverPhone']) if (out[k]) out[k] = maskPhone(out[k]);
    if (out.parcel && out.parcel.recipientPhone) out.parcel = { ...out.parcel, recipientPhone: maskPhone(out.parcel.recipientPhone) };
    return out;
  }

  app.get('/api/admin/requests', requirePerm('requests.view', 'requests.manage', 'requests.price', 'requests.assign'), (req, res) => {
    const kind = str(req.query.kind, 16) || 'shipping';
    const coll = collection(kind);
    if (!coll) return res.status(400).json({ error: 'kind must be purchase, cart or shipping.', code: 'INVALID_INPUT' });
    const status = str(req.query.status, 16);
    let list = Object.values(coll).filter((r) => inScope(req.admin, r.userId));
    const cc = str(req.query.country, 2).toUpperCase();
    if (cc) list = list.filter((r) => countryOfUser(own(store.users, r.userId)) === cc);
    const service = str(req.query.service, 16);
    if (service && kind === 'shipping') list = list.filter((r) => serviceOf(r) === service);
    if (status === 'late') list = list.filter((r) => r.late);
    else if (status) list = list.filter((r) => r.status === status);
    list.sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)));
    const shown = list.slice(0, 500).map((r) => adminRequestView(req.admin, r));
    res.json({ ok: true, total: list.length, requests: shown });
  });

  // نصوص إشعارات حالة الطلب
  const STATUS_TEXT = {
    accepted: 'قُبل طلب الشراء',
    rejected: 'رُفض طلب الشراء',
    assigned: 'تم تعيين سائق لطلب الشحن',
    onTheWay: 'السائق في الطريق إليك',
    delivered: 'تم توصيل الشحنة',
    cancelled: 'أُلغي الطلب',
  };

  app.patch('/api/admin/requests/:kind/:id', requirePerm('requests.manage', 'requests.price', 'requests.assign'), (req, res) => {
    const kind = req.params.kind;
    const coll = collection(kind);
    const item = coll && own(coll, str(req.params.id, 64));
    if (!item) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const body = req.body || {};
    const allowed = kind === 'purchase' ? PURCHASE_STATUSES : kind === 'cart' ? cart.STATUSES : SHIPPING_STATUSES;
    const before = item.status;
    if (body.status !== undefined && !allowed.includes(body.status)) {
      return res.status(400).json({ error: 'Invalid status.', code: 'INVALID_INPUT' });
    }
    if (body.finalCost !== undefined && body.finalCost !== null && (typeof body.finalCost === 'boolean' || body.finalCost === '' || num(body.finalCost, 0, 1e7) === null)) {
      return res.status(400).json({ error: 'Invalid final cost.', code: 'INVALID_INPUT' });
    }
    const costChanged = kind === 'shipping' && body.finalCost !== undefined && (body.finalCost === null ? null : Number(body.finalCost)) !== (item.finalCost ?? null);
    if (costChanged && !hasPerm(req.admin, 'requests.price')) return forbidden(res, 'لا تملك صلاحية تحديد التكلفة.');
    const noteOrStatus = (body.status !== undefined && body.status !== before) || (body.adminNote !== undefined && str(body.adminNote, 300) !== (item.adminNote || ''));
    if (noteOrStatus && !hasPerm(req.admin, 'requests.manage')) return forbidden(res, 'لا تملك صلاحية تغيير حالة الطلب أو ملاحظته.');
    // صفحة الطلب ترسل بيانات السائق كما هي، فلا يُرفض إلا تغييرها فعلاً.
    const driverKeys = ['driverId', 'driverName', 'driverPhone'].filter((k) => body[k] !== undefined && String(body[k] ?? '') !== String(item[k] ?? ''));
    if (kind === 'shipping' && driverKeys.length && !hasPerm(req.admin, 'requests.assign')) return forbidden(res, 'لا تملك صلاحية تعيين السائقين.');
    // تعيين سائق معتمد: يربط الطلب بحسابه فتُسجَّل عليه العمولة عند التوصيل.
    let driver;
    if (kind === 'shipping' && body.driverId !== undefined && body.driverId !== (item.driverId || null)) {
      if (['delivered', 'cancelled'].includes(before)) {
        return res.status(409).json({ error: 'انتهى هذا الطلب ولا يمكن تغيير سائقه.', code: 'CONFLICT' });
      }
      if (body.driverId === null || body.driverId === '') {
        if (before === 'onTheWay') {
          return res.status(409).json({ error: 'السائق استلم الشحنة وهو في الطريق، فلا يمكن إزالته. عيّن سائقاً آخر أو ألغِ الطلب.', code: 'CONFLICT' });
        }
        driver = null;
      } else {
        driver = own(store.partners, str(body.driverId, 64));
        const u = driver && store.users[driver.userId];
        if (!driver || driver.type !== 'driver' || driver.status !== 'approved' || !u || u.banned) {
          return res.status(400).json({ error: 'اختر سائقاً معتمداً.', code: 'INVALID_DRIVER' });
        }
        if (driver.userId === item.userId) return res.status(400).json({ error: 'صاحب الطلب لا يكون سائقه.', code: 'INVALID_DRIVER' });
      }
    }
    const oldDriver = item.driverId;
    if (body.status !== undefined) item.status = body.status;
    if (kind === 'shipping' && oldDriver && ['assigned', 'onTheWay'].includes(before)) {
      if (item.status === 'cancelled') returnAcceptFee(item, oldDriver, 'إعادة عمولة القبول بعد إلغاء الطلب');
      else if (driver !== undefined && item.status !== 'delivered') returnAcceptFee(item, oldDriver, 'إعادة عمولة القبول بعد نقل الطلب');
    }
    if (driver !== undefined) {
      const u = driver ? store.users[driver.userId] : {};
      item.driverId = driver ? driver.userId : null;
      item.driverName = driver ? driver.businessName || u.name || 'سائق' : '';
      item.driverPhone = driver ? u.phone || '' : '';
      item.pendingOffer = null;
      if (driver) {
        item.assignedAt = new Date().toISOString();
        if (item.status === 'pending') item.status = 'assigned';
        notify({ title: 'عُيّن لك طلب من الإدارة 🚚', body: item.itemTitle || 'طلب شحن', audience: driver.userId, kind: 'job', ref: item.id });
      } else if (before === 'assigned' && body.status === undefined) {
        // بلا سائق ولا حالة مرسلة: يعود الطلب متاحاً للسائقين.
        item.status = 'pending';
        item.assignedAt = null;
      }
    }
    if (kind === 'shipping') {
      // السائق المعيّن بحسابه اسمه ورقمه من حسابه، لا من نص الطلب.
      const linked = Boolean(body.driverId && item.driverId === body.driverId);
      if (body.driverName !== undefined && !linked) item.driverName = str(body.driverName, 80);
      if (body.driverPhone !== undefined && !linked) item.driverPhone = str(body.driverPhone, 32);
      if (body.finalCost !== undefined) {
        item.finalCost = body.finalCost === null ? null : num(body.finalCost, 0, 1e7);
      }
      // عند التوصيل تُسجَّل عمولة التطبيق على السائق (الدفع كاش بين العميل والسائق).
      if (item.status === 'delivered' && before !== 'delivered') {
        item.deliveredAt = item.deliveredAt || new Date().toISOString();
        const p = item.driverId && !item.commissionRecorded ? (store.partners || {})[item.driverId] : null;
        if (p) p.completedJobs = (p.completedJobs || 0) + 1;
        recordCommission(store, item);
      }
    }
    if (body.adminNote !== undefined) item.adminNote = str(body.adminNote, 300);
    item.updatedAt = new Date().toISOString();
    if (kind === 'cart' && item.status !== before) {
      item.reason = '';
      cart.announce(item);
      cart.closeCourier(item);
    } else if (item.status !== before && STATUS_TEXT[item.status]) {
      const title = item.listingTitle || item.itemTitle || '';
      notify({
        title: STATUS_TEXT[item.status],
        body: [title, item.driverName && control.translate(`السائق: ${item.driverName} ${item.driverPhone || ''}`.trim()), item.adminNote].filter(Boolean).join(' • '),
        audience: item.userId,
        kind,
        ref: item.id,
        by: req.admin.username,
      });
    }
    if (kind === 'shipping' && (item.status !== before || driver)) {
      handover.announce(item);
      cart.followCourier(item);
    }
    audit(req, `request.${kind}.update`, { id: item.id, status: item.status, driverId: item.driverId || undefined });
    saveStore(store);
    return res.json({ ok: true, request: adminRequestView(req.admin, item) });
  });

  // سجل العمليات: تصفية بالفئة والمسؤول والتاريخ والبحث، مع صفحات (الأحدث أولاً).
  const AUDIT_CATEGORIES = {
    users: ['user', 'users', 'ban', 'kyc', 'name', 'moderator', 'partner', 'badge'],
    market: ['listing', 'comment', 'job', 'cv', 'report'],
    money: ['grant', 'coins', 'payment', 'paypal', 'cosmetic', 'ids', 'package', 'pricing', 'rides'],
    content: ['appearance', 'content', 'ui', 'geo', 'messages', 'library', 'storage', 'branding'],
    app: ['app-config', 'config', 'control', 'versions', 'maps', 'ambience', 'appPermissions', 'versions', 'popup', 'notification', 'integrations'],
    security: ['admin', 'admins', 'roles', 'staff', 'keys', 'reauth', 'login', 'password'],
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
    // سجل الدولة: ما نُفذ داخل بيئتها، وما خص أحد مستخدميها.
    const mine = scopeOf(req.admin);
    const ofMine = (e) => {
      const d = e.details || {};
      return mine.has(String(e.country || d.country || '')) || (d.userId && inScope(req.admin, String(d.userId)));
    };
    const all = store.auditLog.filter((e) => !mine || ofMine(e)).reverse();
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
  /** أول دخول: هدية الترحيب ورسالة دولته إن كتبتها الإدارة. */
  function welcomeBonus(userId) {
    const cc = (own(store.users, userId) || {}).country || 'SA';
    const r = countries.rule(cc);
    if (r.welcomeTitle) notify({ title: r.welcomeTitle, body: r.welcomeBody || '', audience: userId, kind: 'admin', raw: 'all' });
    const coins = Number(control.inCountry(cc, () => settingsOf(store, 'appConfig')).welcomeBonusCoins) || 0;
    if (coins <= 0 || store.grants.some((g) => g.userId === userId && g.type === 'WELCOME')) return;
    wallet.add({
      key: `welcome:${userId}`,
      type: 'WELCOME',
      source: 'system',
      userId,
      coins,
      reason: 'هدية الترحيب',
    });
  }

  /// مسؤول صالح يملك صلاحية معينة (لعرض مرفقات التوثيق الخاصة).
  function adminWithPerm(req, perm) {
    const admin = resolveAdmin(req);
    const env = admin && envOf(req, admin);
    if (!admin || env === false) return null;
    const here = env ? { ...admin, env, envPath: true } : admin;
    if (hasPerm(here, perm)) return here;
    return env && !scopeOf(admin) && hasPerm(admin, perm) ? admin : null;
  }

  /** صاحب المتجر الذي تعمل شاشة الطلبات باسمه، لتقرأ إعدادات دولته. */
  const screenOwner = (req) => {
    const t = verifyToken(bearer(req));
    const s = t && t.role === 'screen' ? own(store.orderScreens || {}, String(t.screen)) : null;
    return s ? own(store.users, s.ownerId) || null : null;
  };

  /** صلاحيات المشرف الفعلية (بعد ترقية الصلاحيات القديمة) ليُخفي التطبيق ما ليس من صلاحياته. */
  const moderatorPermissions = (user) => {
    const m = moderatorOf(user);
    return m ? splitPerms(m, m.permissions).permissions : [];
  };

  return { grantBlocked, tests, systemInfo, accounts, alertsFor, digitsOf, addPaymentReview, moderatorOf, mustChangePassword, PASSWORD_CHANGE_REQUIRED, requirePerm, requireUser, optionalUser, audit, notify, wallet, ledgerFor, spend, welcomeBonus, adminWithPerm, resolveAdmin, hasPerm, moderatorPermissions, requireReauth, reauthOk, canManage, guard, actorCan, setBanned, endSessions, forbidden, scopeOf, inScope, countries, sessionUser, screenOwner, phoneMatches, adminRequestView, handover, push, sounds, business, cart, supportCats };
}

module.exports = {
  events,
  maskPhone,
  phoneFor,
  liveSection,
  PERMISSION_GROUPS,
  SENSITIVE_PERMISSIONS,
  effectivePermissions,
  STAFF_PORTAL_BLOCKED,
  registerAdminAndRequestRoutes,
  publicUserRecord,
  adminUserRecord,
  MODERATOR_PERMS,
  PERMS_VERSION,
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
