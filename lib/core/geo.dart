import 'dart:math' as math;

/// نقطة موقع محفوظة بشكل منظم: الإحداثيات + وصف المكان + وقت التحديد.
class GeoPoint {
  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final String? district;
  final String? city;
  final String? region;
  final String? country;
  final DateTime capturedAt;

  GeoPoint({
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
    this.district,
    this.city,
    this.region,
    this.country,
    DateTime? capturedAt,
  }) : capturedAt = capturedAt ?? DateTime.now();

  bool get isValid =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;

  String get coordinatesText =>
      '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';

  /// وصف مختصر مثل «حي الملقا، الرياض»، أو الإحداثيات إن لم يتوفر اسم.
  String get label {
    final parts = <String>[
      if ((district ?? '').trim().isNotEmpty) district!.trim(),
      if ((city ?? '').trim().isNotEmpty) city!.trim(),
    ];
    if (parts.isEmpty && (region ?? '').trim().isNotEmpty) {
      parts.add(region!.trim());
    }
    return parts.isEmpty ? coordinatesText : parts.join('، ');
  }

  /// العنوان كاملاً: الحي، المدينة، المنطقة، الدولة.
  String get fullLabel {
    final parts = <String>[];
    for (final x in [district, city, region, country]) {
      final v = (x ?? '').trim();
      if (v.isNotEmpty && !parts.contains(v)) parts.add(v);
    }
    return parts.isEmpty ? coordinatesText : parts.join('، ');
  }

  Uri get mapsUri => Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude');

  /// المسافة بالمتر (صيغة هافرساين).
  double distanceTo(GeoPoint other) {
    const earthRadius = 6371000.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(other.latitude - latitude);
    final dLng = rad(other.longitude - longitude);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(rad(latitude)) *
            math.cos(rad(other.latitude)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return earthRadius * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  bool isFresh(Duration maxAge) =>
      DateTime.now().difference(capturedAt) <= maxAge;

  GeoPoint copyWith({
    String? district,
    String? city,
    String? region,
    String? country,
  }) {
    return GeoPoint(
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: accuracyMeters,
      district: district ?? this.district,
      city: city ?? this.city,
      region: region ?? this.region,
      country: country ?? this.country,
      capturedAt: capturedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'lat': latitude,
        'lng': longitude,
        if (accuracyMeters != null) 'acc': accuracyMeters,
        if (district != null) 'district': district,
        if (city != null) 'city': city,
        if (region != null) 'region': region,
        if (country != null) 'country': country,
        'at': capturedAt.toIso8601String(),
      };

  static GeoPoint? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final lat = (raw['lat'] as num?)?.toDouble();
    final lng = (raw['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return null;
    final point = GeoPoint(
      latitude: lat,
      longitude: lng,
      accuracyMeters: (raw['acc'] as num?)?.toDouble(),
      district: raw['district']?.toString(),
      city: raw['city']?.toString(),
      region: raw['region']?.toString(),
      country: raw['country']?.toString(),
      capturedAt: DateTime.tryParse(raw['at']?.toString() ?? ''),
    );
    return point.isValid ? point : null;
  }
}

/// «850 م» أو «3.4 كم» أو «120 كم».
String formatDistance(double meters) {
  if (!meters.isFinite || meters < 0) return '—';
  if (meters < 1000) return '${meters.round()} م';
  final km = meters / 1000;
  return '${km < 10 ? km.toStringAsFixed(1) : km.round()} كم';
}

/// «الآن» أو «منذ 5 دقائق» أو «منذ 3 ساعات» أو «منذ يومين».
String formatAgo(DateTime time) {
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'الآن';
  if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
  if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
  return 'منذ ${diff.inDays} يوم';
}
