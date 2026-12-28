import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'brand.dart';

/// كل الصلاحيات المعروفة مع أسمائها العربية (احتياطية؛ تُحدَّث من السيرفر عند الدخول).
const Map<String, String> kPermissionLabels = {
  'dashboard.view': 'عرض لوحة الإحصائيات',
  'stats.view': 'إحصائيات التثبيت والفتح والمتصلين',
  'users.view': 'عرض المستخدمين',
  'users.edit': 'تعديل بيانات المستخدمين: الاسم والدولة والجنس والنبذة والصور',
  'users.photos': 'تغيير صور المستخدم: الشخصية والغلاف',
  'users.bio': 'تعديل نبذة المستخدم وتفاصيل ملفه',
  'users.privacy': 'تعديل خصوصية ملف المستخدم وظهوره متصلاً',
  'users.phone': 'رؤية أرقام جوالات المستخدمين كاملة',
  'users.phoneEdit': 'تغيير رقم جوال المستخدم (حساس)',
  'users.password': 'توليد كلمة مرور جديدة لأي مستخدم (حساس)',
  'users.ban': 'حظر وفك حظر المستخدمين',
  'users.unban': 'فك حظر المستخدمين',
  'users.restrict': 'تقييد مستخدم عن إجراءات محددة لمدة دون حظر حسابه',
  'users.sessions': 'إنهاء جلسات المستخدمين',
  'users.names': 'اعتماد أو رفض طلبات تغيير الأسماء',
  'users.dossier': 'الملف الكامل للمستخدم: طلباته ومدفوعاته ودردشاته حسب صلاحياتها',
  'kyc.view': 'عرض طلبات توثيق الهوية فقط (بدون صور الهوية)',
  'kyc.documents': 'رؤية صور الهوية وفيديو التحقق (حساس)',
  'kyc.review': 'مراجعة توثيق الهوية',
  'kyc.revoke': 'سحب توثيق حساب موثق (حساس)',
  'partners.view': 'عرض حسابات الأعمال فقط (بدون المستندات)',
  'partners.documents': 'رؤية مستندات حسابات الأعمال (حساس)',
  'partners.manage': 'مراجعة حسابات الأعمال ومستنداتها وقبولها أو رفضها',
  'users.create': 'إضافة مستخدمين جدد برقم الجوال وكلمة مرور مؤقتة (حساس)',
  'partners.create': 'إنشاء حسابات أعمال جاهزة بكلمة مرور (حساس)',
  'partners.suspend': 'إيقاف حسابات الأعمال وإعادة تفعيلها',
  'badges.manage': 'الشارات والمستويات والأوسمة',
  'badges.delete': 'حذف الشارات نهائياً من كل حامليها',
  'badges.grant': 'منح وسحب الشارات للمستخدمين',
  'listings.view': 'عرض الإعلانات والمزادات فقط',
  'listings.manage': 'إخفاء الإعلانات وإظهارها وملاحظات الإدارة',
  'listings.restore': 'إظهار الإعلانات المخفية من جديد',
  'listings.notes': 'ملاحظات الإدارة على الإعلانات',
  'listings.feature': 'تمييز الإعلانات مجاناً',
  'listings.edit': 'تعديل أي إعلان وتحويله لمزاد أو إلغاء مزاده',
  'listings.price': 'تعديل أسعار إعلانات المستخدمين',
  'listings.delete': 'حذف الإعلانات نهائياً (حساس)',
  'auctions.bidders': 'رؤية المزايدين وأسمائهم ولو أخفاها صاحب المزاد',
  'auctions.cancel': 'إلغاء مزاد أي مستخدم قبل المزايدة',
  'auctions.tune': 'إعدادات المزادات: الأسماء والمطرقة والمدد',
  'comments.moderate': 'مراجعة التعليقات وإخفاؤها',
  'comments.restore': 'إظهار التعليقات المخفية من جديد',
  'comments.delete': 'حذف التعليقات وردودها نهائياً',
  'jobs.manage': 'إدارة قسم الوظائف (إخفاء وإظهار)',
  'jobs.restore': 'إظهار الوظائف المخفية من جديد',
  'jobs.feature': 'تمييز الوظائف مجاناً',
  'jobs.delete': 'حذف الوظائف نهائياً (حساس)',
  'cvs.view': 'عرض السير الذاتية وملفاتها',
  'cvs.manage': 'إخفاء السير الذاتية المخالفة عن أصحاب العمل',
  'categories.edit': 'الأقسام الرئيسية والفرعية: إضافتها وترتيبها وإخفاؤها',
  'fields.edit': 'خانات نموذج إضافة الإعلان',
  'requests.view': 'عرض طلبات الشراء والشحن',
  'requests.manage': 'إدارة حالات الطلبات وتكلفتها',
  'requests.price': 'تحديد التكلفة النهائية لطلبات الشحن',
  'requests.assign': 'تعيين السائقين للطلبات وتغييرهم',
  'users.location': 'المواقع المباشرة للمستخدمين والسائقين',
  'ridePricing.edit': 'تسعير المشاوير والعمولة (حساس)',
  'dues.settle': 'تسجيل سداد مستحقات السائقين (حساس)',
  'support.view': 'عرض دردشات الدعم الفني فقط بدون رد',
  'support.chat': 'الرد على دردشات الدعم الفني',
  'support.close': 'إغلاق محادثات الدعم الفني',
  'reports.view': 'عرض البلاغات والشكاوى فقط',
  'reports.manage': 'مراجعة البلاغات والشكاوى',
  'chats.monitor': 'مراقبة دردشات المستخدمين (بدون علم الأطراف)',
  'payments.view': 'عرض المدفوعات',
  'payments.resolve': 'مراجعة المدفوعات وطلبات الشحن بالتحويل (حساس)',
  'support.topup': 'شحن العملات من محادثة الدعم بعد استلام المبلغ (حساس)',
  'payments.methods': 'طرق الدفع وأرقام حسابات التحويل لكل دولة (حساس)',
  'pricing.edit': 'أسعار الخدمات والرسوم (حساس)',
  'packages.edit': 'باقات شحن العملات وأسعارها (حساس)',
  'coins.grant': 'منح وخصم العملات',
  'coins.deduct': 'خصم العملات من المستخدمين',
  'store.manage': 'متجر تزيين البروفايل وأسعاره',
  'store.delete': 'إيقاف قطع متجر الزينة',
  'ids.manage': 'الأرقام المميزة (ID) وأسعارها',
  'ids.grant': 'منح وسحب الأرقام المميزة (حساس)',
  'notifications.send': 'إرسال الإشعارات',
  'notifications.broadcast': 'إرسال إشعار لكل المستخدمين (حساس)',
  'push.manage': 'تنبيهات شاشة الجوال: صوت كل نوع ولونه وصورته وتجربته',
  'push.test': 'إرسال إشعار تجريبي لجوال مستخدم',
  'sounds.manage': 'الصوتيات: رفع النغمات وأصوات التطبيق',
  'sounds.tones': 'رفع النغمات وتسميتها وحذفها',
  'popups.manage': 'الإشعارات المنبثقة: إنشاؤها وشكلها ونغمتها وجمهورها',
  'popups.delete': 'حذف الإشعارات المنبثقة',
  'messages.edit': 'رسائل التطبيق القصيرة: نصوصها وإيقافها وطريقة ظهورها',
  'features.toggle': 'تشغيل وإيقاف خصائص التطبيق',
  'actions.listings': 'إجراءات الإعلانات: من ينشر ويعدّل ويحذف ويرفع ويميّز ويشتري',
  'actions.social': 'إجراءات التواصل: من يتابع ويرسل الوسائط ويعدّل تعليقه ويحذفه',
  'actions.account': 'إجراءات الحساب: من يغيّر اسمه وصورته ورقمه ونبذته',
  'actions.service': 'إجراءات الخدمة: من يقيّم المشوار ويراسل الدعم',
  'actions.jobs': 'إجراءات الوظائف: من ينشر ويتقدم ويضيف سيرته ويدعو المرشحين',
  'settings.edit': 'إعدادات التطبيق والأسعار والباقات',
  'app.critical': 'الإعدادات الحرجة: الصيانة والدفع والدخول والتوثيق (حساس)',
  'limits.manage': 'حدود الاستخدام وسرعة التحديث',
  'privacy.tune': 'افتراضات خصوصية الملفات وعلامات القراءة',
  'options.edit': 'قوائم الاختيارات: أسباب البلاغ وحالات السلعة وغيرها',
  'control.history': 'عرض سجل تغييرات الإعدادات',
  'control.rollback': 'التراجع عن تغييرات الإعدادات واستعادة القيم السابقة (حساس)',
  'control.schedule': 'جدولة تغييرات الإعدادات',
  'control.export': 'تصدير نسخة من الإعدادات',
  'control.transfer': 'تصدير واستيراد الإعدادات (حساس)',
  'maps.manage': 'إعدادات الخرائط ومزوّدها',
  'appPermissions.manage': 'أذونات الجهاز: متى وكيف يطلبها التطبيق',
  'ambience.manage': 'الخلفيات الحية: الموسيقى والفيديو والتأثيرات',
  'branding.manage': 'هوية التطبيق: الاسم والأيقونة',
  'versions.manage': 'الإصدارات وبيانات التحديث (حساس)',
  'updates.auto': 'التحديث التلقائي وطريقة إلزامه (حساس)',
  'versions.build': 'بناء إصدار جديد من التطبيقين ونشره (حساس)',
  'appearance.edit': 'المظهر: الثيم والخلفية والشفافية',
  'themes.manage': 'مكتبة الثيمات: إنشاؤها وتعديلها وجدولتها واختيار الافتراضي',
  'themes.default': 'اختيار الثيم الافتراضي للتطبيق',
  'themes.delete': 'حذف الثيمات المضافة',
  'layout.edit': 'ترتيب وإظهار أقسام وعناصر التطبيق',
  'tiles.edit': 'المربعات المضافة ووجهاتها',
  'ads.boards': 'لوحات الإعلانات ومعالم الدول',
  'content.edit': 'المحتوى: البنرات ومعلومات الدعم والروابط',
  'texts.edit': 'النصوص وإظهار وإخفاء عناصر التطبيق',
  'geo.edit': 'تعديل المناطق والمدن والأحياء',
  'storage.view': 'المخازن: عرض الصور والملفات',
  'storage.manage': 'المخازن: رفع الملفات وتعديل بياناتها',
  'storage.delete': 'المخازن: حذف الملفات نهائياً (حساس)',
  'storage.backup': 'النسخ الاحتياطي ونقل الملفات للسحابة (حساس)',
  'adminApp.devices': 'أجهزة الإدارة: اعتمادها وحظرها (حساس)',
  'adminApp.security': 'قيود دخول تطبيق الإدارة: الأجهزة والشبكات والساعات (حساس)',
  'adminApp.identity': 'اسم تطبيق الإدارة وشعاره وألوانه',
  'adminApp.updates': 'تثبيت تطبيق الإدارة وتحديثه: الرابط والرسالة والإلزام (حساس)',
  'monitor.security': 'المراقبة: محاولات الاختراق والدخول الخاطئ (حساس)',
  'monitor.block': 'المراقبة: حظر الشبكات المشبوهة ورفع حظرها (حساس)',
  'monitor.abuse': 'المراقبة: السب والإساءة وما كُتب فيها (حساس)',
  'words.manage': 'الكلمات المحظورة وما يحدث لمن يكتبها',
  'monitor.performance': 'المراقبة: سرعة الخادم والذاكرة والحفظ والخدمات',
  'monitor.cache': 'المراقبة: تحديث النسخ المخزنة مؤقتاً',
  'monitor.errors': 'المراقبة: أخطاء الخادم والتطبيق ومسحها',
  'monitor.tune': 'المراقبة: الحدود والتنبيهات والحظر التلقائي (حساس)',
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
  'admins.manage': 'إدارة حسابات المسؤولين وصلاحياتهم',
  'moderators.manage': 'ترقية المستخدمين لمشرفين وتعديل صلاحياتهم (حساس)',
  'security.tune': 'ضبط الأمان: رموز التحقق ومدة الجلسات (حساس)',
  'keys.view': 'المفاتيح والربط: عرض الحالة فقط (بدون القيم)',
  'keys.manage': 'المفاتيح والربط: إضافة وتعديل وحذف المفاتيح (حساس)',
  'audit.view': 'عرض سجل العمليات',
  'coins.refund': 'إعادة عملات عملية خصم محددة إلى صاحبها (حساس)',
  'database.view': 'قاعدة البيانات: بنية الجداول والروابط وحالة المطابقة',
  'database.browse': 'قاعدة البيانات: تصفح السجلات، حسب صلاحية كل قسم (حساس)',
  'database.check': 'قاعدة البيانات: فحص الترابط والأرصدة وإعادة المطابقة',
  'database.design': 'قاعدة البيانات: إضافة الروابط والجداول الخاصة وخاناتها (حساس)',
  'database.records': 'قاعدة البيانات: سجلات الجداول الخاصة',
  'database.tune': 'قاعدة البيانات: مدد المطابقة والحفظ',
  'database.mirror': 'قاعدة البيانات: النسخ إلى قاعدة ثانية (حساس)',
};

