import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// أيقونة التطبيق واسمه على شاشة الجوال من الإدارة دون تحديث: يختار النظام بين الأشكال المدمجة في هذه النسخة
/// (`branding/user/kotlin/MainActivity.kt`). أندرويد لا يسمح بصورة تُنزَّل، فالشكل الجديد يحتاج بناءً واحداً.
class LauncherLook {
  static const channel = MethodChannel('haraj/launcher');

  /// ما طلبته الإدارة: رقم الشكل (0 = الأساسي) وبصمته. فارغ قبل أول رد من الخادم.
  static (int, String)? wanted;
  @visibleForTesting
  static bool supported = !kIsWeb && Platform.isAndroid;

  static (int, String)? parse(Object? v) => v is Map && v['slot'] is int ? (v['slot'] as int, '${v['rev'] ?? ''}') : wanted;

  static Future<void> apply() async {
    final look = wanted;
    if (look == null || !supported) return;
    try {
      await channel.invokeMethod<bool>('use', {'slot': look.$1, 'rev': look.$2});
    } on PlatformException catch (e) {
      debugPrint('launcher: ${e.code}');
    } on MissingPluginException {
      // نسخة بُنيت محلياً بلا مدخلات بديلة.
    }
  }
}
