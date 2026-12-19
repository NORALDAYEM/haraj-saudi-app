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

  Future<Position> _readPosition() async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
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
