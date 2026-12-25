import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'ui.dart';

/// رقم بناء هذه النسخة (يمرره GitHub). صفر في المتصفح والبناء المحلي.
const int kAdminBuild = int.fromEnvironment('ADMIN_BUILD');

/// هوية تطبيق الإدارة من الخادم: الاسم والشعار واللون ومهلة عدم الاستخدام.
/// تُحفظ على الجهاز لتظهر فوراً عند الفتح التالي.
class AdminBrand {
  final String title;
  final String subtitle;
  final String note;
  final String logoUrl;
  final int idleMinutes;

  /// آخر نسخة منشورة من تطبيق الإدارة، وأقل نسخة مسموحة، ورابط تنزيلها.
  final int latestBuild;
  final int minBuild;
  final String updateMode;
  final String updateMessage;
  final String updateUrl;

  /// شكل رسالة التحديث المنبثقة وعنوانها ومدة التذكير بعد «لاحقاً».
  final String updateStyle;
  final String updateTitle;
  final int updateRemindHours;
  const AdminBrand({this.title = 'حراج — الإدارة', this.subtitle = 'لوحة التحكم الكاملة بالتطبيق والمستخدمين والطلبات', this.note = '', this.logoUrl = '', this.idleMinutes = 0, this.latestBuild = 0, this.minBuild = 0, this.updateMode = 'off', this.updateMessage = '', this.updateUrl = '', this.updateStyle = 'sheet', this.updateTitle = '', this.updateRemindHours = 24});

  /// رقم هذه النسخة؛ متغير ليختبره الاختبار فقط.
  static int build = kAdminBuild;

  bool get mustUpdate => build > 0 && minBuild > build;
  bool get hasUpdate => mustUpdate || (build > 0 && updateMode != 'off' && latestBuild > build);

  static final ValueNotifier<AdminBrand> current = ValueNotifier(const AdminBrand());
  static const _key = 'admin_brand';
  static Map _update = const {};

  static void apply(Object? raw, {bool save = true}) {
    if (raw is! Map) return;
    const def = AdminBrand();
    // رد الدخول بلا بيانات التحديث، فتبقى المعروفة.
    final up = raw['update'] is Map ? raw['update'] as Map : _update;
    _update = up;
    String t(String k, String d) => '${raw[k] ?? ''}'.trim().isEmpty ? d : '${raw[k]}'.trim();
    current.value = AdminBrand(
      title: t('title', def.title),
      subtitle: t('subtitle', def.subtitle),
      note: t('note', ''),
      logoUrl: t('logoUrl', ''),
      idleMinutes: (raw['idleMinutes'] as num?)?.toInt() ?? 0,
      latestBuild: (up['latest'] as num?)?.toInt() ?? 0,
      minBuild: (up['min'] as num?)?.toInt() ?? 0,
      updateMode: '${up['mode'] ?? 'off'}',
      updateMessage: '${up['message'] ?? ''}',
      updateUrl: '${up['url'] ?? ''}',
      updateStyle: '${up['style'] ?? 'sheet'}',
      updateTitle: '${up['title'] ?? ''}',
      updateRemindHours: (up['remindHours'] as num?)?.toInt() ?? 24,
    );
    final hex = int.tryParse('${raw['accent']}', radix: 16);
    AdminTheme.force(accent: hex == null || '${raw['accent']}'.length != 6 ? null : Color(0xFF000000 | hex), tone: '${raw['tone']}');
    if (save) {
      SharedPreferences.getInstance().then((p) => p.setString(_key, jsonEncode(raw))).ignore();
    }
  }

  static Future<void> restore() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw != null) apply(jsonDecode(raw), save: false);
    } catch (_) {}
  }

  static Future<void> refresh(AdminApi api) async {
    try {
      final d = await api.get('/api/public/admin-app');
      apply(d['adminApp'] ?? d);
    } catch (_) {
      // الهوية المحفوظة تكفي حتى يستيقظ الخادم.
    }
  }
}