/// مجموعات الصلاحيات بنفس ترتيب أقسام الإدارة، وكل صلاحية في مجموعة واحدة.
const Map<String, List<String>> kPermissionGroups = {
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

/// أي واحدة منها تفتح الاستوديو، ويعرض ما تسمح به.
const List<String> kStudioPermissions = ['appearance.edit', 'appearance.fonts', 'appearance.icons', 'appearance.buttons', 'appearance.home', 'appearance.listings', 'appearance.profile', 'appearance.chats', 'appearance.pages', 'appearance.login'];
/// من يملك أي عملية على المستخدمين يفتح قائمتهم (تطابق USER_LIST_PERMS في الخادم).
const List<String> kUserPagePermissions = [
  'users.view', 'users.create', 'users.edit', 'users.photos', 'users.bio', 'users.privacy', 'users.phone', 'users.phoneEdit', 'users.password', //
  'users.ban', 'users.unban', 'users.restrict', 'users.sessions', 'users.dossier', 'moderators.manage',
];
const List<String> kActionPermissions = ['actions.listings', 'actions.social', 'actions.account', 'actions.jobs', 'actions.service'];
const List<String> kCountryPermissions = ['countries.visibility', 'countries.block', 'countries.sections', 'countries.messages', 'countries.design'];

const Set<String> kSensitivePermissions = {
  'coins.refund', 'payments.methods', 'support.topup', 'database.browse', 'database.design', 'database.mirror', 'countries.block', 'adminApp.updates', 'monitor.security', 'monitor.block', 'monitor.abuse', 'monitor.tune',
  'admins.manage', 'keys.manage', 'keys.view', 'users.create', 'users.phoneEdit', 'users.phone', 'chats.monitor', 'coins.grant', 'coins.deduct', 'versions.manage', 'storage.manage', 'users.ban', 'pricing.edit', 'ridePricing.edit', 'app.critical', 'control.transfer', 'security.tune', 'dues.settle', 'ids.grant', 'notifications.broadcast', 'cvs.view', 'users.sessions', 'users.password', 'partners.create', 'users.dossier', 'listings.delete', 'jobs.delete', 'payments.resolve', 'packages.edit', 'control.rollback', 'versions.build', 'storage.delete', 'storage.backup', 'moderators.manage', 'kyc.documents', 'kyc.revoke', 'partners.documents', 'updates.auto', 'adminApp.security', 'adminApp.devices', //
};

/// الكتالوج الحالي من السيرفر (أو الاحتياطي أعلاه).
class PermissionCatalog {
  static Map<String, String> labels = Map.of(kPermissionLabels);
  static Map<String, List<String>> groups = {for (final e in kPermissionGroups.entries) e.key: List.of(e.value)};
  static Set<String> sensitive = Set.of(kSensitivePermissions);

  /// ما يعمل داخل بيئة دولة (من الخادم): على عناصر الدولة، وعلى إعداداتها.
  static Set<String> scoped = const {};
  static Set<String> env = const {};

  static void apply(Map<String, dynamic> data) {
    final cat = data['permissionCatalog'];
    if (cat is Map && cat.isNotEmpty) labels = {for (final e in cat.entries) '${e.key}': '${e.value}'};
    final gr = data['permissionGroups'];
    if (gr is Map && gr.isNotEmpty) {
      groups = {for (final e in gr.entries) '${e.key}': [for (final x in (e.value as List? ?? const [])) '$x']};
    }
    final sen = data['sensitivePermissions'];
    if (sen is List) sensitive = {for (final x in sen) '$x'};
    final by = data['countryPermissions'];
    if (by is Map) {
      scoped = {for (final x in by['always'] as List? ?? const []) '$x'};
      env = {for (final x in by['env'] as List? ?? const []) '$x'};
    }
  }
}

class AdminProfile {
  final String username;
  final String name;
  final String avatarUrl;
  final String role;
  final String roleLabel;
  final List<String> permissions;
  /// صلاحيات تعمل داخل بيئة إحدى دوله فقط.
  final List<String> envPermissions;

  /// الدول المحصور بها، وفارغة لمن يعمل على كل الدول.
  final List<String> countries;
  /// مشرف من تطبيق المستخدمين (يعدّل صورته فقط، واسمه من ملفه الشخصي).
  final bool staffUserProfile;

  const AdminProfile({
    required this.username,
    this.name = '',
    this.avatarUrl = '',
    required this.role,
    required this.roleLabel,
    required this.permissions,
    this.envPermissions = const [],
    this.countries = const [],
    this.staffUserProfile = false,
  });

  bool get isOwner => role == 'owner';
  String get displayName => name.isNotEmpty ? name : username;

  factory AdminProfile.fromJson(Map<String, dynamic> j) => AdminProfile(
        username: j['username']?.toString() ?? '',
        name: j['name']?.toString() ?? '',
        avatarUrl: j['avatarUrl']?.toString() ?? '',
        role: j['role']?.toString() ?? 'custom',
        roleLabel: j['roleLabel']?.toString() ?? '',
        permissions: (j['permissions'] as List? ?? const [])
            .map((e) => e.toString())
            .toList(),
        envPermissions: [for (final x in j['envPermissions'] as List? ?? const []) '$x'],
        countries: [for (final x in (j['limits'] is Map ? (j['limits'] as Map)['countries'] : null) as List? ?? const []) '$x'],
        staffUserProfile: j['staffUserProfile'] == true,
      );

  Map<String, dynamic> toJson() => {
        'username': username,
        'name': name,
        'avatarUrl': avatarUrl,
        'role': role,
        'roleLabel': roleLabel,
        'permissions': permissions,
        'envPermissions': envPermissions,
        'limits': {'countries': countries},
        'staffUserProfile': staffUserProfile,
      };
}

/// جلسة المسؤول: رابط السيرفر، رمز الدخول، والصلاحيات.
class AdminSession extends ChangeNotifier {
  String get _kUrl => '${_prefix}admin_base_url';
  String get _kToken => '${_prefix}admin_token';
  String get _kProfile => '${_prefix}admin_profile';
  String get _kExpires => '${_prefix}admin_expires';
  String get _kCountry => '${_prefix}admin_country';
  String get _prefix => staffPortal ? 'staff_' : '';

  /// بوابة المشرفين داخل تطبيق المستخدمين: صلاحيات الإشراف فقط.
  final bool staffPortal;

  final AdminApi api;
  AdminProfile? profile;
  DateTime? expiresAt;
  SharedPreferences? _prefs;

  /// الرابط المضمّن وقت البناء (للاستعادة من صفحة «الاتصال بالسيرفر»).
  final String defaultBaseUrl;

  AdminSession({this.defaultBaseUrl = '', this.staffPortal = false})
      : api = AdminApi(baseUrl: defaultBaseUrl);

  bool get isLoggedIn =>
      profile != null &&
      (api.token ?? '').isNotEmpty &&
      (expiresAt == null || DateTime.now().isBefore(expiresAt!));

  bool can(String permission) {
    final p = profile;
    if (p == null) return false;
    // من يدير كل الدول تبقى له كل صلاحياته داخل أي دولة.
    if (country.isNotEmpty && scoped && !PermissionCatalog.scoped.contains(permission) && !PermissionCatalog.env.contains(permission)) return false;
    return p.isOwner || p.permissions.contains(permission) || (country.isNotEmpty && p.envPermissions.contains(permission));
  }

  // ───── بيئة الدولة ─────
  String get country => api.country;
  String countryName = '';

  /// محصور بدول محددة.
  bool get scoped => profile?.countries.isNotEmpty ?? false;
  bool get canSwitchCountry => profile != null && !staffPortal && profile!.countries.length != 1;

  /// له ما يعدّله من إعدادات دولة.
  bool get hasEnvironment => !staffPortal && ((profile?.isOwner ?? false) || (profile?.envPermissions.isNotEmpty ?? false));

  Future<void> setCountry(String iso, String name) async {
    api.country = iso;
    countryName = name;
    await _prefs?.setStringList(_kCountry, [iso, name]);
    notifyListeners();
  }

  /// يضبط البيئة على نطاق الحساب: دولة واحدة تُختار وحدها، ودولة خرجت من نطاقه تُترك.
  Future<void> _fitCountry() async {
    final mine = profile?.countries ?? const <String>[];
    if (staffPortal) {
      api.country = '';
      return;
    }
    if (mine.length == 1) {
      if (country == mine.first && countryName.isNotEmpty) return;
      api.country = mine.first;
      countryName = mine.first;
      try {
        final list = (await api.get('/api/admin/countries/list'))['countries'] as List? ?? const [];
        countryName = '${(list.firstOrNull as Map?)?['name'] ?? mine.first}';
      } catch (_) {
        // يبقى الرمز حتى يعود الاتصال.
      }
    } else if (country.isNotEmpty && mine.isNotEmpty && !mine.contains(country)) {
      api.country = '';
      countryName = '';
    } else {
      return;
    }
    await _prefs?.setStringList(_kCountry, [country, countryName]);
  }

  /// يملك واحدة على الأقل من الصلاحيات.
  bool canAny(Iterable<String> permissions) => permissions.any(can);

  Future<void> restore() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (_) {
      return;
    }
    final prefs = _prefs!;
    final url = prefs.getString(_kUrl);
    // في المتصفح السيرفر هو موقع الصفحة دائماً.
    if (!kIsWeb && url != null && url.isNotEmpty) api.baseUrl = url;
    api.token = prefs.getString(_kToken);
    expiresAt = DateTime.tryParse(prefs.getString(_kExpires) ?? '');
    final raw = prefs.getString(_kProfile);
    if (raw != null) {
      try {
        profile = AdminProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        profile = null;
      }
    }
    final env = prefs.getStringList(_kCountry) ?? const [];
    if (!staffPortal && env.length == 2) {
      api.country = env.first;
      countryName = env.last;
    }
    if (!isLoggedIn) await _clearToken();
    notifyListeners();
  }

  Future<void> login({
    required String baseUrl,
    required String username,
    required String password,
  }) async {
    api.baseUrl = AdminApi.normalizeBaseUrl(baseUrl);
    api.token = null;
    final data = await api.post('/api/admin/login', {
      'username': username.trim(),
      'password': password,
      if (staffPortal) 'portal': 'staff' else ...await _device(),
    });
    await _applyLogin(data);
  }

  /// هل السيرفر بلا مسؤولين (أول تشغيل)؟ يعيد اسم المستخدم المقترح أو null.
  Future<String?> checkSetup(String baseUrl) async {
    api.baseUrl = AdminApi.normalizeBaseUrl(baseUrl);
    final data = await api.get('/api/admin/setup-status');
    return data['needsSetup'] == true ? (data['suggestedUsername']?.toString() ?? 'ADMIN') : null;
  }

  /// إنشاء حساب المالك الأول من داخل التطبيق (يعمل مرة واحدة فقط).
  Future<void> setupOwner({
    required String baseUrl,
    required String username,
    required String password,
  }) async {
    api.baseUrl = AdminApi.normalizeBaseUrl(baseUrl);
    api.token = null;
    final data = await api.post('/api/admin/setup', {
      'username': username.trim(),
      'password': password,
      ...await _device(),
    });
    await _applyLogin(data);
  }

  /// معرّف عشوائي لهذا التثبيت، ليعرف المالك أجهزة الإدارة ويعتمدها أو يحظرها.
  Future<Map<String, String>> _device() async {
    try {
      final p = _prefs ??= await SharedPreferences.getInstance();
      var id = p.getString('admin_device_id') ?? '';
      if (id.isEmpty) {
        final r = Random.secure();
        id = List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
        await p.setString('admin_device_id', id);
      }
      final kind = switch (defaultTargetPlatform) {
        TargetPlatform.android => 'أندرويد',
        TargetPlatform.iOS => 'آيفون',
        TargetPlatform.windows => 'ويندوز',
        TargetPlatform.macOS => 'ماك',
        _ => 'لينكس',
      };
      return {'deviceId': id, 'deviceName': kIsWeb ? 'متصفح على $kind' : 'تطبيق $kind'};
    } catch (_) {
      return const {};
    }
  }

  Future<void> _applyLogin(Map<String, dynamic> data) async {
    final token = data['token']?.toString() ?? '';
    final admin = data['admin'];
    if (token.isEmpty || admin is! Map<String, dynamic>) {
      throw const AdminApiException('رد غير مكتمل من السيرفر.');
    }
    api.token = token;
    if (!staffPortal) AdminBrand.apply(data['adminApp']);
    profile = AdminProfile.fromJson(admin);
    expiresAt = DateTime.tryParse(data['expiresAt']?.toString() ?? '');
    await _fitCountry();
    await _save();
    notifyListeners();
  }

  /// تحديث الصلاحيات من السيرفر (إن غيّرها مالك آخر).
  String _catalog = '';
  Future<void> refreshProfile() async {
    final data = await guard(() => api.get('/api/admin/me'));
    PermissionCatalog.apply(data);
    if (!staffPortal) AdminBrand.apply(data['adminApp']);
    final admin = data['admin'];
    if (admin is Map<String, dynamic>) {
      final next = AdminProfile.fromJson(admin);
      final before = '${jsonEncode(profile?.toJson())}$country$countryName$_catalog';
      profile = next;
      await _fitCountry();
      _catalog = '${PermissionCatalog.env.length}/${PermissionCatalog.scoped.length}';
      if ('${jsonEncode(next.toJson())}$country$countryName$_catalog' == before) return;
      await _save();
      notifyListeners();
    }
  }

  /// تحديث الاسم الظاهر وصورة البروفايل للمسؤول.
  Future<void> updateMyProfile({String? name, String? avatarUrl}) async {
    final data = await guard(() => api.patch('/api/admin/me/profile', {
          if (name != null) 'name': name,
          if (avatarUrl != null) 'avatarUrl': avatarUrl,
        }));
    final admin = data['admin'];
    if (admin is Map<String, dynamic>) {
      final cur = profile;
      // يحافظ على الدور والصلاحيات الحالية ويحدّث الاسم والصورة فقط.
      profile = AdminProfile(
        username: admin['username']?.toString() ?? cur?.username ?? '',
        name: admin['name']?.toString() ?? cur?.name ?? '',
        avatarUrl: admin['avatarUrl']?.toString() ?? cur?.avatarUrl ?? '',
        role: cur?.role ?? 'custom',
        roleLabel: cur?.roleLabel ?? '',
        permissions: cur?.permissions ?? const [],
        staffUserProfile: admin['staffUserProfile'] == true || (cur?.staffUserProfile ?? false),
      );
      await _save();
      notifyListeners();
    }
  }

  Future<void> changePassword(String current, String next) async {
    final data = await guard(() => api.post('/api/admin/me/password', {
          'currentPassword': current,
          'newPassword': next,
        }));
    await _applyLogin(data);
  }

  /// تغيير رابط السيرفر من داخل التطبيق: الجلسة الحالية تخص السيرفر القديم، فيُطلب الدخول من جديد.
  Future<void> changeServer(String url) async {
    api.baseUrl = AdminApi.normalizeBaseUrl(url);
    await logout();
  }

  Future<void> logout() async {
    profile = null;
    expiresAt = null;
    await _clearToken();
    notifyListeners();
  }

  /// يستدعي السيرفر، ويُخرج المسؤول تلقائياً إذا انتهت الجلسة.
  /// تُضبط من التطبيق: تطلب كلمة مرور المدير وتعيدها (أو null عند الإلغاء).
  static Future<String?> Function(String? error)? reauthPrompt;

  Future<T> guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on AdminApiException catch (e) {
      if (e.isSessionExpired) await logout();
      // عملية حساسة (مفاتيح، مشرفون، صلاحيات): نطلب كلمة المرور ثم نعيد المحاولة مرة واحدة.
      if (e.code == 'REAUTH_REQUIRED' && await confirmPassword()) return call();
      rethrow;
    }
  }

  /// يطلب كلمة المرور ويحصل على تأكيد صالح لبضع دقائق.
  Future<bool> confirmPassword() async {
    final prompt = reauthPrompt;
    if (prompt == null) return false;
    String? error;
    for (var i = 0; i < 3; i++) {
      final pw = await prompt(error);
      if (pw == null || pw.isEmpty) return false;
      try {
        final d = await api.post('/api/admin/reauth', {'password': pw});
        api.reauthToken = d['reauthToken']?.toString();
        final secs = (d['expiresIn'] as num?)?.toInt() ?? 300;
        api.reauthUntil = DateTime.now().add(Duration(seconds: secs - 10));
        return true;
      } on AdminApiException catch (e) {
        if (e.code != 'WRONG_PASSWORD') rethrow;
        error = e.message;
      }
    }
    return false;
  }

  Future<void> _save() async {
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.setString(_kUrl, api.baseUrl);
    await prefs.setString(_kToken, api.token ?? '');
    await prefs.setString(_kProfile, jsonEncode(profile?.toJson()));
    await prefs.setString(_kExpires, expiresAt?.toIso8601String() ?? '');
  }

  Future<void> _clearToken() async {
    api.token = null;
    api.country = '';
    countryName = '';
    api.reauthToken = null;
    api.reauthUntil = null;
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.remove(_kToken);
    await prefs.remove(_kCountry);
    await prefs.remove(_kProfile);
    await prefs.remove(_kExpires);
    if (api.baseUrl.isNotEmpty) await prefs.setString(_kUrl, api.baseUrl);
  }
}
