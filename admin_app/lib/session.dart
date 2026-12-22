import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

/// كل الصلاحيات المعروفة مع أسمائها العربية (احتياطية إن لم يرسلها السيرفر).
const Map<String, String> kPermissionLabels = {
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
  'users.phone': 'رؤية أرقام جوالات المستخدمين كاملة',
  'users.names': 'اعتماد أو رفض طلبات تغيير الأسماء',
  'coins.deduct': 'خصم العملات من المستخدمين',
  'listings.feature': 'تمييز الإعلانات مجاناً',
  'comments.moderate': 'مراجعة التعليقات وإخفاؤها وحذفها',
  'geo.edit': 'تعديل المناطق والمدن والأحياء',
};

/// مجموعات الصلاحيات للعرض المرتب (تُحدَّث من السيرفر إن توفرت).
const Map<String, List<String>> kPermissionGroups = {
  'لوحة التحكم والإحصائيات': ['dashboard.view', 'stats.view', 'audit.view'],
  'المستخدمون': ['users.view', 'users.phone', 'users.ban', 'users.names', 'kyc.review'],
  'العملات والمدفوعات': ['payments.view', 'coins.grant', 'coins.deduct', 'store.manage'],
  'الإعلانات والتعليقات': ['listings.manage', 'listings.feature', 'comments.moderate', 'reports.manage'],
  'الطلبات وحسابات الأعمال': ['requests.view', 'requests.manage', 'partners.manage'],
  'الدعم والمراقبة': ['support.chat', 'chats.monitor', 'notifications.send'],
  'التحكم بالتطبيق': ['settings.edit', 'content.edit', 'appearance.edit', 'geo.edit', 'badges.manage'],
  'الإدارة العليا': ['admins.manage'],
};

class AdminProfile {
  final String username;
  final String role;
  final String roleLabel;
  final List<String> permissions;

  const AdminProfile({
    required this.username,
    required this.role,
    required this.roleLabel,
    required this.permissions,
  });

  bool get isOwner => role == 'owner';

  factory AdminProfile.fromJson(Map<String, dynamic> j) => AdminProfile(
        username: j['username']?.toString() ?? '',
        role: j['role']?.toString() ?? 'custom',
        roleLabel: j['roleLabel']?.toString() ?? '',
        permissions: (j['permissions'] as List? ?? const [])
            .map((e) => e.toString())
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'username': username,
        'role': role,
        'roleLabel': roleLabel,
        'permissions': permissions,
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

  AdminSession({String defaultBaseUrl = '', this.staffPortal = false})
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

  Future<void> restore() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (_) {
      return;
    }
    final prefs = _prefs!;
    final url = prefs.getString(_kUrl);
    if (url != null && url.isNotEmpty) api.baseUrl = url;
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
    final admin = data['admin'];
    if (admin is Map<String, dynamic>) {
      profile = AdminProfile.fromJson(admin);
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
