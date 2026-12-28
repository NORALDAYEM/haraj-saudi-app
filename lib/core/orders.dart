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

  /// ملاحظة الإدارة على الطلب (تأتي من السيرفر).
  String adminNote;

  /// هل وصل الطلب إلى السيرفر.
  bool synced;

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
    this.adminNote = '',
    this.synced = false,
  }) : createdAt = createdAt ?? DateTime.now();

  bool get isOpen => status == PurchaseStatus.pending;

  /// يطبّق تحديث الحالة القادم من السيرفر. يعيد true إذا تغيّر شيء.
  bool applyServer(Map<String, dynamic> raw) {
    final next = _enumByName(PurchaseStatus.values, raw['status'], status);
    final note = raw['adminNote']?.toString() ?? adminNote;
    final changed = next != status || note != adminNote || !synced;
    status = next;
    adminNote = note;
    synced = true;
    return changed;
  }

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
        if (adminNote.isNotEmpty) 'adminNote': adminNote,
        'synced': synced,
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
      adminNote: raw['adminNote']?.toString() ?? '',
      synced: raw['synced'] == true,
    );
  }
}

// ─────────────────────────── طلبات عربية الشحن ───────────────────────────

enum VehicleType { sedan, comfort, family, pickup, dyna, lorry, carCarrier, motorcycle }

class VehicleInfo {
  final String name;
  final String fits;
  final double baseFare;
  final double perKm;
  const VehicleInfo(this.name, this.fits, this.baseFare, this.perKm);
}

