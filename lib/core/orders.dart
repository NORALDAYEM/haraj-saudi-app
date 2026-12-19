import 'geo.dart';

/// خطأ تحقق من بيانات يُدخلها المستخدم، برسالة عربية.
class AppValidationException implements Exception {
  final String message;
  const AppValidationException(this.message);
  @override
  String toString() => message;
}

T _enumByName<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

// ───────────────────────────── طلبات الشراء ─────────────────────────────

enum PurchaseStatus { pending, accepted, rejected, cancelled }

extension PurchaseStatusLabel on PurchaseStatus {
  String get label => switch (this) {
        PurchaseStatus.pending => 'بانتظار رد البائع',
        PurchaseStatus.accepted => 'مقبول',
        PurchaseStatus.rejected => 'مرفوض',
        PurchaseStatus.cancelled => 'ملغي',
      };
}

class PurchaseRequest {
  final String id;
  final String listingId;
  final String listingTitle;
  final String sellerName;
  final String imageUrl;
  final double listedPrice;
  final double offerPrice;
  final String note;
  final GeoPoint location;
  final String? shippingRequestId;
  final DateTime createdAt;
  PurchaseStatus status;

  PurchaseRequest({
    required this.id,
    required this.listingId,
    required this.listingTitle,
    required this.sellerName,
    required this.imageUrl,
    required this.listedPrice,
    required this.offerPrice,
    required this.note,
    required this.location,
    this.shippingRequestId,
    DateTime? createdAt,
    this.status = PurchaseStatus.pending,
  }) : createdAt = createdAt ?? DateTime.now();

  bool get isOpen => status == PurchaseStatus.pending;

  Map<String, dynamic> toJson() => {
        'id': id,
        'listingId': listingId,
        'listingTitle': listingTitle,
        'sellerName': sellerName,
        'imageUrl': imageUrl,
        'listedPrice': listedPrice,
        'offerPrice': offerPrice,
        'note': note,
        'location': location.toJson(),
        if (shippingRequestId != null) 'shippingRequestId': shippingRequestId,
        'createdAt': createdAt.toIso8601String(),
        'status': status.name,
      };

  static PurchaseRequest? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final location = GeoPoint.fromJson(raw['location']);
    final id = raw['id']?.toString() ?? '';
    if (location == null || id.isEmpty) return null;
    return PurchaseRequest(
      id: id,
      listingId: raw['listingId']?.toString() ?? '',
      listingTitle: raw['listingTitle']?.toString() ?? '',
      sellerName: raw['sellerName']?.toString() ?? '',
      imageUrl: raw['imageUrl']?.toString() ?? '',
      listedPrice: (raw['listedPrice'] as num?)?.toDouble() ?? 0,
      offerPrice: (raw['offerPrice'] as num?)?.toDouble() ?? 0,
      note: raw['note']?.toString() ?? '',
      location: location,
      shippingRequestId: raw['shippingRequestId']?.toString(),
      createdAt: DateTime.tryParse(raw['createdAt']?.toString() ?? ''),
      status: _enumByName(
          PurchaseStatus.values, raw['status'], PurchaseStatus.pending),
    );
  }
}

// ─────────────────────────── طلبات عربية الشحن ───────────────────────────

enum VehicleType { pickup, dyna, lorry, carCarrier }

class VehicleInfo {
  final String name;
  final String fits;
  final double baseFare;
  final double perKm;
  const VehicleInfo(this.name, this.fits, this.baseFare, this.perKm);
}

extension VehicleTypeInfo on VehicleType {
  VehicleInfo get info => switch (this) {
        VehicleType.pickup =>
          const VehicleInfo('ونيت', 'أغراض صغيرة وأجهزة وكراتين', 80, 3),
        VehicleType.dyna =>
          const VehicleInfo('دينا', 'أثاث غرفة أو مجلس، ثلاجة، غسالة', 150, 4),
        VehicleType.lorry =>
          const VehicleInfo('لوري', 'عفش بيت كامل وحمولات كبيرة', 300, 6),
        VehicleType.carCarrier =>
          const VehicleInfo('سطحة', 'نقل السيارات والمعدات', 200, 5),
      };
}

enum ShippingSchedule { now, today, tomorrow }

extension ShippingScheduleLabel on ShippingSchedule {
  String get label => switch (this) {
        ShippingSchedule.now => 'في أقرب وقت',
        ShippingSchedule.today => 'اليوم',
        ShippingSchedule.tomorrow => 'غداً',
      };
}

