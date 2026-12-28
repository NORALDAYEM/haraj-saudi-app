import 'package:flutter/material.dart';

import 'nav.dart';
import 'pages/ad_boards.dart';
import 'pages/admin_app.dart';
import 'pages/admin_updates.dart';
import 'pages/admins.dart';
import 'pages/badges.dart';
import 'pages/connection.dart';
import 'pages/countries.dart';
import 'pages/country_rules.dart';
import 'pages/commerce.dart';
import 'control_kit.dart' show kControlPermissions;
import 'pages/control.dart';
import 'pages/backups.dart';
import 'pages/control_backup.dart';
import 'pages/control_center.dart';
import 'pages/control_content.dart';
import 'pages/custom_content.dart';
import 'pages/control_history.dart';
import 'pages/control_schedule.dart';
import 'pages/dashboard.dart';
import 'pages/database.dart';
import 'pages/experience.dart';
import 'pages/ids.dart';
import 'pages/market.dart';
import 'pages/monitor.dart';
import 'pages/notifications.dart';
import 'pages/ops.dart';
import 'pages/pay_methods.dart';
import 'pages/payment_reviews.dart';
import 'pages/payments.dart';
import 'pages/popups.dart';
import 'pages/prices.dart';
import 'pages/push_settings.dart';
import 'pages/requests.dart';
import 'pages/rides.dart';
import 'pages/roles.dart';
import 'pages/settings.dart';
import 'pages/sounds.dart';
import 'pages/storage.dart';
import 'pages/studio.dart';
import 'pages/themes.dart';
import 'pages/user_actions.dart';
import 'pages/users.dart';
import 'pages/versions.dart';
import 'pages/wallet_statement.dart' show kWalletPermissions;
import 'session.dart';

