import 'dart:async';

import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:geolocator/geolocator.dart';

import 'geo.dart';

enum LocationFailure { serviceDisabled, denied, deniedForever, timeout, unavailable }

/// خطأ تحديد الموقع برسالة عربية جاهزة للعرض.
class LocationException implements Exception {
  final LocationFailure failure;
  const LocationException(this.failure);

  String get message => switch (failure) {
        LocationFailure.serviceDisabled =>
          'خدمة الموقع (GPS) مغلقة في جهازك. فعّلها ثم أعد المحاولة.',
        LocationFailure.denied =>
          'لم تسمح للتطبيق بالوصول إلى موقعك. الموقع مطلوب لإكمال العملية.',
        LocationFailure.deniedForever =>
          'إذن الموقع مرفوض نهائياً. افتح إعدادات التطبيق واسمح بالوصول إلى الموقع.',
        LocationFailure.timeout =>
          'تعذر تحديد موقعك في الوقت المحدد. اقترب من نافذة أو مكان مفتوح وأعد المحاولة.',
        LocationFailure.unavailable =>
          'تعذر تحديد موقعك حالياً. أعد المحاولة بعد قليل.',
      };

  @override
  String toString() => message;
}

/// واجهة تحديد الموقع (يمكن استبدالها في الاختبارات).
abstract class LocationService {
  Future<GeoPoint> currentLocation();
  Future<bool> openAppSettings();
  Future<bool> openLocationSettings();
}

/// تحديد الموقع الفعلي من GPS الجهاز مع اسم الحي والمدينة.
class DeviceLocationService implements LocationService {
  const DeviceLocationService();

  @override
  Future<GeoPoint> currentLocation() async {
    bool enabled = false;
    try {
      enabled = await Geolocator.isLocationServiceEnabled();
    } catch (_) {
      throw const LocationException(LocationFailure.unavailable);
    }
    if (!enabled) {
      throw const LocationException(LocationFailure.serviceDisabled);
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationException(LocationFailure.deniedForever);
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      throw const LocationException(LocationFailure.denied);
    }

    final position = await _readPosition();
    final point = GeoPoint(
      latitude: position.latitude,
      longitude: position.longitude,
      accuracyMeters: position.accuracy,
    );
    return _withPlaceNames(point);
  }

  /// قراءة دقيقة: يستمع لتحديثات GPS حتى 12 ثانية ويأخذ أدقها،
  /// ويتوقف مبكراً عند دقة 12 متراً أو أفضل.
  Future<Position?> _bestFix() async {
    Position? best;
    final done = Completer<Position?>();
    StreamSubscription<Position>? sub;
    Timer? timer;
    void finish() {
      if (done.isCompleted) return;
      timer?.cancel();
      sub?.cancel();
      done.complete(best);
    }

    try {
      sub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, distanceFilter: 0),
      ).listen((p) {
        if (best == null || p.accuracy < best!.accuracy) best = p;
        if (p.accuracy <= 12) finish();
      }, onError: (_) => finish());
      timer = Timer(const Duration(seconds: 12), finish);
    } catch (_) {
      finish();
    }
    return done.future;
  }

  Future<Position> _readPosition() async {
    try {
      final best = await _bestFix();
      if (best != null && best.accuracy <= 60) return best;
    } catch (_) {}
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } on TimeoutException {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) return last;
      throw const LocationException(LocationFailure.timeout);
    } on LocationException {
      rethrow;
    } catch (_) {
      throw const LocationException(LocationFailure.unavailable);
    }
  }

  /// يضيف اسم الحي والمدينة والمنطقة إن أمكن، ولا يفشل إذا تعذر ذلك.
  Future<GeoPoint> _withPlaceNames(GeoPoint point) async {
    try {
      final marks = await geocoding
          .placemarkFromCoordinates(point.latitude, point.longitude)
          .timeout(const Duration(seconds: 8));
      if (marks.isEmpty) return point;
      final m = marks.first;
      String? clean(String? v) {
        final t = (v ?? '').trim();
        return t.isEmpty ? null : t;
      }

      return point.copyWith(
        district: clean(m.subLocality),
        city: clean(m.locality) ?? clean(m.subAdministrativeArea),
        region: clean(m.administrativeArea),
        country: clean(m.country),
      );
    } catch (_) {
      return point;
    }
  }

  @override
  Future<bool> openAppSettings() async {
    try {
      return await Geolocator.openAppSettings();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openLocationSettings() async {
    try {
      return await Geolocator.openLocationSettings();
    } catch (_) {
      return false;
    }
  }
}