enum ShippingStatus { pending, assigned, onTheWay, delivered, cancelled }

extension ShippingStatusLabel on ShippingStatus {
  String get label => switch (this) {
        ShippingStatus.pending => 'بانتظار سائق',
        ShippingStatus.assigned => 'تم تعيين سائق',
        ShippingStatus.onTheWay => 'في الطريق',
        ShippingStatus.delivered => 'تم التوصيل',
        ShippingStatus.cancelled => 'ملغي',
      };
}

/// تسعير تقديري لعربية الشحن.
class ShippingPricing {
  ShippingPricing._();

  static const double helperFee = 100;
  static const double minimumKm = 5;

  /// العربية المقترحة حسب قسم الإعلان.
  static VehicleType suggestFor(String categoryId) => switch (categoryId) {
        'cars' => VehicleType.carCarrier,
        'furniture' => VehicleType.dyna,
        _ => VehicleType.pickup,
      };

  /// التكلفة التقديرية بالريال، مقربة لأقرب 5 ريال.
  static double estimate({
    required VehicleType vehicle,
    double? distanceKm,
    int helpers = 0,
  }) {
    final info = vehicle.info;
    final km = (distanceKm == null || !distanceKm.isFinite)
        ? minimumKm
        : (distanceKm < minimumKm ? minimumKm : distanceKm);
    final total = info.baseFare + info.perKm * km + helperFee * helpers;
    return (total / 5).ceil() * 5.0;
  }
}

class ShippingRequest {
  final String id;
  final String? listingId;
  final String itemTitle;
  final VehicleType vehicle;
  final GeoPoint? pickup;
  final String pickupLabel;
  final GeoPoint dropoff;
  final double? distanceKm;
  final double estimatedCost;
  final ShippingSchedule schedule;
  final int helpers;
  final String note;
  final String contactPhone;
  final DateTime createdAt;
  ShippingStatus status;

  ShippingRequest({
    required this.id,
    required this.listingId,
    required this.itemTitle,
    required this.vehicle,
    required this.pickup,
    required this.pickupLabel,
    required this.dropoff,
    required this.distanceKm,
    required this.estimatedCost,
    required this.schedule,
    required this.helpers,
    required this.note,
    required this.contactPhone,
    DateTime? createdAt,
    this.status = ShippingStatus.pending,
  }) : createdAt = createdAt ?? DateTime.now();

  bool get isOpen =>
      status != ShippingStatus.delivered && status != ShippingStatus.cancelled;

  Map<String, dynamic> toJson() => {
        'id': id,
        if (listingId != null) 'listingId': listingId,
        'itemTitle': itemTitle,
        'vehicle': vehicle.name,
        if (pickup != null) 'pickup': pickup!.toJson(),
        'pickupLabel': pickupLabel,
        'dropoff': dropoff.toJson(),
        if (distanceKm != null) 'distanceKm': distanceKm,
        'estimatedCost': estimatedCost,
        'schedule': schedule.name,
        'helpers': helpers,
        'note': note,
        'contactPhone': contactPhone,
        'createdAt': createdAt.toIso8601String(),
        'status': status.name,
      };

  static ShippingRequest? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final dropoff = GeoPoint.fromJson(raw['dropoff']);
    final id = raw['id']?.toString() ?? '';
    if (dropoff == null || id.isEmpty) return null;
    return ShippingRequest(
      id: id,
      listingId: raw['listingId']?.toString(),
      itemTitle: raw['itemTitle']?.toString() ?? '',
      vehicle:
          _enumByName(VehicleType.values, raw['vehicle'], VehicleType.pickup),
      pickup: GeoPoint.fromJson(raw['pickup']),
      pickupLabel: raw['pickupLabel']?.toString() ?? '',
      dropoff: dropoff,
      distanceKm: (raw['distanceKm'] as num?)?.toDouble(),
      estimatedCost: (raw['estimatedCost'] as num?)?.toDouble() ?? 0,
      schedule: _enumByName(
          ShippingSchedule.values, raw['schedule'], ShippingSchedule.now),
      helpers: (raw['helpers'] as num?)?.toInt() ?? 0,
      note: raw['note']?.toString() ?? '',
      contactPhone: raw['contactPhone']?.toString() ?? '',
      createdAt: DateTime.tryParse(raw['createdAt']?.toString() ?? ''),
      status: _enumByName(
          ShippingStatus.values, raw['status'], ShippingStatus.pending),
    );
  }
}
