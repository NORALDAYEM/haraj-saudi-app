import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

import 'auth/phone_auth_pages.dart';
import 'core/api_client.dart';
import 'core/countries.dart';
import 'core/geo.dart';
import 'core/local_store.dart';
import 'core/location_service.dart';
import 'core/orders.dart';
import 'features/location_gate.dart';
import 'features/profile_page.dart';
import 'features/requests_pages.dart';
import 'theme/app_theme.dart';
import 'theme/theme_settings_page.dart';

export 'core/api_client.dart';
export 'core/countries.dart';
export 'core/geo.dart';
export 'core/location_service.dart';
export 'core/orders.dart';
export 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // أخطاء إطار Flutter (أثناء البناء والرسم) تُسجّل بدل أن تُسقط التطبيق.
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('FlutterError: ${details.exceptionAsString()}');
  };
  // الأخطاء غير المعالجة في الكود غير المتزامن.
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    debugPrint('Uncaught error: $error\n$stack');
    return true;
  };
  // في نسخة الإصدار نعرض رسالة لطيفة بدل الشاشة الحمراء.
  if (const bool.fromEnvironment('dart.vm.product')) {
    ErrorWidget.builder = (_) => const _FriendlyErrorBox();
  }

  final store = LocalStore();
  await store.init();
  final state = HarajState();
  await state.attachStore(store);
  runApp(HarajSaudiApp(state: state));
}

class _FriendlyErrorBox extends StatelessWidget {
  const _FriendlyErrorBox();

  @override
  Widget build(BuildContext context) {
    return const Directionality(
      textDirection: TextDirection.rtl,
      child: ColoredBox(
        color: Color(0x11DC2626),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'تعذر عرض هذا الجزء. حاول مرة أخرى.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFFDC2626), fontSize: 14),
            ),
          ),
        ),
      ),
    );
  }
}

class _Keys {
  static const themeMode = 'theme_mode';
  static const themePreset = 'theme_preset';
  static const backendUrl = 'backend_url';
  static const appKey = 'app_api_key';
  static const goldCoins = 'gold_coins';
  static const paypalOps = 'paypal_ops';
  static const loggedIn = 'session_logged_in';
  static const guest = 'session_guest';
  static const userName = 'user_name';
  static const userPhone = 'user_phone';
  static const pendingOrderId = 'pending_order_id';
  static const pendingOrderCoins = 'pending_order_coins';
  static const countryIso = 'country_iso';
  static const phoneVerified = 'phone_verified';
  static const verifiedUserId = 'verified_user_id';
  static const sessionToken = 'session_token';
  static const avatarPath = 'avatar_path';
  static const userLocation = 'user_location';
  static const purchaseRequests = 'purchase_requests';
  static const shippingRequests = 'shipping_requests';
  static const myListings = 'my_listings';
}

/// نتيجة طلب إرسال رمز التحقق.
class OtpRequest {
  final String phoneE164;
  final int resendAfterSec;
  final String? devCode;
  const OtpRequest({
    required this.phoneE164,
    required this.resendAfterSec,
    this.devCode,
  });
}

class AppImages {
  static const String riyadhHero =
      'https://images.unsplash.com/photo-1586724237569-f3d0c1dee8c6?auto=format&fit=crop&w=1400&q=85';
  static const String homeBanner =
      'https://images.unsplash.com/photo-1578895101408-1a36b834405b?auto=format&fit=crop&w=1400&q=85';

  static const String landCruiser =
      'https://images.unsplash.com/photo-1533473359331-0135ef1b58bf?auto=format&fit=crop&w=1200&q=80';
  static const String landCruiserInterior =
      'https://images.unsplash.com/photo-1549399542-7e3f8b79c341?auto=format&fit=crop&w=1200&q=80';
  static const String landCruiserRoad =
      'https://images.unsplash.com/photo-1503376780353-7e6692767b70?auto=format&fit=crop&w=1200&q=80';

  static const String apartment =
      'https://images.unsplash.com/photo-1522708323590-d24dbb6b0267?auto=format&fit=crop&w=1200&q=80';
  static const String apartmentLiving =
      'https://images.unsplash.com/photo-1502672260266-1c1ef2d93688?auto=format&fit=crop&w=1200&q=80';
  static const String apartmentKitchen =
      'https://images.unsplash.com/photo-1556911220-bff31c812dba?auto=format&fit=crop&w=1200&q=80';

  static const String room =
      'https://images.unsplash.com/photo-1505693416388-ac5ce068fe85?auto=format&fit=crop&w=1200&q=80';
  static const String roomDesk =
      'https://images.unsplash.com/photo-1540518614846-7eded433c457?auto=format&fit=crop&w=1200&q=80';

  static const String sofa =
      'https://images.unsplash.com/photo-1555041469-a586c61ea9bc?auto=format&fit=crop&w=1200&q=80';
  static const String sofaDetail =
      'https://images.unsplash.com/photo-1493663284031-b7e3aefcae8e?auto=format&fit=crop&w=1200&q=80';

  static const String iphone =
      'https://images.unsplash.com/photo-1695048133142-1a20484d2569?auto=format&fit=crop&w=1200&q=80';
  static const String iphoneSide =
      'https://images.unsplash.com/photo-1511707171634-5f897ff02aa9?auto=format&fit=crop&w=1200&q=80';

  static String fallbackForCategory(String categoryId) {
    switch (categoryId) {
      case 'cars':
        return landCruiser;
      case 'rentals':
        return apartment;
      case 'furniture':
        return sofa;
      case 'phones':
        return iphone;
      default:
        return riyadhHero;
    }
  }
}

enum KycStatus { unverified, pendingReview, verified, rejected }

class CategoryItem {
  final String id, name;
  final IconData icon;
  final List<String> fields;
  const CategoryItem(this.id, this.name, this.icon, this.fields);
}

class ListingItem {
  final String id, title, categoryId, condition, region, gov, district, seller, rentalPeriod;
  final double priceSar;
  final bool sellerVerified, isAuction, isRental;
  final String imageUrl;
  final List<String> gallery;
  final String description;
  /// موقع الإعلان الفعلي (GPS) إن توفر.
  final GeoPoint? location;
  /// إعلان أنشأه المستخدم الحالي من هذا الجهاز.
  final bool createdByMe;
  bool isFeatured;
  DateTime bumpedAt;

  ListingItem({
    required this.id,
    required this.title,
    required this.categoryId,
    required this.priceSar,
    required this.condition,
    required this.region,
    required this.gov,
    required this.district,
    required this.seller,
    required this.sellerVerified,
    this.isFeatured = false,
    this.isAuction = false,
    this.isRental = false,
    this.rentalPeriod = '',
    this.imageUrl = '',
    this.gallery = const [],
    this.description = 'إعلان موثوق على منصة حراج السعودية مع إمكانية المعاينة المباشرة والتواصل الفوري مع البائع.',
    this.location,
    this.createdByMe = false,
    DateTime? bumpedAt,
  }) : bumpedAt = bumpedAt ?? DateTime.now();

  String get locationLabel =>
      location?.label ?? [district, gov].where((e) => e.isNotEmpty).join('، ');

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'categoryId': categoryId,
        'priceSar': priceSar,
        'condition': condition,
        'region': region,
        'gov': gov,
        'district': district,
        'seller': seller,
        'sellerVerified': sellerVerified,
        'isFeatured': isFeatured,
        'isAuction': isAuction,
        'isRental': isRental,
        'rentalPeriod': rentalPeriod,
        'imageUrl': imageUrl,
        'description': description,
        if (location != null) 'location': location!.toJson(),
        'createdByMe': createdByMe,
        'bumpedAt': bumpedAt.toIso8601String(),
      };

  static ListingItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString() ?? '';
    final title = raw['title']?.toString() ?? '';
    if (id.isEmpty || title.isEmpty) return null;
    String str(String k) => raw[k]?.toString() ?? '';
    return ListingItem(
      id: id,
      title: title,
      categoryId: str('categoryId'),
      priceSar: (raw['priceSar'] as num?)?.toDouble() ?? 0,
      condition: str('condition'),
      region: str('region'),
      gov: str('gov'),
      district: str('district'),
      seller: str('seller'),
      sellerVerified: raw['sellerVerified'] == true,
      isFeatured: raw['isFeatured'] == true,
      isAuction: raw['isAuction'] == true,
      isRental: raw['isRental'] == true,
      rentalPeriod: str('rentalPeriod'),
      imageUrl: str('imageUrl'),
      description: raw['description']?.toString().isNotEmpty == true
          ? raw['description'].toString()
          : 'إعلان موثوق على منصة حراج السعودية مع إمكانية المعاينة المباشرة والتواصل الفوري مع البائع.',
      location: GeoPoint.fromJson(raw['location']),
      createdByMe: raw['createdByMe'] == true,
      bumpedAt: DateTime.tryParse(str('bumpedAt')),
    );
  }

  String get primaryImage =>
      imageUrl.isNotEmpty ? imageUrl : AppImages.fallbackForCategory(categoryId);

  List<String> get allImages =>
      gallery.isNotEmpty ? gallery : [primaryImage];
}

class BidItem {
  final String name, time;
  final double amount;
  final bool verified;
  const BidItem(this.name, this.amount, this.time, {this.verified = true});
}

class ChatItem {
  final String text, time;
  final bool isMe, isLiveLocation;
  final String? locationLabel;
  const ChatItem(this.text, this.isMe, this.time,
      {this.isLiveLocation = false, this.locationLabel});
}

class KycItem {
  final String id, userName, docType, maskedId, submittedAt;
  KycStatus status;
  KycItem(this.id, this.userName, this.docType, this.maskedId, this.submittedAt,
      {this.status = KycStatus.pendingReview});
}

class TelemetryItem {
  final String name, device, os, city;
  final int logins, recharges, purchases;
  final double totalSar;
  final bool verified;
  const TelemetryItem(this.name, this.device, this.os, this.city, this.logins,
      this.recharges, this.totalSar, this.purchases, this.verified);
}

class CoinPkg {
  String title;
  int coins, bonus;
  double priceSar;
  String badge;

  /// السعر الفعلي بالدولار كما هو على السيرفر (PayPal يحصّل بالدولار).
  double? usd;
  CoinPkg(this.title, this.coins, this.bonus, this.priceSar,
      {this.badge = '', this.usd});

  double get usdAmount => usd ?? priceSar / HarajState.usdToSar;
}

class CoinGrantItem {
  final String recipient;
  final int amount;
  final String reason;
  final DateTime grantedAt;
  const CoinGrantItem({
    required this.recipient,
    required this.amount,
    required this.reason,
    required this.grantedAt,
  });
}

class UserDbRecord {
  final String uniqueIp;
  String name;
  String phone;
  int walletCoins;
  final List<String> listingIds;
  final DateTime createdAt;
  UserDbRecord({
    required this.uniqueIp,
    required this.name,
    required this.phone,
    this.walletCoins = 0,
    List<String>? listingIds,
    DateTime? createdAt,
  })  : listingIds = listingIds ?? [],
        createdAt = createdAt ?? DateTime.now();
}

enum BackendStatus { notConfigured, checking, online, degraded, offline }

class HarajState extends ChangeNotifier {
  // ───────────────────────── المظهر ─────────────────────────
  ThemeMode themeMode = ThemeMode.light;
  String themePresetId = ThemePreset.emerald.id;

  ThemePreset get themePreset => ThemePreset.byId(themePresetId);

  void setThemeMode(ThemeMode mode) {
    if (themeMode == mode) return;
    themeMode = mode;
    notifyListeners();
  }

  void setThemePreset(String id) {
    final preset = ThemePreset.byId(id);
    if (themePresetId == preset.id) return;
    themePresetId = preset.id;
    notifyListeners();
  }

  // ─────────────────── الاتصال بالسيرفر ───────────────────
  String paypalBackendUrl = '';
  String appApiKey = '';
  String adminApiKey = '';

  BackendStatus backendStatus = BackendStatus.notConfigured;
  String backendMessage = 'لم يتم ضبط رابط السيرفر بعد';
  String paypalMode = '';
  DateTime? lastSyncAt;
  String? lastBackendError;

  bool get isBackendReady =>
      backendStatus == BackendStatus.online ||
      backendStatus == BackendStatus.degraded;

  ApiClient get api => ApiClient(
        baseUrl: paypalBackendUrl,
        appKey: appApiKey,
        adminKey: adminApiKey,
      );

  void setBackendSecurityKeys({String? appKey, String? adminKey}) {
    if (appKey != null) {
      appApiKey = appKey.trim();
    }
    if (adminKey != null) {
      adminApiKey = adminKey.trim();
    }
    notifyListeners();
  }

  /// يحفظ رابط السيرفر بعد التحقق منه. يعيد رسالة خطأ أو null عند النجاح.
  String? setPaypalBackendUrl(String url) {
    String normalized = '';
    try {
      normalized = ApiClient.normalizeBaseUrl(url);
    } on ApiException catch (e) {
      return e.message;
    }
    paypalBackendUrl = normalized;
    if (normalized.isEmpty) {
      backendStatus = BackendStatus.notConfigured;
      backendMessage = 'لم يتم ضبط رابط السيرفر بعد';
    } else {
      backendStatus = BackendStatus.checking;
      backendMessage = 'لم يتم اختبار الاتصال بعد';
    }
    notifyListeners();
    return null;
  }

