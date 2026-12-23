import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

/// كل الصلاحيات المعروفة مع أسمائها العربية (احتياطية؛ تُحدَّث من السيرفر عند الدخول).
const Map<String, String> kPermissionLabels = {
  'dashboard.view': 'عرض لوحة الإحصائيات',
  'stats.view': 'إحصائيات التثبيت والفتح والمتصلين',
  'users.view': 'عرض المستخدمين',
  'users.edit': 'تعديل بيانات المستخدمين: الاسم والدولة والجنس والنبذة والصور',
  'users.phone': 'رؤية أرقام جوالات المستخدمين كاملة',
  'users.phoneEdit': 'تغيير رقم جوال المستخدم (حساس)',
  'users.ban': 'حظر وفك حظر المستخدمين',
  'users.sessions': 'إنهاء جلسات المستخدم وإخراجه من كل أجهزته',
  'users.names': 'اعتماد أو رفض طلبات تغيير الأسماء',
  'kyc.review': 'مراجعة توثيق الهوية',
  'partners.manage': 'مراجعة حسابات الأعمال ومستنداتها وقبولها أو رفضها',
  'badges.manage': 'الشارات والمستويات والأوسمة',
  'badges.grant': 'منح الشارات للمستخدمين وسحبها',
  'listings.manage': 'إخفاء الإعلانات وإظهارها وملاحظات الإدارة',
  'listings.feature': 'تمييز الإعلانات مجاناً',
  'listings.edit': 'تعديل أي إعلان وتحويله لمزاد أو إلغاء مزاده',
  'comments.moderate': 'مراجعة التعليقات وإخفاؤها',
  'jobs.manage': 'إدارة قسم الوظائف (إخفاء وإظهار)',
  'cvs.view': 'الاطلاع على السير الذاتية للمستخدمين',
  'requests.view': 'عرض طلبات الشراء والشحن',
  'requests.manage': 'إدارة حالات الطلبات وتكلفتها',
  'users.location': 'المواقع المباشرة للمستخدمين والسائقين',
  'ridePricing.edit': 'تسعير المشاوير وعمولة التطبيق',
  'dues.settle': 'تسجيل سداد مستحقات السائقين (حساس)',
  'support.chat': 'الرد على دردشات الدعم الفني',
  'reports.manage': 'مراجعة البلاغات والشكاوى',
  'chats.monitor': 'مراقبة دردشات المستخدمين (بدون علم الأطراف)',
  'payments.view': 'عرض المدفوعات',
  'coins.grant': 'منح العملات',
  'coins.deduct': 'خصم العملات من المستخدمين',
  'store.manage': 'متجر تزيين البروفايل وأسعاره',
  'ids.manage': 'الأرقام المميزة (ID) وأسعارها',
  'ids.grant': 'منح الأرقام المميزة للمستخدمين وسحبها',
  'pricing.edit': 'أسعار الخدمات والرسوم (حساس)',
  'notifications.send': 'إرسال الإشعارات',
  'notifications.broadcast': 'الإرسال لجميع المستخدمين دفعة واحدة',
  'sounds.manage': 'الصوتيات: رفع النغمات وأصوات التطبيق',
  'users.password': 'توليد كلمة مرور جديدة لأي مستخدم (حساس)',
  'partners.create': 'إنشاء حسابات أعمال جاهزة بكلمة مرور (حساس)',
  'push.manage': 'تنبيهات شاشة الجوال: صوت كل نوع ولونه وصورته وتجربته',
  'themes.manage': 'مكتبة الثيمات: إنشاؤها وتعديلها وجدولتها واختيار الافتراضي',
  'popups.manage': 'الإشعارات المنبثقة: إنشاؤها وشكلها ونغمتها وجمهورها',
  'messages.edit': 'رسائل التطبيق القصيرة: نصوصها وإيقافها وطريقة ظهورها',
  'features.toggle': 'تشغيل وإيقاف خصائص التطبيق',
  'settings.edit': 'إعدادات التطبيق العامة',
  'limits.manage': 'الحدود الرقمية: الإعلانات والصور والمدد',
  'app.critical': 'المفاتيح الحرجة: وضع الصيانة والتسجيل والشراء (حساس)',
  'security.tune': 'ضبط إعدادات الأمان والدخول (حساس)',
  'control.history': 'عرض سجل تغييرات الإعدادات',
  'control.schedule': 'جدولة التغييرات بوقت محدد',
  'control.transfer': 'تصدير واستيراد نسخ الإعدادات (حساس)',
  'maps.manage': 'إعدادات الخرائط ومزوّدها',
  'appPermissions.manage': 'أذونات الجهاز: متى وكيف يطلبها التطبيق',
  'ambience.manage': 'الخلفيات الحية: الموسيقى والفيديو والتأثيرات',
  'branding.manage': 'هوية التطبيق: الاسم والأيقونة',
  'versions.manage': 'الإصدارات وبيانات التحديث (حساس)',
  'appearance.edit': 'المظهر: الثيم والخلفية والشفافية',
  'content.edit': 'المحتوى: البنرات ومعلومات الدعم والروابط',
  'texts.edit': 'النصوص وإظهار وإخفاء عناصر التطبيق',
  'layout.edit': 'ترتيب الشاشات وإظهار أقسامها',
  'options.edit': 'قوائم الاختيار (أسباب البلاغ وفئات الدعم وغيرها)',
  'geo.edit': 'تعديل المناطق والمدن والأحياء',
  'storage.view': 'المخازن: عرض الصور والملفات',
  'storage.manage': 'المخازن: رفع الملفات وتعديل بياناتها',
  'admins.manage': 'إدارة حسابات المسؤولين وصلاحياتهم',
  'keys.view': 'المفاتيح والربط: عرض الحالة فقط (بدون القيم)',
  'keys.manage': 'المفاتيح والربط: إضافة وتعديل وحذف المفاتيح (حساس)',
  'audit.view': 'عرض سجل العمليات',
  'users.dossier': 'الملف الكامل للمستخدم: طلباته ومدفوعاته ودردشاته حسب صلاحياتها',
  'kyc.view': 'عرض طلبات توثيق الهوية فقط (بدون صور الهوية)',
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
  'payments.resolve': 'إغلاق المدفوعات التي تحتاج مراجعة (حساس)',
  'packages.edit': 'باقات شحن العملات وأسعارها (حساس)',
  'categories.edit': 'أقسام السوق: إضافتها وترتيبها وإخفاؤها',
  'control.rollback': 'التراجع عن تغييرات الإعدادات واستعادة القيم السابقة (حساس)',
  'versions.build': 'بناء إصدار جديد من التطبيقين ونشره (حساس)',
  'storage.delete': 'المخازن: حذف الملفات نهائياً (حساس)',
  'storage.backup': 'النسخ الاحتياطي ونقل الملفات للسحابة (حساس)',
  'moderators.manage': 'ترقية المستخدمين لمشرفين وتعديل صلاحياتهم (حساس)',
};

