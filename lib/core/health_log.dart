import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// صحة التطبيق لصفحة «المراقبة» في الإدارة: زمن الفتح، وزمن رد الخادم، والأخطاء البرمجية.
/// بلا أي نص كتبه المستخدم ولا بيانات حسابه، ويُجمع في الذاكرة حتى الإرسال فقط.
class HealthLog {
  HealthLog._();

  static final _boot = Stopwatch()..start();
  static final List<int> _api = [];
  static final Map<String, Map<String, String>> _errors = {};
  static int _openMs = 0;

  /// أول إطار ظهر للمستخدم.
  static void opened() => _openMs = _openMs == 0 ? _boot.elapsedMilliseconds : _openMs;

  static void apiTook(Duration d) {
    if (_api.length >= 50) _api.removeAt(0);
    _api.add(d.inMilliseconds);
  }

  static void error(Object e, StackTrace? stack) {
    // انقطاع الشبكة ليس عطلاً في التطبيق.
    if (e is IOException || e is TimeoutException || '${e.runtimeType}' == 'ApiException' || _errors.length >= 5) return;
    // النوع وحده لما قد يحمل نصاً كتبه المستخدم (مثل FormatException).
    final text = e is FormatException ? 'FormatException: ${e.message}' : '$e';
    final line = text.split('\n').firstWhere((l) => l.trim().isNotEmpty, orElse: () => '${e.runtimeType}').trim();
    final message = line.length > 200 ? line.substring(0, 200) : line;
    final where = RegExp(r'package:(haraj_\w+/[\w/.]+:\d+)').firstMatch('${stack ?? ''}')?.group(1) ?? '';
    _errors['$message|$where'] = {'message': message, 'where': where};
  }

  /// ما جُمع منذ آخر إرسال، أو null إن لم يوجد شيء.
  static Map<String, dynamic>? take() {
    if (_api.isEmpty && _errors.isEmpty) return null;
    final sorted = [..._api]..sort();
    final out = {
      if (_openMs > 0) 'openMs': _openMs,
      if (sorted.isNotEmpty) 'apiMs': sorted[sorted.length ~/ 2],
      'errors': _errors.values.toList(),
    };
    _api.clear();
    _errors.clear();
    _openMs = -1;
    return out;
  }

  @visibleForTesting
  static void reset() {
    _api.clear();
    _errors.clear();
    _openMs = 0;
  }
}