  /// يفحص /health ويحدّث حالة الاتصال المعروضة في الواجهة.
  Future<bool> checkBackendHealth() async {
    if (paypalBackendUrl.isEmpty) {
      backendStatus = BackendStatus.notConfigured;
      backendMessage = 'لم يتم ضبط رابط السيرفر بعد';
      notifyListeners();
      return false;
    }
    backendStatus = BackendStatus.checking;
    backendMessage = 'جاري فحص الاتصال...';
    notifyListeners();
    try {
      final data = await api.get('/health');
      final paypalOk = data['paypalConfigured'] == true;
      paypalMode = data['mode']?.toString() ?? '';
      smsProvider = data['smsProvider']?.toString() ?? '';
      backendStatus =
          paypalOk ? BackendStatus.online : BackendStatus.degraded;
      backendMessage = paypalOk
          ? 'السيرفر متصل وخدمة PayPal جاهزة${paypalMode.isEmpty ? '' : ' ($paypalMode)'}'
          : 'السيرفر متصل لكن مفاتيح PayPal غير مضبوطة عليه';
      lastBackendError = null;
      notifyListeners();
      return true;
    } catch (e) {
      backendStatus = BackendStatus.offline;
      backendMessage = friendlyError(e);
      lastBackendError = backendMessage;
      notifyListeners();
      return false;
    }
  }

  /// فحص الاتصال ثم سحب الأسعار والباقات (يُستدعى عند التشغيل وحفظ الرابط).
  Future<bool> refreshBackend() async {
    final healthy = await checkBackendHealth();
    if (!healthy) return false;
    return syncConfigFromBackend();
  }

  /// معرف المستخدم الحالي كما يُرسل للسيرفر: معرف الرقم الموثّق إن وجد.
  String get currentUserId =>
      verifiedUserId ??
      registerOrGetUser(name: userName, phone: userPhone).uniqueIp;

  // ─────────── الملف الشخصي، الموقع، طلبات الشراء والشحن ───────────
  LocationService locationService = const DeviceLocationService();
  String? avatarPath;
  GeoPoint? userLocation;
  final List<PurchaseRequest> purchaseRequests = [];
  final List<ShippingRequest> shippingRequests = [];

  void setAvatarPath(String? path) {
    final clean = (path ?? '').trim();
    avatarPath = clean.isEmpty ? null : clean;
    notifyListeners();
  }

  void setUserName(String name) {
    final clean = name.trim();
    if (clean.length < 2) {
      throw const AppValidationException('الاسم يجب أن يكون حرفين على الأقل.');
    }
    userName = clean;
    notifyListeners();
  }

  /// يحدد موقع المستخدم الحالي ويحفظه (يرمي LocationException عند الفشل).
  Future<GeoPoint> captureLocation() async {
    final point = await locationService.currentLocation();
    if (!point.isValid) {
      throw const LocationException(LocationFailure.unavailable);
    }
    userLocation = point;
    notifyListeners();
    return point;
  }

  List<ListingItem> get myListings =>
      listings.where((l) => l.createdByMe).toList();

  bool isOwnListing(ListingItem l) =>
      l.createdByMe || (!isGuest && l.seller == userName);

  /// المسافة بين المستخدم والإعلان بالمتر (null إن لم يتوفر أحد الموقعين).
  double? distanceToListing(ListingItem l) {
    final me = userLocation;
    final there = l.location;
    if (me == null || there == null) return null;
    return me.distanceTo(there);
  }

  String _newId(String prefix) =>
      '$prefix${DateTime.now().microsecondsSinceEpoch}';

  PurchaseRequest createPurchaseRequest({
    required ListingItem listing,
    required double offerPrice,
    required GeoPoint location,
    String note = '',
    String? shippingRequestId,
  }) {
    if (isGuest) {
      throw const AppValidationException('سجّل الدخول أولاً لإرسال طلب شراء.');
    }
    if (isOwnListing(listing)) {
      throw const AppValidationException('لا يمكنك إرسال طلب شراء على إعلانك.');
    }
    if (!offerPrice.isFinite || offerPrice <= 0) {
      throw const AppValidationException('أدخل سعراً صحيحاً لعرضك.');
    }
    if (!location.isValid) {
      throw const AppValidationException('الموقع غير صالح، حدّده مرة أخرى.');
    }
    if (purchaseRequests.any((r) => r.listingId == listing.id && r.isOpen)) {
      throw const AppValidationException(
          'لديك طلب شراء مفتوح على هذا الإعلان بالفعل.');
    }
    final request = PurchaseRequest(
      id: _newId('pr'),
      listingId: listing.id,
      listingTitle: listing.title,
      sellerName: listing.seller,
      imageUrl: listing.primaryImage,
      listedPrice: listing.priceSar,
      offerPrice: offerPrice,
      note: note.trim(),
      location: location,
      shippingRequestId: shippingRequestId,
    );
    purchaseRequests.insert(0, request);
    userLocation = location;
    messages.add(ChatItem(
      'طلب شراء: ${listing.title}\nعرضي: ${formatSar(offerPrice)}${note.trim().isEmpty ? '' : '\nملاحظة: ${note.trim()}'}',
      true,
      'الآن',
      isLiveLocation: true,
      locationLabel: location.label,
    ));
    notifyListeners();
    return request;
  }

  void cancelPurchaseRequest(String id) {
    for (final r in purchaseRequests) {
      if (r.id == id && r.isOpen) {
        r.status = PurchaseStatus.cancelled;
        notifyListeners();
        return;
      }
    }
  }

  ShippingRequest createShippingRequest({
    required String itemTitle,
    required VehicleType vehicle,
    required GeoPoint dropoff,
    ListingItem? listing,
    GeoPoint? pickup,
    String pickupLabel = '',
    ShippingSchedule schedule = ShippingSchedule.now,
    int helpers = 0,
    String note = '',
  }) {
    if (isGuest) {
      throw const AppValidationException('سجّل الدخول أولاً لطلب عربية شحن.');
    }
    if (itemTitle.trim().isEmpty) {
      throw const AppValidationException('اكتب وصفاً لما سيتم نقله.');
    }
    if (helpers < 0 || helpers > 4) {
      throw const AppValidationException('عدد العمال من 0 إلى 4.');
    }
    if (!dropoff.isValid) {
      throw const AppValidationException('موقع التسليم غير صالح.');
    }
    final from = pickup ?? listing?.location;
    final distanceKm = from == null ? null : from.distanceTo(dropoff) / 1000;
    final request = ShippingRequest(
      id: _newId('sh'),
      listingId: listing?.id,
      itemTitle: itemTitle.trim(),
      vehicle: vehicle,
      pickup: from,
      pickupLabel: from?.label ??
          (pickupLabel.trim().isNotEmpty
              ? pickupLabel.trim()
              : (listing?.locationLabel ?? 'يُحدد مع البائع')),
      dropoff: dropoff,
      distanceKm: distanceKm,
      estimatedCost: ShippingPricing.estimate(
          vehicle: vehicle, distanceKm: distanceKm, helpers: helpers),
      schedule: schedule,
      helpers: helpers,
      note: note.trim(),
      contactPhone: userPhone,
    );
    shippingRequests.insert(0, request);
    userLocation = dropoff;
    notifyListeners();
    return request;
  }

  void cancelShippingRequest(String id) {
    for (final r in shippingRequests) {
      if (r.id == id && r.isOpen) {
        r.status = ShippingStatus.cancelled;
        notifyListeners();
        return;
      }
    }
  }

  // ─────────────── التحقق من رقم الجوال (SMS) ───────────────
  String countryIso = Countries.defaultIso;
  bool phoneVerified = false;
  String? verifiedUserId;
  String? sessionToken;
  String smsProvider = '';

  Country get country => Countries.byIso(countryIso);

  void setCountry(String iso) {
    countryIso = Countries.byIso(iso).iso;
    notifyListeners();
  }

  /// فحص أولي على الجهاز قبل الإرسال (التحقق الكامل لكل دولة يتم في السيرفر).
  static String? validateLocalPhone(String input) {
    final digits = input.replaceAll(RegExp(r'[\s\-().]'), '');
    if (digits.isEmpty) return 'أدخل رقم الجوال';
    if (!RegExp(r'^\+?\d+$').hasMatch(digits)) {
      return 'رقم الجوال يجب أن يحتوي على أرقام فقط';
    }
    final count = digits.replaceAll('+', '').length;
    if (count < 6 || count > 15) return 'طول رقم الجوال غير صحيح';
    return null;
  }

  Future<OtpRequest> requestOtp(String rawInput) async {
    final phoneInput = normalizeDigits(rawInput);
    final localError = validateLocalPhone(phoneInput);
    if (localError != null) {
      throw ApiException(localError, code: ApiErrorCodes.invalidPhone);
    }
    final data = await api.post('/api/auth/otp/send', {
      'phone': phoneInput.trim(),
      'country': countryIso,
      'locale': 'ar',
    });
    final phone = data['phone']?.toString() ?? '';
    if (!phone.startsWith('+')) {
      throw const ApiException('وصل رد غير مكتمل من السيرفر.');
    }
    final returnedCountry = data['country']?.toString();
    if (returnedCountry != null && returnedCountry.isNotEmpty) {
      countryIso = Countries.byIso(returnedCountry).iso;
    }
    return OtpRequest(
      phoneE164: phone,
      resendAfterSec: (data['resendAfterSec'] as num?)?.toInt() ?? 60,
      devCode: data['devCode']?.toString(),
    );
  }

  Future<void> verifyOtp({
    required String phoneE164,
    required String code,
    required String name,
  }) async {
    final clean = normalizeDigits(code).trim();
    if (!RegExp(r'^\d{4,8}$').hasMatch(clean)) {
      throw const ApiException('أدخل الرمز المكوّن من 6 أرقام',
          code: ApiErrorCodes.otpInvalid);
    }
    final data = await api.post('/api/auth/otp/verify', {
      'phone': phoneE164,
      'code': clean,
    });
    if (data['verified'] != true) {
      throw const ApiException('تعذر تأكيد الرقم، حاول مرة أخرى.');
    }
    userPhone = data['phone']?.toString() ?? phoneE164;
    if (name.trim().isNotEmpty) userName = name.trim();
    verifiedUserId = data['userId']?.toString();
    sessionToken = data['token']?.toString();
    phoneVerified = true;
    isLoggedIn = true;
    isGuest = false;
    dailyLogins++;
    registerOrGetUser(name: userName, phone: userPhone, initialCoins: goldCoins);
    notifyListeners();
  }

  // ─────────────────────── PayPal ───────────────────────
  String? pendingOrderId;
  int? pendingOrderCoins;
  bool paymentInProgress = false;

  Future<Map<String, dynamic>> createPayPalOrder(int coins) async {
    if (!enablePayPal) {
      throw const ApiException('الدفع عبر PayPal متوقف حالياً من الإدارة.');
    }
    if (paymentInProgress) {
      throw const ApiException('هناك عملية دفع قيد التنفيذ، انتظر قليلاً.');
    }
    paymentInProgress = true;
    notifyListeners();
    try {
      final data = await api.post('/api/paypal/create-order', {
        'coins': coins,
        'userId': currentUserId,
      });
      final orderId = data['orderId']?.toString() ?? '';
      final approveUrl = data['approveUrl']?.toString() ?? '';
      if (orderId.isEmpty || Uri.tryParse(approveUrl)?.hasScheme != true) {
        throw const ApiException('وصل رد غير مكتمل من السيرفر عند إنشاء الطلب.');
      }
      pendingOrderId = orderId;
      pendingOrderCoins = (data['coins'] as num?)?.toInt() ?? coins;
      return data;
    } finally {
      paymentInProgress = false;
      notifyListeners();
    }
  }

  Future<Map<String, dynamic>> capturePayPalOrder(String orderId) async {
    if (paymentInProgress) {
      throw const ApiException('جاري التحقق من الدفع، انتظر قليلاً.');
    }
    paymentInProgress = true;
    notifyListeners();
    try {
      final data = await api.post('/api/paypal/capture-order', {
        'orderId': orderId,
        'userId': currentUserId,
      });
      if (data['status'] != 'COMPLETED') {
        throw const ApiException('لم تكتمل عملية الدفع بعد.');
      }
      final credited = (data['coins'] as num?)?.toInt() ?? 0;
      if (credited > 0) {
        goldCoins += credited;
        totalPaypalOps++;
        final rec = usersDb[currentUserId];
        if (rec != null) rec.walletCoins = goldCoins;
      }
      clearPendingOrder(notify: false);
      return data;
    } on ApiException catch (e) {
      // الطلب سبق احتسابه: لا نضيف العملات مرة ثانية ونزيل الطلب المعلّق.
      if (e.code == ApiErrorCodes.alreadyCaptured) {
        clearPendingOrder(notify: false);
      }
      rethrow;
    } finally {
      paymentInProgress = false;
      notifyListeners();
    }
  }

  void clearPendingOrder({bool notify = true}) {
    pendingOrderId = null;
    pendingOrderCoins = null;
    if (notify) notifyListeners();
  }

  // ─────────────────── مزامنة الإعدادات ───────────────────
  static const double usdToSar = 3.75;

  Future<bool> syncConfigFromBackend() async {
    if (paypalBackendUrl.isEmpty) {
      lastBackendError = 'لم يتم ضبط رابط السيرفر بعد';
      notifyListeners();
      return false;
    }
    try {
      final data = await api.get('/api/config');
      final rules = data['pricingRules'];
      if (rules is Map<String, dynamic>) {
        updatePricingRules(
          auctionFee: (rules['auctionEntryFeeCoins'] as num?)?.toInt(),
          standardAdCost: (rules['standardAdCostCoins'] as num?)?.toInt(),
          featuredAdCost: (rules['featuredAdCostCoins'] as num?)?.toInt(),
          adDays: (rules['adDurationDays'] as num?)?.toInt(),
          featuredDays: (rules['featuredDurationDays'] as num?)?.toInt(),
        );
      }
      final next = parsePackagesFromServer(data['packages']);
      if (next.isNotEmpty) {
        packages
          ..clear()
          ..addAll(next);
      }
      lastSyncAt = DateTime.now();
      lastBackendError = null;
      notifyListeners();
      return true;
    } catch (e) {
      lastBackendError = friendlyError(e);
      notifyListeners();
      return false;
    }
  }

