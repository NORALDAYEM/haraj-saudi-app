/// التحكم بالرسائل المنبثقة من لوحة الإدارة: استبدال النص، الإيقاف، وطريقة الظهور.
/// تُطابق الرسالة بنصها الأصلي كما هو مكتوب في التطبيق.
class AppMessages {
  AppMessages._();

  static Map<String, String> _replace = const {};
  static Set<String> _muted = const {};
  static bool top = false;
  static double durationSec = 3;
  static bool showSuccess = true;
  static bool showErrors = true;
  static bool showIcon = true;
  static bool floating = true;

  static void apply(Object? raw) {
    if (raw is! Map) return;
    final rep = raw['replace'];
    _replace = rep is Map ? {for (final e in rep.entries) e.key.toString(): e.value.toString()} : const {};
    final mu = raw['muted'];
    _muted = mu is List ? mu.map((e) => e.toString()).toSet() : const {};
    final s = raw['settings'];
    if (s is Map) {
      top = s['position'] == 'top';
      final d = s['durationSec'];
      if (d is num && d >= 1 && d <= 15) durationSec = d.toDouble();
      bool b(String k, bool cur) => s[k] is bool ? s[k] as bool : cur;
      showSuccess = b('showSuccess', showSuccess);
      showErrors = b('showErrors', showErrors);
      showIcon = b('showIcon', showIcon);
      floating = b('floating', floating);
    }
  }

  /// النص النهائي للرسالة، أو null إذا أوقفتها الإدارة.
  static String? resolve(String text, {required bool error}) {
    if (error ? !showErrors : !showSuccess) return null;
    if (_muted.contains(text)) return null;
    return _replace[text] ?? text;
  }

  static Duration get duration => Duration(milliseconds: (durationSec * 1000).round());
}