extension VehicleTypeInfo on VehicleType {
  VehicleInfo get info => switch (this) {
        VehicleType.sedan =>
          const VehicleInfo('اقتصادي', 'سيارة صغيرة حتى 4 ركاب', 10, 2),
        VehicleType.comfort =>
          const VehicleInfo('مريح', 'سيارة أحدث وأوسع مع كابتن مميز', 14, 2.6),
        VehicleType.family =>
          const VehicleInfo('عائلي', 'حتى 7 ركاب مع مساحة للأمتعة', 18, 3.2),
        VehicleType.pickup =>
          const VehicleInfo('ونيت', 'أغراض صغيرة وأجهزة وكراتين', 80, 3),
        VehicleType.dyna =>
          const VehicleInfo('دينا', 'أثاث غرفة أو مجلس، ثلاجة، غسالة', 150, 4),
        VehicleType.lorry =>
          const VehicleInfo('لوري', 'عفش بيت كامل وحمولات كبيرة', 300, 6),
        VehicleType.carCarrier =>
          const VehicleInfo('سطحة', 'نقل السيارات والمعدات', 200, 5),
        VehicleType.motorcycle =>
          const VehicleInfo('دباب', 'طرود صغيرة وطلبات سريعة', 8, 1.5),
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
  /// المسافة والسعر يحسبهما السيرفر (يُحدَّثان بعد الإرسال).
  double? distanceKm;
  double estimatedCost;
  String paymentMethod;
  String paymentLabel = '';
  final ShippingSchedule schedule;
  final int helpers;
  final String note;
  final String contactPhone;
  final DateTime createdAt;
  ShippingStatus status;

  /// الخدمة: مشوار (ride) أو توصيل طرد (parcel) أو نقل عفش وبضائع (transport).
  final String service;

  /// بيانات الطرد: المحتوى والصور وبيانات المستلم.
  final Map<String, dynamic>? parcel;

  /// كود الاستلام (يعطيه المرسل للسائق) وكود التسليم (يعطيه المستلم للسائق). من السيرفر لصاحب الطلب فقط.
  String pickupCode;
  String deliveryCode;
  List<String> pickupPhotos;
  List<String> deliveryPhotos;

  // تفاصيل يضيفها فريق الإدارة بعد تعيين السائق.
  String driverName;
  String driverPhone;
  double? finalCost;
  String adminNote;
  bool synced;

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
    this.driverName = '',
    this.driverPhone = '',
    this.finalCost,
    this.adminNote = '',
    this.synced = false,
    String payment = '',
    String service = '',
    this.parcel,
    this.pickupCode = '',
    this.deliveryCode = '',
    List<String>? pickupPhotos,
    List<String>? deliveryPhotos,
  })  : createdAt = createdAt ?? DateTime.now(),
        paymentMethod = payment,
        service = service.isNotEmpty ? service : (const [VehicleType.sedan, VehicleType.comfort, VehicleType.family].contains(vehicle) ? 'ride' : 'transport'),
        pickupPhotos = pickupPhotos ?? <String>[],
        deliveryPhotos = deliveryPhotos ?? <String>[];

  bool get isParcel => service == 'parcel';

  bool get isOpen =>
      status != ShippingStatus.delivered && status != ShippingStatus.cancelled;

  /// التكلفة المعتمدة: النهائية من الإدارة إن وُجدت وإلا التقديرية.
  double get cost => finalCost ?? estimatedCost;

  /// يطبّق تحديث الحالة القادم من السيرفر. يعيد true إذا تغيّر شيء.
  bool applyServer(Map<String, dynamic> raw) {
    final next = _enumByName(ShippingStatus.values, raw['status'], status);
    final dn = raw['driverName']?.toString() ?? driverName;
    final dp = raw['driverPhone']?.toString() ?? driverPhone;
    final fc = (raw['finalCost'] as num?)?.toDouble();
    final note = raw['adminNote']?.toString() ?? adminNote;
    final est = (raw['estimatedCost'] as num?)?.toDouble();
    final km = (raw['distanceKm'] as num?)?.toDouble();
    final priced = (est != null && est != estimatedCost) || (km != null && km != distanceKm);
    if (est != null) estimatedCost = est;
    if (km != null) distanceKm = km;
    paymentMethod = raw['paymentMethod']?.toString() ?? paymentMethod;
    paymentLabel = raw['paymentLabel']?.toString() ?? paymentLabel;
    final pc = raw.containsKey('pickupCode') ? raw['pickupCode']?.toString() ?? '' : pickupCode;
    final dc = raw.containsKey('deliveryCode') ? raw['deliveryCode']?.toString() ?? '' : deliveryCode;
    List<String> urls(Object? v, List<String> fallback) =>
        v is List ? [for (final x in v) x.toString()] : fallback;
    final pp = urls(raw['pickupPhotos'], pickupPhotos);
    final dp2 = urls(raw['deliveryPhotos'], deliveryPhotos);
    final codesChanged = pc != pickupCode || dc != deliveryCode || pp.length != pickupPhotos.length || dp2.length != deliveryPhotos.length;
    pickupCode = pc;
    deliveryCode = dc;
    pickupPhotos = pp;
    deliveryPhotos = dp2;
    final changed = priced ||
        codesChanged ||
        next != status ||
        dn != driverName ||
        dp != driverPhone ||
        fc != finalCost ||
        note != adminNote ||
        !synced;
    status = next;
    driverName = dn;
    driverPhone = dp;
    finalCost = fc;
    adminNote = note;
    synced = true;
    return changed;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        if (listingId != null) 'listingId': listingId,
        'itemTitle': itemTitle,
        'vehicle': vehicle.name,
        'service': service,
        if (paymentMethod.isNotEmpty) 'paymentMethod': paymentMethod,
        if (parcel != null) 'parcel': parcel,
        if (pickupCode.isNotEmpty) 'pickupCode': pickupCode,
        if (deliveryCode.isNotEmpty) 'deliveryCode': deliveryCode,
        if (pickupPhotos.isNotEmpty) 'pickupPhotos': pickupPhotos,
        if (deliveryPhotos.isNotEmpty) 'deliveryPhotos': deliveryPhotos,
        if (pickup != null) 'pickup': pickup!.toJson(),
        'pickupLabel': pickupLabel,
        // العنوان الكامل لموقع التوصيل ليظهر للمندوب.
        'dropoffLabel': dropoff.fullLabel,
        'dropoff': dropoff.toJson(),
        if (distanceKm != null) 'distanceKm': distanceKm,
        'estimatedCost': estimatedCost,
        'schedule': schedule.name,
        'helpers': helpers,
        'note': note,
        'contactPhone': contactPhone,
        'createdAt': createdAt.toIso8601String(),
        'status': status.name,
        if (driverName.isNotEmpty) 'driverName': driverName,
        if (driverPhone.isNotEmpty) 'driverPhone': driverPhone,
        if (finalCost != null) 'finalCost': finalCost,
        if (adminNote.isNotEmpty) 'adminNote': adminNote,
        'synced': synced,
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
      driverName: raw['driverName']?.toString() ?? '',
      driverPhone: raw['driverPhone']?.toString() ?? '',
      finalCost: (raw['finalCost'] as num?)?.toDouble(),
      adminNote: raw['adminNote']?.toString() ?? '',
      synced: raw['synced'] == true,
      service: raw['service']?.toString() ?? '',
      parcel: raw['parcel'] is Map ? Map<String, dynamic>.from(raw['parcel'] as Map) : null,
      pickupCode: raw['pickupCode']?.toString() ?? '',
      deliveryCode: raw['deliveryCode']?.toString() ?? '',
      pickupPhotos: raw['pickupPhotos'] is List ? [for (final x in raw['pickupPhotos'] as List) x.toString()] : null,
      deliveryPhotos: raw['deliveryPhotos'] is List ? [for (final x in raw['deliveryPhotos'] as List) x.toString()] : null,
    );
  }
}
