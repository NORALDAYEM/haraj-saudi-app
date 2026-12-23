import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'ui.dart';

/// هوية تطبيق الإدارة من الخادم: الاسم والشعار واللون ومهلة عدم الاستخدام.
/// تُحفظ على الجهاز لتظهر فوراً عند الفتح التالي.
class AdminBrand {
  final String title;
  final String subtitle;
  final String note;
  final String logoUrl;
  final int idleMinutes;
  const AdminBrand({this.title = 'حراج — الإدارة', this.subtitle = 'لوحة التحكم الكاملة بالتطبيق والمستخدمين والطلبات', this.note = '', this.logoUrl = '', this.idleMinutes = 0});

  static final ValueNotifier<AdminBrand> current = ValueNotifier(const AdminBrand());
  static const _key = 'admin_brand';

  static void apply(Object? raw, {bool save = true}) {
    if (raw is! Map) return;
    const def = AdminBrand();
    String t(String k, String d) => '${raw[k] ?? ''}'.trim().isEmpty ? d : '${raw[k]}'.trim();
    current.value = AdminBrand(
      title: t('title', def.title),
      subtitle: t('subtitle', def.subtitle),
      note: t('note', ''),
      logoUrl: t('logoUrl', ''),
      idleMinutes: (raw['idleMinutes'] as num?)?.toInt() ?? 0,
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
