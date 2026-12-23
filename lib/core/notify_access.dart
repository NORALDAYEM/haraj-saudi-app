import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'local_notify.dart';

/// إذن الإشعارات على الجوال: بدونه تصل الإشعارات إلى الجرس داخل التطبيق فقط.
class NotifyAccess {
  NotifyAccess._();
  static const _kReminded = 'notify_access_reminded_at';

  /// يُستبدل في الاختبارات.
  @visibleForTesting
  static Future<bool> Function()? probe;

  static Future<bool> allowed() => (probe ?? LocalNotify.instance.allowed)();

  /// يطلب الإذن. إن كان أندرويد لا يعرض نافذته (رُفض سابقاً) تُفتح إعدادات التطبيق.
  static Future<bool> enable() async {
    final clock = Stopwatch()..start();
    try {
      await Permission.notification.request();
    } catch (e) {
      debugPrint('Notification permission request failed: $e');
    }
    if (await allowed()) return true;
    // رد فوري بلا نافذة: لم يُسأل المستخدم أصلاً.
    if (clock.elapsedMilliseconds < 700) await openAppSettings();
    return allowed();
  }

  /// هل حان تذكير من لم يسمح؟ يُسجَّل وقت التذكير حتى لا يتكرر قبل [days].
  static Future<bool> shouldRemind(int days) async {
    if (days <= 0 || await allowed()) return false;
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - (prefs.getInt(_kReminded) ?? 0) < Duration(days: days).inMilliseconds) return false;
    await prefs.setInt(_kReminded, now);
    return true;
  }
}