  /// يحوّل باقات السيرفر ({"50": {coins, amount, currency}}) إلى باقات التطبيق.
  static List<CoinPkg> parsePackagesFromServer(Object? raw) {
    final next = <CoinPkg>[];
    if (raw is! Map) return next;
    for (final entry in raw.entries) {
      final v = entry.value;
      if (v is! Map) continue;
      final c = (v['coins'] as num?)?.toInt() ??
          int.tryParse(entry.key.toString()) ??
          0;
      final usd = double.tryParse((v['amount'] ?? '').toString()) ?? 0;
      if (c > 0 && usd > 0) {
        final sar = (usd * usdToSar * 100).roundToDouble() / 100;
        next.add(CoinPkg('باقة $c عملة', c, 0, sar, usd: usd));
      }
    }
    next.sort((a, b) => a.coins.compareTo(b.coins));
    return next;
  }

  Future<bool> pushConfigToBackend() async {
    if (paypalBackendUrl.isEmpty) {
      lastBackendError = 'لم يتم ضبط رابط السيرفر بعد';
      notifyListeners();
      return false;
    }
    if (adminApiKey.isEmpty) {
      lastBackendError = 'أدخل مفتاح ADMIN_API_KEY في لوحة التحكم أولاً';
      notifyListeners();
      return false;
    }
    try {
      final pkgMap = <String, dynamic>{};
      for (final p in packages) {
        if (p.coins <= 0 || p.priceSar <= 0) {
          continue;
        }
        final usd = p.usdAmount;
        pkgMap[p.coins.toString()] = {
          'coins': p.coins,
          'amount': (usd < 0.01 ? 0.01 : usd).toStringAsFixed(2),
          'currency': 'USD',
        };
      }
      await api.put(
        '/api/admin/config',
        {
          'packages': pkgMap,
          'pricingRules': {
            'auctionEntryFeeCoins': auctionEntryFeeCoins,
            'standardAdCostCoins': standardAdCostCoins,
            'featuredAdCostCoins': featuredAdCostCoins,
            'adDurationDays': adDurationDays,
            'featuredDurationDays': featuredDurationDays,
          },
        },
        admin: true,
      );
      lastSyncAt = DateTime.now();
      lastBackendError = null;
      notifyListeners();
      return true;
    } catch (e) {
      lastBackendError = friendlyError(e);
      notifyListeners();
      return false;
    }
  }

  // ─────────────────── الحفظ المحلي ───────────────────
  LocalStore? _store;
  Timer? _persistTimer;

