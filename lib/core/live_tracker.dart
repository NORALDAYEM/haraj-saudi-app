import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// تتبع الموقع المباشر بخدمة أمامية (إشعار دائم) ليستمر حتى بعد إغلاق واجهة التطبيق.
/// يتوقف إذا أوقفه المستخدم أو أوقف النظام التطبيق بالقوة أو أُعيد تشغيل الجوال.
class LiveTracker {
  StreamSubscription<Position>? _sub;
  bool get running => _sub != null;

  LocationSettings _settings(int everySec, int distance, String? title, String? text) {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distance,
        intervalDuration: Duration(seconds: everySec),
        foregroundNotificationConfig: ForegroundNotificationConfig(
          notificationTitle: title ?? 'مشاركة الموقع المباشر مفعّلة',
          notificationText: text ?? 'حراج يشارك موقعك. أوقفها من الملف الشخصي متى شئت.',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    return LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: distance);
  }

  /// يبدأ التتبع ويستدعي [onPosition] مع كل موقع جديد.
  Future<void> start(void Function(Position) onPosition, {
    void Function(Object)? onError,
    int everySec = 30,
    int distance = 30,
    String? title,
    String? text,
  }) async {
    await stop();
    _sub = Geolocator.getPositionStream(locationSettings: _settings(everySec, distance, title, text)).listen(
      onPosition,
      onError: (Object e) => onError?.call(e),
      cancelOnError: false,
    );
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
  }
}