/// شجرة تطبيق الإدارة: أقسام رئيسية (القائمة الجانبية) ← فرعية (شريط أعلى الصفحة) ← تحت الفرعية...
/// صلاحية كل صفحة تطابق ما يقبله مسارها في السيرفر؛ والمسارات التي تقبل أكثر من صلاحية تستخدم anyOf.
final List<AdminNode> adminTree = [
  const AdminNode('overview', 'الرئيسية', Icons.insights_rounded, color: Color(0xFF10B981), children: [
    AdminNode('dashboard', 'لوحة الإحصائيات', Icons.space_dashboard_rounded, permission: 'dashboard.view', page: _dashboard),
    AdminNode('stats', 'التثبيت والمتصلون', Icons.query_stats_rounded, permission: 'stats.view', page: _stats),
  ]),
  const AdminNode('people', 'المستخدمون والحسابات', Icons.people_alt_rounded, color: Color(0xFF3B82F6), children: [
    AdminNode('users', 'المستخدمون', Icons.groups_rounded, anyOf: kUserPagePermissions, page: _users),
    AdminNode('names', 'طلبات تغيير الأسماء', Icons.badge_rounded, permission: 'users.names', page: _names),
    AdminNode('kyc', 'توثيق الهوية', Icons.verified_user_rounded, anyOf: ['kyc.review', 'kyc.view', 'kyc.documents', 'kyc.revoke'], page: _kyc),
    AdminNode('partners', 'حسابات الأعمال والسائقون', Icons.business_center_rounded, anyOf: ['partners.manage', 'partners.view', 'partners.suspend', 'partners.create', 'partners.documents'], page: _partners),
    AdminNode('badges', 'الشارات والمستويات', Icons.military_tech_rounded, anyOf: ['badges.manage', 'badges.grant', 'badges.delete'], page: _badges),
  ]),
  const AdminNode('market', 'السوق', Icons.storefront_rounded, color: Color(0xFFF59E0B), hint: 'السوق والإعلانات', children: [
    AdminNode('listings', 'الإعلانات والمزادات', Icons.sell_rounded, anyOf: ['listings.manage', 'listings.view', 'listings.feature', 'listings.edit', 'listings.delete', 'listings.restore', 'listings.notes', 'listings.price', 'auctions.bidders', 'auctions.cancel'], page: _listings),
    AdminNode('comments', 'التعليقات', Icons.mode_comment_rounded, anyOf: ['comments.moderate', 'comments.restore', 'comments.delete'], page: _comments),
    AdminNode('jobs', 'الوظائف والسير الذاتية', Icons.work_rounded, anyOf: ['jobs.manage', 'jobs.feature', 'jobs.delete', 'jobs.restore', 'cvs.view', 'cvs.manage'], page: _jobs),
    AdminNode('mainSections', 'الأقسام الرئيسية', Icons.dashboard_customize_rounded, hint: 'حراج عقارات إيجار سيارة وظائف زر الوسط', permission: 'categories.edit', page: _mainSections),
    AdminNode('categories', 'أقسام السوق (الفرعية)', Icons.category_rounded, permission: 'categories.edit', page: _categories),
    AdminNode('listingFields', 'خانات الإعلان', Icons.dynamic_form_rounded, hint: 'إضافة خانة الموديل عدد الغرف نموذج', permission: 'fields.edit', page: _listingFields),
  ]),
  const AdminNode('rides', 'النقل والمشاوير', Icons.local_taxi_rounded, color: Color(0xFF8B5CF6), hint: 'المشاوير والطلبات التوصيل', children: [
    AdminNode('requests', 'الطلبات والشحن', Icons.local_shipping_rounded, anyOf: ['requests.view', 'requests.manage', 'requests.price', 'requests.assign'], page: _requests),
    AdminNode('live', 'المواقع المباشرة', Icons.my_location_rounded, permission: 'users.location', page: _live),
    AdminNode('trips', 'أسعار المشاوير والعمولة', Icons.route_rounded, anyOf: ['ridePricing.edit', 'settings.edit', 'requests.manage'], page: _rides),
  ]),
  const AdminNode('delivery', 'الخرائط وشاشات التوصيل', Icons.map_rounded, color: Color(0xFF0EA5E9), hint: 'أزرار الخريطة شكل التتبع رمز الاستلام التسليم إلغاء الكود', children: [
    AdminNode('mapLook', 'شكل الخرائط وأزرارها', Icons.layers_rounded, hint: 'حجم لون زر الخريطة موقعي تكبير بحث', anyOf: ['appearance.listings', 'appearance.edit'], page: _mapLook),
    AdminNode('deliveryLook', 'شكل شاشات التوصيل', Icons.delivery_dining_rounded, hint: 'التتبع طلب السيارة السائق المندوب لوحة المركبة خط المسار', anyOf: ['appearance.home', 'appearance.edit'], page: _deliveryLook),
    AdminNode('deliveryOrder', 'ترتيب الأزرار والأجزاء وإخفاؤها', Icons.reorder_rounded, hint: 'أزرار الخريطة أجزاء التتبع بطاقة الرحلة', permission: 'layout.edit', page: _deliveryOrder),
    AdminNode('deliveryCodes', 'رموز الاستلام والتسليم', Icons.pin_rounded, hint: 'تفعيل إلغاء الكود صور الطلبية محاولات', permission: 'settings.edit', page: _deliveryCodes),
    AdminNode('maps', 'الخرائط والمواقع', Icons.map_rounded, anyOf: ['maps.manage', 'settings.edit'], page: _maps),
  ]),
  const AdminNode('support', 'الدعم والبلاغات', Icons.support_agent_rounded, color: Color(0xFF06B6D4), children: [
    AdminNode('tickets', 'الدعم الفني', Icons.headset_mic_rounded, anyOf: ['support.chat', 'support.view', 'support.close', 'support.topup'], page: _support),
    AdminNode('reports', 'البلاغات والشكاوى', Icons.flag_rounded, anyOf: ['reports.manage', 'reports.view'], page: _reports),
    AdminNode('chats', 'مراقبة الدردشات', Icons.forum_rounded, permission: 'chats.monitor', page: _chats),
  ]),
  const AdminNode('monitor', 'المراقبة', Icons.monitor_heart_rounded, color: Color(0xFFF43F5E), hint: 'اختراق سب إساءة سرعة أخطاء ذاكرة', children: [
    // المعرّفان الأولان يطابقان تنبيهي /overview.
    AdminNode('monSecurity', 'محاولات الاختراق', Icons.gpp_maybe_rounded, hint: 'دخول خاطئ حظر شبكة IP هجوم', anyOf: ['monitor.security', 'monitor.block'], page: _monSecurity),
    AdminNode('monAbuse', 'السب والإساءة', Icons.sentiment_very_dissatisfied_rounded, hint: 'مخالفات ألفاظ شتم', permission: 'monitor.abuse', page: _monAbuse),
    AdminNode('monWords', 'الكلمات المحظورة', Icons.block_rounded, hint: 'منع كلمة فلتر', permission: 'words.manage', page: _monWords),
    AdminNode('monPerf', 'السرعة والكفاءة', Icons.speed_rounded, hint: 'أداء الخادم الذاكرة التخزين المؤقت كاش قاعدة البيانات خدمات', anyOf: ['monitor.performance', 'monitor.cache'], page: _monPerf),
    AdminNode('monErrors', 'الأخطاء البرمجية', Icons.bug_report_rounded, hint: 'عطل تطبيق خادم', permission: 'monitor.errors', page: _monErrors),
    AdminNode('monTune', 'ضبط المراقبة', Icons.tune_rounded, hint: 'حساسية تنبيه حظر تلقائي', permission: 'monitor.tune', page: _monTune),
  ]),
  const AdminNode('money', 'المال والمتاجر', Icons.account_balance_wallet_rounded, color: Color(0xFF22C55E), children: [
    AdminNode('payments', 'المدفوعات والعملات', Icons.payments_rounded, hint: 'محفظة كشف حساب استرداد', anyOf: [...kWalletPermissions, 'coins.deduct'], page: _payments),
    // المعرّف يطابق معرّف التنبيه في رد /overview.
    AdminNode('paymentReviews', 'مدفوعات تحتاج مراجعة', Icons.rule_rounded, anyOf: ['payments.view', 'payments.resolve'], page: _paymentReviews),
    AdminNode('topups', 'طلبات الشحن بالتحويل', Icons.account_balance_rounded, hint: 'إيصال تحويل بنكي محفظة عملات قبول', anyOf: ['payments.resolve', 'payments.view'], page: _topups),
    AdminNode('paymentMethods', 'طرق الدفع لكل دولة', Icons.credit_card_rounded, hint: 'نقد كاش تحويل بنكي محفظة باي بال إخفاء إظهار إضافة', permission: 'payments.methods', page: _payMethods),
    AdminNode('prices', 'الأسعار والباقات', Icons.price_change_rounded, children: [
      AdminNode('priceRules', 'الأسعار والرسوم', Icons.sell_rounded, permission: 'pricing.edit', page: _prices),
      AdminNode('packages', 'باقات الشحن', Icons.toll_rounded, permission: 'packages.edit', page: _packages),
    ]),
    AdminNode('dues', 'مستحقات السائقين', Icons.request_quote_rounded, anyOf: ['dues.settle', 'partners.manage', 'payments.view'], page: _dues),
    AdminNode('cosmetics', 'متجر زينة البروفايل', Icons.auto_awesome_rounded, anyOf: ['store.manage', 'store.delete'], page: _cosmetics),
    AdminNode('ids', 'الأرقام المميزة (ID)', Icons.tag_rounded, anyOf: ['ids.manage', 'ids.grant'], page: _ids),
  ]),
  const AdminNode('notify', 'التواصل', Icons.notifications_active_rounded, color: Color(0xFFEC4899), hint: 'الإشعارات والرسائل', children: [
    AdminNode('popups', 'الإشعارات المنبثقة', Icons.campaign_rounded, anyOf: ['popups.manage', 'popups.delete'], page: _popups),
    AdminNode('push', 'إرسال إشعار', Icons.notification_add_rounded, hint: 'داخلي الجرس عام أزرار صورة إعلان', permission: 'notifications.send', page: _push),
    AdminNode('sounds', 'الصوتيات والنغمات', Icons.library_music_rounded, hint: 'نغمة صوت رفع تشغيل', anyOf: ['sounds.manage', 'sounds.tones'], page: _sounds),
    AdminNode('pushSettings', 'تنبيهات شاشة الجوال', Icons.phonelink_ring_rounded, hint: 'صوت الإشعار Firebase والتطبيق مغلق', anyOf: ['push.manage', 'push.test'], page: _pushSettings),
    AdminNode('pushTexts', 'نصوص الإشعارات', Icons.edit_notifications_rounded, hint: 'صياغة التنبيهات التلقائية', permission: 'texts.edit', page: _pushTexts),
    AdminNode('messages', 'رسائل التطبيق القصيرة', Icons.chat_bubble_outline_rounded, permission: 'messages.edit', page: _messages),
  ]),
  const AdminNode('control', 'التحكم بالتطبيق', Icons.tune_rounded, color: Color(0xFFF97316), children: [
    AdminNode('controlCenter', 'مركز التحكم', Icons.dashboard_customize_rounded, anyOf: kControlPermissions, page: _controlCenter),
    AdminNode('features', 'تشغيل وإيقاف الخصائص', Icons.toggle_on_rounded, anyOf: ['features.toggle', 'settings.edit', 'app.critical'], page: _features),
    AdminNode('actions', 'من يستطيع ماذا', Icons.how_to_reg_rounded, hint: 'إيقاف إجراء الموثقون فقط نشر تعديل حذف تعليق متابعة', anyOf: kActionPermissions, page: _actions),
    AdminNode('settings', 'إعدادات التطبيق', Icons.settings_rounded, anyOf: ['settings.edit', 'limits.manage', 'app.critical'], page: _settings),
    AdminNode('permissions', 'أذونات الجهاز', Icons.admin_panel_settings_outlined, permission: 'appPermissions.manage', page: _appPerms),
    AdminNode('geo', 'الدول والمدن والأحياء', Icons.public_rounded, hint: 'إضافة دولة علم مناطق', permission: 'geo.edit', page: _geo),
    AdminNode('countryRules', 'التحكم حسب الدولة', Icons.travel_explore_rounded, hint: 'حظر دولة إعلانات الدولة ثيم نغمة رسالة', anyOf: kCountryPermissions, page: _countryRules),
    AdminNode('versions', 'التثبيت والإصدارات', Icons.system_update_rounded, children: [
      AdminNode('devices', 'الأجهزة والإصدارات', Icons.devices_rounded, anyOf: ['versions.manage', 'stats.view'], page: _versions),
      AdminNode('release', 'التحديث التلقائي ورسالته', Icons.system_update_alt_rounded, hint: 'بيانات التحديث إلزامي اختياري', anyOf: ['updates.auto', 'versions.manage'], page: _release),
      AdminNode('build', 'البناء والنشر', Icons.rocket_launch_rounded, anyOf: ['versions.build', 'versions.manage'], page: _build),
    ]),
    AdminNode('schedule', 'جدولة التغييرات', Icons.schedule_rounded, permission: 'control.schedule', page: _schedule),
    AdminNode('backup', 'نسخ الإعدادات', Icons.save_alt_rounded, anyOf: ['control.export', 'control.transfer'], page: _backup),
  ]),
  const AdminNode('design', 'المظهر والمحتوى', Icons.palette_rounded, color: Color(0xFFA855F7), hint: 'المحتوى والتصميم الألوان الثيم', children: [
    AdminNode('bars', 'الشريطان العلوي والسفلي وأيقوناتهما', Icons.space_bar_rounded, hint: 'الشريط السفلي أيقونات عائمة بلا شريط بروز شفافية زر الوسط', anyOf: ['appearance.home', 'appearance.icons', 'appearance.fonts', 'appearance.edit'], page: _bars),
    AdminNode('studio', 'استوديو التصميم', Icons.brush_rounded, anyOf: kStudioPermissions, page: _studio),
    AdminNode('themes', 'مكتبة الثيمات', Icons.color_lens_rounded, hint: 'الألوان ثيم موسمي اليوم الوطني رمضان العيد الحج خلفية متحركة فيديو طبيعة دول تجارية', anyOf: ['themes.manage', 'themes.default', 'themes.delete'], page: _themes),
    AdminNode('branding', 'هوية التطبيق (الاسم والأيقونة)', Icons.app_shortcut_rounded, permission: 'branding.manage', page: _branding),
    AdminNode('content', 'البنرات وبيانات التواصل', Icons.view_carousel_rounded, hint: 'المحتوى والأقسام رقم الدعم واتساب الشروط', permission: 'content.edit', page: _content),
    AdminNode('textsGroup', 'النصوص', Icons.text_fields_rounded, children: [
      AdminNode('appTexts', 'نصوص التطبيق', Icons.translate_rounded, permission: 'texts.edit', page: _appTexts),
      AdminNode('texts', 'النصوص وإظهار العناصر', Icons.toggle_on_rounded, permission: 'texts.edit', page: _texts),
    ]),
    AdminNode('layouts', 'ترتيب الشاشات', Icons.reorder_rounded, permission: 'layout.edit', page: _layouts),
    AdminNode('adBoards', 'لوحات الإعلانات', Icons.featured_video_rounded, hint: 'إعلان صورة فيديو كتابة لوحة حجم شكل بنر معالم سياحية', children: [
      AdminNode('boards', 'اللوحات', Icons.view_carousel_rounded, hint: 'إضافة لوحة إعلان بحجم وعرض وشكل', permission: 'ads.boards', page: _boards),
      AdminNode('landmarks', 'معالم الدول', Icons.landscape_rounded, hint: 'صور سياحية مكان البنر الفارغ', permission: 'ads.boards', page: _landmarks),
    ]),
    AdminNode('tiles', 'المربعات المضافة', Icons.add_box_rounded, hint: 'زر مربع جديد وجهة رابط', permission: 'tiles.edit', page: _tiles),
    AdminNode('options', 'قوائم الاختيار', Icons.checklist_rounded, hint: 'تصنيفات الوظائف الطرود حسابات الأعمال', permission: 'options.edit', page: _options),
    AdminNode('ambience', 'الخلفيات الحية', Icons.music_video_rounded, children: [
      AdminNode('music', 'الموسيقى', Icons.music_note_rounded, permission: 'ambience.manage', page: _music),
      AdminNode('video', 'الفيديو', Icons.movie_rounded, permission: 'ambience.manage', page: _video),
      AdminNode('effects', 'التأثيرات المتحركة', Icons.auto_awesome_motion_rounded, permission: 'ambience.manage', page: _effects),
    ]),
  ]),
  const AdminNode('storage', 'الصور والملفات', Icons.inventory_2_rounded, color: Color(0xFF14B8A6), hint: 'المخازن الوسائط', children: [
    AdminNode('library', 'مكتبة التطبيق', Icons.photo_library_rounded, anyOf: ['storage.view', 'storage.manage', 'storage.delete'], page: _library),
    AdminNode('files', 'كل الملفات المرفوعة', Icons.folder_copy_rounded, anyOf: ['storage.view', 'storage.manage', 'storage.delete'], page: _files),
    AdminNode('cloud', 'التخزين السحابي', Icons.cloud_rounded, anyOf: ['storage.view', 'storage.manage', 'storage.backup'], page: _cloud),
    AdminNode('backups', 'النسخ الاحتياطي', Icons.backup_rounded, hint: 'نسخة دائمة دورية استرداد استعادة جدولة', permission: 'storage.backup', page: _backups),
  ]),
  const AdminNode('database', 'قاعدة البيانات', Icons.dataset_rounded, color: Color(0xFF6366F1), hint: 'جداول ربط سجلات Postgres', children: [
    AdminNode('dbTables', 'الجداول والعلاقات', Icons.table_chart_rounded, hint: 'تصفح السجلات خانات', anyOf: kDatabaseViewPermissions, page: _dbTables),
    AdminNode('dbReports', 'التقارير', Icons.bar_chart_rounded, hint: 'إحصاء مجموع متوسط تجميع رسم', permission: 'database.browse', page: _dbReports),
    AdminNode('dbDesign', 'الروابط والجداول الخاصة', Icons.hub_rounded, hint: 'ربط جديد جدول جديد خانة', permission: 'database.design', page: _dbDesign),
    AdminNode('dbCheck', 'فحص الترابط والأرصدة', Icons.fact_check_rounded, hint: 'مطابقة المحافظ خلل', permission: 'database.check', page: _dbCheck),
    AdminNode('dbMirror', 'القاعدة الثانية', Icons.copy_all_rounded, hint: 'نسخ نقل Neon Supabase رابط', permission: 'database.mirror', page: _dbMirror),
    AdminNode('dbStructure', 'الهيكل والصيانة', Icons.construction_rounded, hint: 'ترقيات فهارس حماية تنظيف', permission: 'database.tune', page: _dbStructure),
    AdminNode('dbTune', 'ضبط القاعدة', Icons.tune_rounded, hint: 'مدة المطابقة حفظ السجل', permission: 'database.tune', page: _dbTune),
  ]),
  const AdminNode('security', 'الأمان والصلاحيات', Icons.lock_rounded, color: Color(0xFFEF4444), children: [
    AdminNode('admins', 'المسؤولون والصلاحيات', Icons.admin_panel_settings_rounded, permission: 'admins.manage', page: _admins),
    AdminNode('roles', 'الأدوار', Icons.badge_rounded, permission: 'admins.manage', page: _roles),
    AdminNode('keys', 'المفاتيح والربط', Icons.key_rounded, anyOf: ['keys.view', 'keys.manage'], page: _keys),
    AdminNode('audit', 'سجل العمليات', Icons.history_rounded, permission: 'audit.view', page: _audit),
    AdminNode('history', 'سجل التغييرات', Icons.manage_history_rounded, anyOf: ['control.history', 'control.rollback'], page: _history),
  ]),
  const AdminNode('adminApp', 'تطبيق الإدارة', Icons.phonelink_lock_rounded, color: Color(0xFF0EA5E9), hint: 'أمان الإدارة أجهزة اسم شعار', children: [
    AdminNode('adminDevices', 'أجهزة الإدارة', Icons.devices_other_rounded, hint: 'اعتماد حظر جهاز جديد', permission: 'adminApp.devices', page: _adminDevices),
    AdminNode('adminSecurity', 'قيود الدخول', Icons.security_rounded, hint: 'شبكة IP ساعات متصفح جلسة خروج تلقائي', permission: 'adminApp.security', page: _adminSecurity),
    AdminNode('adminIdentity', 'الاسم والشكل', Icons.style_rounded, hint: 'هوية تطبيق الإدارة شعار لون', permission: 'adminApp.identity', page: _adminIdentity),
    AdminNode('adminUpdates', 'التثبيت والتحديث', Icons.system_update_rounded, hint: 'نسخة تطبيق الإدارة رابط إلزامي', permission: 'adminApp.updates', page: _adminUpdates),
  ]),
  const AdminNode('me', 'حسابي', Icons.account_circle_rounded, color: Color(0xFF94A3B8), children: [
    AdminNode('account', 'ملفي الشخصي', Icons.person_rounded, page: _account),
    AdminNode('theme', 'ثيم الإدارة', Icons.format_paint_rounded, page: _theme),
    AdminNode('server', 'الاتصال بالسيرفر', Icons.dns_rounded, permission: '#app', page: _server),
  ]),
];