  /// يربط التخزين المحلي ويستعيد آخر حالة محفوظة.
  Future<void> attachStore(LocalStore store) async {
    _store = store;
    if (!store.isReady) return;
    final mode = store.getString(_Keys.themeMode);
    themeMode = ThemeMode.values.firstWhere(
      (m) => m.name == mode,
      orElse: () => themeMode,
    );
    themePresetId = ThemePreset.byId(store.getString(_Keys.themePreset)).id;
    final url = store.getString(_Keys.backendUrl) ?? '';
    if (url.isNotEmpty) {
      try {
        paypalBackendUrl = ApiClient.normalizeBaseUrl(url);
        backendStatus = BackendStatus.checking;
        backendMessage = 'جاري فحص الاتصال...';
      } on ApiException {
        paypalBackendUrl = '';
      }
    }
    appApiKey = store.getString(_Keys.appKey) ?? appApiKey;
    goldCoins = store.getInt(_Keys.goldCoins) ?? goldCoins;
    totalPaypalOps = store.getInt(_Keys.paypalOps) ?? totalPaypalOps;
    isLoggedIn = store.getBool(_Keys.loggedIn) ?? isLoggedIn;
    isGuest = store.getBool(_Keys.guest) ?? isGuest;
    userName = store.getString(_Keys.userName) ?? userName;
    userPhone = store.getString(_Keys.userPhone) ?? userPhone;
    pendingOrderId = store.getString(_Keys.pendingOrderId);
    pendingOrderCoins = store.getInt(_Keys.pendingOrderCoins);
    if (pendingOrderId == null) pendingOrderCoins = null;
    countryIso = Countries.byIso(store.getString(_Keys.countryIso)).iso;
    phoneVerified = store.getBool(_Keys.phoneVerified) ?? false;
    verifiedUserId = store.getString(_Keys.verifiedUserId);
    sessionToken = store.getString(_Keys.sessionToken);
    if (!phoneVerified) {
      verifiedUserId = null;
      sessionToken = null;
    }
    avatarPath = store.getString(_Keys.avatarPath);
    userLocation = GeoPoint.fromJson(_decodeJson(store.getString(_Keys.userLocation)));
    purchaseRequests
      ..clear()
      ..addAll(_decodeList(store.getString(_Keys.purchaseRequests))
          .map(PurchaseRequest.fromJson)
          .whereType<PurchaseRequest>());
    shippingRequests
      ..clear()
      ..addAll(_decodeList(store.getString(_Keys.shippingRequests))
          .map(ShippingRequest.fromJson)
          .whereType<ShippingRequest>());
    final mine = _decodeList(store.getString(_Keys.myListings))
        .map(ListingItem.fromJson)
        .whereType<ListingItem>()
        .where((l) => !listings.any((x) => x.id == l.id))
        .toList();
    listings.insertAll(0, mine);
    notifyListeners();
    if (paypalBackendUrl.isNotEmpty) {
      unawaited(refreshBackend());
    }
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    if (_store == null) return;
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 400), _persistNow);
  }

  Future<void> _persistNow() async {
    final store = _store;
    if (store == null) return;
    await store.writeAll({
      _Keys.themeMode: themeMode.name,
      _Keys.themePreset: themePresetId,
      _Keys.backendUrl: paypalBackendUrl,
      _Keys.appKey: appApiKey,
      _Keys.goldCoins: goldCoins,
      _Keys.paypalOps: totalPaypalOps,
      _Keys.loggedIn: isLoggedIn,
      _Keys.guest: isGuest,
      _Keys.userName: userName,
      _Keys.userPhone: userPhone,
      _Keys.pendingOrderId: pendingOrderId,
      _Keys.pendingOrderCoins: pendingOrderCoins,
      _Keys.countryIso: countryIso,
      _Keys.phoneVerified: phoneVerified,
      _Keys.verifiedUserId: verifiedUserId,
      _Keys.sessionToken: sessionToken,
      _Keys.avatarPath: avatarPath,
      _Keys.userLocation:
          userLocation == null ? null : jsonEncode(userLocation!.toJson()),
      _Keys.purchaseRequests:
          jsonEncode(purchaseRequests.take(100).map((r) => r.toJson()).toList()),
      _Keys.shippingRequests:
          jsonEncode(shippingRequests.take(100).map((r) => r.toJson()).toList()),
      _Keys.myListings:
          jsonEncode(myListings.take(200).map((l) => l.toJson()).toList()),
    });
  }

  /// يحفظ فوراً دون انتظار (عند خروج التطبيق للخلفية مثلاً).
  Future<void> saveNow() async {
    _persistTimer?.cancel();
    await _persistNow();
  }

  static Object? _decodeJson(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  static List<Object?> _decodeList(String? raw) {
    final decoded = _decodeJson(raw);
    return decoded is List ? decoded : const [];
  }

  @override
  void dispose() {
    _persistTimer?.cancel();
    super.dispose();
  }

  bool enableAuctions = true,
      enableRentals = true,
      enablePayPal = true,
      requireKycToBid = false,
      maintenanceMode = false;
  int bumpCost = 15, featureCost = 20, goldCoins = 1250;
  int auctionEntryFeeCoins = 5;
  int standardAdCostCoins = 0;
  int featuredAdCostCoins = 20;
  int adDurationDays = 30;
  int featuredDurationDays = 7;
  final List<CoinGrantItem> coinGrants = [];
  int _nextUserIpSeq = 1;
  final Map<String, UserDbRecord> usersDb = {};

  String generateUniqueUserIp() {
    while (true) {
      final octet3 = (_nextUserIpSeq ~/ 250) % 250;
      final octet4 = (_nextUserIpSeq % 250) + 1;
      _nextUserIpSeq++;
      final ip = '10.24.$octet3.$octet4';
      if (!usersDb.containsKey(ip)) return ip;
    }
  }

  UserDbRecord registerOrGetUser({
    required String name,
    String phone = '',
    int initialCoins = 0,
  }) {
    final cleanName = name.trim();
    final cleanPhone = phone.trim();
    for (final u in usersDb.values) {
      if ((cleanPhone.isNotEmpty && u.phone == cleanPhone) ||
          (cleanName.isNotEmpty && u.name == cleanName)) {
        if (cleanPhone.isNotEmpty && u.phone.isEmpty) u.phone = cleanPhone;
        return u;
      }
    }
    final ip = generateUniqueUserIp();
    final rec = UserDbRecord(
      uniqueIp: ip,
      name: cleanName.isEmpty ? 'مستخدم $ip' : cleanName,
      phone: cleanPhone,
      walletCoins: initialCoins,
    );
    usersDb[ip] = rec;
    return rec;
  }

  void linkListingToUser(String userIp, String listingId) {
    final rec = usersDb[userIp];
    if (rec == null || rec.listingIds.contains(listingId)) return;
    rec.listingIds.add(listingId);
    notifyListeners();
  }

  List<UserDbRecord> get sortedUsersDb {
    final list = usersDb.values.toList();
    list.sort((a, b) => a.uniqueIp.compareTo(b.uniqueIp));
    return list;
  }

  void updatePricingRules({
    int? auctionFee,
    int? standardAdCost,
    int? featuredAdCost,
    int? adDays,
    int? featuredDays,
  }) {
    if (auctionFee != null && auctionFee >= 0) auctionEntryFeeCoins = auctionFee;
    if (standardAdCost != null && standardAdCost >= 0) standardAdCostCoins = standardAdCost;
    if (featuredAdCost != null && featuredAdCost >= 0) {
      featuredAdCostCoins = featuredAdCost;
      featureCost = featuredAdCost;
    }
    if (adDays != null && adDays > 0) adDurationDays = adDays;
    if (featuredDays != null && featuredDays > 0) featuredDurationDays = featuredDays;
    notifyListeners();
  }

  void updateCoinPackage(int index, int coins, double sarPrice, String badge) {
    if (index < 0 || index >= packages.length) return;
    final p = packages[index];
    if (coins <= 0 || sarPrice <= 0) return;
    p.coins = coins;
    if (p.priceSar != sarPrice) p.usd = null;
    p.priceSar = sarPrice;
    p.badge = badge.trim();
    p.title = 'باقة $coins عملة';
    notifyListeners();
  }

  void grantCoinsToUser({
    required String recipient,
    required int amount,
    required String reason,
  }) {
    final clean = recipient.trim();
    if (clean.isEmpty || amount <= 0) return;
    coinGrants.insert(
      0,
      CoinGrantItem(
        recipient: clean,
        amount: amount,
        reason: reason.trim().isEmpty ? 'منحة من الإدارة' : reason.trim(),
        grantedAt: DateTime.now(),
      ),
    );
    final uRec = registerOrGetUser(name: clean == 'المستخدم الحالي' ? userName : clean, phone: clean == userPhone ? clean : (clean == 'المستخدم الحالي' ? userPhone : ''));
    uRec.walletCoins += amount;
    if (clean == 'المستخدم الحالي' || clean == userName || clean == userPhone) {
      goldCoins += amount;
    }
    notifyListeners();
  }
  int totalDownloads = 48200, dailyLogins = 12450, totalPaypalOps = 3180;

  bool isLoggedIn = false, isGuest = false, verifiedOnly = false;
  bool useGeoFilter = false;
  String userName = 'أحمد الشمري', userPhone = '+966 55 123 4567';
  KycStatus kycStatus = KycStatus.unverified;

  final Map<String, Map<String, List<String>>> geo = {
    'منطقة الرياض': {
      'الرياض': ['حي الملقا', 'حي الياسمين', 'حي النرجس'],
      'الخرج': ['حي الخزامى', 'حي الهدا'],
    },
    'منطقة القصيم': {
      'بريدة': ['حي الصفراء', 'حي الريان', 'حي النهضة'],
      'عنيزة': ['حي الفاخرية', 'حي الأشرفية'],
    },
    'منطقة مكة المكرمة': {
      'جدة': ['حي الشاطئ', 'حي السلامة'],
      'مكة': ['حي العوالي', 'حي الشوقية'],
    },
    'المنطقة الشرقية': {
      'الدمام': ['حي الفيصلية', 'حي الشاطئ'],
      'الخبر': ['حي الحزام الذهبي', 'حي العقربية'],
    },
  };

  String region = 'منطقة الرياض',
      gov = 'الرياض',
      district = 'حي الملقا',
      catId = 'all',
      query = '',
      conditionFilter = 'الكل';

  final List<CategoryItem> categories = [
    const CategoryItem('furniture', 'أثاث', Icons.chair_rounded,
        ['جديد/مستعمل', 'الأبعاد', 'التوصيل']),
    const CategoryItem('rentals', 'شقق وغرف', Icons.apartment_rounded,
        ['سنوي/شهري/يومي', 'عدد الغرف', 'مؤثثة']),
    const CategoryItem('cars', 'سيارات', Icons.directions_car_rounded,
        ['الموديل', 'الممشى', 'الفحص']),
    const CategoryItem('phones', 'هواتف', Icons.smartphone_rounded,
        ['السعة', 'البطارية', 'الضمان']),
    const CategoryItem('auctions', 'مزاد', Icons.gavel_rounded,
        ['سعر البداية', 'الزيادة', 'المدة']),
  ];

  final List<ListingItem> listings = [
    ListingItem(
      id: '1',
      title: 'تويوتا لاندكروزر VXR 2023 فل كامل',
      categoryId: 'cars',
      priceSar: 285000,
      condition: 'مستعمل',
      region: 'منطقة الرياض',
      gov: 'الرياض',
      district: 'حي الملقا',
      seller: 'معرض النخبة',
      sellerVerified: true,
      isFeatured: true,
      isAuction: true,
      imageUrl: AppImages.landCruiser,
      gallery: [
        AppImages.landCruiser,
        AppImages.landCruiserInterior,
        AppImages.landCruiserRoad,
      ],
      location: GeoPoint(latitude: 24.8106, longitude: 46.6136, district: 'حي الملقا', city: 'الرياض', region: 'منطقة الرياض'),
      description:
          'لاندكروزر VXR 2023 فل كامل بحالة الوكالة، ممشى قليل، صيانة دورية منتظمة، فحص كامل جاهز للنقل الفوري مع إمكانية المزايدة المباشرة.',
    ),
    ListingItem(
      id: '2',
      title: 'شقة مفروشة فاخرة — إيجار شهري وسنوي',
      categoryId: 'rentals',
      priceSar: 3200,
      condition: 'جديد',
      region: 'منطقة الرياض',
      gov: 'الرياض',
      district: 'حي الياسمين',
      seller: 'عقارات المملكة',
      sellerVerified: true,
      isFeatured: true,
      isRental: true,
      rentalPeriod: 'شهري',
      imageUrl: AppImages.apartment,
      gallery: [
        AppImages.apartment,
        AppImages.apartmentLiving,
        AppImages.apartmentKitchen,
      ],
      location: GeoPoint(latitude: 24.8270, longitude: 46.6420, district: 'حي الياسمين', city: 'الرياض', region: 'منطقة الرياض'),
      description:
          'شقة مودرن مؤثثة بالكامل في حي الياسمين قريبة من طريق أنس بن مالك، تضم صالة واسعة ومطبخ مجهز وموقف خاص.',
    ),
    ListingItem(
      id: '3',
      title: 'غرفة مفروشة وسرير خاص — يومي وشهري',
      categoryId: 'rentals',
      priceSar: 120,
      condition: 'جديد',
      region: 'منطقة القصيم',
      gov: 'بريدة',
      district: 'حي الصفراء',
      seller: 'سكن الواحة',
      sellerVerified: true,
      isRental: true,
      rentalPeriod: 'يومي',
      imageUrl: AppImages.room,
      gallery: [
        AppImages.room,
        AppImages.roomDesk,
      ],
      location: GeoPoint(latitude: 26.3592, longitude: 43.9818, district: 'حي الصفراء', city: 'بريدة', region: 'منطقة القصيم'),
      description:
          'غرفة هادئة ونظيفة ومفروشة بالكامل في حي الصفراء ببريدة، إنترنت سريع وتكييف سبليت ومناسبة للإقامة اليومية والشهرية.',
    ),
    ListingItem(
      id: '4',
      title: 'طقم كنب مودرن تركي 7 مقاعد',
      categoryId: 'furniture',
      priceSar: 2400,
      condition: 'مستعمل',
      region: 'منطقة الرياض',
      gov: 'الرياض',
      district: 'حي الملقا',
      seller: 'أحمد الشمري',
      sellerVerified: true,
      imageUrl: AppImages.sofa,
      gallery: [
        AppImages.sofa,
        AppImages.sofaDetail,
      ],
      location: GeoPoint(latitude: 24.8030, longitude: 46.6050, district: 'حي الملقا', city: 'الرياض', region: 'منطقة الرياض'),
      description:
          'طقم كنب تركي فاخر نظيف جداً يتسع لـ 7 أشخاص، قماش مخملي مقاوم للبقع ولون عصري يناسب المجالس والصالات.',
    ),
    ListingItem(
      id: '5',
      title: 'آيفون 16 برو ماكس 256 جيجا ضمان',
      categoryId: 'phones',
      priceSar: 4350,
      condition: 'جديد',
      region: 'منطقة مكة المكرمة',
      gov: 'جدة',
      district: 'حي الشاطئ',
      seller: 'متجر التقنية',
      sellerVerified: true,
      isFeatured: true,
      imageUrl: AppImages.iphone,
      gallery: [
        AppImages.iphone,
        AppImages.iphoneSide,
      ],
      location: GeoPoint(latitude: 21.5955, longitude: 39.1067, district: 'حي الشاطئ', city: 'جدة', region: 'منطقة مكة المكرمة'),
      description:
          'آيفون 16 برو ماكس سعة 256 جيجا نسخة الشرق الأوسط مع ضمان الوكيل سنتين، جديد بتغليف المصنع الأصلي.',
    ),
  ];

  double auctionBid = 85500;
  int auctionSeconds = 8075;
  final List<BidItem> bids = [
    const BidItem('س*** الحربي', 85500, 'منذ دقيقة'),
    const BidItem('أ*** الشمري', 85000, 'منذ 3 دقائق'),
  ];

  final List<ChatItem> messages = [
    const ChatItem('مرحباً! تم تجهيز طلبك وجاهز للاستلام.', false, '10:28 ص'),
    const ChatItem('موقع مباشر • 1.5 كم (5 دقائق)', false, '10:28 ص',
        isLiveLocation: true, locationLabel: 'حي الياسمين، الرياض'),
    const ChatItem('تمام، أنا في الطريق إليك الآن.', true, '10:30 ص'),
  ];

  // مطابقة لباقات السيرفر الافتراضية حتى تعمل قبل أول مزامنة.
  final List<CoinPkg> packages = [
    CoinPkg('باقة 50 عملة', 50, 0, 18.75, usd: 5.00),
    CoinPkg('باقة 150 عملة', 150, 0, 48.75, usd: 13.00),
    CoinPkg('باقة 400 عملة', 400, 0, 120, usd: 32.00, badge: 'الأكثر طلباً'),
    CoinPkg('باقة 1000 عملة', 1000, 0, 270, usd: 72.00, badge: 'الأوفر'),
  ];

  final List<KycItem> kycQueue = [
    KycItem('k1', 'خالد العتيبي', 'هوية وطنية', '1092****44', 'قبل 10 دقائق'),
    KycItem('k2', 'نورة السالم', 'إقامة', '2451****82', 'قبل ساعة'),
  ];

  final List<TelemetryItem> telemetry = const [
    TelemetryItem('أحمد الشمري', 'iPhone 15 Pro', 'iOS 18', 'الرياض', 14, 3,
        148, 2, true),
    TelemetryItem('فهد الدوسري', 'Galaxy S24', 'Android 14', 'جدة', 9, 2, 98,
        1, true),
    TelemetryItem('سارة القصيم', 'iPhone 14', 'iOS 17', 'بريدة', 21, 5, 245, 4,
        false),
  ];

  List<ListingItem> get filtered {
    final q = query.trim().toLowerCase();
    final list = listings.where((l) {
      if (!enableAuctions && l.isAuction) return false;
      if (!enableRentals && l.isRental) return false;
      if (catId != 'all') {
        if (catId == 'auctions') {
          if (!l.isAuction) return false;
        } else if (l.categoryId != catId) {
          return false;
        }
      }
      if (conditionFilter != 'الكل' && l.condition != conditionFilter) {
        return false;
      }
      if (verifiedOnly && !l.sellerVerified) return false;
      if (useGeoFilter) {
        if (l.region != region) return false;
        if (gov.isNotEmpty && l.gov != gov) return false;
        if (district.isNotEmpty && l.district != district) return false;
      }
      if (q.isNotEmpty) {
        final hay =
            '${l.title} ${l.district} ${l.gov} ${l.seller}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
    list.sort((a, b) {
      if (a.isFeatured != b.isFeatured) return a.isFeatured ? -1 : 1;
      return b.bumpedAt.compareTo(a.bumpedAt);
    });
    return list;
  }

  void login(String name, String phone) {
    if (name.isNotEmpty) userName = name;
    if (phone.isNotEmpty) userPhone = phone;
    isLoggedIn = true;
    isGuest = false;
    dailyLogins++;
    notifyListeners();
  }

  void loginAsGuest() {
    isLoggedIn = true;
    isGuest = true;
    notifyListeners();
  }

  void logout() {
    isLoggedIn = false;
    isGuest = false;
    phoneVerified = false;
    verifiedUserId = null;
    sessionToken = null;
    notifyListeners();
  }

  void setCategory(String id) {
    catId = id;
    notifyListeners();
  }

  void setQuery(String v) {
    query = v;
    notifyListeners();
  }

  void setFilters(String r, String g, String d, String cond, bool verOnly,
      bool geoOn) {
    region = r;
    gov = g;
    district = d;
    conditionFilter = cond;
    verifiedOnly = verOnly;
    useGeoFilter = geoOn;
    notifyListeners();
  }

  void clearFilters() {
    catId = 'all';
    query = '';
    conditionFilter = 'الكل';
    verifiedOnly = false;
    useGeoFilter = false;
    notifyListeners();
  }

  void setConfig({bool? auc, bool? rent, bool? pp, bool? kycBid, bool? maint}) {
    if (auc != null) enableAuctions = auc;
    if (rent != null) enableRentals = rent;
    if (pp != null) enablePayPal = pp;
    if (kycBid != null) requireKycToBid = kycBid;
    if (maint != null) maintenanceMode = maint;
    notifyListeners();
  }

  void addCategory(String name) {
    final id = 'cat_${DateTime.now().millisecondsSinceEpoch}';
    categories.add(CategoryItem(id, name, Icons.label_rounded, const ['الحالة']));
    notifyListeners();
  }

  bool addListing(
    String title,
    String categoryId,
    double priceSar,
    String condition,
    bool isAuction,
    bool isFeatured,
    String rentalPeriod, {
    bool isRental = false,
    String imageUrl = '',
    GeoPoint? location,
  }) {
    final requiredCoins = isFeatured ? featuredAdCostCoins : standardAdCostCoins;
    if (goldCoins < requiredCoins) {
      return false;
    }
    if (requiredCoins > 0) {
      goldCoins -= requiredCoins;
    }
    final rental = isRental || categoryId == 'rentals' || rentalPeriod.isNotEmpty;
    if (location != null) userLocation = location;
    final newId = '${DateTime.now().millisecondsSinceEpoch}';
    final ownerRec = registerOrGetUser(name: userName, phone: userPhone, initialCoins: goldCoins);
    ownerRec.walletCoins = goldCoins;
    linkListingToUser(ownerRec.uniqueIp, newId);
    listings.insert(
      0,
      ListingItem(
        id: newId,
        title: title,
        categoryId: categoryId,
        priceSar: priceSar,
        condition: condition,
        region: location?.region ?? region,
        gov: location?.city ?? gov,
        district: location?.district ?? district,
        seller: userName,
        sellerVerified: kycStatus == KycStatus.verified || phoneVerified,
        location: location,
        createdByMe: true,
        isFeatured: isFeatured,
        isAuction: isAuction,
        isRental: rental,
        rentalPeriod: rentalPeriod,
        imageUrl: imageUrl.isNotEmpty
            ? imageUrl
            : AppImages.fallbackForCategory(categoryId),
      ),
    );
    notifyListeners();
    return true;
  }

  bool bumpListing(ListingItem item) {
    if (goldCoins < bumpCost) return false;
    goldCoins -= bumpCost;
    item.bumpedAt = DateTime.now();
    notifyListeners();
    return true;
  }

  bool featureListing(ListingItem item) {
    if (item.isFeatured) return true;
    if (goldCoins < featureCost) return false;
    goldCoins -= featureCost;
    item.isFeatured = true;
    notifyListeners();
    return true;
  }

  bool placeBid(double inc) {
    if (requireKycToBid && kycStatus != KycStatus.verified) return false;
    auctionBid += inc;
    bids.insert(0, BidItem(userName, auctionBid, 'الآن'));
    notifyListeners();
    return true;
  }

  void sendMessage(String text) {
    if (text.trim().isEmpty) return;
    messages.add(ChatItem(text.trim(), true, 'الآن'));
    notifyListeners();
  }

  void buyCoins(CoinPkg pkg) {
    goldCoins += pkg.coins + pkg.bonus;
    totalPaypalOps++;
    notifyListeners();
  }

  void submitKyc(String docType, String idNum) {
    final masked = idNum.length >= 6
        ? '${idNum.substring(0, 4)}****${idNum.substring(idNum.length - 2)}'
        : idNum;
    kycStatus = KycStatus.pendingReview;
    kycQueue.insert(
        0,
        KycItem('k_${DateTime.now().millisecondsSinceEpoch}', userName, docType,
            masked, 'الآن'));
    notifyListeners();
  }

  void reviewKyc(KycItem item, bool approve) {
    item.status = approve ? KycStatus.verified : KycStatus.rejected;
    if (item.userName == userName) {
      kycStatus = item.status;
    }
    notifyListeners();
  }
}

class HarajSaudiApp extends StatefulWidget {
  final HarajState? state;
  const HarajSaudiApp({super.key, this.state});
  @override
  State<HarajSaudiApp> createState() => _HarajSaudiAppState();
}

class _HarajSaudiAppState extends State<HarajSaudiApp>
    with WidgetsBindingObserver {
  late final HarajState state = widget.state ?? HarajState();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    // حفظ فوري عند خروج المستخدم من التطبيق حتى لا تضيع البيانات.
    if (lifecycle == AppLifecycleState.paused ||
        lifecycle == AppLifecycleState.detached) {
      unawaited(state.saveNow());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final preset = state.themePreset;
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'حراج السعودية',
          locale: const Locale('ar', 'SA'),
          supportedLocales: const [Locale('ar', 'SA'), Locale('en', 'US')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.build(preset, Brightness.light),
          darkTheme: AppTheme.build(preset, Brightness.dark),
          themeMode: state.themeMode,
          themeAnimationDuration: const Duration(milliseconds: 320),
          themeAnimationCurve: Curves.easeOutCubic,
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          home: state.isLoggedIn ? MainShell(state) : LoginPage(state),
        );
      },
    );
  }
}

/// مسار صفحة يُعاد بناؤها تلقائياً عند أي تغيير في الحالة،
/// حتى تبقى الصفحات المفتوحة فوق بعضها مرتبطة بالبيانات الحية.
Route<T> stateRoute<T>(HarajState st, Widget Function() page) {
  return MaterialPageRoute<T>(
    builder: (_) => ListenableBuilder(
      listenable: st,
      builder: (context, _) => page(),
    ),
  );
}

/// رسالة سريعة موحدة الشكل (نجاح/خطأ) في أسفل الشاشة.
void showAppSnack(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final p = context.palette;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: error ? p.danger : null,
        content: Row(
          children: [
            Icon(
              error ? Icons.error_outline_rounded : Icons.check_circle_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
}

class NetworkPhoto extends StatelessWidget {
  final String url;
  final double? height;
  final double? width;
  final BoxFit fit;
  final BorderRadius? borderRadius;

  const NetworkPhoto({
    super.key,
    required this.url,
    this.height,
    this.width,
    this.fit = BoxFit.cover,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final img = Image.network(
      url,
      height: height,
      width: width,
      fit: fit,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
          height: height,
          width: width,
          color: context.palette.border.withValues(alpha: 0.5),
          child: Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: context.palette.primary,
              ),
            ),
          ),
        );
      },
      errorBuilder: (context, _, __) => Container(
        height: height,
        width: width,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [context.palette.primaryDark, context.palette.primaryLight],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
        ),
        child: const Center(
          child: Icon(Icons.image_outlined, color: Colors.white70, size: 40),
        ),
      ),
    );
    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: img);
    }
    return img;
  }
}

