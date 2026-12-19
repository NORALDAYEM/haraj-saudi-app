import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// تتبع الموقع المباشر بخدمة أمامية (إشعار دائم) ليستمر حتى بعد إغلاق واجهة التطبيق.
/// يتوقف إذا أوقفه المستخدم أو أوقف النظام التطبيق بالقوة أو أُعيد تشغيل الجوال.
class LiveTracker {
  StreamSubscription<Position>? _sub;
  bool get running => _sub != null;

  LocationSettings _settings() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 30,
        intervalDuration: const Duration(seconds: 30),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'مشاركة الموقع المباشر مفعّلة',
          notificationText: 'حراج يشارك موقعك. أوقفها من الملف الشخصي متى شئت.',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    return const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 30);
  }

  /// يبدأ التتبع ويستدعي [onPosition] مع كل موقع جديد.
  Future<void> start(void Function(Position) onPosition, {void Function(Object)? onError}) async {
    await stop();
    _sub = Geolocator.getPositionStream(locationSettings: _settings()).listen(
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