Widget _dbTables(AdminSession s) => DatabasePage(session: s);
Widget _dbReports(AdminSession s) => DatabaseReportsPage(session: s);
Widget _dbStructure(AdminSession s) => DatabaseStructurePage(session: s);
Widget _dbDesign(AdminSession s) => DatabaseDesignPage(session: s);
Widget _dbCheck(AdminSession s) => DatabaseCheckPage(session: s);
Widget _dbMirror(AdminSession s) => DatabaseMirrorPage(session: s);
Widget _dbTune(AdminSession s) => DatabaseTunePage(session: s);
Widget _monSecurity(AdminSession s) => MonitorSecurityPage(session: s);
Widget _monAbuse(AdminSession s) => MonitorAbusePage(session: s);
Widget _monWords(AdminSession s) => MonitorWordsPage(session: s);
Widget _monPerf(AdminSession s) => MonitorPerformancePage(session: s);
Widget _monErrors(AdminSession s) => MonitorErrorsPage(session: s);
Widget _monTune(AdminSession s) => MonitorTunePage(session: s);
Widget _adminUpdates(AdminSession s) => AdminUpdatesPage(session: s);
Widget _adminDevices(AdminSession s) => AdminDevicesPage(session: s);
Widget _adminSecurity(AdminSession s) => AdminSecurityPage(session: s);
Widget _adminIdentity(AdminSession s) => AdminIdentityPage(session: s);
Widget _actions(AdminSession s) => UserActionsPage(session: s);
Widget _controlCenter(AdminSession s) => ControlCenterPage(session: s);
Widget _schedule(AdminSession s) => ControlSchedulePage(session: s);
Widget _backup(AdminSession s) => ControlBackupPage(session: s);
Widget _appTexts(AdminSession s) => AppTextsPage(session: s);
Widget _layouts(AdminSession s) => LayoutsPage(session: s);
Widget _pushTexts(AdminSession s) => AppTextsPage(key: const ValueKey('pushTexts'), session: s, group: 'الإشعارات');
Widget _listingFields(AdminSession s) => CustomContentPage(key: const ValueKey('listingFields'), session: s, id: 'listingFields');
Widget _mainSections(AdminSession s) => CustomContentPage(key: const ValueKey('mainSections'), session: s, id: 'mainSections');
Widget _boards(AdminSession s) => CustomContentPage(key: const ValueKey('boards'), session: s, id: 'boards');
Widget _landmarks(AdminSession s) => LandmarksPage(session: s);
Widget _payMethods(AdminSession s) => CustomContentPage(key: const ValueKey('paymentMethods'), session: s, id: 'paymentMethods');
Widget _topups(AdminSession s) => TopupsPage(session: s);
Widget _tiles(AdminSession s) => CustomContentPage(key: const ValueKey('tiles'), session: s, id: 'tiles');
Widget _options(AdminSession s) => OptionsPage(session: s);
Widget _history(AdminSession s) => ControlHistoryPage(session: s);
Widget _roles(AdminSession s) => RolesPage(session: s);
Widget _dashboard(AdminSession s) => DashboardPage(session: s);
Widget _server(AdminSession s) => ServerConnectionPage(session: s);
Widget _stats(AdminSession s) => StatsPage(session: s);
Widget _users(AdminSession s) => UsersPage(session: s);
Widget _names(AdminSession s) => NameRequestsPage(session: s);
Widget _kyc(AdminSession s) => KycReviewPage(session: s);
Widget _partners(AdminSession s) => PartnersPage(session: s);
Widget _badges(AdminSession s) => BadgesPage(session: s);
Widget _listings(AdminSession s) => ListingsPage(session: s);
Widget _comments(AdminSession s) => CommentsPage(session: s);
Widget _jobs(AdminSession s) => JobsAdminPage(session: s);
Widget _requests(AdminSession s) => RequestsPage(session: s);
Widget _dues(AdminSession s) => DuesPage(session: s);
Widget _rides(AdminSession s) => RidesPage(session: s);
Widget _prices(AdminSession s) => PricesPage(session: s);
Widget _packages(AdminSession s) => PackagesPage(session: s);
Widget _categories(AdminSession s) => CategoriesPage(session: s);
Widget _live(AdminSession s) => LiveLocationsPage(session: s);
Widget _support(AdminSession s) => SupportPage(session: s);
Widget _reports(AdminSession s) => ReportsPage(session: s);
Widget _chats(AdminSession s) => ChatMonitorPage(session: s);
Widget _paymentReviews(AdminSession s) => PaymentReviewsPage(session: s);
Widget _payments(AdminSession s) => PaymentsPage(session: s);
Widget _cosmetics(AdminSession s) => CosmeticsPage(session: s);
Widget _ids(AdminSession s) => IdsAdminPage(session: s);
Widget _popups(AdminSession s) => PopupsPage(session: s);
Widget _pushSettings(AdminSession s) => PushSettingsPage(session: s);
Widget _themes(AdminSession s) => ThemesPage(session: s);
Widget _push(AdminSession s) => NotificationsPage(session: s);
Widget _messages(AdminSession s) => PopupMessagesPage(session: s);
Widget _features(AdminSession s) => FeaturesPage(session: s);
Widget _settings(AdminSession s) => SettingsPage(session: s);
Widget _music(AdminSession s) => AmbiencePartPage(session: s, part: 'music');
Widget _video(AdminSession s) => AmbiencePartPage(session: s, part: 'video');
Widget _effects(AdminSession s) => AmbiencePartPage(session: s, part: 'effect');
Widget _appPerms(AdminSession s) => AppPermissionsPage(session: s);
Widget _maps(AdminSession s) => MapsAdminPage(session: s);
Widget _branding(AdminSession s) => BrandingPage(session: s);
Widget _versions(AdminSession s) => VersionsPage(session: s);
Widget _release(AdminSession s) => ReleaseDataPage(session: s);
Widget _build(AdminSession s) => BuildsPage(session: s);
Widget _studio(AdminSession s) => DesignStudioPage(key: const ValueKey('studio'), session: s, country: s.country, countryName: s.countryName, part: 'studio');
Widget _bars(AdminSession s) => DesignStudioPage(key: const ValueKey('bars'), session: s, country: s.country, countryName: s.countryName, part: 'bars');
Widget _mapLook(AdminSession s) => DesignStudioPage(key: const ValueKey('mapLook'), session: s, country: s.country, countryName: s.countryName, part: 'map');
Widget _deliveryLook(AdminSession s) => DesignStudioPage(key: const ValueKey('deliveryLook'), session: s, country: s.country, countryName: s.countryName, part: 'rides');
Widget _deliveryOrder(AdminSession s) => LayoutsPage(key: const ValueKey('deliveryOrder'), session: s, delivery: true);
Widget _deliveryCodes(AdminSession s) => ControlCenterPage(key: const ValueKey('deliveryCodes'), session: s, sections: _codeKeys, intro: 'يسري التغيير على الطلبات الجديدة. لإلغاء رمز طلب قائم أو إصدار رمز جديد له افتحه من «الطلبات والشحن».');
const _codeKeys = [
  ControlSection('أين يُطلب الرمز؟', Icons.pin_rounded, {'rides.rideCodes': '', 'rides.codesParcel': '', 'rides.codesTransport': '', 'rides.codesDelivery': '', 'rides.codeSteps': ''}),
  ControlSection('الصور والحماية', Icons.shield_rounded, {'rides.handoverPhotos': '', 'rides.codeTries': '', 'rides.codeLockMin': ''}),
];
Widget _content(AdminSession s) => ContentPage(session: s);
Widget _texts(AdminSession s) => UiTextsPage(session: s);
Widget _countryRules(AdminSession s) => CountryRulesPage(session: s);
Widget _geo(AdminSession s) => CountriesPage(session: s);
Widget _sounds(AdminSession s) => SoundsPage(session: s);
Widget _library(AdminSession s) => StorageLibraryPage(session: s);
Widget _files(AdminSession s) => StorageFilesPage(session: s);
Widget _backups(AdminSession s) => BackupsPage(session: s);
Widget _cloud(AdminSession s) => CloudStoragePage(session: s);
Widget _admins(AdminSession s) => AdminsPage(session: s);
Widget _keys(AdminSession s) => KeysPage(session: s);
Widget _audit(AdminSession s) => AuditPage(session: s);
Widget _account(AdminSession s) => AccountPage(session: s);
Widget _theme(AdminSession s) => AdminThemePage(session: s);

/// قسم مسطّح (للتوافق مع لوحة المشرفين داخل تطبيق المستخدمين).
class AdminSection {
  final String title;
  final IconData icon;
  final String? permission;
  final Widget Function(AdminSession s) page;
  final String group;

  /// كل الصلاحيات التي تفتح القسم؛ [permission] هي الأولى منها.
  final List<String> anyOf;
  const AdminSection(this.title, this.icon, this.permission, this.page, [this.group = '', this.anyOf = const []]);
}

Set<String> _allPermissions(AdminNode n) => {...n.permissions, for (final c in n.children) ..._allPermissions(c)};

AdminSection _section(AdminNode g, AdminNode n) {
  final perms = _allPermissions(n).toList();
  return AdminSection(n.title, n.icon, perms.isEmpty ? null : perms.first, (s) => NodeView(node: n, session: s, depth: 1), g.title, perms);
}

/// كل الأقسام الفرعية كقائمة (كل قسم يعرض شجرته الداخلية بنفس الشكل).
final List<AdminSection> adminSections = [
  for (final g in adminTree)
    for (final n in g.children)
      _section(g, n),
];