/// يحوّل الأرقام العربية الهندية (٠١٢...) إلى أرقام لاتينية قبل التحويل لرقم.
String normalizeDigits(String input) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  final b = StringBuffer();
  for (final ch in input.split('')) {
    final i = arabic.indexOf(ch);
    final j = persian.indexOf(ch);
    if (i >= 0) {
      b.write(i);
    } else if (j >= 0) {
      b.write(j);
    } else if (ch == '٫') {
      b.write('.');
    } else {
      b.write(ch);
    }
  }
  return b.toString();
}

String formatSar(double price) {
  if (price.isNaN || price.isInfinite) return '— ر.س';
  final negative = price < 0;
  final cents = (price.abs() * 100).round();
  final str = (cents ~/ 100).toString();
  final fraction = cents % 100;
  final buffer = StringBuffer();
  for (int i = 0; i < str.length; i++) {
    final fromEnd = str.length - i;
    buffer.write(str[i]);
    if (fromEnd > 1 && fromEnd % 3 == 1) buffer.write(',');
  }
  if (fraction != 0) {
    buffer.write('.${fraction.toString().padLeft(2, '0')}');
  }
  return '${negative ? '-' : ''}${buffer.toString()} ر.س';
}

class MainShell extends StatefulWidget {
  final HarajState st;
  const MainShell(this.st, {super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int idx = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(widget.st),
      AuctionPage(widget.st),
      AddListingPage(widget.st, onAdded: () => setState(() => idx = 0)),
      ChatPage(widget.st),
      ProfilePage(widget.st),
    ];
    return Scaffold(
      body: widget.st.maintenanceMode
          ? Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.build_circle_outlined,
                        size: 64, color: context.palette.primary),
                    SizedBox(height: 12),
                    Text('الموقع في وضع الصيانة حالياً',
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            )
          : pages[idx],
      bottomNavigationBar: NavigationBar(
        selectedIndex: idx,
        onDestinationSelected: (i) => setState(() => idx = i),
        destinations: [
          NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded, color: context.palette.primary),
              label: 'الرئيسية'),
          NavigationDestination(
              icon: Icon(Icons.gavel_outlined),
              selectedIcon: Icon(Icons.gavel_rounded, color: context.palette.primary),
              label: 'المزاد'),
          NavigationDestination(
              icon: Icon(Icons.add_circle_outline_rounded),
              selectedIcon:
                  Icon(Icons.add_circle_rounded, color: context.palette.primary),
              label: 'أضف إعلان'),
          NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline_rounded),
              selectedIcon:
                  Icon(Icons.chat_bubble_rounded, color: context.palette.primary),
              label: 'الرسائل'),
          NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon:
                  Icon(Icons.person_rounded, color: context.palette.primary),
              label: 'حسابي'),
        ],
      ),
    );
  }
}

class HomePage extends StatelessWidget {
  final HarajState st;
  const HomePage(this.st, {super.key});

