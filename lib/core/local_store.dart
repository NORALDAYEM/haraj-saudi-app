import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// تخزين محلي آمن الفشل: أي خطأ في القراءة أو الكتابة لا يوقف التطبيق.
class LocalStore {
  SharedPreferences? _prefs;

  bool get isReady => _prefs != null;

  Future<void> init() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (e) {
      debugPrint('LocalStore: تعذر تهيئة التخزين المحلي: $e');
    }
  }

  String? getString(String key) {
    try {
      return _prefs?.getString(key);
    } catch (_) {
      return null;
    }
  }

  int? getInt(String key) {
    try {
      return _prefs?.getInt(key);
    } catch (_) {
      return null;
    }
  }

  bool? getBool(String key) {
    try {
      return _prefs?.getBool(key);
    } catch (_) {
      return null;
    }
  }

  Future<void> writeAll(Map<String, Object?> values) async {
    final prefs = _prefs;
    if (prefs == null) return;
    for (final entry in values.entries) {
      try {
        final v = entry.value;
        if (v == null) {
          await prefs.remove(entry.key);
        } else if (v is String) {
          await prefs.setString(entry.key, v);
        } else if (v is int) {
          await prefs.setInt(entry.key, v);
        } else if (v is bool) {
          await prefs.setBool(entry.key, v);
        } else if (v is double) {
          await prefs.setDouble(entry.key, v);
        }
      } catch (e) {
        debugPrint('LocalStore: تعذر حفظ ${entry.key}: $e');
      }
    }
  }
}