/// مجموعات الصلاحيات بنفس ترتيب أقسام الإدارة، وكل صلاحية في مجموعة واحدة.
const Map<String, List<String>> kPermissionGroups = {
  'نظرة عامة': ['dashboard.view', 'stats.view'],
  'المستخدمون والحسابات': ['users.view', 'users.edit', 'users.phone', 'users.phoneEdit', 'users.password', 'users.ban', 'users.sessions', 'users.names', 'users.dossier', 'kyc.view', 'kyc.review', 'partners.view', 'partners.manage', 'partners.create', 'partners.suspend', 'badges.manage', 'badges.grant'],
  'السوق والإعلانات': ['listings.view', 'listings.manage', 'listings.feature', 'listings.edit', 'listings.delete', 'comments.moderate', 'comments.delete', 'jobs.manage', 'jobs.feature', 'jobs.delete', 'cvs.view', 'cvs.manage', 'categories.edit'],
  'المشاوير والطلبات': ['requests.view', 'requests.manage', 'requests.assign', 'users.location', 'ridePricing.edit', 'dues.settle'],
  'الدعم والمراقبة': ['support.view', 'support.chat', 'reports.view', 'reports.manage', 'chats.monitor'],
  'المال والمتاجر': ['payments.view', 'payments.resolve', 'pricing.edit', 'packages.edit', 'coins.grant', 'coins.deduct', 'store.manage', 'ids.manage', 'ids.grant'],
  'الإشعارات والرسائل': ['notifications.send', 'notifications.broadcast', 'push.manage', 'sounds.manage', 'popups.manage', 'messages.edit'],
  'التحكم بالتطبيق': ['features.toggle', 'settings.edit', 'app.critical', 'limits.manage', 'options.edit', 'control.history', 'control.rollback', 'control.schedule', 'control.transfer', 'maps.manage', 'appPermissions.manage', 'ambience.manage', 'branding.manage', 'versions.manage', 'versions.build'],
  'المحتوى والتصميم': ['appearance.edit', 'themes.manage', 'layout.edit', 'content.edit', 'texts.edit', 'geo.edit'],
  'المخازن': ['storage.view', 'storage.manage', 'storage.delete', 'storage.backup'],
  'الأمان والصلاحيات': ['admins.manage', 'moderators.manage', 'security.tune', 'keys.view', 'keys.manage', 'audit.view'],
};