  void _openFilters(BuildContext context) {
    String r = st.region;
    String g = st.gov;
    String d = st.district;
    String cond = st.conditionFilter;
    bool ver = st.verifiedOnly;
    bool geoOn = st.useGeoFilter;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final govs = st.geo[r]?.keys.toList() ?? [];
          if (!govs.contains(g) && govs.isNotEmpty) g = govs.first;
          final dists = st.geo[r]?[g] ?? [];
          if (!dists.contains(d) && dists.isNotEmpty) d = dists.first;

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: context.palette.border,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('تصفية النتائج',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تفعيل التصفية الجغرافية'),
                  value: geoOn,
                  onChanged: (v) => setS(() => geoOn = v),
                ),
                if (geoOn) ...[
                  DropdownButtonFormField<String>(
                    initialValue: r,
                    decoration: const InputDecoration(labelText: 'المنطقة'),
                    items: st.geo.keys
                        .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                        .toList(),
                    onChanged: (v) => setS(() => r = v ?? r),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: g,
                          decoration: const InputDecoration(labelText: 'المدينة'),
                          items: govs
                              .map((e) =>
                                  DropdownMenuItem(value: e, child: Text(e)))
                              .toList(),
                          onChanged: (v) => setS(() => g = v ?? g),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: d,
                          decoration: const InputDecoration(labelText: 'الحي'),
                          items: dists
                              .map((e) =>
                                  DropdownMenuItem(value: e, child: Text(e)))
                              .toList(),
                          onChanged: (v) => setS(() => d = v ?? d),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                DropdownButtonFormField<String>(
                  initialValue: cond,
                  decoration: const InputDecoration(labelText: 'الحالة'),
                  items: ['الكل', 'جديد', 'مستعمل']
                      .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                      .toList(),
                  onChanged: (v) => setS(() => cond = v ?? cond),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('البائعين الموثقين فقط'),
                  value: ver,
                  onChanged: (v) => setS(() => ver = v),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          st.clearFilters();
                          Navigator.pop(ctx);
                        },
                        child: const Text('مسح الكل'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          st.setFilters(r, g, d, cond, ver, geoOn);
                          Navigator.pop(ctx);
                        },
                        child: const Text('تطبيق'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = st.filtered;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  context.palette.primaryDark,
                  context.palette.primary,
                  context.palette.primaryLight
                ],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius:
                  BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.storefront_rounded,
                              color: Colors.white, size: 22),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('حراج السعودية',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800)),
                              Text('تصفح أحدث العروض في جميع مناطق المملكة',
                                  style: TextStyle(
                                      color: Colors.white70, fontSize: 12)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: context.palette.goldLight,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.monetization_on_rounded,
                                  color: context.palette.gold, size: 16),
                              const SizedBox(width: 4),
                              Text(
                                '${st.goldCoins}',
                                style: TextStyle(
                                    color: context.palette.gold,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            onChanged: st.setQuery,
                            decoration: InputDecoration(
                              hintText: 'ابحث عن سيارة، شقة، جوال...',
                              prefixIcon: Icon(Icons.search_rounded,
                                  color: context.palette.primary),
                              contentPadding:
                                  const EdgeInsets.symmetric(vertical: 12),
                              filled: true,
                              fillColor: context.palette.card,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () => _openFilters(context),
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.3)),
                            ),
                            child: const Icon(Icons.tune_rounded,
                                color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Stack(
                children: [
                  const NetworkPhoto(
                    url: AppImages.homeBanner,
                    height: 145,
                    width: double.infinity,
                  ),
                  Container(
                    height: 145,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerRight,
                        end: Alignment.centerLeft,
                        colors: [
                          context.palette.primaryDark.withValues(alpha: 0.9),
                          context.palette.primaryDark.withValues(alpha: 0.35),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    right: 18,
                    top: 22,
                    bottom: 22,
                    left: 90,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: context.palette.gold,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text('عروض مميزة اليوم',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'اكتشف أفضل الصفقات والمزادات الموثوقة في الرياض وجدة والقصيم',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 54,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              children: [
                _CategoryChip(
                  label: 'الكل',
                  icon: Icons.apps_rounded,
                  selected: st.catId == 'all',
                  onTap: () => st.setCategory('all'),
                ),
                ...st.categories.map(
                  (c) => _CategoryChip(
                    label: c.name,
                    icon: c.icon,
                    selected: st.catId == c.id,
                    onTap: () => st.setCategory(c.id),
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'الإعلانات المتاحة (${items.length})',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: context.palette.ink),
                ),
                if (st.useGeoFilter ||
                    st.catId != 'all' ||
                    st.conditionFilter != 'الكل' ||
                    st.verifiedOnly ||
                    st.query.isNotEmpty)
                  TextButton.icon(
                    onPressed: st.clearFilters,
                    icon: const Icon(Icons.clear_all_rounded, size: 18),
                    label: const Text('مسح التصفية'),
                  ),
              ],
            ),
          ),
        ),
        if (items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.search_off_rounded,
                        size: 56, color: context.palette.muted),
                    SizedBox(height: 10),
                    Text('لا توجد إعلانات مطابقة لخيارات البحث الحالية',
                        style: TextStyle(color: context.palette.muted, fontSize: 15)),
                  ],
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            sliver: SliverList.separated(
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (context, i) => ListingCard(
                item: items[i],
                onTap: () => Navigator.push(
                  context,
                  stateRoute(st, () => ListingDetailPage(st, items[i])),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Material(
        color: selected ? context.palette.primary : context.palette.card,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: selected ? context.palette.primary : context.palette.border,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon,
                    size: 16,
                    color: selected ? Colors.white : context.palette.primary),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : context.palette.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData icon;

  const _Badge({required this.label, required this.color, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
                color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

class ListingCard extends StatelessWidget {
  final ListingItem item;
  final VoidCallback onTap;

  const ListingCard({super.key, required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.palette.card,
      borderRadius: BorderRadius.circular(20),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: context.palette.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  NetworkPhoto(
                    url: item.primaryImage,
                    height: 195,
                    width: double.infinity,
                  ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.05),
                            Colors.black.withValues(alpha: 0.45),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (item.isFeatured)
                          _Badge(
                              label: 'مميز',
                              color: context.palette.gold,
                              icon: Icons.star_rounded),
                        if (item.isAuction)
                          _Badge(
                              label: 'مزاد',
                              color: context.palette.danger,
                              icon: Icons.gavel_rounded),
                        if (item.isRental)
                          _Badge(
                              label: item.rentalPeriod.isNotEmpty
                                  ? 'إيجار ${item.rentalPeriod}'
                                  : 'إيجار',
                              color: context.palette.primaryLight,
                              icon: Icons.apartment_rounded),
                      ],
                    ),
                  ),
                  Positioned(
                    bottom: 12,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: context.palette.primaryDark.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        item.isRental && item.rentalPeriod.isNotEmpty
                            ? '${formatSar(item.priceSar)} / ${item.rentalPeriod}'
                            : formatSar(item.priceSar),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 12,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        item.condition,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: context.palette.ink,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(Icons.location_on_outlined,
                            size: 16, color: context.palette.primary),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '${item.gov} • ${item.district}',
                            style: TextStyle(
                                color: context.palette.muted, fontSize: 13),
                          ),
                        ),
                        Icon(
                          Icons.verified_rounded,
                          size: 16,
                          color: item.sellerVerified
                              ? context.palette.verifiedBlue
                              : context.palette.muted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          item.seller,
                          style: TextStyle(
                            color: context.palette.ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ListingDetailPage extends StatefulWidget {
  final HarajState st;
  final ListingItem item;
  const ListingDetailPage(this.st, this.item, {super.key});

  @override
  State<ListingDetailPage> createState() => _ListingDetailPageState();
}

class _ListingDetailPageState extends State<ListingDetailPage> {
  final PageController _pageCtrl = PageController();
  int _current = 0;

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final gallery = item.allImages;

    return Scaffold(
      appBar: AppBar(
        title: const Text('تفاصيل الإعلان'),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(
                  text: 'حراج السعودية — ${widget.item.title} (${formatSar(widget.item.priceSar)})'));
              if (!context.mounted) return;
              showAppSnack(context, 'تم نسخ بيانات الإعلان للمشاركة');
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 100),
        children: [
          Stack(
            children: [
              SizedBox(
                height: 280,
                child: PageView.builder(
                  controller: _pageCtrl,
                  itemCount: gallery.length,
                  onPageChanged: (i) => setState(() => _current = i),
                  itemBuilder: (_, i) => NetworkPhoto(
                    url: gallery[i],
                    height: 280,
                    width: double.infinity,
                  ),
                ),
              ),
              Positioned(
                top: 14,
                right: 14,
                child: Wrap(
                  spacing: 6,
                  children: [
                    if (item.isFeatured)
                      _Badge(
                          label: 'مميز',
                          color: context.palette.gold,
                          icon: Icons.star_rounded),
                    if (item.isAuction)
                      _Badge(
                          label: 'مزاد',
                          color: context.palette.danger,
                          icon: Icons.gavel_rounded),
                    if (item.isRental)
                      _Badge(
                          label: item.rentalPeriod.isNotEmpty
                              ? 'إيجار ${item.rentalPeriod}'
                              : 'إيجار',
                          color: context.palette.primaryLight,
                          icon: Icons.apartment_rounded),
                  ],
                ),
              ),
              Positioned(
                bottom: 14,
                left: 14,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '${_current + 1} / ${gallery.length}',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
          if (gallery.length > 1)
            SizedBox(
              height: 76,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                itemCount: gallery.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => GestureDetector(
                  onTap: () => _pageCtrl.animateToPage(
                    i,
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOut,
                  ),
                  child: Container(
                    width: 72,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: i == _current
                            ? context.palette.primary
                            : context.palette.border,
                        width: i == _current ? 2.2 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: NetworkPhoto(url: gallery[i], fit: BoxFit.cover),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: context.palette.ink,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: context.palette.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.payments_outlined,
                          color: context.palette.primary),
                      const SizedBox(width: 8),
                      Text(
                        item.isRental && item.rentalPeriod.isNotEmpty
                            ? '${formatSar(item.priceSar)} / ${item.rentalPeriod}'
                            : formatSar(item.priceSar),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: context.palette.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        if (widget.st.isOwnListing(item))
                          UserAvatar(
                            path: widget.st.avatarPath,
                            name: item.seller,
                            radius: 24,
                          )
                        else
                          CircleAvatar(
                            radius: 24,
                            backgroundColor:
                                context.palette.primary.withValues(alpha: 0.12),
                            child: Icon(Icons.storefront_rounded,
                                color: context.palette.primary),
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(item.seller,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15)),
                                  ),
                                  if (item.sellerVerified) ...[
                                    const SizedBox(width: 4),
                                    Icon(Icons.verified_rounded,
                                        size: 16,
                                        color: context.palette.verifiedBlue),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${item.region} • ${item.gov} • ${item.district}',
                                style: TextStyle(
                                    color: context.palette.muted, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (item.location != null)
                  LocationSummaryCard(
                    point: item.location!,
                    title: 'موقع الإعلان',
                    distanceMeters: widget.st.distanceToListing(item),
                  )
                else
                  Card(
                    child: ListTile(
                      leading: Icon(Icons.location_on_outlined,
                          color: context.palette.primary),
                      title: Text(item.locationLabel),
                      subtitle: const Text('الموقع الدقيق يُحدد مع البائع'),
                    ),
                  ),
                const SizedBox(height: 16),
                const Text('وصف الإعلان',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(
                  item.description,
                  style: TextStyle(
                      fontSize: 15, color: context.palette.ink, height: 1.6),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          final ok = widget.st.bumpListing(item);
                          showAppSnack(
                            context,
                            ok
                                ? 'تم رفع الإعلان للأعلى'
                                : 'رصيد العملات غير كافٍ (تحتاج ${widget.st.bumpCost} عملة)',
                            error: !ok,
                          );
                        },
                        icon: const Icon(Icons.arrow_upward_rounded),
                        label: Text('رفع (${widget.st.bumpCost})'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          final already = item.isFeatured;
                          final ok = widget.st.featureListing(item);
                          showAppSnack(
                            context,
                            already
                                ? 'الإعلان مميز بالفعل'
                                : ok
                                    ? 'تم تمييز الإعلان بنجاح'
                                    : 'رصيد العملات غير كافٍ (تحتاج ${widget.st.featureCost} عملة)',
                            error: !ok,
                          );
                        },
                        icon: Icon(Icons.star_outline_rounded,
                            color: context.palette.gold),
                        label: Text('تمييز (${widget.st.featureCost})'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: context.palette.card,
            border: Border(top: BorderSide(color: context.palette.border)),
          ),
          child: widget.st.isOwnListing(item)
              ? Row(
                  children: [
                    Icon(Icons.storefront_rounded,
                        color: context.palette.primary),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('هذا إعلانك • يمكنك رفعه أو تمييزه من الأعلى'),
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: item.isAuction
                          ? FilledButton.icon(
                              style: FilledButton.styleFrom(
                                  backgroundColor: context.palette.danger),
                              onPressed: () => Navigator.push(
                                context,
                                stateRoute(
                                    widget.st, () => AuctionPage(widget.st)),
                              ),
                              icon: const Icon(Icons.gavel_rounded),
                              label: const Text('دخول المزاد'),
                            )
                          : FilledButton.icon(
                              onPressed: () => showPurchaseRequestSheet(
                                  context, widget.st, item),
                              icon: const Icon(Icons.shopping_bag_outlined),
                              label: Text(
                                  item.isRental ? 'طلب حجز' : 'طلب شراء'),
                            ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      tooltip: 'مراسلة البائع',
                      onPressed: () => Navigator.push(
                        context,
                        stateRoute(widget.st, () => ChatPage(widget.st)),
                      ),
                      icon: const Icon(Icons.chat_rounded),
                    ),
                    if (!item.isRental) ...[
                      const SizedBox(width: 6),
                      IconButton.outlined(
                        tooltip: 'طلب عربية شحن',
                        onPressed: () => Navigator.push(
                          context,
                          stateRoute(
                            widget.st,
                            () => ShippingRequestPage(widget.st, listing: item),
                          ),
                        ),
                        icon: const Icon(Icons.local_shipping_outlined),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

class AuctionPage extends StatefulWidget {
  final HarajState st;
  const AuctionPage(this.st, {super.key});
  @override
  State<AuctionPage> createState() => _AuctionPageState();
}

class _AuctionPageState extends State<AuctionPage> {
  Timer? _timer;
  late int secs = widget.st.auctionSeconds;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && secs > 0) setState(() => secs--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = secs ~/ 3600;
    final m = (secs % 3600) ~/ 60;
    final s = secs % 60;
    return Scaffold(
      appBar: AppBar(title: const Text('المزاد المباشر')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              children: [
                const NetworkPhoto(
                  url: AppImages.landCruiser,
                  height: 210,
                  width: double.infinity,
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: _Badge(
                    label:
                        '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}',
                    color: context.palette.danger,
                    icon: Icons.timer_outlined,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('تويوتا لاندكروزر VXR 2023 فل كامل',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(
                    'أعلى سومة حالية: ${formatSar(widget.st.auctionBid)}',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: context.palette.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'رسوم المشاركة في المزاد: ${widget.st.auctionEntryFeeCoins} عملة',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.palette.muted),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [500.0, 1000.0, 5000.0].map((inc) {
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: FilledButton(
                            onPressed: () {
                              if (secs <= 0) {
                                showAppSnack(context, 'انتهى وقت المزاد', error: true);
                                return;
                              }
                              final ok = widget.st.placeBid(inc);
                              showAppSnack(
                                context,
                                ok
                                    ? 'تم تسجيل مزايدتك بنجاح'
                                    : 'يجب توثيق الهوية للمزايدة',
                                error: !ok,
                              );
                            },
                            child: Text('+${inc.toInt()}'),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('سجل المزايدات',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ...widget.st.bids.map(
            (b) => Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: context.palette.surface,
                  child: Icon(Icons.gavel_rounded, color: context.palette.primary),
                ),
                title: Text(b.name,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(b.time),
                trailing: Text(
                  formatSar(b.amount),
                  style: TextStyle(
                      color: context.palette.primary, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AddListingPage extends StatefulWidget {
  final HarajState st;
  final VoidCallback onAdded;
  const AddListingPage(this.st, {super.key, required this.onAdded});
  @override
  State<AddListingPage> createState() => _AddListingPageState();
}

class _AddListingPageState extends State<AddListingPage> {
  final titleCtrl = TextEditingController();
  final priceCtrl = TextEditingController();
  String cat = 'furniture';
  String cond = 'مستعمل';
  String rentalPeriod = '';
  bool isAuction = false;
  bool isFeatured = false;
  bool _publishing = false;

  @override
  void dispose() {
    titleCtrl.dispose();
    priceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إضافة إعلان جديد')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: titleCtrl,
            decoration: const InputDecoration(labelText: 'عنوان الإعلان'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: cat,
            decoration: const InputDecoration(labelText: 'القسم'),
            items: widget.st.categories
                .where((c) => c.id != 'auctions')
                .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                .toList(),
            onChanged: (v) => setState(() => cat = v ?? cat),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: priceCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'السعر (ر.س)'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: cond,
            decoration: const InputDecoration(labelText: 'الحالة'),
            items: ['جديد', 'مستعمل']
                .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                .toList(),
            onChanged: (v) => setState(() => cond = v ?? cond),
          ),
          if (cat == 'rentals') ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: rentalPeriod.isEmpty ? 'شهري' : rentalPeriod,
              decoration: const InputDecoration(labelText: 'مدة الإيجار'),
              items: ['يومي', 'شهري', 'سنوي']
                  .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                  .toList(),
              onChanged: (v) => setState(() => rentalPeriod = v ?? 'شهري'),
            ),
          ],
          SwitchListTile(
            title: const Text('عرض في المزاد'),
            value: isAuction,
            onChanged: (v) => setState(() => isAuction = v),
          ),
          SwitchListTile(
            title: Text('تمييز الإعلان (${widget.st.featuredAdCostCoins} عملة • ${widget.st.featuredDurationDays} أيام)'),
            subtitle: Text('الإعلان العادي: ${widget.st.standardAdCostCoins} عملة • مدة البقاء: ${widget.st.adDurationDays} يوم'),
            value: isFeatured,
            onChanged: (v) => setState(() => isFeatured = v),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _publishing ? null : () async {
              if (!await ensureSignedIn(context, widget.st)) return;
              if (!context.mounted) return;
              final title = titleCtrl.text.trim();
              final price = double.tryParse(
                      normalizeDigits(priceCtrl.text).replaceAll(',', '').trim()) ??
                  0;
              if (title.length < 4) {
                showAppSnack(context, 'اكتب عنواناً واضحاً للإعلان (4 أحرف على الأقل)',
                    error: true);
                return;
              }
              if (price <= 0 || price > 100000000) {
                showAppSnack(context, 'أدخل سعراً صحيحاً بالريال', error: true);
                return;
              }
              setState(() => _publishing = true);
              final location = await requireLocation(
                context,
                widget.st,
                reason:
                    'موقع الإعلان إجباري حتى يرى المشترون المسافة ويطلبوا الشحن بدقة.',
              );
              if (mounted) setState(() => _publishing = false);
              if (location == null || !context.mounted) {
                if (context.mounted) {
                  showAppSnack(context, 'لا يمكن نشر الإعلان بدون تحديد الموقع',
                      error: true);
                }
                return;
              }
              final ok = widget.st.addListing(
                title,
                cat,
                price,
                cond,
                isAuction,
                isFeatured,
                cat == 'rentals'
                    ? (rentalPeriod.isEmpty ? 'شهري' : rentalPeriod)
                    : '',
                location: location,
              );
              if (!ok) {
                final need = isFeatured
                    ? widget.st.featuredAdCostCoins
                    : widget.st.standardAdCostCoins;
                showAppSnack(
                  context,
                  'رصيدك ${widget.st.goldCoins} عملة ولا يكفي — تحتاج $need عملة للنشر',
                  error: true,
                );
                return;
              }
              titleCtrl.clear();
              priceCtrl.clear();
              setState(() {
                isAuction = false;
                isFeatured = false;
              });
              showAppSnack(context, 'تم نشر إعلانك بنجاح');
              widget.onAdded();
            },
            icon: const Icon(Icons.publish_rounded),
            label: Text(_publishing ? 'جاري تحديد الموقع...' : 'نشر الإعلان الآن'),
          ),
        ],
      ),
    );
  }
}

class ChatPage extends StatefulWidget {
  final HarajState st;
  const ChatPage(this.st, {super.key});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final msgCtrl = TextEditingController();
  final scrollCtrl = ScrollController();

  @override
  void dispose() {
    msgCtrl.dispose();
    scrollCtrl.dispose();
    super.dispose();
  }

  void _send() {
    final text = msgCtrl.text.trim();
    if (text.isEmpty) return;
    widget.st.sendMessage(text);
    msgCtrl.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!scrollCtrl.hasClients) return;
      scrollCtrl.animateTo(
        scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('المحادثة الفورية')),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: scrollCtrl,
              padding: const EdgeInsets.all(14),
              itemCount: widget.st.messages.length,
              itemBuilder: (_, i) {
                final m = widget.st.messages[i];
                return Align(
                  alignment:
                      m.isMe ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 5),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    constraints: const BoxConstraints(maxWidth: 280),
                    decoration: BoxDecoration(
                      color: m.isMe ? context.palette.primary : context.palette.card,
                      borderRadius: BorderRadius.circular(16),
                      border:
                          m.isMe ? null : Border.all(color: context.palette.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (m.isLiveLocation)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.location_on_rounded,
                                  color: context.palette.danger, size: 18),
                              const SizedBox(width: 4),
                              Text(m.locationLabel ?? '',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12)),
                            ],
                          ),
                        Text(
                          m.text,
                          style: TextStyle(
                              color: m.isMe ? Colors.white : context.palette.ink),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          m.time,
                          style: TextStyle(
                              fontSize: 10,
                              color: m.isMe ? Colors.white70 : context.palette.muted),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: msgCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration:
                          const InputDecoration(hintText: 'اكتب رسالتك...'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                        backgroundColor: context.palette.primary),
                    onPressed: _send,
                    icon: const Icon(Icons.send_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PayPalTopUpSection extends StatefulWidget {
  final HarajState st;
  const PayPalTopUpSection(this.st, {super.key});

  @override
  State<PayPalTopUpSection> createState() => _PayPalTopUpSectionState();
}

class _PayPalTopUpSectionState extends State<PayPalTopUpSection> {
  HarajState get st => widget.st;

  Future<void> _startPayPalOrder(int coins) async {
    try {
      final res = await st.createPayPalOrder(coins);
      final uri = Uri.parse(res['approveUrl'].toString());
      final launched =
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!mounted) return;
      if (!launched) {
        showAppSnack(context, 'تعذر فتح صفحة PayPal. تأكد من وجود متصفح على الجهاز.',
            error: true);
        return;
      }
      showAppSnack(
          context, 'أكمل الدفع في PayPal ثم عد واضغط «تأكيد واستلام العملات»');
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _confirmPayPalOrder() async {
    final orderId = st.pendingOrderId;
    if (orderId == null) return;
    final expected = st.pendingOrderCoins ?? 0;
    try {
      final res = await st.capturePayPalOrder(orderId);
      final coins = (res['coins'] as num?)?.toInt() ?? expected;
      if (!mounted) return;
      showAppSnack(context, 'تم تأكيد الدفع وإضافة $coins عملة إلى رصيدك');
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _cancelPending() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء طلب الدفع'),
        content: const Text(
            'إذا كنت قد دفعت فعلاً في PayPal فاضغط «تأكيد واستلام العملات» بدلاً من الإلغاء. هل تريد إلغاء الطلب المعلّق؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إلغاء الطلب'),
          ),
        ],
      ),
    );
    if (ok == true) st.clearPendingOrder();
  }

  Widget _statusBanner(BuildContext context) {
    final p = context.palette;
    String? text;
    Color color = p.gold;
    IconData icon = Icons.info_outline_rounded;
    if (!st.enablePayPal) {
      text = 'الشحن عبر PayPal متوقف مؤقتاً من الإدارة.';
    } else if (st.paypalBackendUrl.isEmpty) {
      text = 'خدمة الشحن غير مهيأة بعد. اضبط رابط السيرفر من لوحة التحكم.';
    } else if (st.backendStatus == BackendStatus.offline) {
      text = st.backendMessage;
      color = p.danger;
      icon = Icons.cloud_off_rounded;
    } else if (st.backendStatus == BackendStatus.degraded) {
      text = st.backendMessage;
    }
    if (text == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: TextStyle(color: p.ink, fontSize: 13, height: 1.4)),
          ),
          if (st.paypalBackendUrl.isNotEmpty &&
              st.backendStatus == BackendStatus.offline)
            TextButton(
              onPressed: st.refreshBackend,
              child: const Text('إعادة المحاولة'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final busy = st.paymentInProgress;
    final canPay = st.enablePayPal && st.paypalBackendUrl.isNotEmpty && !busy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _statusBanner(context),
        if (st.pendingOrderId != null)
          Card(
            color: p.goldLight,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.hourglass_top_rounded, color: p.gold),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'طلب دفع بانتظار التأكيد (${st.pendingOrderCoins ?? '—'} عملة)',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: busy ? null : _confirmPayPalOrder,
                    icon: busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.verified_rounded),
                    label: Text(busy ? 'جاري التحقق...' : 'تأكيد واستلام العملات'),
                  ),
                  TextButton(
                    onPressed: busy ? null : _cancelPending,
                    child: const Text('إلغاء الطلب المعلّق'),
                  ),
                ],
              ),
            ),
          ),
        if (st.packages.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.inventory_2_outlined),
              title: Text('لا توجد باقات متاحة حالياً'),
            ),
          ),
        ...st.packages.map(
          (pkg) => Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: p.goldLight,
                child: Icon(Icons.monetization_on_rounded, color: p.gold),
              ),
              title: Row(
                children: [
                  Flexible(
                    child: Text(pkg.title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  if (pkg.badge.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: p.gold,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        pkg.badge,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ],
              ),
              subtitle: Text(
                  '${formatSar(pkg.priceSar)} • يُدفع ${pkg.usdAmount.toStringAsFixed(2)} USD عبر PayPal'),
              trailing: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: p.paypalBlue,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
                onPressed: canPay ? () => _startPayPalOrder(pkg.coins) : null,
                child: const Text('شحن'),
              ),
            ),
          ),
        ),
        if (st.lastSyncAt != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'الأسعار محدّثة من السيرفر',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

class KycPage extends StatefulWidget {
  final HarajState st;
  const KycPage(this.st, {super.key});
  @override
  State<KycPage> createState() => _KycPageState();
}

class _KycPageState extends State<KycPage> {
  String doc = 'هوية وطنية';
  final idCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    idCtrl.dispose();
    super.dispose();
  }

  /// الهوية الوطنية تبدأ بـ 1 والإقامة بـ 2، وكلاهما 10 أرقام.
  String? _validate(String raw) {
    final v = normalizeDigits(raw).replaceAll(RegExp(r'\s'), '');
    if (v.isEmpty) return 'أدخل رقم الوثيقة';
    if (!RegExp(r'^\d{10}$').hasMatch(v)) return 'الرقم يجب أن يتكون من 10 أرقام';
    final expected = doc == 'إقامة' ? '2' : '1';
    if (!v.startsWith(expected)) {
      return doc == 'إقامة'
          ? 'رقم الإقامة يبدأ بالرقم 2'
          : 'رقم الهوية الوطنية يبدأ بالرقم 1';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pending = widget.st.kycStatus == KycStatus.pendingReview;
    return Scaffold(
      appBar: AppBar(title: const Text('توثيق الحساب')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (pending)
            Card(
              color: p.goldLight,
              child: ListTile(
                leading: Icon(Icons.hourglass_top_rounded, color: p.gold),
                title: const Text('طلب التوثيق قيد المراجعة'),
                subtitle: const Text('سيتم إشعارك فور مراجعة الإدارة لطلبك.'),
              ),
            ),
          if (widget.st.kycStatus == KycStatus.verified)
            Card(
              child: ListTile(
                leading: Icon(Icons.verified_rounded, color: p.verifiedBlue),
                title: const Text('حسابك موثق'),
              ),
            ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: doc,
            decoration: const InputDecoration(labelText: 'نوع الوثيقة'),
            items: const [
              DropdownMenuItem(value: 'هوية وطنية', child: Text('هوية وطنية')),
              DropdownMenuItem(value: 'إقامة', child: Text('إقامة')),
            ],
            onChanged: (v) => setState(() {
              doc = v ?? doc;
              _error = null;
            }),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: idCtrl,
            keyboardType: TextInputType.number,
            maxLength: 10,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: 'رقم الهوية / الإقامة',
              errorText: _error,
              prefixIcon: const Icon(Icons.badge_outlined),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            icon: const Icon(Icons.send_rounded),
            onPressed: pending
                ? null
                : () {
                    final err = _validate(idCtrl.text);
                    setState(() => _error = err);
                    if (err != null) return;
                    widget.st.submitKyc(
                        doc, normalizeDigits(idCtrl.text).replaceAll(RegExp(r'\s'), ''));
                    showAppSnack(context, 'تم إرسال طلب التوثيق للمراجعة');
                    Navigator.pop(context);
                  },
            label: const Text('إرسال للتوثيق'),
          ),
        ],
      ),
    );
  }
}

class AdminPage extends StatefulWidget {
  final HarajState st;
  const AdminPage(this.st, {super.key});
  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  final newCat = TextEditingController();
  late final TextEditingController paypalCtrl =
      TextEditingController(text: widget.st.paypalBackendUrl);
  late final TextEditingController appKeyCtrl =
      TextEditingController(text: widget.st.appApiKey);
  late final TextEditingController adminKeyCtrl =
      TextEditingController(text: widget.st.adminApiKey);
  String? _urlError;

  @override
  void dispose() {
    newCat.dispose();
    paypalCtrl.dispose();
    appKeyCtrl.dispose();
    adminKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveAndConnect() async {
    FocusScope.of(context).unfocus();
    final error = widget.st.setPaypalBackendUrl(paypalCtrl.text);
    setState(() => _urlError = error);
    if (error != null) return;
    paypalCtrl.text = widget.st.paypalBackendUrl;
    widget.st.setBackendSecurityKeys(
      appKey: appKeyCtrl.text,
      adminKey: adminKeyCtrl.text,
    );
    if (widget.st.paypalBackendUrl.isEmpty) {
      showAppSnack(context, 'تم إلغاء ربط السيرفر');
      return;
    }
    final ok = await widget.st.refreshBackend();
    if (!mounted) return;
    showAppSnack(
      context,
      ok
          ? 'تم الاتصال بالسيرفر وتحديث الأسعار والباقات'
          : (widget.st.lastBackendError ?? widget.st.backendMessage),
      error: !ok,
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('لوحة التحكم الشاملة'),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'التحليل والأجهزة'),
              Tab(text: 'تحكم بدون كود'),
              Tab(text: 'توثيق الهويات'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ListView(
              padding: const EdgeInsets.all(14),
              children: [
                Card(
                  child: ListTile(
                    title: const Text('إجمالي التحميلات'),
                    trailing: Text(
                      '${widget.st.totalDownloads}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    title: const Text('مرات الدخول اليوم'),
                    trailing: Text(
                      '${widget.st.dailyLogins}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    title: const Text('عمليات شحن PayPal'),
                    trailing: Text(
                      '${widget.st.totalPaypalOps}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                ...widget.st.telemetry.map(
                  (u) => Card(
                    child: ListTile(
                      title: Text('${u.name} (${u.city})'),
                      subtitle: Text(
                        'الهاتف: ${u.device} • دخول: ${u.logins} • شحن: ${u.recharges} (${u.totalSar.toInt()} ر.س) • شراء: ${u.purchases}',
                      ),
                    ),
                  ),
                ),
              ],
            ),
            ListView(
              padding: const EdgeInsets.all(14),
              children: [
                Card(
                  color: context.palette.primary.withValues(alpha: 0.08),
                  child: ListTile(
                    leading: Icon(Icons.monetization_on_rounded, color: context.palette.primary),
                    title: const Text('إدارة العملات والأسعار والمنح', style: TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: const Text('تعديل أسعار المزادات والإعلانات، المدة، باقات العملات ومنح المستخدمين'),
                    trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                    onTap: () => Navigator.of(context).push(
                      stateRoute(widget.st, () => AdminEconomyPage(widget.st)),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  title: const Text('تفعيل المزادات'),
                  value: widget.st.enableAuctions,
                  onChanged: (v) => widget.st.setConfig(auc: v),
                ),
                SwitchListTile(
                  title: const Text('تفعيل الإيجار والحجز'),
                  value: widget.st.enableRentals,
                  onChanged: (v) => widget.st.setConfig(rent: v),
                ),
                SwitchListTile(
                  title: const Text('تفعيل PayPal'),
                  value: widget.st.enablePayPal,
                  onChanged: (v) => widget.st.setConfig(pp: v),
                ),
                SwitchListTile(
                  title: const Text('اشتراط التوثيق للمزايدة'),
                  value: widget.st.requireKycToBid,
                  onChanged: (v) => widget.st.setConfig(kycBid: v),
                ),
                SwitchListTile(
                  title: const Text('وضع الصيانة الشامل'),
                  value: widget.st.maintenanceMode,
                  onChanged: (v) => widget.st.setConfig(maint: v),
                ),
                const Divider(),
                const SizedBox(height: 8),
                const Text('ربط السيرفر (PayPal Orders v2)',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                _BackendStatusCard(widget.st),
                const SizedBox(height: 10),
                TextField(
                  controller: paypalCtrl,
                  keyboardType: TextInputType.url,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: 'رابط السيرفر',
                    hintText: 'https://your-service.onrender.com',
                    errorText: _urlError,
                    prefixIcon: const Icon(Icons.link_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: appKeyCtrl,
                  obscureText: true,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    labelText: 'APP_API_KEY (اختياري)',
                    hintText: 'مفتاح حماية طلبات التطبيق',
                    prefixIcon: Icon(Icons.key_rounded),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: adminKeyCtrl,
                  obscureText: true,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    labelText: 'ADMIN_API_KEY (اختياري)',
                    hintText: 'لمزامنة الأسعار — لا يُحفظ على الجهاز',
                    prefixIcon: Icon(Icons.admin_panel_settings_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.save_rounded),
                        label: const Text('حفظ والاتصال'),
                        onPressed: _saveAndConnect,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.wifi_tethering_rounded),
                        label: const Text('اختبار الاتصال'),
                        onPressed: widget.st.backendStatus ==
                                BackendStatus.checking
                            ? null
                            : () async {
                                final ok =
                                    await widget.st.checkBackendHealth();
                                if (!context.mounted) return;
                                showAppSnack(context, widget.st.backendMessage,
                                    error: !ok);
                              },
                      ),
                    ),
                  ],
                ),
                const Divider(),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: newCat,
                        decoration:
                            const InputDecoration(hintText: 'اسم قسم جديد...'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () {
                        final name = newCat.text.trim();
                        if (name.isEmpty) {
                          showAppSnack(context, 'اكتب اسم القسم أولاً',
                              error: true);
                          return;
                        }
                        if (widget.st.categories.any((c) => c.name == name)) {
                          showAppSnack(context, 'هذا القسم موجود مسبقاً',
                              error: true);
                          return;
                        }
                        widget.st.addCategory(name);
                        newCat.clear();
                        showAppSnack(context, 'تمت إضافة قسم «$name»');
                      },
                      child: const Text('إضافة قسم'),
                    ),
                  ],
                ),
              ],
            ),
            ListView(
              padding: const EdgeInsets.all(14),
              children: widget.st.kycQueue
                  .map(
                    (k) => Card(
                      child: ListTile(
                        title: Text(k.userName),
                        subtitle: Text(
                            '${k.docType} • ${k.maskedId} • ${k.submittedAt}'),
                        trailing: k.status == KycStatus.pendingReview
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: Icon(Icons.check_circle,
                                        color: context.palette.primary),
                                    onPressed: () =>
                                        widget.st.reviewKyc(k, true),
                                  ),
                                  IconButton(
                                    icon: Icon(Icons.cancel,
                                        color: context.palette.danger),
                                    onPressed: () =>
                                        widget.st.reviewKyc(k, false),
                                  ),
                                ],
                              )
                            : Text(k.status == KycStatus.verified
                                ? 'موثق'
                                : 'مرفوض'),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _BackendStatusCard extends StatelessWidget {
  final HarajState st;
  const _BackendStatusCard(this.st);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (Color color, IconData icon, String label) = switch (st.backendStatus) {
      BackendStatus.notConfigured => (p.muted, Icons.link_off_rounded, 'غير مربوط'),
      BackendStatus.checking => (p.gold, Icons.sync_rounded, 'جاري الفحص'),
      BackendStatus.online => (p.success, Icons.cloud_done_rounded, 'متصل'),
      BackendStatus.degraded => (p.gold, Icons.cloud_queue_rounded, 'متصل جزئياً'),
      BackendStatus.offline => (p.danger, Icons.cloud_off_rounded, 'غير متصل'),
    };
    final sync = st.lastSyncAt;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          if (st.backendStatus == BackendStatus.checking)
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: color),
            )
          else
            Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        color: color, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(st.backendMessage,
                    style: TextStyle(color: p.ink, fontSize: 12.5)),
                if (st.isBackendReady)
                  Text(
                    switch (st.smsProvider) {
                      'twilio' => 'رسائل التحقق: Twilio (حقيقية)',
                      'infobip' => 'رسائل التحقق: Infobip',
                      'textbee' => 'رسائل التحقق: textbee (من هاتف أندرويد)',
                      'dev' => 'رسائل التحقق: وضع تجريبي (بدون SMS)',
                      _ => 'رسائل التحقق: غير مفعّلة على السيرفر',
                    },
                    style: TextStyle(color: p.muted, fontSize: 11.5),
                  ),
                if (sync != null)
                  Text(
                    'آخر مزامنة: ${sync.hour.toString().padLeft(2, '0')}:${sync.minute.toString().padLeft(2, '0')}',
                    style: TextStyle(color: p.muted, fontSize: 11.5),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AdminEconomyPage extends StatefulWidget {
  final HarajState st;
  const AdminEconomyPage(this.st, {super.key});
  @override
  State<AdminEconomyPage> createState() => _AdminEconomyPageState();
}

class _AdminEconomyPageState extends State<AdminEconomyPage> {
  late final TextEditingController auctionFeeCtrl = TextEditingController(text: '${widget.st.auctionEntryFeeCoins}');
  late final TextEditingController standardAdCtrl = TextEditingController(text: '${widget.st.standardAdCostCoins}');
  late final TextEditingController featuredAdCtrl = TextEditingController(text: '${widget.st.featuredAdCostCoins}');
  late final TextEditingController adDaysCtrl = TextEditingController(text: '${widget.st.adDurationDays}');
  late final TextEditingController featuredDaysCtrl = TextEditingController(text: '${widget.st.featuredDurationDays}');
  final recipientCtrl = TextEditingController(text: 'المستخدم الحالي');
  final grantAmountCtrl = TextEditingController(text: '100');
  final grantReasonCtrl = TextEditingController(text: 'مكافأة من الإدارة');
  final List<TextEditingController> pkgCoinsCtrls = [];
  final List<TextEditingController> pkgPriceCtrls = [];
  final List<TextEditingController> pkgBadgeCtrls = [];

  @override
  void initState() {
    super.initState();
    _resetPackageControllers();
  }

  static String _priceText(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  /// يعيد بناء حقول الباقات لتطابق الباقات الحالية (بعد المزامنة مثلاً).
  void _resetPackageControllers() {
    final old = [...pkgCoinsCtrls, ...pkgPriceCtrls, ...pkgBadgeCtrls];
    pkgCoinsCtrls
      ..clear()
      ..addAll(widget.st.packages
          .map((p) => TextEditingController(text: '${p.coins}')));
    pkgPriceCtrls
      ..clear()
      ..addAll(widget.st.packages
          .map((p) => TextEditingController(text: _priceText(p.priceSar))));
    pkgBadgeCtrls
      ..clear()
      ..addAll(
          widget.st.packages.map((p) => TextEditingController(text: p.badge)));
    if (old.isNotEmpty) {
      // نتخلص من الحقول القديمة بعد انتهاء الإطار الحالي لتجنب استخدامها بعد الإتلاف.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final c in old) {
          c.dispose();
        }
      });
    }
  }

  void _reloadPricingFields() {
    auctionFeeCtrl.text = widget.st.auctionEntryFeeCoins.toString();
    standardAdCtrl.text = widget.st.standardAdCostCoins.toString();
    featuredAdCtrl.text = widget.st.featuredAdCostCoins.toString();
    adDaysCtrl.text = widget.st.adDurationDays.toString();
    featuredDaysCtrl.text = widget.st.featuredDurationDays.toString();
  }

  @override
  void dispose() {
    auctionFeeCtrl.dispose();
    standardAdCtrl.dispose();
    featuredAdCtrl.dispose();
    adDaysCtrl.dispose();
    featuredDaysCtrl.dispose();
    recipientCtrl.dispose();
    grantAmountCtrl.dispose();
    grantReasonCtrl.dispose();
    for (final c in pkgCoinsCtrls) { c.dispose(); }
    for (final c in pkgPriceCtrls) { c.dispose(); }
    for (final c in pkgBadgeCtrls) { c.dispose(); }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (pkgCoinsCtrls.length != widget.st.packages.length) {
      _resetPackageControllers();
    }
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('إدارة العملات والأسعار والمنح')),
        body: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('التحكم بأسعار الإعلانات والمدة والمزادات', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    TextField(controller: auctionFeeCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر المشاركة في المزاد (عملة)')),
                    const SizedBox(height: 8),
                    TextField(controller: standardAdCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر الإعلان العادي (عملة)')),
                    const SizedBox(height: 8),
                    TextField(controller: featuredAdCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر الإعلان المميز (عملة)')),
                    const SizedBox(height: 8),
                    TextField(controller: adDaysCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مدة الإعلان العادي (أيام)')),
                    const SizedBox(height: 8),
                    TextField(controller: featuredDaysCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مدة التمييز (أيام)')),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        icon: const Icon(Icons.save_rounded),
                        label: const Text('حفظ الإعدادات'),
                        onPressed: () {
                          int? read(TextEditingController c, int min) {
                            final v = int.tryParse(c.text.trim());
                            return (v == null || v < min) ? null : v;
                          }
                          final values = [
                            read(auctionFeeCtrl, 0),
                            read(standardAdCtrl, 0),
                            read(featuredAdCtrl, 0),
                            read(adDaysCtrl, 1),
                            read(featuredDaysCtrl, 1),
                          ];
                          if (values.any((v) => v == null)) {
                            showAppSnack(context,
                                'تحقق من القيم: يجب أن تكون أرقاماً صحيحة (المدة يوم واحد على الأقل)',
                                error: true);
                            return;
                          }
                          widget.st.updatePricingRules(
                            auctionFee: values[0],
                            standardAdCost: values[1],
                            featuredAdCost: values[2],
                            adDays: values[3],
                            featuredDays: values[4],
                          );
                          showAppSnack(context, 'تم حفظ إعدادات الأسعار والمدة');
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.cloud_upload_rounded),
                            label: const Text('مزامنة الأسعار مع السيرفر'),
                            onPressed: () async {
                              final ok = await widget.st.pushConfigToBackend();
                              if (!context.mounted) return;
                              showAppSnack(
                                context,
                                ok
                                    ? 'تمت مزامنة الأسعار والباقات مع السيرفر بنجاح'
                                    : 'تعذرت المزامنة: ${widget.st.lastBackendError ?? ''}',
                                error: !ok,
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.cloud_download_rounded),
                            label: const Text('سحب الإعدادات من السيرفر'),
                            onPressed: () async {
                              final ok = await widget.st.syncConfigFromBackend();
                              if (!mounted) return;
                              if (ok) {
                                setState(() {
                                  _reloadPricingFields();
                                  _resetPackageControllers();
                                });
                              }
                              if (!context.mounted) return;
                              showAppSnack(
                                context,
                                ok
                                    ? 'تم سحب الإعدادات والباقات من السيرفر بنجاح'
                                    : 'تعذر سحب الإعدادات: ${widget.st.lastBackendError ?? ''}',
                                error: !ok,
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('إدارة باقات العملات الذهبية', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    ...List.generate(widget.st.packages.length, (i) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: TextField(controller: pkgCoinsCtrls[i], keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'عملات الباقة ${i + 1}'))),
                                const SizedBox(width: 8),
                                Expanded(child: TextField(controller: pkgPriceCtrls[i], keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'السعر (ر.س)'))),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(child: TextField(controller: pkgBadgeCtrls[i], decoration: const InputDecoration(labelText: 'شارة الباقة (اختياري)'))),
                                const SizedBox(width: 8),
                                FilledButton(
                                  onPressed: () {
                                    final c = int.tryParse(pkgCoinsCtrls[i].text.trim());
                                    final p = double.tryParse(pkgPriceCtrls[i].text.trim());
                                    if (c == null || c <= 0 || p == null || p <= 0) {
                                      showAppSnack(context, 'أدخل عدد عملات وسعراً أكبر من صفر', error: true);
                                      return;
                                    }
                                    final duplicate = widget.st.packages
                                        .asMap()
                                        .entries
                                        .any((e) => e.key != i && e.value.coins == c);
                                    if (duplicate) {
                                      showAppSnack(context, 'توجد باقة أخرى بنفس عدد العملات', error: true);
                                      return;
                                    }
                                    widget.st.updateCoinPackage(i, c, p, pkgBadgeCtrls[i].text);
                                    showAppSnack(context, 'تم تحديث الباقة ${i + 1} — اضغط «مزامنة الأسعار مع السيرفر» لاعتمادها في الدفع');
                                  },
                                  child: const Text('حفظ'),
                                ),
                              ],
                            ),
                            if (i < widget.st.packages.length - 1) const Divider(),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('منح عملات ذهبية لمستخدم معين', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      children: ['المستخدم الحالي', widget.st.userName, ...widget.st.telemetry.map((e) => e.name)].toSet().map((name) {
                        return ActionChip(label: Text(name), onPressed: () => recipientCtrl.text = name);
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    TextField(controller: recipientCtrl, decoration: const InputDecoration(labelText: 'اسم المستخدم أو رقم الجوال أو المعرّف')),
                    const SizedBox(height: 8),
                    TextField(controller: grantAmountCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عدد العملات المراد منحها')),
                    const SizedBox(height: 8),
                    TextField(controller: grantReasonCtrl, decoration: const InputDecoration(labelText: 'سبب المنح')),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        icon: const Icon(Icons.card_giftcard_rounded),
                        label: const Text('منح العملات الآن'),
                        onPressed: () {
                          final amt = int.tryParse(grantAmountCtrl.text.trim()) ?? 0;
                          if (recipientCtrl.text.trim().isEmpty || amt <= 0 || amt > 1000000) {
                            showAppSnack(context, 'يرجى إدخال المستلم وعدد عملات صحيح', error: true);
                            return;
                          }
                          widget.st.grantCoinsToUser(recipient: recipientCtrl.text, amount: amt, reason: grantReasonCtrl.text);
                          showAppSnack(context, 'تم منح $amt عملة لـ ${recipientCtrl.text.trim()}');
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text('سجل المنح الأخيرة', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            if (widget.st.coinGrants.isEmpty)
              const Card(child: ListTile(title: Text('لا توجد منح مسجلة حتى الآن')))
            else
              ...widget.st.coinGrants.map((g) {
                final t = '${g.grantedAt.hour.toString().padLeft(2, '0')}:${g.grantedAt.minute.toString().padLeft(2, '0')}';
                return Card(
                  child: ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.card_giftcard_rounded)),
                    title: Text('${g.recipient} • +${g.amount} عملة'),
                    subtitle: Text('${g.reason} • الساعة $t'),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