const Set<String> kSensitivePermissions = {
  'admins.manage', 'keys.manage', 'keys.view', 'users.phoneEdit', 'users.phone', 'chats.monitor', 'coins.grant', 'coins.deduct', 'versions.manage', 'storage.manage', 'users.ban', 'pricing.edit', 'ridePricing.edit', 'app.critical', 'control.transfer', 'security.tune', 'dues.settle', 'ids.grant', 'notifications.broadcast', 'cvs.view', 'users.sessions', 'users.password', 'partners.create', 'users.dossier', 'listings.delete', 'jobs.delete', 'payments.resolve', 'packages.edit', 'control.rollback', 'versions.build', 'storage.delete', 'storage.backup', 'moderators.manage',
};

/// الكتالوج الحالي من السيرفر (أو الاحتياطي أعلاه).
class PermissionCatalog {
  static Map<String, String> labels = Map.of(kPermissionLabels);
  static Map<String, List<String>> groups = {for (final e in kPermissionGroups.entries) e.key: List.of(e.value)};
  static Set<String> sensitive = Set.of(kSensitivePermissions);

  static void apply(Map<String, dynamic> data) {
    final cat = data['permissionCatalog'];
    if (cat is Map && cat.isNotEmpty) labels = {for (final e in cat.entries) '${e.key}': '${e.value}'};
    final gr = data['permissionGroups'];
    if (gr is Map && gr.isNotEmpty) {
      groups = {for (final e in gr.entries) '${e.key}': [for (final x in (e.value as List? ?? const [])) '$x']};
    }
    final sen = data['sensitivePermissions'];
    if (sen is List) sensitive = {for (final x in sen) '$x'};
  }
}

class AdminProfile {
  final String username;
  final String name;
  final String avatarUrl;
  final String role;
  final String roleLabel;
  final List<String> permissions;
  /// مشرف من تطبيق المستخدمين (يعدّل صورته فقط، واسمه من ملفه الشخصي).
  final bool staffUserProfile;

  const AdminProfile({
    required this.username,
    this.name = '',
    this.avatarUrl = '',
    required this.role,
    required this.roleLabel,
    required this.permissions,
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
        staffUserProfile: j['staffUserProfile'] == true,
      );

  Map<String, dynamic> toJson() => {
        'username': username,
        'name': name,
        'avatarUrl': avatarUrl,
        'role': role,
        'roleLabel': roleLabel,
        'permissions': permissions,
        'staffUserProfile': staffUserProfile,
      };
}

/// جلسة المسؤول: رابط السيرفر، رمز الدخول، والصلاحيات.
class AdminSession extends ChangeNotifier {
  String get _kUrl => '${_prefix}admin_base_url';
  String get _kToken => '${_prefix}admin_token';
  String get _kProfile => '${_prefix}admin_profile';
  String get _kExpires => '${_prefix}admin_expires';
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
    return p.isOwner || p.permissions.contains(permission);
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
      if (staffPortal) 'portal': 'staff',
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
    });
    await _applyLogin(data);
  }

  Future<void> _applyLogin(Map<String, dynamic> data) async {
    final token = data['token']?.toString() ?? '';
    final admin = data['admin'];
    if (token.isEmpty || admin is! Map<String, dynamic>) {
      throw const AdminApiException('رد غير مكتمل من السيرفر.');
    }
    api.token = token;
    profile = AdminProfile.fromJson(admin);
    expiresAt = DateTime.tryParse(data['expiresAt']?.toString() ?? '');
    await _save();
    notifyListeners();
  }

  /// تحديث الصلاحيات من السيرفر (إن غيّرها مالك آخر).
  Future<void> refreshProfile() async {
    final data = await guard(() => api.get('/api/admin/me'));
    PermissionCatalog.apply(data);
    final admin = data['admin'];
    if (admin is Map<String, dynamic>) {
      final next = AdminProfile.fromJson(admin);
      if (jsonEncode(next.toJson()) == jsonEncode(profile?.toJson())) return;
      profile = next;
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
    api.reauthToken = null;
    api.reauthUntil = null;
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.remove(_kToken);
    await prefs.remove(_kProfile);
    await prefs.remove(_kExpires);
    if (api.baseUrl.isNotEmpty) await prefs.setString(_kUrl, api.baseUrl);
  }
}
